#!/usr/bin/env python3
"""Trial-run safety before #1035's controlled first run (#1148; A136): S1304-S1313, S1318, S1319.

Run by test/cases/s130[4-9]_mrr_*.sh, s131[0-3]_mrr_*.sh, s1318_mrr_*.sh and s1319_mrr_*.sh as

    python3 -I test/fixtures/merge-risk-run-1035/safety_1148.py <scenario> [--runner PATH]

S1304-S1308, S1310, S1318 and S1319 drive the runner through the command-line seam of seam.md with the offline
Adapter, built on matrix.py's `Lab` and lineup_1035.py's helpers. S1318 and S1319 also start the runner with a
sleeping stand-in for the offline session, and S1318 a live preflight with stand-in runtimes (live_1063.py).
S1309 and S1311-S1313 load the runner's modules in this process and give them stand-ins: no real runtime,
sandbox or login. `--runner` also selects which copy of the modules they load.

No model call, no network beyond loopback, no real credential: every login is synthetic, in the lab's own HOME or
in a directory of the lab that an arm names as CODEX_HOME.
"""

import base64
import contextlib
import copy
import glob
import importlib.machinery
import importlib.util
import io
import json
import os
import secrets
import select
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
from unittest.mock import patch

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, path):
    loader = importlib.machinery.SourceFileLoader(name, path)
    spec = importlib.util.spec_from_file_location(name, path, loader=loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


L = _load("lineup_1035_1148", os.path.join(HERE, "lineup_1035.py"))
M = L.M
L1063 = _load("live_1063_1148", os.path.join(HERE, "live_1063.py"))

j, rb, rj, wb, sha = M.j, M.rb, M.rj, M.wb, M.sha
Stop, expect, require, problem = M.Stop, M.expect, M.require, M.problem


def arm(fn, *args):
    """One arm; whatever stops it is its own problem and the other arms still run."""
    try:
        fn(*args)
    except Stop as stop:
        problem("%s: %s" % (fn.__name__, stop))
    except Exception as exc:
        problem("%s: the arm stopped on %s: %s" % (fn.__name__, type(exc).__name__, exc))


def overwrite(path, data):
    """Replace a file of a lab whatever mode it was left in, and keep that mode."""
    mode = os.stat(path).st_mode & 0o7777
    os.chmod(path, 0o600)
    wb(path, data)
    os.chmod(path, mode)


def as_bytes(document):
    return (json.dumps(document, sort_keys=True) + "\n").encode("utf-8")


# ======================================================================= S1304

def artifact(corpus):
    return next(n for n in sorted(os.listdir(corpus)) if n != "manifest.json" and os.path.getsize(j(corpus, n)))


def far_corpus(lab, not_this):
    """(sample ID, stored corpus) of the last sample in the manifest's list other than `not_this`: one that the
    call under test does not reach first, so only a comparison of every corpus sees the change."""
    sid = [s["id"] for s in lab.manifest["samples"] if s["id"] != not_this][-1]
    corpus = rj(j(lab.run_dir, "state", "plan.json"))["samples"][sid]["corpus"]
    require(sha(rb(j(corpus, "manifest.json"))) == lab.samples[sid]["corpus_manifest_sha256"],
            "setup: the stored corpus of %s is not the bound one before anything was changed" % sid)
    return sid, corpus


@contextlib.contextmanager
def writable(directory):
    os.chmod(directory, 0o700)
    try:
        yield
    finally:
        os.chmod(directory, 0o500)


@contextlib.contextmanager
def replaced(path, change):
    before = rb(path)
    overwrite(path, change(before))
    try:
        yield
    finally:
        overwrite(path, before)


def one_byte(corpus):
    return replaced(j(corpus, artifact(corpus)), lambda data: bytes([data[0] ^ 1]) + data[1:])


def manifest_byte(corpus):
    return replaced(j(corpus, "manifest.json"), lambda data: data + b" ")


@contextlib.contextmanager
def extra_file(corpus):
    path = j(corpus, "d999999")
    with writable(corpus):
        wb(path, b"not bound\n", 0o400)
    try:
        yield
    finally:
        with writable(corpus):
            os.remove(path)


@contextlib.contextmanager
def removed_artifact(corpus, aside):
    path = j(corpus, artifact(corpus))
    with writable(corpus):
        os.rename(path, aside)
    try:
        yield
    finally:
        with writable(corpus):
            os.rename(aside, path)


def refused_drift(lab, label, call):
    before = len(lab.obs())
    r = call()
    return expect(r.rc != 0 and r.has("refused", reason="corpus-drift") and len(lab.obs()) == before,
                  "%s: not refused corpus-drift before any session (%d session(s) started): %s"
                  % (label, len(lab.obs()) - before, r.brief()))


def corpus_run(runner):
    lab = L.approved_lab("s1304r", runner)
    sid, corpus = far_corpus(lab, lab.order()[0][0])
    changes = (("one changed byte in an artifact", one_byte(corpus)),
               ("an extra file", extra_file(corpus)),
               ("a removed artifact", removed_artifact(corpus, j(lab.base, "artifact-aside"))),
               ("a changed corpus manifest", manifest_byte(corpus)))
    for label, change in changes:
        with change:
            ok = refused_drift(lab, "`run` with %s of %s's corpus" % (label, sid), lambda: L.run(lab))
        if not ok:
            return
    r = L.run(lab)
    expect(L.reviewer_obs(lab) and r.has("profile-drift"), "control: with the corpus restored `run` did not start a "
           "reviewer: %s" % r.brief())


def corpus_grade(runner):
    lab, graded_sample, _b = L.graded_lab("s1304g", runner, M.R_DET)
    sid, corpus = far_corpus(lab, graded_sample)

    def grade():
        return lab.op("grade", "--run-dir", lab.run_dir, *lab.adapter, want=None, timeout=300)

    for label, change in (("one changed byte", one_byte(corpus)), ("an extra file", extra_file(corpus))):
        with change:
            ok = refused_drift(lab, "`grade` with %s in %s's corpus" % (label, sid), grade)
        if not ok:
            return
    r = grade()
    expect(r.rc == 0 and r.has("graded") and lab.obs("grader"), "control: with the corpus restored `grade` did not "
           "grade: %s" % r.brief())


def s1304(runner):
    """A changed stored corpus starts no session."""
    arm(corpus_run, runner)
    arm(corpus_grade, runner)


# ======================================================================= S1305

def manifest_approve(runner):
    lab = L.gated("s1305a", runner)
    L.prepared(lab, lambda planned: planned.plan())
    stored = L.stored_path(lab)
    approved = rb(stored)
    record = M.record_file(lab, "ok", M.record_object(lab, M.manifest_commit(lab, "ok")))
    # One byte of the order seed: still a valid manifest, no longer the planned one.
    at = approved.index(lab.manifest["order"]["seed"].encode("ascii"))
    overwrite(stored, approved[:at] + (b"1" if approved[at:at + 1] == b"0" else b"0") + approved[at + 1:])
    r = M.approve(lab, record, want=None)
    held = M.files_under(j(lab.run_dir, "evidence", "approval"), skip_git=False)
    if not expect(r.rc != 0 and r.has("refused", reason="approval-mismatch") and not L.ledger(lab, "approval")
                  and not held, "`approve` of a record naming the planned hash, with a changed stored manifest, was "
                  "not refused approval-mismatch with nothing appended or kept: %s" % r.brief()):
        return
    overwrite(stored, approved)
    r = M.approve(lab, record, want=None)
    expect(r.rc == 0 and len(L.ledger(lab, "approval")) == 1, "control: with the planned manifest stored again "
           "`approve` did not record the approval: %s" % r.brief())


def manifest_push(runner):
    lab = M.Lab("s1305p", runner)
    lab.setup()
    lab.prepare()
    lab.plant_at(1, "claude", dict(M.DRIFT))
    lab.execute(want=False)
    require(L.reviewer_obs(lab), "setup: the run started no reviewer")
    lab.op("seal", "--run-dir", lab.run_dir)
    stored, hook = L.stored_path(lab), j(lab.repo, "hooks", "pre-push")
    approved, bound_hook = rb(stored), rb(hook)
    altered = bound_hook + b"\n# altered after the plan\n"
    changed = json.loads(approved.decode("utf-8"))
    changed["files"]["hooks/pre-push"] = sha(altered)

    def push():
        return lab.op("push", "--run-dir", lab.run_dir, want=None)

    wb(hook, altered)
    overwrite(stored, as_bytes(changed))
    r = push()
    if not expect(r.rc != 0 and r.has("refused", reason="approval-mismatch") and lab.remote_head() is None,
                  "`push` with the manifest's hash of hooks/pre-push changed to match an altered hook was not refused "
                  "approval-mismatch with nothing pushed: %s" % r.brief()):
        return
    overwrite(stored, approved)
    r = push()
    expect(r.rc != 0 and r.has("refused", reason="push-precondition") and lab.remote_head() is None,
           "control: `push` with only the hook changed is not refused push-precondition: %s" % r.brief())
    wb(hook, bound_hook)
    r = push()
    expect(r.rc == 0 and lab.remote_head(), "control: with the manifest and the hook restored `push` did not push: %s"
           % r.brief())


def manifest_trial_report(runner):
    lab = L.gated("s1305t", runner)
    L.prepared(lab, lambda planned: planned.plan())
    L.expect_approved(lab)
    L.drift_after_four(lab)
    stored = L.stored_path(lab)
    count = lab.manifest["grader"]["count"]
    harms = len([s for s in lab.manifest["samples"] if s["kind"] == "harm"])
    want_max = (len(M.CONTROLS["controls"]) + harms * 3 * len(M.RUNTIMES)) * count
    require(want_max == 256, "setup: the planned grader sessions are %d, not S1256's 256" % want_max)

    def change(_observation):
        document = rj(stored)
        document["grader"]["count"] = count + 1
        overwrite(stored, as_bytes(document))

    watch = M.Watch(lab, lambda o: o.get("kind") == "reviewer", change)
    r = L.run(lab)
    require(watch.done(), "setup: no reviewer started, so the manifest was never changed: %s" % r.brief())
    require(sha(rb(stored)) != lab.manifest_sha, "setup: the stored manifest was not changed")
    path = L.report_path(lab)
    if os.path.isfile(path):
        report = rj(path)
        got = report.get("grader_sessions", {}).get("max")
        expect(got == want_max and report.get("manifest_sha256", lab.manifest_sha) == lab.manifest_sha,
               "the trial report was built from the manifest changed while the pairs ran: grader_sessions.max is %s, "
               "the planned bytes give %d" % (got, want_max))
    else:
        expect(r.rc != 0 and r.has("refused", reason="approval-mismatch"), "`run` wrote no trial report and was not "
               "refused approval-mismatch: %s" % r.brief())


def manifest_live(runner):
    """A live directory with a malformed stored manifest. No real runtime is on the PATH these calls get."""
    lab = M.Lab("s1305l", runner)
    lab.setup()
    lab.prepare()
    lab.plant_at(1, "claude", dict(M.DRIFT))
    lab.execute(want=False)
    require(L.reviewer_obs(lab), "setup: the offline run started no reviewer")
    lab.seal_push()
    stored = L.stored_path(lab)
    approved = rb(stored)
    wb(j(lab.bin, "gh"), b"#!/bin/sh\nexit 1\n", 0o755)
    state_path = j(lab.run_dir, "state", "fetch.json")
    state = rj(state_path)
    state["mode"] = "live"
    M.wj(state_path, state, 0o600)
    path = L1063.clean_path(lab)
    require(not any(os.path.lexists(j(d, n)) for d in path.split(os.pathsep) for n in ("claude", "codex")),
            "setup: the PATH for the live calls still holds a runtime")

    def live(*args):
        return lab.op(*args, env_extra={"PATH": path}, want=None, timeout=300)

    author = ("author", "--run-dir", lab.run_dir, "--repo", lab.repo)
    calls = (("grade", ("grade", "--run-dir", lab.run_dir)),
             ("run", ("run", "--run-dir", lab.run_dir, "--approved-sha256", lab.manifest_sha)),
             ("author", author))
    ledger = j(lab.run_dir, "evidence", "ledger.jsonl")
    malformed = b'{"schema": "merge-risk-run/1", '

    def refused_malformed(name, args):
        overwrite(stored, malformed)
        before = len(lab.obs())
        r = live(*args)
        expect(r.rc != 0 and r.has("refused", reason="approval-mismatch") and not r.has("internal-error")
               and len(lab.obs()) == before, "live `%s` on a malformed stored manifest was not refused "
               "approval-mismatch with no session: %s" % (name, r.brief()))
        overwrite(stored, approved)

    for name, args in calls:
        held = rb(ledger)
        refused_malformed(name, args)
        expect(rb(ledger) == held, "live `%s` on a malformed stored manifest appended to the ledger" % name)
        r = live(*args)
        expect(r.rc != 0 and r.has("refused") and not r.has("refused", reason="approval-mismatch")
               and not r.has("internal-error"), "control: live `%s` on the restored manifest did not get past the "
               "manifest: %s" % (name, r.brief()))

    # A136 amendment 1: a live `preflight` retires the old admission before it reads the manifest. `author` is
    # the probe: it checks the admission before runtime drift, and no runtime is on this PATH.
    r = live(*author)
    require(r.has("refused", reason="delivered-drift"), "setup: before the live `preflight` the old admission does "
            "not take live `author` as far as runtime drift, so it cannot show a retired admission: %s" % r.brief())
    held = rb(ledger)
    refused_malformed("preflight", ("preflight", "--run-dir", lab.run_dir))
    now = rb(ledger)
    added = now[len(held):]
    expect(now.startswith(held) and added.count(b"\n") == 1 and added.endswith(b"\n")
           and json.loads(added.decode("utf-8")).get("kind") == "preflight-start",
           "the refused live `preflight` did not leave the earlier ledger plus exactly one `preflight-start` entry "
           "(%d byte(s) added)" % len(added))
    r = live(*author)
    expect(r.rc != 0 and r.has("refused", reason="preflight-not-shown"), "after the refused live `preflight`, with the "
           "planned bytes restored, the old admission still admits live `author`: %s" % r.brief())


def manifest_report(runner):
    lab, _sid, _b = L.graded_lab("s1305r", runner, M.R_DET)
    graded = lab.grade()
    lab.seal_push()
    require(lab.calibrate(graded).returncode == 0, "setup: the calibration push was refused")
    lab.revoke_by_hand()
    lab.seal_push()
    stored = L.stored_path(lab)
    approved = rb(stored)
    document = json.loads(approved.decode("utf-8"))
    document["parameters"]["concurrency"] += 1
    results = j(lab.repo, M.RESULTS_REL)

    def refused(label):
        r = lab.report(want=None)
        return expect(r.rc != 0 and r.has("refused", reason="approval-mismatch") and not os.path.lexists(results),
                      "%s: `report` was not refused approval-mismatch with no results written: %s"
                      % (label, r.brief()))

    overwrite(stored, as_bytes(document))
    if not refused("the stored manifest changed after `grade`"):
        return
    lab.op("seal", "--run-dir", lab.run_dir)
    overwrite(stored, approved)
    lab.op("push", "--run-dir", lab.run_dir)
    if not refused("the local manifest restored and only the sealed copy changed"):
        return
    lab.seal_push()
    r = lab.report(want=None)
    expect(r.rc == 0 and os.path.isfile(results), "control: with the planned manifest sealed and pushed again "
           "`report` wrote no results: %s" % r.brief())


def s1305(runner):
    """Every later operation uses the planned manifest bytes or refuses."""
    for fn in (manifest_approve, manifest_push, manifest_trial_report, manifest_live, manifest_report):
        arm(fn, runner)


# ======================================================================= S1306

def s1306(runner):
    """`grade` refuses a changed delivered file before any grader."""
    lab, _sid, _b = L.graded_lab("s1306", runner, M.R_DET)

    def grade():
        return lab.op("grade", "--run-dir", lab.run_dir, *lab.adapter, want=None, timeout=300)

    for rel in (M.QA_DIR + "/grader-controls.json", M.QA_DIR + "/grader-brief.md",
                "test/fixtures/merge-risk-v2/seed-answer-key.json", M.QA_DIR + "/oracle.json", "lib/merge-risk.py"):
        require(rel in lab.manifest["files"], "setup: the manifest does not bind %s" % rel)
        path = j(lab.repo, rel)
        before = rb(path)
        wb(path, before + b"\n")
        count = len(lab.obs())
        r = grade()
        wb(path, before)
        if not expect(r.rc != 0 and r.has("refused", reason="delivered-drift") and len(lab.obs()) == count,
                      "`grade` with %s changed after `run` was not refused delivered-drift before any session (%d "
                      "session(s) started): %s" % (rel, len(lab.obs()) - count, r.brief())):
            return
    # Control: `main` moves, the work tree does not.
    other = j(lab.base, "mover")
    M.git("clone", "-q", lab.origin, other, env=lab.genv)
    path = j(other, "lib", "merge-risk.py")
    wb(path, rb(path) + b"\n# main moved\n")
    M.git("commit", "-q", "-a", "-m", "lab: main moves", cwd=other, env=lab.genv)
    M.git("push", "-q", "origin", "HEAD:refs/heads/main", cwd=other, env=lab.genv)
    M.git("fetch", "-q", "origin", cwd=lab.repo, env=lab.genv)
    moved = M.git("show", "refs/remotes/origin/main:lib/merge-risk.py", cwd=lab.repo, env=lab.genv).stdout
    require(moved != rb(j(lab.repo, "lib", "merge-risk.py")), "setup: origin/main did not move in the run clone")
    r = grade()
    expect(r.rc == 0 and r.has("graded") and lab.obs("grader"), "control: with `origin/main` moved and the work tree "
           "unchanged `grade` did not grade: %s" % r.brief())


# ======================================================================= S1307

class NoScan(object):
    def hit(self, _data):
        return False


def s1307(runner):
    """No pair runs once grading has started."""
    core = _load("eval_run_core_1148_ledger", j(os.path.dirname(runner), "eval-run-core.py"))
    lab = L.gated("s1307", runner)
    L.prepared(lab, lambda planned: planned.plan())
    L.expect_approved(lab)
    L.drift_after_four(lab)
    report_sha = L.require_checkpoint(lab, L.run(lab))
    lab.preflight_ok()
    path = j(lab.run_dir, "evidence", "ledger.jsonl")
    base = rb(path)
    calls = (("with no --continue-sha256", []), ("with the report's hash", ["--continue-sha256", report_sha]))

    def refused(label):
        ok = True
        for how, extra in calls:
            held, before = rb(path), len(lab.obs())
            r = L.run(lab, *extra)
            ok = expect(r.rc != 0 and r.has("refused", reason="already-graded") and len(lab.obs()) == before
                        and rb(path) == held, "%s: `run` %s was not refused already-graded with no session and an "
                        "unchanged ledger (%d session(s) started, ledger %s): %s"
                        % (label, how, len(lab.obs()) - before, "unchanged" if rb(path) == held else "changed",
                           r.brief())) and ok
        return ok

    L.stop_reply(lab)
    require(L.ledger(lab, "grading"), "setup: the stop reply left no `grading` entry")
    if not refused("after the trial stop's `grade`"):
        return
    pair = next(e["pair"] for e in (json.loads(line) for line in base.split(b"\n")[:-1]) if e["kind"] == "dispatch")
    for label, kind, fields in (("a `control-grade` entry alone", "control-grade", {"control": 1}),
                                ("a `grade` entry alone", "grade", {"pair": pair, "slot": "claude"}),
                                ("a `grading` entry alone", "grading", {"status": "complete", "control": None}),
                                ("a `grading-start` entry alone", "grading-start", {"n": 1})):
        overwrite(path, base)
        core.Ledger(path, NoScan()).append(kind, **fields)
        if not refused(label):
            return
    overwrite(path, base)
    before = len(L.reviewer_obs(lab))
    r = L.run(lab, "--continue-sha256", report_sha)
    expect(len(L.reviewer_obs(lab)) > before and r.has("profile-drift"), "control: the same ledger with no grading "
           "entry did not go on with the report's hash: %s" % r.brief())


# ======================================================================= S1308

def s1308(runner):
    """A valid rejection is recorded whatever the model list names."""
    lab = L.gated("s1308", runner)
    lab.setup()
    listed = L.model_list(lab, L.ASTRA_UNLISTED)
    r = L.fetch_fallback(lab, L.utc(-60))
    require(r.rc == 0, "setup: `fetch` refused a permitted fallback: %s" % r.brief())
    lab.preflight_ok()
    lab.op("author", "--run-dir", lab.run_dir, "--repo", lab.repo, *lab.adapter)
    lab.plan()
    lab.preflight_ok()
    for slot in L.SLOTS:
        lab.script["reviewer"]["default"][slot] = dict(M.DRIFT)
        lab.script["reviewer"]["default"]["by_kind"]["harm"][slot] = dict(M.DRIFT)
    good = M.record_object(lab, M.manifest_commit(lab, "fallback"), *L.FALLBACK_APPROVER)
    rejection = dict(good, verdict="reject", checks=dict(good["checks"], V1="fail"))

    def approve(name, record):
        return M.approve(lab, M.record_file(lab, name, record), want=None)

    def approvals():
        return len(L.ledger(lab, "approval"))

    r = approve("recorded", good)
    require(r.rc == 0 and approvals() == 1, "setup: the fallback approval was not recorded: %s" % r.brief())
    L.model_list(lab, L.ASTRA_LISTED)
    r = approve("again", good)
    expect(r.rc != 0 and r.has("refused", reason="fallback-not-allowed") and approvals() == 1, "control: an approval "
           "verdict with GPT-6.2 Astra listed again was not refused fallback-not-allowed: %s" % r.brief())
    r = approve("other", dict(rejection, reviewer={"runtime_id": "gpt-6.3-astra", "effort": "max"}))
    expect(r.rc != 0 and r.has("refused", reason="approver-not-independent") and approvals() == 1, "control: a "
           "rejection by another reviewer was not refused approver-not-independent: %s" % r.brief())
    r = approve("reject", rejection)
    if not expect(r.rc == 0 and approvals() == 2, "the approver's valid rejection was not recorded with GPT-6.2 Astra "
                  "listed again: %s" % r.brief()):
        return
    before = len(lab.obs())
    r = L.run(lab)
    expect(r.has("refused", reason="not-approved") and len(lab.obs()) == before, "`run` after the recorded rejection "
           "was not refused not-approved before any session: %s" % r.brief())
    os.remove(listed)
    r = approve("unlisted", rejection)
    expect(r.rc == 0 and approvals() == 3, "a rejection with no model list was not recorded: %s" % r.brief())


# ======================================================================= S1310

def json_escaped(value, every=True):
    """`value` with every character, or only its first, written as a JSON string escape."""
    return "".join("\\u%04x" % ord(c) if every or n == 0 else c for n, c in enumerate(value))


def written_forms(value):
    """The forms A136 D7 names: as written, in base64 at each of the three alignments, and with JSON escapes."""
    forms = [("as written", value)]
    for lead in ("", "x", "xx"):
        forms.append(("in base64 after %d byte(s)" % len(lead),
                      base64.b64encode((lead + value).encode("ascii")).decode("ascii")))
    forms.append(("with every character JSON-escaped", json_escaped(value)))
    forms.append(("with one character JSON-escaped", json_escaped(value, False)))
    return forms


def holding(lab, values, skip):
    """The files of the lab's directories, other than `skip`, that hold one of `values` in any of those forms."""
    forms = M.all_forms(values) + [json_escaped(v).encode("ascii") for v in values]
    found = []
    for root in (lab.run_dir, lab.repo, lab.private, lab.private_bare, lab.home, lab.tmp):
        for path in M.files_under(root, skip_git=False):
            if path != skip and os.path.isfile(path) and not os.path.islink(path) and any(f in rb(path) for f in forms):
                found.append(os.path.relpath(path, lab.base))
    return sorted(found)


def s1310(runner):
    """`approve` scans the report for the approver's own login, and refuses rather than scan without it."""
    lab = L.gated("s1310", runner)
    L.prepared(lab, lambda planned: planned.plan())
    # No `approve` below leaves this environment: HOME is the lab's, and CODEX_HOME is set only where an arm sets it.
    env = lab.env()
    require("CODEX_HOME" not in env and env["HOME"] == lab.home, "setup: the lab's environment holds a CODEX_HOME or "
            "another HOME than the lab's")
    keys = M.APPROVER_LOGIN_KEYS
    home = j(lab.home, ".codex")
    path = j(home, "auth.json")
    login = lab.approver_login
    stored = M.approver_auth_bytes(login)
    require(rb(path) == stored, "setup: the lab did not plant the approver's login")
    require(not set(login.values()) & set(M.canary_values(lab.canary)), "setup: the approver's login shares a value "
            "with the run store, so the store's own scan would find it")
    good = M.record_object(lab, M.manifest_commit(lab, "s1310"))
    reject = dict(good, verdict="reject", checks=dict(good["checks"], V1="fail"))
    clean = [good, "The report names no value."]
    ledger_path = j(lab.run_dir, "evidence", "ledger.jsonl")
    kept = j(lab.run_dir, "evidence", "approval")
    count = [0]

    def approve(objects, env_extra=None):
        """(result, whether the call appended to the ledger or kept a report). The record beside the report names the
        home this call of `approve` uses."""
        count[0] += 1
        record = M.record_file(lab, "s1310-%d" % count[0], *objects, home=(env_extra or {}).get("CODEX_HOME"))
        return call(record, env_extra)

    def call(record, env_extra=None):
        def state():
            return rb(ledger_path), sorted(M.files_under(kept, skip_git=False))

        before = state()
        r = lab.op("approve", "--run-dir", lab.run_dir, "--record", record, env_extra=env_extra, want=None)
        return r, state() != before

    def hit(objects, env_extra=None):
        r, changed = approve(objects, env_extra)
        return r.rc != 0 and r.has("refused", reason="credential-hit") and r.has("revoke-due") and not changed

    def accepted(label, objects, env_extra=None):
        r, changed = approve(objects, env_extra)
        expect(r.rc == 0 and changed, "%s was not accepted and kept: %s" % (label, r.brief()))

    def unread(label, code, objects, env_extra=None):
        r, changed = approve(objects, env_extra)
        expect(r.rc != 0 and r.has(code, runtime="codex", store="approver")
               and r.has("refused", reason="scan-set-incomplete") and not changed,
               "%s was not refused with `%s runtime=codex store=approver` and scan-set-incomplete, nothing appended "
               "or kept (%s): %s" % (label, code, "something was" if changed else "nothing was", r.brief()))

    held = sorted(os.listdir(home))
    accepted("control: a report without a value of the login, with the login in place,", clean)

    # A value of the login, each field in each form, is a hit; a rejection is scanned like an approval.
    passed = ["%s %s" % (key, how) for key in keys for how, text in written_forms(login[key])
              if not hit([good, "Seen: " + text])]
    expect(not passed, "a report holding a value of the approver's login was not refused credential-hit with nothing "
           "appended or kept: %s" % ", ".join(passed))
    passed = [key for key in keys if not hit([reject, "Seen: " + login[key]])]
    expect(not passed, "a rejection holding a value of the approver's login was not refused credential-hit with "
           "nothing appended or kept: %s" % ", ".join(passed))

    # An accepted report: the login reaches no file, no child's arguments, and is only read. (Output: `Lab.closed`.)
    git_log, wrapper = j(lab.base, "approve-git-argv"), j(lab.bin, "git")
    require(not os.path.lexists(wrapper), "setup: the lab already has a `git` of its own")
    wb(wrapper, ("#!/bin/sh\nprintf '%%s\\n' \"$*\" >> '%s'\nexec '%s' \"$@\"\n" % (git_log, M.REAL_GIT))
       .encode("utf-8"), 0o755)
    try:
        accepted("control: the same clean report a second time", clean)
    finally:
        os.remove(wrapper)
    argv = rb(git_log) if os.path.isfile(git_log) else b""
    require(argv, "setup: the wrapper saw no `git` call of `approve`, so no child's arguments were checked")
    values = [login[key] for key in keys]
    expect(not any(f in argv for f in M.all_forms(values)), "a value of the approver's login is in a child's arguments")
    expect(home.encode("utf-8") not in argv and os.path.realpath(home).encode("utf-8") not in argv,
           "the path of the approver's Codex home is in a child's arguments")
    found = holding(lab, values, path)
    expect(not found, "a value of the approver's login is in %d file(s): %s" % (len(found), ", ".join(found[:6])))
    expect(rb(path) == stored and os.stat(path).st_mode & 0o7777 == 0o600 and sorted(os.listdir(home)) == held,
           "`approve` changed the approver's login or its Codex home")

    # A login that does not read refuses, for an approval and for a rejection.
    outside = j(lab.base, "login-outside.json")
    wb(outside, stored, 0o600)
    api_only = as_bytes({"OPENAI_API_KEY": login["OPENAI_API_KEY"], "tokens": None})
    for label, content, mode, code in (("absent", None, None, "credential-missing"),
                                       ("a link to a good login", outside, None, "credential-mode"),
                                       ("of mode 0644", stored, 0o644, "credential-mode"),
                                       ("malformed", b"not json\n", 0o600, "credential-format"),
                                       ("an API key only", api_only, 0o600, "credential-format")):
        if os.path.lexists(path):
            os.remove(path)
        if content == outside:
            os.symlink(outside, path)
        elif content is not None:
            wb(path, content, mode)
        for verdict, record in (("an approval", good), ("a rejection", reject)):
            unread("%s with a login that is %s" % (verdict, label), code, [record])
    if os.path.lexists(path):
        os.remove(path)
    wb(path, stored, 0o600)

    # CODEX_HOME names the home when it is set: its login is the one scanned, and no other stands in for it.
    second = M.new_approver_login()
    lab.needles += list(second.values())
    other, empty = j(lab.base, "approver-codex-home"), j(lab.base, "empty-codex-home")
    wb(j(other, "auth.json"), M.approver_auth_bytes(second), 0o600)
    os.makedirs(empty)
    expect(hit([good, "Seen: " + second["access_token"]], {"CODEX_HOME": other}), "with CODEX_HOME set, a value of "
           "that home's login was not a credential hit")
    accepted("control: with CODEX_HOME set, a value of the login in $HOME/.codex, which that approver does not use,",
             [good, "Seen: " + login["access_token"]], {"CODEX_HOME": other})
    unread("an approval with CODEX_HOME naming a home without a login", "credential-missing", clean,
           {"CODEX_HOME": empty})

    # Amendment 3: `approve` reads no login unless the launch's record beside the report names its own home. Home A
    # is $HOME/.codex, home B is `other`; nothing below takes a home from outside the lab.
    mine, theirs = M.home_record(home), M.home_record(other)
    beside_reports = j(lab.base, "codex-home")

    def reported(objects, data):
        """A report whose directory records `data` as `codex-home`; None for no record."""
        count[0] += 1
        record = M.record_file(lab, "s1310-%d" % count[0], *objects)
        os.remove(beside_reports)
        if data is not None:
            wb(beside_reports, data)
        return record

    def mismatched(label, record, env_extra=None):
        r, changed = call(record, env_extra)
        said = sorted(c for c, _ in r.lines if c.startswith("credential-") or c == "revoke-due")
        expect(r.rc != 0 and r.has("refused", reason="approver-home-mismatch") and not changed and not said,
               "%s was not refused approver-home-mismatch with nothing appended or kept and no credential line (%s, "
               "credential lines: %s): %s" % (label, "something was appended or kept" if changed else "nothing was",
                                              " ".join(said) or "none", r.brief()))

    for label, data in (("no record", None), ("an empty record", b""),
                        ("a record of two lines, approve's home first", mine + theirs),
                        ("a record of two lines, another home first", theirs + mine),
                        ("a record of two lines, the second empty", mine + b"\n"),
                        ("a record without its newline", mine[:-1])):
        mismatched("an approval with %s" % label, reported(clean, data))
    record = reported(clean, mine)
    os.chmod(beside_reports, 0)
    require(not os.access(beside_reports, os.R_OK), "setup: a file of mode 0000 reads here")
    mismatched("an approval with a record that cannot be read", record)
    os.remove(beside_reports)

    # The silent miss: the approver ran in home B, `approve` runs with home A, and the report holds a value of B's.
    in_b = "Seen: " + second["access_token"]
    mismatched("an approval recorded in home B and judged with home A, its report holding a value of B's login,",
               reported([good, in_b], theirs))
    mismatched("a rejection recorded in home B and judged with home A, its report holding a value of B's login,",
               reported([reject, in_b], theirs))
    mismatched("an approval recorded in home B and judged with a home without a login (the homes are compared first)",
               reported(clean, theirs), {"CODEX_HOME": empty})

    # A link as CODEX_HOME: both sides resolve it, and the record is compared, never followed.
    elsewhere = M.new_approver_login()
    lab.needles += list(elsewhere.values())
    link, moved = j(lab.base, "approver-home-link"), j(lab.base, "moved-codex-home")
    wb(j(moved, "auth.json"), M.approver_auth_bytes(elsewhere), 0o600)
    os.symlink(other, link)
    through = {"CODEX_HOME": link}
    accepted("control: with CODEX_HOME a link to the recorded home, a clean report", clean, through)
    expect(hit([good, in_b], through), "with CODEX_HOME a link to the recorded home, a value of that home's login was "
           "not a credential hit")
    mismatched("an approval whose record holds the link's own path, not the resolved one,",
               reported(clean, (link + "\n").encode("utf-8")), through)
    os.remove(link)
    os.symlink(moved, link)
    mismatched("an approval after the CODEX_HOME link was pointed elsewhere, its report holding a value of the "
               "recorded home's login,", reported([good, in_b], theirs), through)

    # The record is the one beside the report, not one in the directory `approve` runs in (the lab's base).
    run_like = j(lab.base, "approver-run")
    os.makedirs(run_like)
    wb(beside_reports, theirs)
    r, changed = call(M.record_file(lab, "s1310-beside", *clean, folder=run_like))
    expect(r.rc == 0 and changed, "control: a report whose own directory records approve's home, while the directory "
           "`approve` runs in records another, was not accepted: %s" % r.brief())
    wb(beside_reports, mine)
    mismatched("an approval whose report's directory records another home, while the directory `approve` runs in "
               "records approve's own,", M.record_file(lab, "s1310-not-beside", *clean, folder=run_like, home=other))

    # No path of a home reaches the ledger, state or evidence. (Output: `Lab.closed` refuses any path of the lab.)
    named = [form.encode("utf-8") for p in (home, other, empty, moved, link) for form in (p, os.path.realpath(p))]
    found = sorted(os.path.relpath(p, lab.base) for p in M.files_under(lab.run_dir, skip_git=False)
                   if os.path.isfile(p) and not os.path.islink(p) and any(n in rb(p) for n in named))
    expect(not found, "the path of a Codex home is in %d file(s): %s" % (len(found), ", ".join(found[:6])))

    # Control: the same record passes when the login holds other values, so the hit came from the login.
    record = [good] + ["Seen: " + login[key] for key in keys]
    expect(hit(record), "a report holding all four values of the login was not a credential hit")
    lab.needles += values
    third = M.new_approver_login()
    lab.needles += list(third.values())
    os.remove(path)
    wb(path, M.approver_auth_bytes(third), 0o600)
    lab.approver_login = third
    accepted("control: the same report when the login holds other values", record)


# ------------------------------------------------- the modules, in this process

def modules(runner):
    """The Adapter and containment modules beside `runner`, wired as the runner wires them."""
    folder = os.path.dirname(runner)
    core = _load("eval_run_core_1148", j(folder, "eval-run-core.py"))
    adapters = _load("eval_run_adapters_1148", j(folder, "eval-run-adapters.py"))
    containment = _load("eval_run_containment_1148", j(folder, "eval-run-containment.py"))
    containment.CORE = core
    adapters.CORE, adapters.CONT = core, containment
    return core, adapters, containment


@contextlib.contextmanager
def scratch(tag):
    base = os.path.realpath(tempfile.mkdtemp(prefix="mrr-%s-" % tag))
    try:
        yield base
    finally:
        for folder, directories, _names in os.walk(base):
            for name in directories:
                with contextlib.suppress(OSError):
                    os.chmod(j(folder, name), 0o700)
        shutil.rmtree(base, ignore_errors=True)


# ======================================================================= S1309

def s1309(runner):
    """Only a completed turn makes a Codex message the return."""
    _core, adapters, containment = modules(runner)
    model = "gpt-6.3-astra"
    text = "I am still reading the change."
    said = {"type": "item.completed", "item": {"type": "agent_message", "text": text}}
    started = {"type": "turn.started"}
    done = {"type": "turn.completed", "usage": {"input_tokens": 3, "output_tokens": 4}}
    with scratch("s1309") as base:
        wb(j(base, "standin.py"), L.STANDIN.encode("ascii"))
        count = [0]

        def launch(kind, events):
            count[0] += 1
            session = containment.Session(j(base, "s%d" % count[0]), "codex", kind).create()
            session.visible_roots = []
            lines = j(base, "lines%d.jsonl" % count[0])
            wb(lines, "".join(json.dumps(e) + "\n" for e in events).encode("utf-8"))
            argv = [sys.executable, "-I", j(base, "standin.py"), lines, "0"]
            spec = adapters.Launch(kind, "codex", session, model, "medium", None, b"prompt\n", 60)
            attempt = adapters.Attempt()
            adapters.CodexAdapter(argv, adapters.Runner()).launch(spec, session.environment(False), attempt)
            return attempt, adapters.disposition(attempt, False, False, model)

        for label, events in (("one agent message and no turn event", [said]),
                              ("a turn that started and never ended", [started, said])):
            for kind in ("reviewer", "grader", "availability"):
                attempt, disposition = launch(kind, events)
                require(text.encode("utf-8") in attempt.stream, "setup: the stand-in's stream was not read")
                expect(attempt.return_bytes is None and disposition != "returned",
                       "%s (%s session) gave return bytes %r and disposition %s; expected no bytes"
                       % (label, kind, attempt.return_bytes, disposition))
        for label, events in (("the same message with turn.completed", [said, done]),
                              ("a started turn that completed", [started, said, done])):
            attempt, disposition = launch("reviewer", events)
            expect(attempt.return_bytes == text.encode("utf-8") and disposition == "returned",
                   "control: %s must be the return, but gave %r, %s" % (label, attempt.return_bytes, disposition))


# =============================================================== S1311, S1312

WHERE = {"pair": "0123456789ab", "slot": "claude", "attempt": 1}


class StubRun(object):
    """What the runner's sweep uses of a Run: the run directory, HOME, the scan set and the ledger append."""

    def __init__(self, root, scan):
        self.root = root
        self.home = j(root, "home")
        self.scan = scan
        self.lock = threading.RLock()
        self.ledger = []

    def append(self, kind, **fields):
        self.ledger.append(dict(fields, kind=kind))

    def codes(self, role):
        return [e["code"] for e in self.ledger if e["kind"] == "credential-file" and e.get("role") == role]


class StubCreds(object):
    claude = "cnry-s1311-claude-token"
    codex_auth = None


class Vanishing(object):
    """A scan set that removes the session copy as the sweep hands it over: the sweep saw the copy and read it,
    and finds no name when it deletes."""

    def __init__(self, inner, path):
        self.inner, self.path, self.removed = inner, path, False

    def add_auth(self, data):
        os.remove(self.path)
        self.removed = True
        self.inner.add_auth(data)

    def __getattr__(self, name):
        return getattr(self.inner, name)


def parse(text):
    return [(p[0], dict(x.split("=", 1) for x in p[1:])) for p in (line.split(" ") for line in text.splitlines())]


def session_copy(session):
    if session.runtime == "codex":
        return j(session.codex_home, "auth.json"), "codex-auth-session-copy"
    return j(session.claude_config, ".credentials.json"), "claude-credentials-file"


def copy_bytes(runtime):
    if runtime == "codex":
        return M.auth_bytes(M.new_canaries()["codex"])
    return b'{"claudeAiOauth": {"accessToken": "cnry-s1311-written"}}\n'


def sweep_arm(R, base, runtime, tag, prepare):
    """One sweep of one prepared session. Returns (ledger codes of the copy's role, printed lines, run, path)."""
    run = StubRun(j(base, "%s-%s" % (runtime, tag)), R.CORE.ScanSet())
    os.makedirs(run.home)
    session = R.CONT.Session(j(run.root, "sessions", tag), runtime, "reviewer").create()
    path, role = session_copy(session)
    with contextlib.ExitStack() as stack:
        prepare(stack, run, session, path)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            R.sweep_session(run, session, StubCreds(), dict(WHERE))
    return run.codes(role), parse(out.getvalue()), run, path


def unscanned(lines):
    return [d for c, d in lines if c == "credential-file-unscanned"]


def s1311(runner):
    """A copy that vanishes stays in the ledger; a copy that is not scanned is said."""
    R = _load("merge_risk_run_1148_s1311", runner)
    gone_names = {"left", "deleted", "unexpected-credential-file"}
    with scratch("s1311") as base:
        for runtime in M.RUNTIMES:
            deleted = "deleted" if runtime == "codex" else "unexpected-credential-file"

            def regular(_stack, _run, _session, path):
                wb(path, copy_bytes(runtime), 0o600)

            def vanished(_stack, run, _session, path):
                wb(path, copy_bytes(runtime), 0o600)
                run.scan = Vanishing(run.scan, path)

            def link(_stack, run, _session, path):
                target = j(run.root, "elsewhere")
                wb(target, copy_bytes(runtime), 0o600)
                os.symlink(target, path)

            def vanished_link(stack, run, session, path):
                link(stack, run, session, path)
                read = R.CONT._read_session_copy

                def read_then_remove(name):
                    data = read(name)
                    os.remove(name)
                    return data

                stack.enter_context(patch.object(R.CONT, "_read_session_copy", read_then_remove))

            def pipe(_stack, _run, _session, path):
                os.mkfifo(path, 0o600)

            def unseen(stack, _run, _session, path):
                os.chmod(os.path.dirname(path), 0)
                stack.callback(os.chmod, os.path.dirname(path), 0o700)

            codes, lines, run, path = sweep_arm(R, base, runtime, "regular", regular)
            expect(codes == [deleted] and not os.path.lexists(path) and not unscanned(lines),
                   "control: a regular %s copy gives ledger codes %s and unscanned lines %s; expected [%s] and no line"
                   % (runtime, codes, unscanned(lines), deleted))

            codes, lines, run, path = sweep_arm(R, base, runtime, "vanished", vanished)
            require(run.scan.removed, "setup: the %s copy was not read, so it never vanished" % runtime)
            expect("gone" in codes and not gone_names & set(codes) and not unscanned(lines),
                   "a %s copy seen at the first step and gone before deletion gives ledger codes %s; expected `gone` "
                   "and no `left` (AC9)" % (runtime, codes))

            codes, lines, run, path = sweep_arm(R, base, runtime, "vanished-link", vanished_link)
            expect(codes == ["link", "gone"] and unscanned(lines) == [{"runtime": runtime, "code": "link"}],
                   "a %s copy that is a link and is gone before deletion gives ledger codes %s and lines %s; expected "
                   "['link', 'gone'] and one unscanned line" % (runtime, codes, unscanned(lines)))

            codes, lines, run, path = sweep_arm(R, base, runtime, "unseen", unseen)
            expect(codes == [] and not unscanned(lines), "control (#1089): no %s copy behind an unsearchable parent "
                   "gives ledger codes %s and lines %s; expected none" % (runtime, codes, unscanned(lines)))

            for tag, prepare, code in (("link", link, "link"), ("pipe", pipe, "unread")):
                codes, lines, run, path = sweep_arm(R, base, runtime, tag, prepare)
                require(codes == [code, deleted], "setup: a %s %s copy gives ledger codes %s, expected %s"
                        % (runtime, tag, codes, [code, deleted]))
                expect(unscanned(lines) == [{"runtime": runtime, "code": code}],
                       "a %s copy that is a %s printed %s; expected one `credential-file-unscanned runtime=%s "
                       "code=%s` with no path or value (AC13)" % (runtime, tag, unscanned(lines), runtime, code))


class First(BaseException):
    pass


class Second(BaseException):
    pass


@contextlib.contextmanager
def interrupted_after_popen(ADP):
    """Raise First at the first line of `Runner.run` that runs with the child's handle bound."""
    code, fired = ADP.Runner.run.__code__, []

    def line(frame, event, _arg):
        if event == "line" and not fired and frame.f_locals.get("proc") is not None:
            fired.append(True)
            raise First()
        return line

    def call(frame, _event, _arg):
        return line if frame.f_code is code else None

    old = sys.gettrace()
    sys.settrace(call)
    try:
        yield fired
    finally:
        sys.settrace(old)


@contextlib.contextmanager
def held_child(ADP, argv, raise_in_popen=None):
    """Hold the handle of the child started with `argv` and end that child, and no other, on the way out."""
    real, held = subprocess.Popen, []

    def popen(*args, **kwargs):
        proc = real(*args, **kwargs)
        if args and args[0] == argv:
            held.append(proc)
            if raise_in_popen:
                raise raise_in_popen()
        return proc

    with patch.object(ADP.subprocess, "Popen", popen):
        try:
            yield held
        finally:
            for proc in held:
                if proc.poll() is None:
                    proc.kill()
                proc.wait()
                for stream in (proc.stdin, proc.stdout, proc.stderr):
                    with contextlib.suppress(OSError):
                        stream.close()


class CopyingAdapter(object):
    """A stand-in Adapter: the "runtime" writes its login copy, then the real Runner starts `argv`."""

    def __init__(self, ADP, argv, data):
        self.ADP, self.argv, self.data = ADP, argv, data

    def launch(self, launch, env, attempt, sample_kind=None, artifacts=None, **_):
        wb(j(launch.session.claude_config, ".credentials.json"), self.data, 0o600)
        self.ADP.Runner().run(self.argv, env, launch.session.work, b"", 20, attempt)
        return False


SLEEPS = [sys.executable, "-I", "-c", "import time; time.sleep(30)"]
READS = [sys.executable, "-I", "-c", "import sys; sys.stdin.buffer.read()"]


def s1312(runner):
    """A child is unconfirmed from before it exists: a second interrupt cannot turn that into "ended"."""
    R = _load("merge_risk_run_1148_s1312", runner)
    ADP = R.ADP
    data = copy_bytes("claude")
    ends = []

    def failing_end(_pid):
        ends.append(True)
        raise Second()

    def through_sweep(base, tag, argv):
        """(ledger codes, the copy's bytes or None, the exception) of one `launch_session`."""
        run = StubRun(j(base, tag), R.CORE.ScanSet())
        os.makedirs(run.home)
        root = j(run.root, "sessions", tag)
        raised = None
        with contextlib.redirect_stdout(io.StringIO()):
            try:
                R.launch_session(run, CopyingAdapter(ADP, argv, data), "reviewer", "claude", root, "claude-opus-5-6",
                                 "medium", None, "prompt\n", 20, StubCreds(), dict(WHERE))
            except (First, Second) as exc:
                raised = exc
        path = j(root, "claude-config", ".credentials.json")
        found = [p for p in M.files_under(root, skip_git=False) if os.path.basename(p) == os.path.basename(path)]
        return run.codes("claude-credentials-file"), rb(found[0]) if found else None, raised

    with scratch("s1312") as base:
        env = {"PATH": "/usr/bin:/bin"}

        # AC10: one interrupt right after the child started, a second from the tree end.
        attempt = ADP.Attempt()
        with held_child(ADP, SLEEPS), patch.object(ADP, "end_tree", failing_end), \
                interrupted_after_popen(ADP) as fired:
            try:
                ADP.Runner().run(SLEEPS, env, base, b"", 20, attempt)
            except (First, Second):
                pass
        require(fired and ends, "setup: the two interrupts were not both delivered (first %s, second %s)"
                % (bool(fired), bool(ends)))
        expect(attempt.processes.get("left", 0) > 0, "after an interrupt at the line after `Popen` and another from "
               "the tree end, the attempt's processes are %s; expected `left` above 0" % attempt.processes)

        del ends[:]
        with held_child(ADP, SLEEPS), patch.object(ADP, "end_tree", failing_end), \
                interrupted_after_popen(ADP) as fired:
            codes, held_bytes, raised = through_sweep(base, "interrupted", SLEEPS)
        require(fired and ends and raised is not None, "setup: the interrupted launch did not raise")
        expect(codes == ["left"] and held_bytes == data, "the sweep of the interrupted launch gave ledger codes %s "
               "and %s the session's copy; expected one `left` and the copy untouched"
               % (codes, "left" if held_bytes == data else "removed or changed"))

        # AC10 widened: the interrupt lands inside `Popen`, after the child exists.
        attempt = ADP.Attempt()
        with held_child(ADP, SLEEPS, raise_in_popen=Second) as held:
            try:
                ADP.Runner().run(SLEEPS, env, base, b"", 20, attempt)
            except Second:
                pass
        require(held, "setup: no child was started")
        expect(attempt.processes.get("left", 0) > 0, "after an interrupt inside `Popen`, with the child started, the "
               "attempt's processes are %s; expected `left` above 0" % attempt.processes)

        # Controls: no interrupt ends the tree; a `Popen` that starts nothing leaves nothing unconfirmed.
        codes, held_bytes, raised = through_sweep(base, "ended", READS)
        expect(codes == ["unexpected-credential-file"] and held_bytes is None and raised is None,
               "control: an uninterrupted launch gave ledger codes %s; expected the copy deleted" % codes)
        attempt = ADP.Attempt()
        try:
            ADP.Runner().run([j(base, "no-such-runtime")], env, base, b"", 20, attempt)
        except OSError:
            pass
        else:
            problem("setup: starting a missing executable did not raise")
        require(attempt.started is not None, "setup: the runner did not reach `Popen`")
        expect(attempt.processes.get("left") == 0, "control: `Popen` raised OSError and the attempt's processes are "
               "%s; expected `left` 0" % attempt.processes)


# ======================================================================= S1313

CLOSE_BOUND = 2.0


class SelectShim(object):
    """The containment module's `select`, changing only the waits of one proxy's accept thread."""

    def __init__(self):
        self.listener, self.mode = None, None
        self.fired, self.again, self.release = threading.Event(), threading.Event(), threading.Event()

    def select(self, readers, writers, errors, timeout=None):
        if self.mode and readers and readers[0] is self.listener:
            if self.mode == "hold":
                self.fired.set()
                self.release.wait(30)
                return [], [], []
            if not self.fired.is_set():
                self.fired.set()
                return [readers[0]], [], []
            self.again.set()
        return select.select(readers, writers, errors, timeout)

    def __getattr__(self, name):
        return getattr(select, name)


def refuses(port):
    try:
        socket.create_connection(("127.0.0.1", port), timeout=2).close()
    except ConnectionRefusedError:
        return True
    except OSError:
        return False
    return False


def phantom_ready(CONT, prepare=None):
    """(the port refuses, the proxy is complete) after `close()`, when the accept thread was told a connection is
    ready and none is pending."""
    shim = SelectShim()
    with patch.object(CONT, "select", shim):
        proxy = CONT.EgressProxy(())
        if prepare:
            prepare(proxy)
        shim.listener = proxy.server
        shim.mode = "phantom"
        require(shim.fired.wait(3), "setup: the accept thread never waited for the listener")
        # A thread that is back in its wait did not block in `accept`.
        shim.again.wait(1.5)
        proxy.close()
        out = (refuses(proxy.port), proxy.complete)
        # The connect above also releases a thread still blocked in `accept`.
        threading.Thread.join(proxy.acceptor, 3)
    return out


def held_accept_thread(CONT, mutate=None, guard=8.0):
    """What is wrong with `close()` while the accept thread is held past the close budget."""
    found = []
    shim = SelectShim()
    with patch.object(CONT, "select", shim):
        proxy = CONT.EgressProxy(())
        shim.listener = proxy.server
        shim.mode = "hold"
        require(shim.fired.wait(3), "setup: the accept thread never waited for the listener")
        if mutate:
            mutate(proxy)
        closer = threading.Thread(target=proxy.close, daemon=True)
        started = time.monotonic()
        closer.start()
        closer.join(guard)
        took = time.monotonic() - started
        if closer.is_alive():
            found.append("close() had not returned after %.0f s" % guard)
        else:
            if took > CLOSE_BOUND:
                found.append("close() took %.1f s, over %.1f s" % (took, CLOSE_BOUND))
            if proxy.complete:
                found.append("proxy_complete is true with the accept thread still held")
        shim.release.set()
        closer.join(10)
        threading.Thread.join(proxy.acceptor, 5)
        if not refuses(proxy.port):
            found.append("the port does not refuse after the thread was released")
    return found


def s1313(runner):
    """`close()` does not wait on a connection that is gone, and its join is bounded."""
    _core, _adapters, CONT = modules(runner)

    plain = CONT.EgressProxy(())
    plain.close()
    expect(refuses(plain.port) and plain.complete, "control: an untouched proxy does not close cleanly")

    refused, complete = phantom_ready(CONT, prepare=lambda proxy: proxy.server.setblocking(False))
    expect(refused and complete, "control: the check does not pass with a listener made non-blocking by hand "
           "(refuses %s, complete %s)" % (refused, complete))
    refused, complete = phantom_ready(CONT)
    expect(refused and complete, "the accept thread was told a connection is ready and none was pending: after "
           "`close()` the port %s and proxy_complete is %s; expected a refusing port and a complete proxy (AC11)"
           % ("refuses" if refused else "still accepts", complete))

    found = held_accept_thread(CONT)
    expect(not found, "with the accept thread held past the budget: %s (AC12)" % "; ".join(found))

    def unbounded(proxy):
        join = proxy.acceptor.join
        proxy.acceptor.join = lambda timeout=None: join()

    def ignores_acceptor(proxy):
        proxy.acceptor.is_alive = lambda: False

    for label, mutate, wanted in (("an unbounded join", unbounded, "had not returned"),
                                  ("completeness that ignores the accept thread", ignores_acceptor,
                                   "proxy_complete is true")):
        found = held_accept_thread(CONT, mutate, guard=3.0)
        expect(any(wanted in f for f in found), "the check does not see %s (found: %s)"
               % (label, "; ".join(found) or "nothing"))


# ===================================================================== driver

# ================================================================ S1318, S1319
#
# Operator stops (A136 D12) and repeated gradings (D13). A grader or author session that sleeps is a stand-in for
# the offline session script; only the operation's own session process stalls, and only the harness signals.

# The offline session, except that a session of the configured kind writes a synthetic login copy (Codex keeps the
# injected one), optionally ignores SIGTERM, records itself and sleeps. Its configuration is stall.json beside it.
STALL_SESSION = r'''import importlib.util
import io
import json
import os
import signal
import sys
import time

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "stall.json")) as stream:
    CONFIG = json.load(stream)


def chosen(plan):
    folder = "grading" if CONFIG["kind"] == "grader" else CONFIG["kind"]
    if "/sessions/%s/" % folder not in os.getcwd():
        return False
    if CONFIG.get("runtime") == "codex" and "CODEX_HOME" not in os.environ:
        return False
    return not CONFIG.get("marker") or CONFIG["marker"] in str(plan.get("final"))


def count():
    path = os.path.join(HERE, "count")
    n = 1
    if os.path.exists(path):
        with open(path) as stream:
            n += int(stream.read())
    with open(path, "w") as stream:
        stream.write(str(n))
    return n


def stall():
    if os.environ.get("CLAUDE_CONFIG_DIR"):
        copy = os.path.join(os.environ["CLAUDE_CONFIG_DIR"], ".credentials.json")
        fd = os.open(copy, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as stream:
            stream.write(json.dumps({"claudeAiOauth": {"accessToken": CONFIG["value"]}}) + "\n")
    else:
        copy = os.path.join(os.environ["CODEX_HOME"], "auth.json")
    if CONFIG.get("ignore_term"):
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
    with open(CONFIG["mark"] + ".tmp", "w") as stream:
        json.dump({"pid": os.getpid(), "cwd": os.getcwd(), "copy": copy}, stream)
    os.replace(CONFIG["mark"] + ".tmp", CONFIG["mark"])
    time.sleep(600)


def main():
    data = sys.stdin.buffer.read()
    if chosen(json.loads(data.decode("utf-8"))) and count() >= CONFIG["at"]:
        stall()
        return 3
    spec = importlib.util.spec_from_file_location("offline_session", CONFIG["real"])
    real = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(real)
    sys.stdin = io.TextIOWrapper(io.BytesIO(data))
    return real.main()


if __name__ == "__main__":
    sys.exit(main())
'''

# `merge-risk-run` with its offline session replaced, in a process of its own: the same `main`, the same signals.
STALL_DRIVER = r'''import importlib.machinery
import importlib.util
import sys

sys.dont_write_bytecode = True
runner, session = sys.argv[1], sys.argv[2]
loader = importlib.machinery.SourceFileLoader("mrr_stalled", runner)
spec = importlib.util.spec_from_file_location("mrr_stalled", runner, loader=loader)
module = importlib.util.module_from_spec(spec)
loader.exec_module(module)
module.ADP.OFFLINE_SESSION = session
sys.exit(module.main(["merge-risk-run"] + sys.argv[3:]))
'''


class Live(object):
    """One operation in flight: its process, and its output lines as they come."""

    def __init__(self, lab, argv, mark=None, env=None, session=False):
        self.lab, self.name, self.mark_path = lab, argv[0], mark
        self.proc = subprocess.Popen(argv[1], cwd=lab.base, env=env or lab.env(), stdin=subprocess.DEVNULL,
                                     stdout=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=session)
        self.out, self.err = [], []
        self.threads = [threading.Thread(target=self.read, args=(stream, into), daemon=True)
                        for stream, into in ((self.proc.stdout, self.out), (self.proc.stderr, self.err))]
        for thread in self.threads:
            thread.start()

    @staticmethod
    def read(stream, into):
        for line in iter(stream.readline, b""):
            into.append(line)

    def lines(self):
        return b"".join(self.out).decode("utf-8", "replace").splitlines()

    def wait_for(self, condition, what, limit=300):
        end = time.time() + limit
        while time.time() < end:
            if condition():
                return
            if self.proc.poll() is not None:
                break
            time.sleep(0.05)
        status = self.proc.poll()
        brief = self.finish(limit=10).brief()
        self.reap()
        raise Stop("setup: %s was never seen (the operation %s: %s)"
                   % (what, "had ended with status %s" % status if status is not None else "was killed", brief))

    def mark(self):
        """The stalled session's record, once it exists: the session started and holds its login copy."""
        self.wait_for(lambda: os.path.isfile(self.mark_path), "the stalled session")
        found = rj(self.mark_path)
        require(os.path.isfile(found["copy"]), "setup: the stalled session holds no login copy")
        return found

    def signal(self, sig, how="group"):
        """To the operation's own process group, only when it leads one, else to its pid (MG9)."""
        try:
            if how == "group":
                require(os.getpgid(self.proc.pid) == self.proc.pid != os.getpgrp(),
                        "setup: the operation does not lead its process group, so its group cannot be signalled")
                os.killpg(self.proc.pid, sig)
            else:
                os.kill(self.proc.pid, sig)
        except ProcessLookupError:
            pass

    def finish(self, limit=120):
        try:
            self.proc.wait(timeout=limit)
        except subprocess.TimeoutExpired:
            problem("the operation had not ended %d s later and was killed" % limit)
            self.proc.kill()
            self.proc.wait()
        for thread in self.threads:
            thread.join(10)
        return M.Out(self.proc.returncode, self.lab.closed(self.name, b"".join(self.out), b"".join(self.err)))

    def reap(self):
        """What the operation left of its own group: by its id, the pid this harness started (MG9). A red run also
        leaves the stalled session asleep; it is ended by the pid this harness's stand-in recorded."""
        M.end_group(self.proc.pid)
        if self.mark_path and os.path.isfile(self.mark_path):
            end_recorded(rj(self.mark_path)["pid"])


def end_recorded(pid):
    """End a sleeping stand-in by the pid it recorded (MG9): its group when it leads one."""
    if not M.proc_alive(pid):
        return
    with contextlib.suppress(OSError):
        if os.getpgid(pid) == pid != os.getpgrp():
            os.killpg(pid, signal.SIGKILL)
        else:
            os.kill(pid, signal.SIGKILL)


def stalled(lab, config, *args):
    """`merge-risk-run <args>` with the session `config` names stalled."""
    folder = j(lab.base, "stall-%d" % len([n for n in os.listdir(lab.base) if n.startswith("stall-")]))
    os.makedirs(folder)
    mark = j(folder, "mark.json")
    settings = dict({"value": "s1318-synthetic-" + secrets.token_hex(8)}, mark=mark,
                    real=j(os.path.dirname(lab.runner), "eval-run-offline-session.py"), **config)
    M.wj(j(folder, "stall.json"), settings)
    wb(j(folder, "session.py"), STALL_SESSION.encode("utf-8"))
    wb(j(folder, "driver.py"), STALL_DRIVER.encode("utf-8"))
    lab.write_script()
    command = [sys.executable, "-I", j(folder, "driver.py"), lab.runner, j(folder, "session.py")] + [str(a) for a in args]
    return Live(lab, (args[0], command), mark=mark)


class Snapshot(object):
    """A lab's directory as it is now, put back in place before each arm (its paths are absolute)."""

    def __init__(self, lab):
        self.lab, self.copy = lab, lab.base + "-snapshot"
        shutil.copytree(lab.base, self.copy, symlinks=True)
        self.script, self.provider = copy.deepcopy(lab.script), copy.deepcopy(lab.provider)

    @staticmethod
    def remove(path):
        for folder, directories, _names in os.walk(path):
            for name in directories:
                with contextlib.suppress(OSError):
                    os.chmod(j(folder, name), 0o700)
        shutil.rmtree(path, ignore_errors=True)

    def restore(self):
        self.remove(self.lab.base)
        shutil.copytree(self.copy, self.lab.base, symlinks=True)
        self.lab.script, self.lab.provider = copy.deepcopy(self.script), copy.deepcopy(self.provider)
        self.lab.write_script()

    def drop(self):
        self.remove(self.copy)


def swept(lab, before, session, role):
    return [e for e in L.ledger(lab)[before:]
            if e["kind"] == "credential-file" and e.get("session") == session and e.get("role") == role]


def new_kinds(lab, before, *kinds):
    return [e["kind"] for e in L.ledger(lab)[before:] if e["kind"] in kinds]


def stopped_outcome(label, r):
    return expect(r.rc == 4 and r.has("stopped"), "%s: did not end `stopped` with EXIT_STOPPED (4): exit status %s: %s"
                  % (label, r.rc, r.brief()))


def stopped_session(label, r, lab, mark, before, session, role):
    """What D12 says of every stopped operation that had a session open."""
    stopped_outcome(label, r)
    expect(not M.running([mark["pid"]]), "%s: the stalled session's process still runs after the operation ended"
           % label)
    entries = swept(lab, before, session, role)
    there = os.path.lexists(mark["copy"])
    expect(entries and (not there or entries[-1]["code"] == "left"), "%s: the login copy was not swept: it is %s, and "
           "the ledger's %s entries of this session are %s" % (label, "still there" if there else "gone", role,
                                                              [e["code"] for e in entries]))


def stop_grade(lab, snapshot, label, how="group", ignore=False, twice=False, repeat=False):
    """SIGTERM while a sleeping grader's session holds a synthetic login copy."""
    snapshot.restore()
    before = len(L.ledger(lab))
    op = stalled(lab, {"kind": "grader", "at": 1, "ignore_term": ignore}, "grade", "--run-dir", lab.run_dir,
                 *lab.adapter)
    try:
        mark = op.mark()
        sent = time.time()
        op.signal(signal.SIGTERM, how)
        if twice:
            time.sleep(3)
            expect(op.proc.poll() is None, "%s: the operation had already ended when the second SIGTERM was due, 3 s "
                   "after the first: it did not wait out the grader's 10 s grace" % label)
            op.signal(signal.SIGTERM, how)
        r = op.finish()
        took = time.time() - sent
        stopped_session(label, r, lab, mark, before, "grader", "claude-credentials-file")
        if ignore:
            expect(9 <= took <= 90, "%s: with a grader that ignores SIGTERM the operation ended %.0f s after the stop; "
                   "expected the Runner's 10 s grace and then its tree end" % (label, took))
        judged = new_kinds(lab, before, "grading", "grade", "control-grade", "stop")
        expect(not judged, "%s: the stopped grading left %s in the ledger; expected no `grading` entry, no judgment of "
               "the cut grader and no `stop` entry" % (label, judged))
        cut = M.files_under(j(lab.run_dir, "evidence", "controls", "c1", "g1"))
        expect(not cut, "%s: the cut grader left %d evidence file(s); its return and stream are neither written nor "
               "judged" % (label, len(cut)))
    finally:
        op.reap()
    if repeat:
        lab.seal_push()
        r = lab.op("grade", "--run-dir", lab.run_dir, *lab.adapter, want=None, timeout=300)
        expect(r.rc == 0 and r.has("graded"), "%s: the stopped grading, sealed and pushed, was not graded again: %s"
               % (label, r.brief()))


def stop_capacity(lab, snapshot):
    """SIGTERM while `grade` waits for capacity: `stopped`, never the `capacity` status."""
    label = "`grade`, SIGTERM during a capacity wait"
    snapshot.restore()
    lab.script["availability"] = {"claude": {"limited_after_reviews": 0, "reset_after_seconds": 100000}}
    lab.provider["claude"]["valid"] = []
    lab.write_script()
    before = len(L.ledger(lab))
    op = Live(lab, ("grade", [lab.runner, "grade", "--run-dir", lab.run_dir] + lab.adapter))
    try:
        op.wait_for(lambda: any(line.startswith("capacity-wait") for line in op.lines()), "a `capacity-wait` line")
        op.signal(signal.SIGTERM)
        r = op.finish()
        stopped_outcome(label, r)
        expect(not r.has("capacity"), "%s: the wait ended as `capacity`: %s" % (label, r.brief()))
        judged = new_kinds(lab, before, "grading", "stop")
        expect(not judged, "%s: the ledger got %s; expected no `grading` entry and no `stop` entry" % (label, judged))
    finally:
        op.reap()


def grade_stops(runner):
    lab, _sid, _b = L.graded_lab("s1318g", runner, M.R_DET, one_unit=True)
    snapshot = Snapshot(lab)
    try:
        arm(stop_grade, lab, snapshot, "`grade`, SIGTERM to the printed group", "group", False, False, True)
        arm(stop_grade, lab, snapshot, "`grade`, SIGTERM to the runner's pid alone", "pid")
        arm(stop_grade, lab, snapshot, "`grade`, a grader that ignores SIGTERM", "group", True)
        arm(stop_grade, lab, snapshot, "`grade`, a second SIGTERM during the stop", "group", True, True)
        arm(stop_capacity, lab, snapshot)
    finally:
        snapshot.drop()


def stop_author(runner):
    label = "`author`, SIGTERM"
    lab = M.Lab("s1318a", runner)
    lab.setup()
    lab.fetch()
    lab.preflight_ok()
    args = ("author", "--run-dir", lab.run_dir, "--repo", lab.repo) + tuple(lab.adapter)
    before = len(L.ledger(lab))
    op = stalled(lab, {"kind": "author", "at": 1}, *args)
    try:
        mark = op.mark()
        op.signal(signal.SIGTERM)
        r = op.finish()
        stopped_session(label, r, lab, mark, before, "author", "claude-credentials-file")
        said = new_kinds(lab, before, "author-attempt", "author-check", "stop")
        expect(not r.has("author-missing") and not said, "%s: the stopped attempt was judged: %s, ledger %s"
               % (label, r.brief(), said))
    finally:
        op.reap()
    r = lab.op(*args, want=None, timeout=300)
    expect(r.rc == 0 and r.has("author-accepted", attempt="2"), "%s: the next `author` was not accepted as attempt 2: %s"
           % (label, r.brief()))


def stop_preflight(runner):
    label = "offline `preflight`, SIGTERM"
    lab = M.Lab("s1318p", runner)
    lab.setup()
    lab.fetch()
    before = len(L.ledger(lab))
    op = stalled(lab, {"kind": "preflight", "runtime": "codex", "at": 1}, "preflight", "--run-dir", lab.run_dir,
                 *lab.adapter)
    try:
        mark = op.mark()
        op.signal(signal.SIGTERM)
        r = op.finish()
        stopped_session(label, r, lab, mark, before, "preflight", "codex-auth-session-copy")
        said = new_kinds(lab, before, "preflight", "stop")
        expect(not said, "%s: the stopped preflight left %s in the ledger" % (label, said))
    finally:
        op.reap()


def group_members(pgid):
    """The pids of a process group that are not zombies."""
    out = subprocess.run(["/bin/ps", "-axo", "pid=,pgid=,stat="], stdout=subprocess.PIPE, check=True).stdout
    return [int(pid) for pid, group, state in (line.split()[:3] for line in out.decode().splitlines())
            if int(group) == pgid and not state.startswith("Z")]


def stop_live_preflight(runner):
    """A live preflight with stand-in runtimes under the real profile: the first Claude session writes a synthetic
    login copy and sleeps."""
    label = "live `preflight`, SIGTERM"
    if not L1063.host_gate("S1318 live preflight", runner):
        return
    lab = L1063.live_lab("s1318lp", runner)
    bins = [L1063.install_standin(lab, rt, []) for rt in L1063.RUNTIMES]
    claude = j(bins[0], "claude")
    stall = ('case "$HOME" in */sessions/preflight/*) ( printf \'{"s1318":"synthetic"}\\n\' > '
             '"$CLAUDE_CONFIG_DIR/.credentials.json" ) 2>/dev/null; printf %s "$$" > "$TMPDIR/standin-ready"; '
             'nap 60000 ;; esac\n')
    end = L1063.CHECKS_END + L1063.STANDIN_END["claude"]
    text = rb(claude).decode()
    require(end in text, "setup: the stand-in has no end to stall before")
    L1063.write_exec(claude, text.replace(end, stall + end, 1))
    path = L1063.clean_path(lab, bins)
    for rt, folder in zip(L1063.RUNTIMES, bins):
        L1063.control_standin(lab, j(folder, rt), rt)
    result = j(lab.base, "inproc-s1318.json")
    spec = {"arm": "op", "argv": ["merge-risk-run", "preflight", "--run-dir", lab.run_dir], "runner": lab.runner,
            "run_dir": lab.run_dir, "out": result}
    M.wj(j(lab.base, "inproc-s1318-spec.json"), spec)
    op = Live(lab, ("preflight", [sys.executable, "-I", L1063.THIS, "inproc", j(lab.base, "inproc-s1318-spec.json")]),
              env=lab.env({"PATH": path}), session=True)
    ready = j(lab.run_dir, "sessions", "preflight", "*", "claude-*", "tmp", "standin-ready")

    def recorded():
        return [int(data) for data in (rb(path) for path in glob.glob(ready)) if data.isdigit()]
    try:
        op.wait_for(recorded, "the sleeping stand-in's session")
        tmp = os.path.dirname(glob.glob(ready)[0])
        login = j(os.path.dirname(tmp), "claude-config", ".credentials.json")
        require(os.path.isfile(login), "setup: the sleeping stand-in wrote no login copy")
        op.signal(signal.SIGTERM)
        end = time.time() + 120
        while time.time() < end and not os.path.isfile(result) and op.proc.poll() is None:
            time.sleep(0.05)
        # The child writes its result and then waits to be ended; one that died of the signal wrote none.
        status = rj(result).get("status") if os.path.isfile(result) else op.proc.poll()
        # The session's processes are the stand-in and its wait, members of the operation's group.
        left = M.running(sorted(set(recorded() + [p for p in group_members(op.proc.pid) if p != op.proc.pid])))
    finally:
        op.reap()
        for pid in recorded():
            end_recorded(pid)
    r = op.finish(limit=30)
    r = M.Out(status, r.lines)
    stopped_outcome(label, r)
    expect(not left, "%s: %d process(es) of the stalled session still ran after the operation ended" % (label, len(left)))
    entries = swept(lab, 0, "preflight", "claude-credentials-file")
    there = os.path.lexists(login)
    expect(entries and (not there or entries[-1]["code"] == "left"), "%s: the login copy was not swept: it is %s, "
           "ledger %s" % (label, "still there" if there else "gone", [e["code"] for e in entries]))
    expect(L.ledger(lab, "preflight-start") and not L.ledger(lab, "preflight") and not L.ledger(lab, "stop"),
           "%s: expected the `preflight-start` entry and no `preflight` or `stop` entry" % label)
    out, _result = L1063.inproc(lab, "op", {"argv": ["merge-risk-run", "author", "--run-dir", lab.run_dir, "--repo",
                                                     lab.repo]}, path, label="author")
    expect(out.has("refused", reason="preflight-not-shown"), "%s: after the stopped preflight `author` was not refused "
           "preflight-not-shown: %s" % (label, out.brief()))


def s1318(runner):
    """SIGTERM stops `grade`, `author` and `preflight` through the sweep."""
    L1063.M = M
    for fn in (grade_stops, stop_author, stop_preflight, stop_live_preflight):
        arm(fn, runner)


FIRST_PASS = "s1319 first pass"
UNIT = "s1319 unit: names the planted location, mechanism and consequence"


def graded_files(lab):
    """{rel: bytes} of the graders' evidence under `controls/` and `grading/`."""
    root = j(lab.run_dir, "evidence")
    return {os.path.relpath(path, root): rb(path) for top in ("controls", "grading")
            for path in M.files_under(j(root, top))}


def starts(lab):
    return [e.get("n") for e in L.ledger(lab, "grading-start")]


def grade_op(lab):
    return lab.op("grade", "--run-dir", lab.run_dir, *lab.adapter, want=None, timeout=300)


def empty_pool(lab):
    """A refused pool check leaves no `grading-start`: it comes after the last opening check."""
    path = j(lab.run_dir, "state", "grading-pool.json")
    before, held = rb(path), rb(j(lab.run_dir, "evidence", "ledger.jsonl"))
    pool = rj(path)
    pool["used"] = list(pool["parents"])
    M.wj(path, pool)
    r = grade_op(lab)
    wb(path, before)
    expect(r.has("refused", reason="grading-pool-empty") and rb(j(lab.run_dir, "evidence", "ledger.jsonl")) == held,
           "control: a `grade` refused for an empty pool changed the ledger or was not refused grading-pool-empty: %s"
           % r.brief())


def repeated_after_kill(runner):
    lab, sid, b = L.graded_lab("s1319", runner, UNIT, one_unit=True)
    position = next(n for n, (s, rep) in enumerate(lab.order(), 1)
                    if M.blind(lab.manifest["order"]["seed"], s, rep) == b)
    count = lab.manifest["grader"]["count"]
    controls = len(M.CONTROLS["controls"])
    empty_pool(lab)
    # The first pass grades the unit `not-detected` once; its second grader of the unit stalls and is killed.
    lab.grader_for(UNIT, [M.grade(loc="not-named", why=FIRST_PASS)] * 2)
    before = len(L.ledger(lab))
    op = stalled(lab, {"kind": "grader", "marker": FIRST_PASS, "at": 2}, "grade", "--run-dir", lab.run_dir,
                 *lab.adapter)
    try:
        op.mark()
        op.signal(signal.SIGKILL)
        r = op.finish()
        require(r.rc == -signal.SIGKILL, "setup: the grading was not ended by SIGKILL: status %s" % r.rc)
    finally:
        op.reap()
    kinds = new_kinds(lab, before, "grading-start", "control-grade", "grade", "grading")
    require(kinds.count("control-grade") == controls * count and kinds.count("grade") == 1 and "grading" not in kinds,
            "setup: the killed pass is not every control, one grade of the unit and no `grading` entry: %s" % kinds)
    expect(starts(lab) == [1] and kinds[:1] == ["grading-start"], "the first pass did not record `grading-start` n=1 "
           "before its first grader: grading-start n=%s, the first entries %s" % (starts(lab), kinds[:2]))
    killed = graded_files(lab)
    launched = len(lab.obs("grader"))
    r = grade_op(lab)
    expect(r.has("refused", reason="seal-not-on-remote") and len(lab.obs("grader")) == launched, "a direct second "
           "`grade` was not refused seal-not-on-remote with no grader: %s" % r.brief())
    lab.seal_push()
    lab.grader_for(UNIT, [M.grade(why="s1319 repeat")])
    graded = grade_op(lab)
    if not expect(graded.rc == 0 and graded.has("graded"), "after `seal` and `push` the unfinished grading was not "
                  "repeated to `graded`: %s" % graded.brief()):
        return
    again = len(lab.obs("grader")) - launched
    expect(again == (controls + 1) * count, "the repeat launched %d graders; every control and unit grader starts "
           "afresh, so %d" % (again, (controls + 1) * count))
    expect(starts(lab) == [1, 2], "the ledger's `grading-start` entries are n=%s, expected 1 and 2" % starts(lab))
    now = graded_files(lab)
    changed = sorted(name for name, data in killed.items() if now.get(name) != data)
    expect(not changed, "the repeat changed or removed %d file(s) of the first pass: %s" % (len(changed), changed[:4]))
    under = ["repeats/r2/controls/c1/projection.json", "repeats/r2/grading/%s/claude/projection.json" % b]
    missing = [name for name in under if not os.path.isfile(j(lab.run_dir, "evidence", name))]
    missing += [] if M.files_under(j(lab.run_dir, "evidence", "repeats", "r2", "grading", b, "claude", "g1")) \
        else ["repeats/r2/grading/%s/claude/g1/" % b]
    expect(not missing, "the repeat's files are not under `repeats/r2/`: %s missing" % missing)
    lab.seal_push()
    results = L.finish(lab, graded)
    unit = M.pair_at(results, position)
    expect(unit and unit["slots"]["claude"]["grade"] == "detected", "`report` does not show the repeat's `detected` "
           "for the unit of %s: %s (the first pass's `not-detected` was counted)" % (sid, unit))
    sessions = len(L.ledger(lab, "grade")) + len(L.ledger(lab, "control-grade"))
    expect(results["usefulness"]["cost"]["sessions"]["grader"] == sessions, "`report` counts %s grader sessions; the "
           "ledger has %d, the unfinished pass's included"
           % (results["usefulness"]["cost"]["sessions"]["grader"], sessions))
    r = lab.op("verify", "--run-dir", lab.run_dir, "--private", lab.private, "--results", j(lab.repo, M.RESULTS_REL),
               want=None)
    expect(r.has("verify-match"), "`verify` does not match the repeated grading's results: %s" % r.brief())
    lab.seal_push()
    launched = len(lab.obs("grader"))
    r = grade_op(lab)
    expect(r.has("refused", reason="already-graded") and len(lab.obs("grader")) == launched, "a `grade` after the "
           "finished repeat was not refused already-graded with no grader: %s" % r.brief())
    last = graded_files(lab)
    expect(all(last.get(name) == data for name, data in killed.items()), "the first pass's files did not stay as they "
           "were after the third `grade`")


def s1319(runner):
    """An unfinished grading is repeated whole; a finished one never is."""
    repeated_after_kill(runner)


SCENARIOS = {"s1304": s1304, "s1305": s1305, "s1306": s1306, "s1307": s1307, "s1308": s1308, "s1309": s1309,
             "s1310": s1310, "s1311": s1311, "s1312": s1312, "s1313": s1313, "s1318": s1318, "s1319": s1319}


def main(argv):
    args, runner = list(argv[1:]), M.RUNNER
    if "--runner" in args:
        at = args.index("--runner")
        runner = os.path.abspath(args[at + 1])
        del args[at:at + 2]
    if len(args) != 1 or args[0] not in SCENARIOS:
        sys.stderr.write("usage: safety_1148.py <%s> [--runner PATH]\n" % "|".join(sorted(SCENARIOS)))
        return 2
    M.SID[0] = args[0]
    try:
        SCENARIOS[args[0]](runner)
    except Stop as stop:
        problem(str(stop))
    except Exception as exc:  # the fixture reports, never hides, an unexpected stop
        problem("the fixture stopped on %s: %s" % (type(exc).__name__, exc))
    finally:
        M.cleanup()
    for line in M.PROBLEMS:
        print(line)
    return 1 if M.PROBLEMS else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

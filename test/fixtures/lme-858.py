#!/usr/bin/env python3
"""Scenario driver for S920-S934 (#858; A88, A83 addendum, A84), S941-S945 (#884; A88 and A84
addenda) and S1473-S1478 (#1200; A193).

Usage: python3 -I lme-858.py <repo root> <scenario number>
Needs $SANDBOX (test/lib.sh sandbox_create). Prints `FAIL:` lines to stderr
and exits 1 on any failure.

Seams (A88 "QA Seams"):

* `verify <pr>` of `local-macos-evidence.sh`, with a fake `gh`
  (lme-858-gh.py) first on the caller PATH that serves recorded JSON for the
  reads A88 lists and rejects any other invocation (exit 64, logged).
  Private test settings: LOCAL_MACOS_EVIDENCE_TEST_NOW (epoch seconds) and
  LOCAL_MACOS_EVIDENCE_TEST_VERIFY_DEADLINE_SECONDS.
* The valid record and log chain come from real `run 7` executions of the
  #857 fixture (lme-857.py's Fixture, unchanged, repository name set to
  TiesL/spec-driven-guardrails). Mutations re-render only what they change,
  in A84's comment format.
* The merge guard (hooks/git-guardrails, through its stdin hook JSON),
  merge-preflight.sh and wait-for-ci.sh run from a fixture project whose
  `origin` names SDG, or another repository for AC14.
* AC14 compares those three callers byte for byte with their copies at
  cd508b5 (test/fixtures/lme-858-prechange/, blob SHAs pinned below).
"""
import base64
import copy
import hashlib
import importlib.util
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time

ROOT = os.path.abspath(sys.argv[1])
SCEN = sys.argv[2]
SANDBOX = os.environ["SANDBOX"]
MODULE = os.path.join(ROOT, "local-macos-evidence.sh")
FIX = os.path.join(ROOT, "test", "fixtures")
FAKE_GH = os.path.join(FIX, "lme-858-gh.py")
PRECHANGE = os.path.join(FIX, "lme-858-prechange")
PRECHANGE_BLOBS = {"git-guardrails": "bd04b6b0f255181fc3dc97220e63b581831b1a62",
                   "merge-preflight": "2673cd25de5d7d2e1113c7e499f62905e739b189",
                   "wait-for-ci": "fc31e7a88cb635d562507aadfc31ab5a90ad8ea4"}
REPO = "TiesL/spec-driven-guardrails"
LOGIN = "fixture-maintainer"
NOW = 1796385600  # 2026-12-04T12:00:00Z
PHRASE = "The job was not acquired by Runner of type hosted even after multiple attempts"
ON = "local-macos-fallback=on\n"
OFF = "local-macos-fallback=off\n"
SDG_ORIGIN = "git@github.com:TiesL/spec-driven-guardrails.git"
CHUNK_BYTES = 30 * 1024
EXIT = {"hosted-green": 0, "local-valid": 3, "capacity-pending": 4, "blocked": 5}
CODE_RE = re.compile(r"^[a-z]+(\.[a-z0-9-]+)+$")
PINNED_CODES = """hosted.green local.valid record.missing checks.red checks.pending checks.none
jobs.run-absent jobs.queued jobs.running jobs.started-failed jobs.uncoverable jobs.unknown-state
jobs.ambiguous lookup.repository lookup.pr lookup.checks lookup.runs lookup.jobs lookup.annotations
lookup.base-rules lookup.merge-ref lookup.tree lookup.login lookup.comments lookup.timeout
pr.not-open switch.absent switch.off switch.unreadable switch.malformed base.requires-macos
merge.computing merge.conflict merge.parents merge.no-runner record.format
record.keys record.types record.schema record.digest record.commands record.environment
record.result record.platform record.repository record.pr record.stale record.runner-blob
record.conflict log.url log.chunk-author log.chunk-run log.chunk-order log.chunk-count
log.chunk-digest log.chunk-missing log.digest log.content
pr.not-runnable lookup.commits""".split()

failures = []


def fail(msg):
    failures.append(msg)
    sys.stderr.write("    FAIL: S%s — %s\n" % (SCEN, msg))


def check(cond, msg):
    if not cond:
        fail(msg)
    return bool(cond)


def sh(args, cwd=None, env=None, data=None):
    return subprocess.run(args, cwd=cwd, env=env, check=True, input=data, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE).stdout.decode().strip()


def write(path, text, mode=0o644):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    os.chmod(path, mode)


def q(s):
    return "'" + s.replace("'", "'\\''") + "'"


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def fields_digest(rec):
    rest = dict(rec)
    rest.pop("fields_sha256", None)
    return hashlib.sha256(canonical(rest).encode("utf-8")).hexdigest()


def sha256(b):
    return hashlib.sha256(b).hexdigest()


def iso(epoch):
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(epoch))


def tail(text):
    text = (text or "").strip().replace("\n", " | ")
    return text[-400:] if text else "(empty)"


def norm(text):
    return re.sub(r"\s+", " ", text).lower()


class SetupError(Exception):
    pass


# --- the #857 fixture as the source of real records --------------------------

def load_857():
    path = os.path.join(FIX, "lme-857.py")
    spec = importlib.util.spec_from_file_location("lme857", path)
    mod = importlib.util.module_from_spec(spec)
    saved = sys.argv
    sys.argv = [path, ROOT, "858"]
    try:
        spec.loader.exec_module(mod)
    finally:
        sys.argv = saved
    mod.REPO = REPO
    mod.LOGIN = LOGIN
    return mod


L857 = load_857()


class Evidence(object):
    """One bare repository and PR, with real `run` executions posting real records."""

    def __init__(self, name, pr=7, lines=2000):
        L857.PR = pr
        try:
            self.fx = L857.Fixture(name, lines=lines)
        finally:
            L857.PR = 7
        self.pr = pr
        self.bare = self.fx.bare
        self.H, self.B, self.M, self.tree = self.fx.H, self.fx.B, self.fx.M, self.fx.tree
        self.H2, self.B2, self.M2 = self.fx.H2, self.fx.B2, self.fx.M2
        self.runs = []

    def git(self, *args, **kw):
        return sh(["git", "--git-dir", self.bare] + list(args), env=self.fx.gitenv, **kw)

    def commit(self, tree, parents, msg):
        args = ["commit-tree", tree]
        for p in parents:
            args += ["-p", p]
        return self.git(*(args + ["-m", msg]))

    def live(self):
        return (self.git("rev-parse", "refs/pull/%d/head" % self.pr),
                self.git("rev-parse", "refs/heads/main"),
                self.git("rev-parse", "refs/pull/%d/merge" % self.pr))

    def run(self, extra=None):
        before = len(self.fx.state()["comments"])
        rc, out, err = self.fx.run(["run", str(self.pr)], extra=extra)
        if rc != 0:
            raise SetupError("`run %d` of the #857 fixture exited %s: %s" % (self.pr, rc, tail(err)))
        comments = [{k: v for k, v in c.items() if k != "ordinal"}
                    for c in self.fx.state()["comments"][before:]]
        H, B, M = self.live()
        r = {"H": H, "B": B, "M": M, "tree": self.git("rev-parse", M + "^{tree}"), "comments": comments}
        self.runs.append(r)
        return r

    def move(self, head=None, base=None):
        """Point the PR at another head or base with a GitHub-shaped merge commit."""
        H, B, M = self.live()
        head, base = head or H, base or B
        merge = self.commit(self.tree, [base, head], "Merge %s into %s" % (head[:7], base[:7]))
        self.git("update-ref", "refs/pull/%d/head" % self.pr, head)
        self.git("update-ref", "refs/heads/main", base)
        self.git("update-ref", "refs/pull/%d/merge" % self.pr, merge)
        return head, base, merge


# --- A84 comment format --------------------------------------------------------

CHUNK_HDR = re.compile(r"^<!-- sdg\.local-macos-evidence-log/1 run=([0-9a-f]{16}) index=([0-9]+) total=([0-9]+) -->$", re.M)
CHUNK_PREV = re.compile(r"^Previous chunk: (none|https://\S+)$", re.M)
CHUNK_PAYLOAD = re.compile(r"^~~~base64\n((?:[A-Za-z0-9+/=]+\n)+)~~~$", re.M)
RECORD_MARK = "<!-- sdg.local-macos-evidence/1 -->"
LIMIT = ("Evidence limit: this record gives auditability and catches accidental edits and stale reuse. "
         "It does not prove an honest run, does not prove that another Mac or macOS version would pass, "
         "and does not protect against a dishonest maintainer. It is single-maintainer operational "
         "evidence, not independent attestation.")


def is_record(c):
    return c["body"].split("\n", 1)[0] == RECORD_MARK


def record_of(c):
    m = re.search(r"\n~~~json\n(.*)\n~~~\n", c["body"])
    return json.loads(m.group(1))


def with_record(c, rec, recompute=True, line=None):
    rec = dict(rec)
    if recompute:
        rec["fields_sha256"] = fields_digest(rec)
    c = dict(c)
    c["body"] = re.sub(r"\n~~~json\n.*\n~~~\n", lambda m: "\n~~~json\n%s\n~~~\n" % (line or canonical(rec)),
                       c["body"], count=1)
    return c


def chunk_of(c):
    h, p, d = CHUNK_HDR.search(c["body"]), CHUNK_PREV.search(c["body"]), CHUNK_PAYLOAD.search(c["body"])
    return {"run": h.group(1), "index": int(h.group(2)), "total": int(h.group(3)), "prev": p.group(1),
            "data": base64.b64decode(d.group(1).replace("\n", ""))}


def chunk_body(pr, run, index, total, prev, data, digest=None, size=None):
    b64 = base64.b64encode(data).decode("ascii")
    lines = "".join(b64[i:i + 76] + "\n" for i in range(0, len(b64), 76))
    return ("<!-- sdg.local-macos-evidence-log/1 run=%s index=%d total=%d -->\n"
            "Local macOS evidence log of PR #%d, chunk %d of %d (run %s).\n"
            "Previous chunk: %s\n"
            "Chunk: %d raw bytes, SHA-256 %s. The raw bytes are the base64 lines below.\n"
            "\n~~~base64\n%s~~~\n"
            % (run, index, total, pr, index + 1, total, run, prev or "none",
               len(data) if size is None else size, digest or sha256(data), lines))


def record_body(rec, line=None):
    return ("%s\nLocal macOS evidence record for PR #%s: merge %s (tree %s) of head %s into base %s; "
            "%s cases passed on macOS.\n\n~~~json\n%s\n~~~\n\nComplete log: %s linked comment(s), "
            "SHA-256 %s, last chunk %s\n\n%s\n"
            % (RECORD_MARK, rec.get("pr"), rec.get("merge_sha"), rec.get("tree_sha"), rec.get("head_sha"),
               rec.get("base_sha"), rec.get("case_count"), line or canonical(rec), rec.get("log_chunk_count"),
               rec.get("log_sha256"), rec.get("log_url"), LIMIT))


def split_run(comments):
    """(chunk comments in posting order, record comment) of one run."""
    chunks = [c for c in comments if not is_record(c)]
    recs = [c for c in comments if is_record(c)]
    return chunks, recs[-1]


def log_of(chunks):
    return b"".join(chunk_of(c)["data"] for c in sorted(chunks, key=lambda c: chunk_of(c)["index"]))


# --- the GitHub world `verify` reads ---------------------------------------------

class World(object):
    def __init__(self, name, ev, pr=None):
        self.dir = os.path.join(SANDBOX, name)
        self.fakebin = os.path.join(self.dir, "fakebin")
        os.makedirs(self.fakebin)
        self.ev = ev
        self.pr = pr or ev.pr
        self.state_path = os.path.join(self.dir, "gh-state.json")
        self.calls_path = os.path.join(self.dir, "calls.jsonl")
        self.next_id = 50000
        H, B, M = ev.live()
        self.s = {"repo": REPO, "default_branch": "main", "login": LOGIN, "bare": ev.bare,
                  "calls": self.calls_path, "prs": {}, "checks": {}, "comments": {}, "runs": [],
                  "jobs": {}, "jobs_all": {}, "annotations": {}, "switch": {"main": ON},
                  "branches": {}, "rules": {}, "fail": {}, "phases": [], "behind_by": 0}
        self.set_pr(self.pr, H, B, M)
        self.s["comments"][str(self.pr)] = []
        self.set_jobs(["success"] * 3)
        write(os.path.join(self.fakebin, "gh"), "#!/bin/sh\nexec %s -I %s %s \"$@\"\n" % (
            q(sys.executable), q(FAKE_GH), q(self.state_path)), 0o755)

    # state builders
    def set_pr(self, pr, H, B, M, base_ref="main", mergeable=True, state="open"):
        self.s["prs"][str(pr)] = {
            "number": pr, "state": state, "title": "Fixture PR %d" % pr, "body": "",
            "html_url": "https://github.com/%s/pull/%d" % (REPO, pr),
            "user": {"login": LOGIN, "type": "User"},
            "head": {"sha": H, "ref": "feature/work", "repo": {"full_name": REPO}},
            "base": {"sha": B, "ref": base_ref, "repo": {"full_name": REPO}},
            "merge_commit_sha": M, "mergeable": mergeable}

    def pull(self, pr=None):
        return self.s["prs"][str(pr or self.pr)]

    def comments(self, pr=None):
        return self.s["comments"].setdefault(str(pr or self.pr), [])

    def set_comments(self, comments, pr=None):
        self.s["comments"][str(pr or self.pr)] = copy.deepcopy(comments)

    def add(self, body, author=LOGIN, pr=None):
        pr = pr or self.pr
        self.next_id += 1
        cid = self.next_id
        c = {"id": cid, "node_id": "IC_%d" % cid,
             "url": "https://api.github.com/repos/%s/issues/comments/%d" % (REPO, cid),
             "html_url": "https://github.com/%s/pull/%d#issuecomment-%d" % (REPO, pr, cid),
             "issue_url": "https://api.github.com/repos/%s/issues/%d" % (REPO, pr),
             "body": body, "user": {"login": author},
             "created_at": iso(NOW - 600), "updated_at": iso(NOW - 600)}
        self.comments(pr).append(c)
        return c

    def fillers(self, n, pr=None):
        for i in range(n):
            self.add("Review note %d: nothing to report." % i, pr=pr)

    def publish(self, log, rec, run="0123456789abcdef", pr=None, chunk_edit=None,
                recompute_log=True, recompute_fields=True):
        """Post `log` as an A84 chain and `rec` as its record; chunk_edit(i, spec) may change a chunk."""
        pr = pr or self.pr
        parts = [log[i:i + CHUNK_BYTES] for i in range(0, len(log), CHUNK_BYTES)] or [b""]
        prev, posted = None, []
        for i, part in enumerate(parts):
            spec = {"run": run, "index": i, "total": len(parts), "prev": prev, "data": part,
                    "digest": None, "author": LOGIN}
            if chunk_edit:
                spec = chunk_edit(i, spec) or spec
            c = self.add(chunk_body(pr, spec["run"], spec["index"], spec["total"], spec["prev"],
                                    spec["data"], spec["digest"]), author=spec["author"], pr=pr)
            posted.append(c)
            prev = c["html_url"]
        rec = dict(rec)
        if recompute_log:
            rec.update(log_sha256=sha256(log), log_url=prev, log_chunk_count=len(parts))
        if recompute_fields:
            rec["fields_sha256"] = fields_digest(rec)
        r = self.add(record_body(rec), author=LOGIN, pr=pr)
        return posted, r

    def set_jobs(self, kinds, head=None, run_id=300, linux="pass", rerun=None, pr=None, extra_checks=()):
        """kinds: one per shard; see job(). rerun: kinds of a second attempt (latest)."""
        pr = pr or self.pr
        head = head or self.pull(pr)["head"]["sha"]
        jobs = [job(i, k, run_id, 301 + i) for i, k in enumerate(kinds)]
        self.s["jobs_all"] = {}
        attempt = 1
        if rerun:
            self.s["jobs_all"][str(run_id)] = [j for j, _ in jobs]
            jobs = [job(i, k, run_id, 311 + i, attempt=2) for i, k in enumerate(rerun)]
            attempt = 2
        self.s["runs"] = [{"id": run_id, "head_sha": head, "event": "pull_request",
                           "path": ".github/workflows/macos.yml", "name": "CI macOS",
                           "status": "completed", "conclusion": "cancelled", "run_attempt": attempt,
                           "created_at": iso(NOW - 40 * 60)}]
        self.s["jobs"] = {str(run_id): [j for j, _ in jobs]}
        self.s["annotations"] = {}
        for j, ann in jobs:
            if ann is not None:
                self.s["annotations"][str(j["id"])] = [{"path": ".github", "annotation_level": "failure",
                                                        "message": ann, "start_line": 1, "end_line": 1}]
        lstate = {"pass": ("SUCCESS", "pass"), "pending": ("IN_PROGRESS", "pending"),
                  "fail": ("FAILURE", "fail")}[linux]
        checks = [{"name": "check", "state": lstate[0], "bucket": lstate[1],
                   "link": "https://github.com/%s/actions/runs/100/job/101" % REPO}]
        for j, _ in jobs:
            st, bucket = bucket_of(j)
            checks.append({"name": j["name"], "state": st, "bucket": bucket,
                           "link": "https://github.com/%s/actions/runs/%d/job/%d" % (REPO, run_id, j["id"])})
        checks.extend(extra_checks)
        self.s["checks"][str(pr)] = checks

    def save(self):
        s = dict(self.s)
        with open(self.state_path, "w") as f:
            json.dump(s, f)
        open(self.calls_path, "w").close()
        open(self.calls_path + ".started", "w").close()

    def started(self):
        """Calls the fake recorded before a sleep fault, so also those a deadline killed."""
        path = self.calls_path + ".started"
        if not os.path.exists(path):
            return []
        with open(path) as f:
            return [json.loads(line) for line in f]

    def calls(self):
        out = []
        if os.path.exists(self.calls_path):
            with open(self.calls_path) as f:
                for line in f:
                    out.append(json.loads(line))
        return out

    def env(self, extra=None, path=None):
        env = dict(os.environ)
        for k in ("GH_REPO", "GH_HOST", "CLAUDE_WORKFLOW_MERGE_GUARD_OFF", "TEST_JOBS",
                  "WAIT_FOR_CI_INITIAL_WAIT", "WAIT_FOR_CI_POLL_INTERVAL", "WAIT_FOR_CI_WORKFLOW"):
            env.pop(k, None)
        env["PATH"] = path or (self.fakebin + ":" + os.environ.get("PATH", ""))
        env["LOCAL_MACOS_EVIDENCE_TEST_NOW"] = str(NOW)
        env.update(extra or {})
        return env


def job(shard, kind, run_id, jid, attempt=1):
    """(job object, annotation message or None)."""
    created = NOW - 25 * 60
    setup = {"name": "Set up job", "status": "completed", "conclusion": "success", "number": 1}
    steps, status, concl, ann = [], "completed", "success", None
    if kind == "success":
        steps = [setup, {"name": "Full test suite (bash 3.2)", "status": "completed", "conclusion": "success",
                         "number": 2}]
    elif kind == "capacity":
        concl, ann, created = "cancelled", PHRASE, NOW - 15 * 60
    elif kind == "nophrase":
        concl, ann, created = "cancelled", "The operation was canceled.", NOW - 15 * 60
    elif kind == "steps":
        concl, ann = "cancelled", PHRASE
        steps = [setup, {"name": "Full test suite (bash 3.2)", "status": "completed", "conclusion": "cancelled",
                         "number": 2}]
    elif kind.startswith("queued:"):
        status, concl, created = "queued", None, NOW - int(kind.split(":")[1]) * 60
    elif kind == "queued-step":
        status, concl, created = "queued", None, NOW - 31 * 60
        steps = [dict(setup, status="in_progress", conclusion=None)]
    elif kind == "running":
        status, concl = "in_progress", None
        steps = [setup, {"name": "Full test suite (bash 3.2)", "status": "in_progress", "conclusion": None,
                         "number": 2}]
    elif kind == "failed":
        concl = "failure"
        steps = [setup, {"name": "Full test suite (bash 3.2)", "status": "completed", "conclusion": "failure",
                         "number": 2}]
    elif kind == "zero-failure":
        concl = "failure"
    elif kind == "unknown":
        status, concl = "mystery", None
    else:
        raise ValueError(kind)
    j = {"id": jid, "run_id": run_id, "run_attempt": attempt, "name": "macos (%d)" % shard,
         "workflow_name": "CI macOS", "status": status, "conclusion": concl,
         # GitHub gives a completed job without steps a start time: its creation time (run 52256194036).
         "created_at": iso(created),
         "started_at": iso(created + 5) if steps else (iso(created) if status == "completed" else None),
         "completed_at": iso(NOW - 60) if status == "completed" else None, "steps": steps,
         "html_url": "https://github.com/%s/actions/runs/%d/job/%d" % (REPO, run_id, jid)}
    return j, ann


def bucket_of(j):
    if j["status"] == "completed":
        return {"success": ("SUCCESS", "pass"), "cancelled": ("CANCELLED", "cancel"),
                "failure": ("FAILURE", "fail")}[j["conclusion"]]
    if j["status"] == "queued":
        return ("QUEUED", "pending")
    if j["status"] == "in_progress":
        return ("IN_PROGRESS", "pending")
    return ("WAITING", "pending")


# --- running verify -----------------------------------------------------------

class Result(object):
    def __init__(self, rc, out, err, calls, elapsed):
        self.rc, self.out, self.err, self.calls, self.elapsed = rc, out, err, calls, elapsed
        self.lines = out.split("\n")
        if self.lines and self.lines[-1] == "":
            self.lines.pop()
        self.f = {}
        for line in self.lines:
            k, _, v = line.partition("=")
            self.f.setdefault(k, v)

    def kinds(self):
        return [c.get("kind") for c in self.calls]


def verify(w, pr=None, args=None, extra=None, path=None, timeout=120, save=True):
    if save:
        w.save()
    t0 = time.time()
    p = subprocess.run([MODULE] + (args if args is not None else ["verify", str(pr or w.pr)]),
                       cwd=w.dir, env=w.env(extra, path), stdin=subprocess.DEVNULL,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=timeout)
    return Result(p.returncode, p.stdout.decode("utf-8", "replace"), p.stderr.decode("utf-8", "replace"),
                  w.calls(), time.time() - t0)


def default_waiter(verdict, code, queued=False):
    if verdict in ("hosted-green", "local-valid"):
        return "stop"
    if verdict == "capacity-pending":
        return "continue"
    if code.startswith("record.") or code.startswith("log.") or code == "merge.parents":
        return "continue"
    if code in ("switch.absent", "switch.off", "base.requires-macos"):
        return "continue" if queued else "stop"
    return "stop"


def well_formed(r, label):
    ok = check(len(r.lines) == 4 and [l.partition("=")[0] for l in r.lines] == ["verdict", "code", "waiter", "reason"],
               "%s: stdout is not exactly the four lines verdict=, code=, waiter=, reason= (exit %s, stdout %r, stderr %s)"
               % (label, r.rc, r.out[:300], tail(r.err)))
    if not ok:
        return False
    v, c = r.f["verdict"], r.f["code"]
    ok = check(v in EXIT and r.rc == EXIT[v], "%s: verdict %r with exit %s (expected 0/3/4/5 per verdict)"
               % (label, v, r.rc)) and ok
    ok = check(CODE_RE.match(c), "%s: code %r does not match ^[a-z]+(\\.[a-z0-9-]+)+$" % (label, c)) and ok
    ok = check(r.f["waiter"] in ("continue", "stop"), "%s: waiter=%r" % (label, r.f["waiter"])) and ok
    ok = check(r.f["reason"].strip() != "", "%s: empty reason" % label) and ok
    return ok


def expect(r, label, verdict, code, waiter=None, queued=False):
    bad = [c for c in r.calls if c.get("unlisted")]
    check(not bad, "%s: verify made a gh call the fake does not list: %s" % (
        label, "; ".join("gh " + " ".join(c["argv"]) for c in bad[:3])))
    if not well_formed(r, label):
        return False
    codes = code if isinstance(code, (tuple, list, set)) else (code,)
    ok = check(r.f["verdict"] == verdict and r.f["code"] in codes,
               "%s: got verdict=%s code=%s, expected verdict=%s code=%s (reason: %s)"
               % (label, r.f["verdict"], r.f["code"], verdict, "|".join(codes), r.f["reason"][:200]))
    want = waiter or default_waiter(verdict, r.f["code"], queued)
    ok = check(r.f["waiter"] == want, "%s: waiter=%s, expected %s for %s %s"
               % (label, r.f["waiter"], want, verdict, r.f["code"])) and ok
    return ok


def expect_stale(r, label, pr=7):
    """Stale-only (A88 selection rule 4): capacity-pending record.stale, exit 4, waiter=continue, `run` named."""
    ok = expect(r, label, "capacity-pending", "record.stale", waiter="continue")
    if ok:
        check("local-macos-evidence.sh run %d" % pr in r.f["reason"],
              "%s: the record.stale reason does not name `local-macos-evidence.sh run %d`: %s"
              % (label, pr, r.f["reason"][:200]))
    return ok


def expect_missing(r, label, pr=7):
    """No candidate (A88 selection rule 5): capacity-pending record.missing, exit 4, waiter=continue, `run` named."""
    ok = expect(r, label, "capacity-pending", "record.missing", waiter="continue")
    if ok:
        check("local-macos-evidence.sh run %d" % pr in r.f["reason"],
              "%s: the record.missing reason does not name `local-macos-evidence.sh run %d`: %s"
              % (label, pr, r.f["reason"][:200]))
    return ok


# --- shared evidence -----------------------------------------------------------

_EV = {}


def evidence(key="base", pr=7):
    """A memoized #857 run world: key 'base' is one valid run of PR 7."""
    if key not in _EV:
        ev = Evidence("ev-" + key, pr=pr)
        ev.run()
        _EV[key] = ev
    return _EV[key]


def valid_world(name, kinds=("capacity", "success", "success"), ev=None):
    ev = ev or evidence()
    w = World(name, ev)
    w.set_comments(ev.runs[0]["comments"])
    w.set_jobs(list(kinds))
    return w


def base_record(ev=None):
    ev = ev or evidence()
    chunks, rc = split_run(ev.runs[0]["comments"])
    return chunks, rc, record_of(rc)


# --- scenarios: verify ---------------------------------------------------------

def expired_read_arm(label, kind, what, stdout, new_world):
    """A168 and addendum 1 (#1199): the `kind` read outlives the verify deadline, on a machine of any speed.

    The one budget also covers every earlier read, so an attempt whose `kind` request never reached the fake is
    inconclusive and is repeated with a longer deadline, in a fresh world from new_world(deadline)."""
    for deadline in (3, 12, 48):
        w = new_world(deadline)
        # the fake's clock starts at the request: the read completes only if verify lets it live 25 s too long
        w.s["fail"] = {kind: {"sleep": deadline + 25, "stdout": stdout, "exit": 0}}
        r = run_caller(w, [MODULE, "verify", str(w.pr)], w.dir, timeout=150,
                       extra={"LOCAL_MACOS_EVIDENCE_TEST_VERIFY_DEADLINE_SECONDS": str(deadline)})
        # the fake records a request before it sleeps (w.started()), and a completed call only when it ran to its end
        requested = any(c.get("kind") == kind for c in w.started())
        if requested or r.f.get("code") != "lookup.timeout":
            break
    tag = "%s (last deadline %d s; reason: %s)" % (label, deadline, r.f.get("reason", "")[:200])
    expect(r, tag, "blocked", "lookup.timeout", waiter="stop")
    check(requested, "%s: the %s was never requested" % (tag, what))
    check(not any(c.get("kind") == kind for c in r.calls), "%s: verify waited for the slow %s to finish" % (tag, what))


def s920():
    """AC1: typed verdict Interface."""
    w = valid_world("s920")
    for args in (["verify"], ["verify", "0"], ["verify", "abc"], ["verify", "7", "8"], ["verify", "-7"],
                 ["verify", "--pr", "7"]):
        r = verify(w, args=args)
        check(r.rc == 2, "arguments %r: exit %s, expected 2 (usage)" % (args, r.rc))
        check(r.out == "", "arguments %r: usage error printed stdout %r" % (args, r.out[:120]))
        check(not r.calls, "arguments %r: a usage error made gh calls" % (args,))
    nogh = os.path.join(SANDBOX, "s920-nogh")
    os.makedirs(nogh)
    for t in ("bash", "sh", "env", "python3", "git", "cat", "mktemp", "rm", "date", "sleep", "dirname",
              "tr", "grep", "sed", "awk", "head", "tail", "od", "cut", "id", "uname", "kill", "mkdir"):
        found = shutil.which(t)
        if found:
            os.symlink(found, os.path.join(nogh, t))
    r = verify(w, path=nogh)
    check(r.rc == 2 and r.out == "", "gh missing: exit %s stdout %r, expected exit 2 and no stdout" % (r.rc, r.out[:120]))
    os.remove(os.path.join(nogh, "python3"))
    os.symlink(os.path.join(w.fakebin, "gh"), os.path.join(nogh, "gh"))
    r = verify(w, path=nogh)
    check(r.rc == 2 and r.out == "", "python3 missing: exit %s stdout %r, expected exit 2 and no stdout"
          % (r.rc, r.out[:120]))
    # hosted green: no record at all, nothing beyond the five reads
    w.set_comments([])
    w.set_jobs(["success"] * 3)
    r = verify(w)
    expect(r, "hosted green without any record", "hosted-green", "hosted.green")
    check(not set(r.kinds()) & {"switch", "comments", "user", "branches", "rules", "commit", "tree", "annotations"},
          "hosted green read %s; A88: no switch, rule or comment read" % sorted(set(r.kinds())))
    # one case per verdict: exit code and four lines
    seen = list(r.calls)
    w = valid_world("s920-lv")
    r = verify(w)
    seen += r.calls
    expect(r, "capacity-covered shard with a valid record", "local-valid", "local.valid")
    w.set_comments([])
    r = verify(w)
    seen += r.calls
    expect(r, "capacity-covered shard without a record", "capacity-pending", "record.missing")
    w.set_jobs(["failed", "success", "success"])
    r = verify(w)
    seen += r.calls
    expect(r, "started failure", "blocked", "jobs.started-failed")
    # read-only
    for c in seen:
        check(c["argv"][:2] != ["pr", "comment"] and "POST" not in c["argv"] and "--method" not in c["argv"],
              "verify wrote to GitHub: gh %s" % " ".join(c["argv"]))


def s921():
    """AC2: coverable capacity states."""
    cases = [
        ("all three shards green", ["success"] * 3, "hosted-green", "hosted.green"),
        ("shard 0 cancelled at 15 min, zero steps, runner-acquisition annotation",
         ["capacity", "success", "success"], "local-valid", "local.valid"),
        ("all three shards capacity-cancelled", ["capacity"] * 3, "local-valid", "local.valid"),
        ("shard 1 queued 19 min, zero steps", ["success", "queued:19", "success"], "capacity-pending", "jobs.queued"),
        ("shard 1 queued 20 min, zero steps", ["success", "queued:20", "success"], "local-valid", "local.valid"),
        ("shard 1 queued 31 min, zero steps", ["success", "queued:31", "success"], "local-valid", "local.valid"),
        ("mixed: success, capacity cancel, queued 31 min", ["success", "capacity", "queued:31"],
         "local-valid", "local.valid"),
    ]
    for i, (label, kinds, verdict, code) in enumerate(cases):
        w = valid_world("s921-%d" % i, kinds)
        r = verify(w)
        if expect(r, label, verdict, code) and verdict == "local-valid":
            rec_url = split_run(evidence().runs[0]["comments"])[1]["html_url"]
            check(rec_url in r.f["reason"], "%s: local-valid reason does not name the record %s" % (label, rec_url))
    w = valid_world("s921-nr", ["success", "queued:31", "success"])
    w.set_comments([])
    expect(verify(w), "queued 31 min without a record", "capacity-pending", "record.missing")


def s922():
    """AC2: states that are never covered."""
    cases = [
        ("shard 2 started and still running", ["success", "success", "running"], {},
         "capacity-pending", "jobs.running"),
        ("shard 2 queued with an executed step", ["success", "success", "queued-step"], {},
         "capacity-pending", "jobs.running"),
        ("shard 0 started and failed, valid record present", ["failed", "success", "success"], {},
         "blocked", "jobs.started-failed"),
        ("started failure beside a capacity cancel, valid record present", ["capacity", "failed", "success"], {},
         "blocked", "jobs.started-failed"),
        ("cancelled with executed steps and the acquisition phrase", ["steps", "success", "success"], {},
         "blocked", "jobs.started-failed"),
        ("cancelled with zero steps but no runner-acquisition reason", ["nophrase", "success", "success"], {},
         "blocked", "jobs.uncoverable"),
        ("zero-step terminal failure", ["zero-failure", "success", "success"], {}, "blocked", "jobs.uncoverable"),
        ("unknown job status", ["unknown", "success", "success"], {}, "blocked", "jobs.unknown-state"),
        ("rerun after the local run started and runs", ["capacity", "success", "success"],
         {"rerun": ["running", "success", "success"]}, "capacity-pending", "jobs.running"),
        ("rerun after the local run started and failed", ["capacity", "success", "success"],
         {"rerun": ["failed", "success", "success"]}, "blocked", "jobs.started-failed"),
        ("blocked beats pending: queued 19 min beside a started failure", ["queued:19", "success", "failed"], {},
         "blocked", "jobs.started-failed"),
    ]
    for i, (label, kinds, kw, verdict, code) in enumerate(cases):
        w = valid_world("s922-%d" % i, ["success"] * 3)
        w.set_jobs(kinds, **kw)
        r = verify(w)
        expect(r, label, verdict, code)
        check(not {"comments", "switch"} & set(r.kinds()) or verdict != "blocked",
              "%s: an uncoverable state still read the switch or the comments" % label)


def s923():
    """AC3: unknown state never creates cover."""
    lookups = [("repo", "lookup.repository"), ("pr", "lookup.pr"), ("checks", "lookup.checks"),
               ("runs", "lookup.runs"), ("jobs", "lookup.jobs"), ("annotations", "lookup.annotations"),
               ("branches", "lookup.base-rules"), ("rules", "lookup.base-rules"), ("commit", "lookup.merge-ref"),
               ("tree", "lookup.tree"), ("user", "lookup.login"), ("comments", "lookup.comments")]
    faults = [("fails (HTTP 502)", {"stderr": "HTTP 502: Bad Gateway (https://api.github.com/)", "exit": 1}),
              ("returns garbage", {"stdout": "<html><body>Unicorn!</body></html>\n", "exit": 0})]
    for kind, code in lookups:
        for flabel, f in faults:
            w = valid_world("s923-%s-%s" % (kind, flabel.split()[0]))
            w.s["fail"] = {kind: f}
            expect(verify(w), "%s lookup %s" % (kind, flabel), "blocked", code)
    w = valid_world("s923-net")
    w.s["fail"] = {"checks": {"stderr": "error connecting to api.github.com", "exit": 1}}
    expect(verify(w), "no network at the checks lookup", "blocked", "lookup.checks")
    w = valid_world("s923-trunc")
    w.s["trees_truncated"] = [evidence().tree]
    expect(verify(w), "truncated tree response", "blocked", "lookup.tree")
    w = valid_world("s923-dup")
    w.s["jobs"]["300"].append(dict(w.s["jobs"]["300"][1], id=399))
    expect(verify(w), "two jobs named macos (1) in the run", "blocked", "jobs.ambiguous")
    w = valid_world("s923-miss")
    w.s["jobs"]["300"].pop()
    expect(verify(w), "no job named macos (2) in the run", "blocked", "jobs.ambiguous")
    w = valid_world("s923-norun")
    w.s["runs"] = []
    w.s["checks"]["7"] = w.s["checks"]["7"][:1]
    expect(verify(w), "no macOS run for H yet (only the Linux check reported)", "capacity-pending", "jobs.run-absent")
    w = valid_world("s923-otherhead")
    w.s["runs"][0]["head_sha"] = evidence().H2
    w.s["checks"]["7"] = w.s["checks"]["7"][:1]
    expect(verify(w), "the only macOS run is for another head", "capacity-pending", "jobs.run-absent")
    ev = evidence()
    w = valid_world("s923-nomerge")
    w.pull()["merge_commit_sha"] = None
    r = verify(w)
    if expect(r, "mergeable but no merge_commit_sha", "blocked", r.f.get("code", "?")):
        check(r.f["code"].startswith("lookup.") or r.f["code"].startswith("merge."),
              "mergeable but no merge_commit_sha: code %s is not a lookup.* or merge.* code" % r.f["code"])
    w = valid_world("s923-unreach")
    w.pull()["merge_commit_sha"] = "1234567890abcdef1234567890abcdef12345678"
    expect(verify(w), "merge_commit_sha not reachable", "blocked", "lookup.merge-ref")
    w = valid_world("s923-computing")
    w.pull()["mergeable"] = None
    expect(verify(w), "mergeable not yet computed", "capacity-pending", "merge.computing")
    w = valid_world("s923-conflict")
    w.pull()["mergeable"] = False
    expect(verify(w), "merge conflict", "blocked", "merge.conflict")
    w = valid_world("s923-parents")
    w.pull()["merge_commit_sha"] = ev.commit(ev.tree, [ev.H, ev.B], "parents in the wrong order")
    expect(verify(w), "merge commit parents [H, B]", "blocked", "merge.parents")
    entries = "\n".join(l for l in ev.git("ls-tree", ev.tree).split("\n") if not l.endswith("\tlocal-macos-evidence.sh"))
    tree_nr = ev.git("mktree", data=(entries + "\n").encode())
    w = valid_world("s923-norunner")
    w.pull()["merge_commit_sha"] = ev.commit(tree_nr, [ev.B, ev.H], "merge without the runner")
    expect(verify(w), "merge tree without local-macos-evidence.sh", "blocked", "merge.no-runner")
    w = valid_world("s923-closed")
    w.pull()["state"] = "closed"
    expect(verify(w), "closed PR", "blocked", "pr.not-open")
    w = valid_world("s923-none")
    w.s["checks"]["7"] = []
    expect(verify(w), "no checks reported", "blocked", "checks.none")
    expired_read_arm("the comments read outlives the test deadline", "comments", "comments read", "[]\n",
                     lambda deadline: valid_world("s923-deadline-%d" % deadline))


FIELD_MUTATIONS = [
    # (label, mutate(rec, ev), code when fields_sha256 is stale, code when recomputed)
    ("schema", lambda r, e: r.update(schema="sdg.local-macos-evidence/2"), "record.schema", "record.schema"),
    ("repository", lambda r, e: r.update(repository="TiesL/another-repository"), "record.digest", "record.repository"),
    ("pr", lambda r, e: r.update(pr=8), "record.digest", "record.pr"),
    ("head_sha", lambda r, e: r.update(head_sha=e.H2), "record.digest", "log.content"),
    ("base_sha", lambda r, e: r.update(base_sha=e.B2), "record.digest", "log.content"),
    ("merge_sha", lambda r, e: r.update(merge_sha=e.M2), "record.digest", "log.content"),
    ("tree_sha", lambda r, e: r.update(tree_sha=e.git("rev-parse", e.M2 + "^{tree}")), "record.digest", "log.content"),
    ("commands (a shard argument)", lambda r, e: r.update(commands=["/bin/bash test/platform-identity.sh",
                                                                    "/bin/bash test/run.sh 1"]),
     "record.digest", "record.commands"),
    ("environment PATH with a GNU tool directory first", lambda r, e: r["environment"].update(
        PATH="/opt/homebrew/opt/gawk/libexec/gnubin:" + r["environment"]["PATH"]), "record.digest", "record.environment"),
    ("environment TEST_SHARD set", lambda r, e: r["environment"].update(TEST_SHARD="1"),
     "record.digest", "record.environment"),
    ("environment TEST_JOBS 8", lambda r, e: r["environment"].update(TEST_JOBS="8"),
     "record.digest", "record.environment"),
    ("platform identity line showing GNU awk", lambda r, e: r["platform"]["identity_lines"].__setitem__(
        0, "awk:    GNU Awk 5.3.0, API 4.0"), "record.digest", "record.platform"),
    ("platform identity line showing GNU grep", lambda r, e: r["platform"]["identity_lines"].__setitem__(
        1, "grep:   grep (GNU grep) 3.11"), "record.digest", "record.platform"),
    ("case_count", lambda r, e: r.update(case_count=r["case_count"] + 1), "record.digest", "log.content"),
    ("exit_codes", lambda r, e: r.update(exit_codes=[0, 1]), "record.digest", "record.result"),
    ("preflight_clean", lambda r, e: r.update(preflight_clean=False), "record.digest", "record.result"),
    ("postflight_clean", lambda r, e: r.update(postflight_clean=False), "record.digest", "record.result"),
    ("runner_blob_sha", lambda r, e: r.update(runner_blob_sha="0" * 40), "record.digest", "record.runner-blob"),
    ("log_sha256", lambda r, e: r.update(log_sha256="0" * 64), "record.digest", "log.digest"),
    ("log_url (a comment on another PR)", lambda r, e: r.update(
        log_url="https://github.com/%s/pull/8#issuecomment-123" % REPO), "record.digest", "log.url"),
    ("log_chunk_count", lambda r, e: r.update(log_chunk_count=r["log_chunk_count"] + 1),
     "record.digest", "log.chunk-count"),
    ("an unknown extra key", lambda r, e: r.update(note="extra"), "record.keys", "record.keys"),
    ("a missing key", lambda r, e: r.pop("ended_utc"), "record.keys", "record.keys"),
    ("a wrong type (pr as a string)", lambda r, e: r.update(pr="7"), "record.types", "record.types"),
    ("a wrong type (preflight_clean as a string)", lambda r, e: r.update(preflight_clean="true"),
     "record.types", "record.types"),
    ("a non-lowercase head SHA", lambda r, e: r.update(head_sha=r["head_sha"].upper()), "record.types", "record.types"),
    ("a short head SHA", lambda r, e: r.update(head_sha=r["head_sha"][:39]), "record.types", "record.types"),
]


def s924():
    """AC4/AC5: each field mutation, once stale and once recomputed."""
    ev = evidence()
    chunks, rc, rec = base_record()
    w = valid_world("s924-valid")
    expect(verify(w), "the unmutated record", "local-valid", "local.valid")
    for i, (label, mutate, stale_code, recomputed_code) in enumerate(FIELD_MUTATIONS):
        for recompute, code in ((False, stale_code), (True, recomputed_code)):
            m = copy.deepcopy(rec)
            mutate(m, ev)
            w = valid_world("s924-%d-%s" % (i, "r" if recompute else "s"))
            w.set_comments(chunks + [with_record(rc, m, recompute=recompute)])
            expect(verify(w), "%s mutated, fields_sha256 %s" % (label, "recomputed" if recompute else "stale"),
                   "blocked", code)
    spaced = json.dumps(rec, sort_keys=True)
    w = valid_world("s924-fmt")
    w.set_comments(chunks + [with_record(rc, rec, recompute=False, line=spaced)])
    expect(verify(w), "record line not in canonical form", "blocked", "record.format")


def s925():
    """AC4/AC5: log chain, log content and author."""
    ev = evidence()
    chunks, rc, rec = base_record()
    log = log_of(chunks)
    run = chunk_of(chunks[0])["run"]
    total = len(chunks)
    check(total >= 3, "setup: the base run has %d log chunks, expected at least 3" % total)

    def case(label, code, chunk_edit=None, log_bytes=None, post=None):
        w = World("s925-%d" % len(_seen), ev)
        _seen.append(label)
        w.set_jobs(["capacity", "success", "success"])
        posted, r = w.publish(log if log_bytes is None else log_bytes, rec, run=run, chunk_edit=chunk_edit)
        if post:
            post(w, posted, r)
        expect(verify(w), label, "blocked" if code != "local.valid" else "local-valid", code)

    _seen = []
    case("re-rendered chain, unmutated (control)", "local.valid")

    def edit_payload(i, s):
        if i == 1:
            s["data"] = s["data"].replace(b"lme857-suite-line-0", b"lme857-suite-line-9", 1)
            s["digest"] = sha256(log[CHUNK_BYTES:2 * CHUNK_BYTES])
        return s
    case("log bytes edited, chunk digest left stale", "log.chunk-digest", chunk_edit=edit_payload)

    def edit_payload2(i, s):
        if i == 1:
            s["data"] = s["data"].replace(b"lme857-suite-line-0", b"lme857-suite-line-9", 1)
        return s
    case("log bytes edited, chunk digest recomputed, log_sha256 stale", "log.digest", chunk_edit=edit_payload2)
    head_line = log.split(b"\n", 1)[0]
    case("log header names another head, consistently re-digested", "log.content",
         log_bytes=log.replace(head_line, head_line.replace(ev.H.encode(), ev.H2.encode()), 1))
    case("log carries a failing identity trailer, consistently re-digested", "log.content",
         log_bytes=log.replace(b"== exit 0: /bin/bash test/platform-identity.sh",
                               b"== exit 1: /bin/bash test/platform-identity.sh", 1))
    case("log carries a second Cases run summary, consistently re-digested", "log.content",
         log_bytes=log.replace(b"Cases run: 3\n", b"Cases run: 3\nCases run: 3\n", 1))
    case("log identity lines differ from the record, consistently re-digested", "log.content",
         log_bytes=log.replace(b"awk version 20200816", b"awk version 20240422", 1))

    def drop_middle(w, posted, r):
        w.comments().remove(posted[1])
    case("a chunk missing", "log.chunk-missing", post=drop_middle)

    def reorder(w, posted, r):
        posted[1]["body"], posted[2]["body"] = posted[2]["body"], posted[1]["body"]
    case("two chunks reordered", "log.chunk-order", post=reorder)

    def duplicate(w, posted, r):
        posted[2]["body"] = posted[1]["body"]
    case("a chunk duplicated in place of the next", "log.chunk-order", post=duplicate)

    def cycle(i, s):
        if i == 2:
            s["prev"] = "SELF"
        return s

    def fix_cycle(w, posted, r):
        posted[2]["body"] = posted[2]["body"].replace("Previous chunk: SELF", "Previous chunk: " + posted[2]["html_url"])
    case("a chunk linking to itself", "log.chunk-order", chunk_edit=cycle, post=fix_cycle)

    def other_run(i, s):
        if i == 1:
            s["run"] = "fedcba9876543210"
        return s
    case("a chunk from another run", "log.chunk-run", chunk_edit=other_run)

    def other_author(i, s):
        if i == 1:
            s["author"] = "someone-else"
        return s
    case("a chunk authored by another login", "log.chunk-author", chunk_edit=other_author)

    def last_chunk_author(i, s):
        if i == total - 1:
            s["author"] = "someone-else"
        return s
    # the chunk log_url names is by another login: the walk reads the whole list, so this is not log.url
    case("the last chunk, the one log_url names, authored by another login", "log.chunk-author",
         chunk_edit=last_chunk_author)

    def no_payload(w, posted, r):
        posted[1]["body"] = re.sub(r"~~~base64\n.*?~~~\n", "", posted[1]["body"], flags=re.S)
    case("a chunk without its base64 block", "log.chunk-format", post=no_payload)

    def drop_all(w, posted, r):
        for c in posted:
            w.comments().remove(c)
    case("the whole log missing", "log.url", post=drop_all)


def s926():
    """AC4/AC5: record selection, duplicates, stale and paged records."""
    ev = evidence("sel")
    first = ev.runs[0]
    second = ev.run()                       # same identity, same result: a re-run
    third = ev.run({"TEST_JOBS": "2"})      # same identity, different environment
    H, B, M = ev.live()
    chunks, rc = split_run(first["comments"])
    rec = record_of(rc)

    def world(name, comments):
        w = World("s926-" + name, ev)
        w.set_jobs(["capacity", "success", "success"])
        w.set_comments(comments)
        return w

    expect(verify(world("one", first["comments"])), "one valid record", "local-valid", "local.valid")
    r = verify(world("rerun", first["comments"] + second["comments"]))
    if expect(r, "a re-run duplicate (times and log differ)", "local-valid", "local.valid"):
        check(split_run(second["comments"])[1]["html_url"] in r.f["reason"],
              "re-run duplicate: the reason does not name the newest record")
    expect(verify(world("conflict", first["comments"] + third["comments"])),
           "a duplicate whose environment.TEST_JOBS differs", "blocked", "record.conflict")
    bad = with_record(rc, dict(rec, exit_codes=[0, 1]), recompute=False)
    c3chunks, c3rec = split_run(third["comments"])
    inv3 = with_record(c3rec, dict(record_of(c3rec), exit_codes=[0, 1]), recompute=False)
    expect(verify(world("dup-invalid", first["comments"] + c3chunks + [inv3])),
           "an invalid duplicate that would conflict does not count", "local-valid", "local.valid")
    w = world("newer-invalid", first["comments"])
    w.add(bad["body"])
    expect(verify(w), "an invalid record newer than a current valid one", "local-valid", "local.valid")
    w = world("older-invalid", [])
    w.add(bad["body"])
    w.comments().extend(copy.deepcopy(first["comments"]))
    expect(verify(w), "an invalid record older than a current valid one", "local-valid", "local.valid")
    expect(verify(world("only-invalid", chunks + [bad])), "only an invalid record", "blocked", "record.digest")
    # two failing records, both by the own login: the older fails record.result, the newer record.digest
    older_bad = with_record(rc, dict(rec, exit_codes=[0, 1]))
    w = world("newest-code", chunks)
    w.add(older_bad["body"])
    w.add(bad["body"])
    expect(verify(w), "two failing records: the newest one's code applies", "blocked", "record.digest")
    # marker comments by another login are not candidates (D858-6): beside an invalid own record the
    # own record's code applies, whichever is newer; beside a valid own record the result is local-valid
    foreign_copy = rc["body"]
    foreign_junk = RECORD_MARK + "\nnot mine, and not even a record\n"
    for kind, label, body in (("copy", "a foreign copy of a valid record", foreign_copy),
                              ("junk", "an unparseable foreign marker comment", foreign_junk)):
        for pos in ("newer", "older"):
            w = world("foreign-invalid-%s-%s" % (kind, pos), chunks if pos == "newer" else [])
            if pos == "older":
                w.add(body, author="someone-else")
                w.comments().extend(copy.deepcopy(chunks))
                w.add(bad["body"])
            else:
                w.add(bad["body"])
                w.add(body, author="someone-else")
            expect(verify(w), "%s, %s than an invalid own record" % (label, pos), "blocked", "record.digest")
    for pos in ("newer", "older"):
        w = world("foreign-valid-" + pos, first["comments"] if pos == "newer" else [])
        if pos == "older":
            w.add(foreign_copy, author="someone-else")
            w.comments().extend(copy.deepcopy(first["comments"]))
        else:
            w.add(foreign_copy, author="someone-else")
        expect(verify(w), "a foreign copy of the valid record, %s than the own valid record" % pos,
               "local-valid", "local.valid")
    w = world("chunks-only", chunks)
    r = verify(w)
    if expect(r, "log chunks without a record", "capacity-pending", "record.missing"):
        check("local-macos-evidence.sh run 7" in r.f["reason"],
              "record.missing reason does not name `local-macos-evidence.sh run 7`: %s" % r.f["reason"])
    expect(verify(world("none", [])), "no record at all", "capacity-pending", "record.missing")
    # pages: 105 other comments first
    w = world("page2-valid", [])
    w.fillers(105)
    w.comments().extend(copy.deepcopy(first["comments"]))
    expect(verify(w), "a valid record only on comment page 2", "local-valid", "local.valid")
    w = world("page2-invalid", [])
    w.fillers(105)
    w.comments().extend(copy.deepcopy(chunks + [bad]))
    expect(verify(w), "an invalid record only on comment page 2", "blocked", "record.digest")
    # stale identities: move the PR, then the old record is stale
    w = world("on-other-pr", first["comments"])
    w.set_pr(8, H, B, M)
    w.s["comments"]["8"] = copy.deepcopy(first["comments"])
    w.s["checks"]["8"] = w.s["checks"]["7"]
    w.pr = 8
    expect(verify(w, pr=8), "PR 7's record posted on PR 8", "blocked", "record.pr")
    ch = ev.commit(ev.git("rev-parse", H + "^{tree}"), [ev.git("rev-parse", H + "^")], "cherry-picked H")
    cm = ev.commit(ev.tree, [B, ch], "Merge cherry-pick into B")
    w = world("cherry", first["comments"])
    w.set_pr(7, ch, B, cm)
    w.set_jobs(["capacity", "success", "success"])
    expect_stale(verify(w), "the head replaced by a cherry-pick of H (same tree, new identity)")
    for label, head, base in (("a moved head", ev.H2, B), ("a moved base", H, ev.B2)):
        w = world("stale-" + label.split()[-1], first["comments"])
        w.set_pr(7, head, base, ev.commit(ev.tree, [base, head], "merge"))
        w.set_jobs(["capacity", "success", "success"])
        expect_stale(verify(w), "record for a stale identity: %s" % label)
    w = world("stale-merge", first["comments"])
    w.set_pr(7, H, B, ev.M2)
    expect_stale(verify(w), "record for a merge ref that moved (same parents, other tree)")
    # stale beside current: a later run for H2 makes the H record stale
    h2, b2, m2 = ev.move(head=ev.H2)
    fourth = ev.run()
    w = world("stale-beside-current", first["comments"] + fourth["comments"])
    w.set_pr(7, h2, b2, m2)
    w.set_jobs(["capacity", "success", "success"])
    expect(verify(w), "a stale record beside a current valid one (current newest)", "local-valid", "local.valid")
    w = world("current-beside-stale", fourth["comments"] + first["comments"])
    w.set_pr(7, h2, b2, m2)
    w.set_jobs(["capacity", "success", "success"])
    expect(verify(w), "a stale record beside a current valid one (stale newest)", "local-valid", "local.valid")
    # stale beside a failing record that is not stale: the failing code applies, in both comment orders (rule 3)
    c4chunks, c4rec = split_run(fourth["comments"])
    bad4 = with_record(c4rec, dict(record_of(c4rec), exit_codes=[0, 1]), recompute=False)
    for label, order in (("invalid newer", first["comments"] + c4chunks + [bad4]),
                         ("invalid older", c4chunks + [bad4] + first["comments"])):
        w = world("stale-invalid-" + label.split()[1], order)
        w.set_pr(7, h2, b2, m2)
        w.set_jobs(["capacity", "success", "success"])
        expect(verify(w), "a stale record beside an invalid current-identity record (%s)" % label,
               "blocked", "record.digest")
    # a record by another login is no candidate (D858-6): alone it is no record, beside a stale own
    # record the result is the stale-only one; both name `run`
    w = world("author-alone", c4chunks)
    w.add(c4rec["body"], author="someone-else")
    w.set_pr(7, h2, b2, m2)
    w.set_jobs(["capacity", "success", "success"])
    expect_missing(verify(w), "another login's record alone")
    w = world("author-beside-stale", first["comments"] + c4chunks)
    w.add(c4rec["body"], author="someone-else")
    w.set_pr(7, h2, b2, m2)
    w.set_jobs(["capacity", "success", "success"])
    expect_stale(verify(w), "another login's record beside a stale record")
    # tampered and stale: check 10 runs after 1-9, so the tamper code shows
    w = world("tampered-stale", chunks + [bad])
    w.set_pr(7, h2, b2, m2)
    w.set_jobs(["capacity", "success", "success"])
    expect(verify(w), "a record that is both tampered and stale", "blocked", "record.digest")
    # a third party's marker comment with deeply nested JSON must not hide a current valid record
    nested = RECORD_MARK + "\nnot mine\n\n~~~json\n" + "[" * 5000 + "]" * 5000 + "\n~~~\n"
    for label, order in (("newer", "after"), ("older", "before")):
        # the head moved to h2 above: the current valid record is fourth's, not first's
        w = world("nested-valid-" + label, [] if order == "before" else fourth["comments"])
        if order == "before":
            w.add(nested, author="outsider")
            w.comments().extend(copy.deepcopy(fourth["comments"]))
        else:
            w.add(nested, author="outsider")
        w.set_pr(7, h2, b2, m2)
        r = verify(w)
        check("Traceback" not in r.err and "RecursionError" not in r.out,
              "nested JSON (%s than the record): a traceback or RecursionError leaked: %s" % (label, tail(r.err + r.out)))
        expect(r, "a deeply nested marker comment by a third party, %s than a current valid record" % label,
               "local-valid", "local.valid")
    w = world("nested-only", [])
    w.add(nested, author="outsider")
    r = verify(w)
    check(r.f.get("code") != "lookup.unexpected" and "RecursionError" not in r.out,
          "nested JSON alone: the result is the catch-all %s: %s" % (r.f.get("code"), r.f.get("reason", "")[:200]))
    expect_missing(r, "a deeply nested marker comment alone, by a third party")


def shipped_switch_problem(path):
    """The shipped switch file's form (#859 AC7, A88 addendum): exactly one of the two valid byte forms.
    Returns None, or the failure text. It never says which form the file holds: that state is the maintainer's."""
    if not os.path.isfile(path):
        return "the switch file local-macos-fallback is absent at the repository root"
    with open(path, "rb") as f:
        data = f.read()
    if data not in (OFF.encode(), ON.encode()):
        return ("the shipped switch is neither 'local-macos-fallback=off\\n' nor 'local-macos-fallback=on\\n': %r"
                % data[:80])
    return None


def s927():
    """AC13: one versioned repository switch, read from the default branch; base rules. AC7 (#859): form, not state."""
    problem = shipped_switch_problem(os.path.join(ROOT, "local-macos-fallback"))
    check(problem is None, problem or "")
    # deletion controls: the same check on sandbox copies; both valid forms pass, a malformed form and an absent file fail
    ctl = os.path.join(SANDBOX, "s927-form")
    os.makedirs(ctl, exist_ok=True)
    for label, data, ok in (("off", OFF.encode(), True), ("on", ON.encode(), True),
                            ("upper case", b"local-macos-fallback=ON\n", False),
                            ("without LF", b"local-macos-fallback=on", False),
                            ("CRLF", b"local-macos-fallback=off\r\n", False),
                            ("empty", b"", False)):
        cp = os.path.join(ctl, label.replace(" ", "-"))
        with open(cp, "wb") as f:
            f.write(data)
        check((shipped_switch_problem(cp) is None) == ok,
              "S927 form control (%s): the shipped-bytes check %s it" % (label, "rejected" if ok else "accepted"))
    check(shipped_switch_problem(os.path.join(ctl, "absent")) is not None,
          "S927 form control (absent): the shipped-bytes check accepted a missing file")
    cases = [
        ("switch on", {"main": ON}, ["capacity", "success", "success"], "local-valid", "local.valid", None),
        ("switch off", {"main": OFF}, ["capacity", "success", "success"], "blocked", "switch.off", "stop"),
        ("switch off while a coverable job is still queued", {"main": OFF}, ["success", "queued:25", "success"],
         "blocked", "switch.off", "continue"),
        ("switch file absent", {}, ["capacity", "success", "success"], "blocked", "switch.absent", "stop"),
        ("switch file absent while a coverable job is still queued", {}, ["queued:25", "success", "success"],
         "blocked", "switch.absent", "continue"),
        ("switch with CRLF", {"main": "local-macos-fallback=on\r\n"}, None, "blocked", "switch.malformed", "stop"),
        ("switch with a BOM", {"main": "﻿local-macos-fallback=on\n"}, None, "blocked", "switch.malformed", "stop"),
        ("switch without the final newline", {"main": "local-macos-fallback=on"}, None, "blocked",
         "switch.malformed", "stop"),
        ("switch with a trailing space", {"main": "local-macos-fallback=on \n"}, None, "blocked",
         "switch.malformed", "stop"),
        ("switch with an extra line", {"main": ON + "# comment\n"}, None, "blocked", "switch.malformed", "stop"),
        ("switch in upper case", {"main": "local-macos-fallback=ON\n"}, None, "blocked", "switch.malformed", "stop"),
        ("switch on only in the PR's head", {"main": OFF, "feature/work": ON, evidence().H: ON}, None,
         "blocked", "switch.off", "stop"),
        ("switch on only on the release branch", {"main": OFF, "release/853-pipeline-friction-2": ON}, None,
         "blocked", "switch.off", "stop"),
    ]
    for i, (label, switch, kinds, verdict, code, waiter) in enumerate(cases):
        w = valid_world("s927-%d" % i, kinds or ["capacity", "success", "success"])
        w.s["switch"] = switch
        r = verify(w)
        expect(r, label, verdict, code, waiter=waiter)
        reads = [c for c in r.calls if c.get("kind") == "switch"]
        check(reads and all(c.get("ref") in (None, "main") for c in reads),
              "%s: the switch was not read from the default branch main (reads: %s)"
              % (label, [c.get("ref") for c in reads]))
    w = valid_world("s927-unread")
    w.s["fail"] = {"switch": {"stderr": "HTTP 500: Internal Server Error", "exit": 1}}
    expect(verify(w), "switch unreadable (HTTP 500)", "blocked", "switch.unreadable")
    w = valid_world("s927-green")
    w.s["switch"] = {}
    w.set_jobs(["success"] * 3)
    r = verify(w)
    expect(r, "hosted green with the switch absent", "hosted-green", "hosted.green")
    check("switch" not in r.kinds(), "hosted green read the switch")
    w = valid_world("s927-classic")
    w.s["branches"]["main"] = {"name": "main", "protected": True, "protection": {
        "enabled": True, "required_status_checks": {"enforcement_level": "everyone",
                                                    "contexts": ["check", "macos (1)"],
                                                    "checks": [{"context": "check"}, {"context": "macos (1)"}]}}}
    expect(verify(w), "base protection requires macos (1)", "blocked", "base.requires-macos")
    w = valid_world("s927-ruleset")
    w.s["rules"]["main"] = [{"type": "required_status_checks", "ruleset_id": 1, "parameters": {
        "strict_required_status_checks_policy": False,
        "required_status_checks": [{"context": "check"}, {"context": "CI macOS / macos (1)"}]}}]
    expect(verify(w), "a ruleset requires CI macOS / macos (1)", "blocked", "base.requires-macos")
    w = valid_world("s927-ruleset-other")
    w.s["rules"]["main"] = [{"type": "required_status_checks", "ruleset_id": 1, "parameters": {
        "required_status_checks": [{"context": "check"}]}}]
    expect(verify(w), "a ruleset that requires only check", "local-valid", "local.valid")


def s931():
    """AC10: all four stages."""
    ev = evidence()
    w = valid_world("s931-wi")
    w.pull()["base"]["ref"] = "release/853-pipeline-friction-2"
    r = verify(w)
    expect(r, "work-item PR into a release branch, own record", "local-valid", "local.valid")
    refs = [(c.get("kind"), c.get("ref")) for c in r.calls if c.get("kind") in ("branches", "rules", "switch")]
    check(("branches", "release/853-pipeline-friction-2") in refs and ("rules", "release/853-pipeline-friction-2") in refs,
          "work-item PR: base rules were not read for the PR's base release/853-pipeline-friction-2: %s" % refs)
    check(all(ref in (None, "main") for k, ref in refs if k == "switch"),
          "work-item PR: the switch was read from %s, not the default branch" % refs)
    rel = evidence("release9", pr=9)
    w = World("s931-rel-own", rel, pr=9)
    w.set_comments(rel.runs[0]["comments"], pr=9)
    w.set_jobs(["capacity", "capacity", "success"], pr=9)
    expect(verify(w, pr=9), "release PR 9 into main with its own record", "local-valid", "local.valid")
    w = World("s931-rel-wi", rel, pr=9)
    w.set_comments(ev.runs[0]["comments"], pr=9)
    w.set_jobs(["capacity", "capacity", "success"], pr=9)
    expect(verify(w, pr=9), "release PR 9 carrying only work-item PR 7's record", "blocked", "record.pr")
    w = valid_world("s931-wi-moved")
    w.pull()["base"]["ref"] = "release/853-pipeline-friction-2"
    b2m = ev.commit(ev.tree, [ev.B2, ev.live()[0]], "merge into the moved release base")
    w.set_pr(7, ev.live()[0], ev.B2, b2m, base_ref="release/853-pipeline-friction-2")
    w.set_jobs(["capacity", "success", "success"])
    expect_stale(verify(w), "work-item PR whose release base moved after its record")
    w = valid_world("s931-direct", ["queued:22", "success", "success"])
    expect(verify(w), "direct-to-main PR, shard 0 queued 22 min, own record", "local-valid", "local.valid")
    for label, linux, code, verdict in (("Linux check pending", "pending", "checks.pending", "capacity-pending"),
                                        ("Linux check failed", "fail", "checks.red", "blocked")):
        w = valid_world("s931-" + linux)
        w.set_jobs(["capacity", "success", "success"], linux=linux)
        expect(verify(w), "direct-to-main PR, %s, valid record" % label, verdict, code)


# --- callers: hook, preflight, waiter -----------------------------------------

class Project(object):
    def __init__(self, name, origin):
        self.dir = os.path.join(SANDBOX, name)
        sh(["git", "init", "-q", "-b", "main", self.dir])
        sh(["git", "-C", self.dir, "commit", "-q", "--allow-empty", "-m", "start"])
        sh(["git", "-C", self.dir, "checkout", "-q", "-b", "feature/work"])
        sh(["git", "-C", self.dir, "remote", "add", "origin", origin])


def hook_input(project, cmd):
    return json.dumps({"hook_event_name": "PreToolUse", "tool_name": "Bash", "cwd": project.dir,
                       "tool_input": {"command": cmd}})


def run_caller(w, argv, cwd, data=None, extra=None, timeout=240, save=True):
    """Run a caller; one that outlives `timeout` is killed with its group and reported (exit 124)."""
    if save:
        w.save()
    else:
        open(w.calls_path, "w").close()
    t0 = time.time()
    p = subprocess.Popen(argv, cwd=cwd, env=w.env(extra), stdin=subprocess.PIPE if data else subprocess.DEVNULL,
                         stdout=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=True)
    try:
        out, err = p.communicate(data.encode() if data else None, timeout=timeout)
        rc = p.returncode
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        out, err = p.communicate()
        rc = 124
        fail("%s did not finish within %d s" % (os.path.basename(argv[0]), timeout))
    return Result(rc, out.decode("utf-8", "replace"), err.decode("utf-8", "replace"), w.calls(), time.time() - t0)


def hook(w, project, tree=ROOT, cmd="gh pr merge 7", extra=None):
    return run_caller(w, [os.path.join(tree, "hooks", "git-guardrails")], project.dir,
                      data=hook_input(project, cmd), extra=extra)


def preflight(w, project, tree=ROOT, pr=7, extra=None):
    return run_caller(w, [os.path.join(tree, "merge-preflight.sh"), str(pr)], project.dir, extra=extra)


def waiter(w, project, tree=ROOT, pr=7, initial="0", poll="0", timeout=60):
    return run_caller(w, [os.path.join(tree, "wait-for-ci.sh"), str(pr)], project.dir,
                      extra={"WAIT_FOR_CI_INITIAL_WAIT": initial, "WAIT_FOR_CI_POLL_INTERVAL": poll},
                      timeout=timeout)


def mirror(name, prechange=False, module="real"):
    """A copy of the guard layout: hooks/, the three callers, lib and skills linked."""
    d = os.path.join(SANDBOX, name)
    os.makedirs(os.path.join(d, "hooks"))
    for f in os.listdir(os.path.join(ROOT, "hooks")):
        src = os.path.join(ROOT, "hooks", f)
        if os.path.isfile(src):
            shutil.copy2(src, os.path.join(d, "hooks", f))
    for f in ("lib", "skills"):
        os.symlink(os.path.join(ROOT, f), os.path.join(d, f))
    shutil.copy2(os.path.join(ROOT, "merge-preflight.sh"), os.path.join(d, "merge-preflight.sh"))
    shutil.copy2(os.path.join(ROOT, "wait-for-ci.sh"), os.path.join(d, "wait-for-ci.sh"))
    if module == "real":
        shutil.copy2(MODULE, os.path.join(d, "local-macos-evidence.sh"))
    elif module is not None:
        write(os.path.join(d, "local-macos-evidence.sh"), module, 0o755)
    if prechange:
        install_prechange(d)
    return d


def install_prechange(d):
    for name, dest in (("git-guardrails", "hooks/git-guardrails"), ("merge-preflight", "merge-preflight.sh"),
                       ("wait-for-ci", "wait-for-ci.sh")):
        shutil.copy2(os.path.join(PRECHANGE, name), os.path.join(d, dest))
        os.chmod(os.path.join(d, dest), 0o755)


def install_current(d):
    shutil.copy2(os.path.join(ROOT, "hooks", "git-guardrails"), os.path.join(d, "hooks", "git-guardrails"))
    shutil.copy2(os.path.join(ROOT, "merge-preflight.sh"), os.path.join(d, "merge-preflight.sh"))
    shutil.copy2(os.path.join(ROOT, "wait-for-ci.sh"), os.path.join(d, "wait-for-ci.sh"))


def stub_module(lines, rc):
    return "#!/bin/sh\n[ \"$1\" = verify ] || exit 2\nprintf '%s' " + q("".join(l + "\n" for l in lines)) + "\nexit %d\n" % rc


GOOD_HOSTED = (["verdict=hosted-green", "code=hosted.green", "waiter=stop", "reason=all checks green"], 0)
GOOD_LOCAL = (["verdict=local-valid", "code=local.valid", "waiter=stop",
               "reason=covered by https://github.com/%s/pull/7#issuecomment-1" % REPO], 3)
UNACCEPTED = [
    ("verdict and exit code disagree", ["verdict=hosted-green", "code=hosted.green", "waiter=stop", "reason=x"], 3),
    ("five lines", ["verdict=hosted-green", "code=hosted.green", "waiter=stop", "reason=x", "extra=1"], 0),
    ("three lines", ["verdict=hosted-green", "code=hosted.green", "waiter=stop"], 0),
    ("a malformed code", ["verdict=hosted-green", "code=Hosted Green", "waiter=stop", "reason=x"], 0),
    ("an unknown verdict", ["verdict=green-enough", "code=hosted.green", "waiter=stop", "reason=x"], 0),
    ("exit 1", ["verdict=hosted-green", "code=hosted.green", "waiter=stop", "reason=x"], 1),
    ("exit 2 without output", [], 2),
    ("lines out of order", ["code=hosted.green", "verdict=hosted-green", "waiter=stop", "reason=x"], 0),
]


def s928():
    """AC6/AC7: hook and preflight agree in an SDG fixture; no escape hatch."""
    ev = evidence()
    proj = Project("s928-proj", SDG_ORIGIN)
    chunks, rc, rec = base_record()
    bad = with_record(rc, dict(rec, exit_codes=[0, 1]), recompute=False)
    decoy = {"name": "macos (0)", "state": "CANCELLED", "bucket": "cancel",
             "link": "https://github.com/%s/actions/runs/999/job/998" % REPO}
    cases = [
        ("hosted green", dict(kinds=["success"] * 3), None, "hosted-green", "hosted.green"),
        ("capacity cancel with a valid record", dict(kinds=["capacity", "success", "success"]), None,
         "local-valid", "local.valid"),
        ("queued 19 min", dict(kinds=["queued:19", "success", "success"]), None, "capacity-pending", "jobs.queued"),
        ("started failure with a valid record", dict(kinds=["failed", "capacity", "success"]), None,
         "blocked", "jobs.started-failed"),
        ("Linux check red beside a covered job", dict(kinds=["capacity", "success", "success"], linux="fail"), None,
         "blocked", "checks.red"),
        ("Linux check pending beside a covered job", dict(kinds=["capacity", "success", "success"], linux="pending"),
         None, "capacity-pending", "checks.pending"),
        ("a cancelled check named macos (0) from another workflow", dict(kinds=["success"] * 3,
                                                                         extra_checks=[decoy]), None,
         "blocked", "checks.red"),
        ("an invalid record", dict(kinds=["capacity", "success", "success"]), chunks + [bad], "blocked",
         "record.digest"),
        ("no record", dict(kinds=["capacity", "success", "success"]), [], "capacity-pending", "record.missing"),
        ("the CI lookup unavailable", dict(kinds=["capacity", "success", "success"]), "fail-checks", "blocked",
         "lookup.checks"),
    ]
    for i, (label, kw, comments, verdict, code) in enumerate(cases):
        w = valid_world("s928-%d" % i)
        w.set_jobs(**kw)
        if comments == "fail-checks":
            w.s["fail"] = {"checks": {"stderr": "error connecting to api.github.com", "exit": 1}}
        elif comments is not None:
            w.set_comments(comments)
        direct = verify(w)
        expect(direct, "%s (verify)" % label, verdict, code)
        h = hook(w, proj)
        p = preflight(w, proj)
        green = verdict in ("hosted-green", "local-valid")
        check(h.rc == (0 if green else 2), "%s: the hook exited %s, expected %s; stderr: %s"
              % (label, h.rc, 0 if green else 2, tail(h.err)))
        check((p.rc, p.out, p.err) == (h.rc, h.out, h.err),
              "%s: merge-preflight.sh and the hook differ (exit %s vs %s; stderr %s vs %s)"
              % (label, p.rc, h.rc, tail(p.err), tail(h.err)))
        if not green:
            check(code in h.err and verdict in h.err, "%s: the hook's block names neither verdict %s nor code %s: %s"
                  % (label, verdict, code, tail(h.err)))
        if verdict == "local-valid":
            url = split_run(ev.runs[0]["comments"])[1]["html_url"]
            lines = [l for l in h.err.split("\n") if "local.valid" in l]
            check(len(lines) == 1 and url in lines[0],
                  "%s: the hook did not print one line with local.valid and the record URL: %s" % (label, tail(h.err)))
        check(not [c for c in h.calls if c["argv"][:2] == ["pr", "checks"] and "bucket,name" in c["argv"]],
              "%s: in SDG the hook still ran today's own `gh pr checks --json bucket,name` beside verify" % label)
    # callers accept only well-formed results
    stubs = UNACCEPTED + [("well-formed hosted green", GOOD_HOSTED[0], GOOD_HOSTED[1]),
                          ("well-formed local-valid", GOOD_LOCAL[0], GOOD_LOCAL[1])]
    for si, (label, lines, rc) in enumerate(stubs):
        d = mirror("s928-stub-%d" % si, module=stub_module(lines, rc))
        w = valid_world("s928-w-%d" % si)
        h = hook(w, proj, tree=d)
        want = 0 if label.startswith("well-formed") else 2
        check(h.rc == want, "verifier output with %s: the hook exited %s, expected %s; stderr: %s"
              % (label, h.rc, want, tail(h.err)))
    d = mirror("s928-nomodule", module=None)
    w = valid_world("s928-w-nomodule")
    h = hook(w, proj, tree=d)
    check(h.rc == 2 and "guard.verifier-missing" in h.err,
          "no verifier next to the hook: exit %s, expected 2 with guard.verifier-missing: %s" % (h.rc, tail(h.err)))
    w = valid_world("s928-w-nopr")
    w.s["prs"]["7"]["head"]["ref"] = "another-branch"
    h = hook(w, proj, cmd="gh pr merge --merge")  # #1052 (A113 D17): a plain --merge keeps A88's refusal
    check(h.rc == 2 and "guard.pr-number" in h.err,
          "the PR number cannot be resolved: exit %s, expected 2 with guard.pr-number: %s" % (h.rc, tail(h.err)))
    # a URL target names another repository's PR: its CI is judged there (or the merge is refused), never on
    # SDG's PR with the same number
    url = "https://github.com/Example-Owner/other-repo/pull/7"
    foreign_red = [{"name": "check", "state": "FAILURE", "bucket": "fail",
                    "link": "https://github.com/Example-Owner/other-repo/actions/runs/1/job/2"}]
    foreign_green = [dict(foreign_red[0], state="SUCCESS", bucket="pass")]
    for label, sdg_linux, foreign in (("red there, SDG's PR 7 hosted green", "pass", foreign_red),
                                      ("green there, SDG's PR 7 has a red check", "fail", foreign_green)):
        w = valid_world("s928-url-" + sdg_linux, ["success"] * 3)
        w.set_jobs(["success"] * 3, linux=sdg_linux)
        w.s["prs"][url] = copy.deepcopy(w.pull())
        w.s["checks"][url] = foreign
        h = hook(w, proj, cmd="gh pr merge " + url)
        if sdg_linux == "pass":
            check(h.rc == 2, "URL of another repository, %s: the hook exited %s, expected 2 (that PR's red check, or "
                  "a refusal); stderr: %s" % (label, h.rc, tail(h.err)))
        else:
            check(h.rc == 0 or "checks.red" not in h.err,
                  "URL of another repository, %s: SDG's own red check blocked it (%s): %s"
                  % (label, h.rc, tail(h.err)))
    s928_repository_binding(proj, url, foreign_red, foreign_green)
    # every other gate is unchanged
    w = valid_world("s928-behind")
    w.s["behind_by"] = 3
    h = hook(w, proj)
    check(h.rc == 2 and "behind its base" in h.err, "a behind PR with a valid record was not blocked by the "
          "up-to-date check: exit %s, %s" % (h.rc, tail(h.err)))
    w = valid_world("s928-nomarker")
    w.s["marker"] = False
    h = hook(w, proj)
    check(h.rc == 2 and "review marker" in h.err, "a PR without a review marker but with a valid record was not "
          "blocked by the marker check: exit %s, %s" % (h.rc, tail(h.err)))
    with open(os.path.join(ROOT, ".github", "workflows", "macos.yml"), encoding="utf-8") as f:
        wf = f.read()
    # #885: only the timing upload step may set continue-on-error. The planted lines prove the check sees the job, the
    # identity step and the suite step.
    check(not s928_tolerated(wf), "macos.yml sets continue-on-error outside the timing upload step: %s"
          % s928_tolerated(wf))
    for label, anchor in (("the job", "    runs-on: macos-latest\n"),
                          ("the identity step", "        run: /bin/bash test/platform-identity.sh\n"),
                          ("the suite step", "        run: /bin/bash test/run.sh\n")):
        indent = " " * (4 if label == "the job" else 8)
        planted = wf.replace(anchor, anchor + indent + "continue-on-error: true\n", 1)
        check(planted != wf and s928_tolerated(planted), "a continue-on-error on %s goes unseen" % label)
    check(re.search(r"(?m)^name: CI macOS$", wf) and re.search(r"shard: \[0, 1, 2\]", wf),
          "macos.yml no longer runs the visible CI macOS matrix of three shards")


def logged_stub(name, lines, rc):
    """A guard layout whose verifier stub records each invocation's argv in a log, then prints `lines`."""
    log = os.path.join(SANDBOX, name + ".verify-log")
    module = ("#!/bin/sh\nprintf '%%s\\n' \"$*\" >> %s\n" % q(log)) + stub_module(lines, rc).split("\n", 1)[1]
    return mirror(name, module=module), log


def stub_calls(log):
    if not os.path.exists(log):
        return []
    with open(log) as f:
        out = [l.rstrip("\n") for l in f]
    os.unlink(log)
    return out


STUB_BLOCKED = (["verdict=blocked", "code=record.digest", "waiter=stop", "reason=stub verdict for SDG PR 7"], 5)


def s928_tolerated(wf):
    """The non-comment lines of macos.yml that name continue-on-error anywhere but as a key inside a step that
    uses actions/upload-artifact (#885: the timing upload may fail, the job, identity and suite steps may not)."""
    lines = [l for l in wf.split("\n") if not l.lstrip().startswith("#")]
    found, step = [], []
    steps = []
    for line in lines:
        if re.match(r"^      - ", line):
            step = []
            steps.append(step)
        elif line.strip() and len(line) - len(line.lstrip()) < 8:
            step = None
        if step is not None and steps:
            step.append(line)
        if "continue-on-error" in line:
            found.append((line, step if steps else None))
    return [line.strip() for line, owner in found
            if not owner or not any(re.match(r"^      (- |  )uses: actions/upload-artifact@", l) for l in owner)]


def s928_repository_binding(proj, url, foreign_red, foreign_green):
    """A88 addendum (OR20): in SDG, the repository a merge acts on decides whether verify runs (URL target in
    any http(s) spelling, then GH_REPO in any gh form, then origin); an unidentifiable one is refused."""
    green_tree, green_log = logged_stub("s928-bind-green", GOOD_HOSTED[0], GOOD_HOSTED[1])
    blocked_tree, blocked_log = logged_stub("s928-bind-blocked", STUB_BLOCKED[0], STUB_BLOCKED[1])
    path = url.split("://", 1)[1]
    sdg_path = "github.com/TiesL/spec-driven-guardrails/pull/7"

    def world(label, targets, foreign=None, sdg_linux="pass"):
        w = valid_world("s928-bind-" + label, ["success"] * 3)
        w.set_jobs(["success"] * 3, linux=sdg_linux)
        for t in targets:
            w.s["prs"][t] = copy.deepcopy(w.pull())
            if foreign is not None:
                w.s["checks"][t] = foreign
        return w

    # a URL of another repository, in every http(s) spelling: judged there, never by verify on SDG's PR 7
    for i, scheme in enumerate(("https://", "http://", "HTTPS://", "Http://")):
        target = scheme + path
        w = world("red-%d" % i, [target], foreign_red)
        h = hook(w, proj, tree=green_tree, cmd="gh pr merge " + target)
        ran = stub_calls(green_log)
        check(h.rc == 2 and not ran and [c for c in h.calls if c["argv"][:3] == ["pr", "checks", target]],
              "URL target %s (red there, SDG's PR 7 hosted green): exit %s, verify calls %s; expected exit 2 from "
              "that PR's own red check and no verify run; stderr: %s" % (target, h.rc, ran, tail(h.err)))
        w = world("green-%d" % i, [target], foreign_green, sdg_linux="fail")
        h = hook(w, proj, tree=blocked_tree, cmd="gh pr merge " + target)
        ran = stub_calls(blocked_log)
        check(h.rc == 0 and not ran,
              "URL target %s (green there, SDG's PR 7 blocked): exit %s, verify calls %s; expected exit 0 and no "
              "verify run; stderr: %s" % (target, h.rc, ran, tail(h.err)))
    # SDG's own PR as a URL, upper-case scheme or a URL tail: verify 7 runs, and its blocked verdict blocks
    for i, target in enumerate(("HTTPS://" + sdg_path, "Http://" + sdg_path + "/files")):
        w = world("own-%d" % i, [target], foreign_green)
        h = hook(w, proj, tree=blocked_tree, cmd="gh pr merge " + target)
        ran = stub_calls(blocked_log)
        check(h.rc == 2 and ran == ["verify 7"] and "record.digest" in h.err,
              "SDG's own PR as %s: exit %s, verify calls %s; expected `verify 7` and its blocked record.digest to "
              "block; stderr: %s" % (target, h.rc, ran, tail(h.err)))
    # a /pull/ target in any other shape cannot be identified: guard.pr-number, no verify run. A plain --merge,
    # because since decision 104 any other form (a squash, a rebase or no method) stops earlier with
    # release.base-unknown for a PR that cannot be resolved (A113 D24)
    for i, target in enumerate((path, "ftp://" + path, "ftp://" + sdg_path, "https://github.com/pull/7")):
        w = world("shape-%d" % i, [target], foreign_green)
        h = hook(w, proj, tree=green_tree, cmd="gh pr merge --merge " + target)
        ran = stub_calls(green_log)
        check(h.rc == 2 and "guard.pr-number" in h.err and not ran,
              "unidentifiable /pull/ target %s: exit %s, verify calls %s; expected exit 2 with guard.pr-number and "
              "no verify run; stderr: %s" % (target, h.rc, ran, tail(h.err)))
    # an inherited GH_REPO naming SDG in every gh form: verify 7 runs, and its blocked verdict blocks
    for i, (repo, host) in enumerate((("TiesL/spec-driven-guardrails", None),
                                      ("tiesl/spec-driven-guardrails", None),
                                      ("TiesL/spec-driven-guardrails", "github.com"),
                                      ("github.com/TiesL/spec-driven-guardrails", None),
                                      ("https://github.com/TiesL/spec-driven-guardrails", None))):
        extra = {"GH_REPO": repo}
        if host:
            extra["GH_HOST"] = host
        w = world("ghrepo-%d" % i, [])
        h = run_caller(w, [os.path.join(blocked_tree, "hooks", "git-guardrails")], proj.dir,
                       data=hook_input(proj, "gh pr merge 7"), extra=extra)
        ran = stub_calls(blocked_log)
        check(h.rc == 2 and ran == ["verify 7"] and "record.digest" in h.err,
              "inherited %s: exit %s, verify calls %s; expected `verify 7` and its blocked record.digest to block; "
              "stderr: %s" % (" ".join("%s=%s" % kv for kv in sorted(extra.items())), h.rc, ran, tail(h.err)))
    # an inherited GH_REPO naming another repository: today's code, no verify run
    w = world("ghrepo-other", [])
    h = run_caller(w, [os.path.join(blocked_tree, "hooks", "git-guardrails")], proj.dir,
                   data=hook_input(proj, "gh pr merge 7"), extra={"GH_REPO": "Example-Owner/other-repo"})
    ran = stub_calls(blocked_log)
    check(not ran, "inherited GH_REPO=Example-Owner/other-repo: verify ran (%s); expected today's code" % ran)
    # an inherited GH_REPO that cannot be identified: guard.pr-number, no verify run
    for i, repo in enumerate(("TiesL", "ftp://github.com/TiesL/spec-driven-guardrails",
                              "github.com/TiesL/spec-driven-guardrails/extra")):
        w = world("ghrepo-bad-%d" % i, [])
        h = run_caller(w, [os.path.join(green_tree, "hooks", "git-guardrails")], proj.dir,
                       data=hook_input(proj, "gh pr merge 7"), extra={"GH_REPO": repo})
        ran = stub_calls(green_log)
        check(h.rc == 2 and "guard.pr-number" in h.err and not ran,
              "inherited GH_REPO=%s cannot be identified: exit %s, verify calls %s; expected exit 2 with "
              "guard.pr-number and no verify run; stderr: %s" % (repo, h.rc, ran, tail(h.err)))
    s928_url_target_binds_sdg(proj, world, sdg_path)


def s928_url_target_binds_sdg(proj, world, sdg_path):
    """#884 AC19: an SDG URL target with an inherited foreign GH_REPO (and GH_HOST): `verify` judges SDG, the
    repository the merge acts on. Either hook form of AC19 passes: GH_REPO unset or naming SDG, GH_HOST unset
    or github.com."""
    log = os.path.join(SANDBOX, "s928-bind-env.verify-log")
    module = ("#!/bin/sh\nprintf '%%s|%%s|%%s\\n' \"$*\" \"${GH_REPO-<unset>}\" \"${GH_HOST-<unset>}\" >> %s\n"
              % q(log)) + stub_module(STUB_BLOCKED[0], STUB_BLOCKED[1]).split("\n", 1)[1]
    tree = mirror("s928-bind-env", module=module)
    target = "https://" + sdg_path

    def names_sdg(value):
        v = value.lower().rstrip("/")
        for prefix in ("https://", "http://"):
            if v.startswith(prefix):
                v = v[len(prefix):]
        if v.endswith(".git"):
            v = v[:-4]
        return v in ("tiesl/spec-driven-guardrails", "github.com/tiesl/spec-driven-guardrails")

    for i, extra in enumerate(({"GH_REPO": "Example-Owner/other-repo"},
                               {"GH_REPO": "Example-Owner/other-repo", "GH_HOST": "example.invalid"})):
        w = world("ghrepo-url-%d" % i, [target])
        h = run_caller(w, [os.path.join(tree, "hooks", "git-guardrails")], proj.dir,
                       data=hook_input(proj, "gh pr merge " + target), extra=extra)
        ran = stub_calls(log)
        inherited = " ".join("%s=%s" % kv for kv in sorted(extra.items()))
        if not check(h.rc == 2 and "record.digest" in h.err and len(ran) == 1 and ran[0].split("|")[0] == "verify 7",
                     "AC19 SDG URL target with inherited %s: exit %s, verify calls %s; expected `verify 7` and its "
                     "blocked record.digest to block; stderr: %s" % (inherited, h.rc, ran, tail(h.err))):
            continue
        _, repo, host = ran[0].split("|")
        check(repo == "<unset>" or names_sdg(repo),
              "AC19 SDG URL target with inherited %s: verify ran with GH_REPO=%s, not unset or SDG" % (inherited, repo))
        check(host in ("<unset>", "github.com"),
              "AC19 SDG URL target with inherited %s: verify ran with GH_HOST=%s" % (inherited, host))
    # the real verifier: no verify read under the inherited foreign GH_REPO, and SDG's own verdict decides
    w = valid_world("s928-bind-url-real")
    w.s["prs"][target] = copy.deepcopy(w.pull())
    h = run_caller(w, [os.path.join(ROOT, "hooks", "git-guardrails")], proj.dir,
                   data=hook_input(proj, "gh pr merge " + target), extra={"GH_REPO": "Example-Owner/other-repo"})
    foreign = [c for c in h.calls if c.get("kind") in VERIFY_KINDS
               and (c.get("env") or {}).get("GH_REPO") == "Example-Owner/other-repo"]
    check(not foreign, "AC19 SDG URL target with inherited GH_REPO=Example-Owner/other-repo: verify read %s under "
          "the foreign GH_REPO" % sorted(set(c.get("kind") for c in foreign)))
    check(h.rc == 0 and "local.valid" in h.err, "AC19 SDG URL target, SDG PR 7 covered by a valid record: exit %s, "
          "expected 0 with local.valid; stderr: %s" % (h.rc, tail(h.err)))




def s929():
    """AC8: recheck at merge time."""
    ev = evidence()
    proj = Project("s929-proj", SDG_ORIGIN)
    H, B, M = ev.live()
    h2m = ev.commit(ev.tree, [B, ev.H2], "merge H2")
    b2m = ev.commit(ev.tree, [ev.B2, H], "merge into B2")
    variants = [
        ("the head moved", {"prs": {"7": dict_pr(H=ev.H2, B=B, M=h2m)}}, "record.stale"),
        ("the base moved", {"prs": {"7": dict_pr(H=H, B=ev.B2, M=b2m)}}, "record.stale"),
        ("the merge ref moved", {"prs": {"7": dict_pr(H=H, B=B, M=ev.M2)}}, "record.stale"),
    ]
    for i, (label, change, code) in enumerate(variants):
        w = valid_world("s929-%d" % i)
        head = change["prs"]["7"]["head"]["sha"]
        change["runs"] = [dict(run, head_sha=head) for run in w.s["runs"]]
        w.s["phases"] = [{"counter": "verify", "from": 2, "set": change}]
        h1 = hook(w, proj)
        check(h1.rc == 0 and "local.valid" in h1.err, "%s: the first merge attempt with a valid record did not pass: "
              "exit %s, %s" % (label, h1.rc, tail(h1.err)))
        h2 = hook_again(w, proj)
        check(h2.rc == 2 and code in h2.err, "%s: the next merge attempt was not blocked with %s: exit %s, %s"
              % (label, code, h2.rc, tail(h2.err)))
        check("capacity-pending" in h2.err and "local-macos-evidence.sh run 7" in h2.err,
              "%s: the block does not name capacity-pending and the `local-macos-evidence.sh run 7` step: %s"
              % (label, tail(h2.err)))
    w = valid_world("s929-job")
    w2 = valid_world("s929-job-later", ["failed", "success", "success"])
    w3 = valid_world("s929-job-green", ["success", "success", "success"])
    w.s["phases"] = [{"counter": "verify", "from": 2, "set": {"jobs": w2.s["jobs"], "checks": w2.s["checks"],
                                                              "annotations": w2.s["annotations"]}},
                     {"counter": "verify", "from": 3, "set": {"jobs": w3.s["jobs"], "checks": w3.s["checks"],
                                                              "annotations": {}}}]
    h1 = hook(w, proj)
    h2 = hook_again(w, proj)
    h3 = hook_again(w, proj)
    check(h1.rc == 0, "later job: the first attempt with a valid record did not pass: %s" % tail(h1.err))
    check(h2.rc == 2 and "jobs.started-failed" in h2.err,
          "a macOS job that later started and failed did not remove the cover: exit %s, %s" % (h2.rc, tail(h2.err)))
    check(h3.rc == 0 and "local.valid" not in h3.err,
          "after that job succeeded the merge did not pass as hosted green: exit %s, %s" % (h3.rc, tail(h3.err)))


def dict_pr(H, B, M, pr=7):
    return {"number": pr, "state": "open", "title": "Fixture PR %d" % pr, "body": "",
            "html_url": "https://github.com/%s/pull/%d" % (REPO, pr),
            "user": {"login": LOGIN, "type": "User"},
            "head": {"sha": H, "ref": "feature/work", "repo": {"full_name": REPO}},
            "base": {"sha": B, "ref": "main", "repo": {"full_name": REPO}},
            "merge_commit_sha": M, "mergeable": True}


def hook_again(w, proj, cmd="gh pr merge 7"):
    """Run the hook again without resetting the fake's counters."""
    return run_caller(w, [os.path.join(ROOT, "hooks", "git-guardrails")], proj.dir, data=hook_input(proj, cmd),
                      save=False)


def s930():
    """AC9: the waiter ends only after evidence verifies."""
    ev = evidence()
    chunks, rc, rec = base_record()
    proj = Project("s930-proj", SDG_ORIGIN)
    full = ev.runs[0]["comments"]

    def cycles(r):
        return re.findall(r"(?m)^wait-for-ci: verify (\S+) (\S+):", r.out + r.err)

    # (a) no record for two cycles, then the record appears
    w = valid_world("s930-a")
    w.set_comments([])
    w.s["phases"] = [{"counter": "verify", "from": 3, "set": {"comments": {"7": full}}}]
    r = waiter(w, proj, initial="1", poll="2")
    seen = cycles(r)
    check(r.rc == 0, "record appears on cycle 3: the waiter exited %s, expected 0; output: %s" % (r.rc, tail(r.out + r.err)))
    check([c for c in seen if c == ("capacity-pending", "record.missing")].__len__() >= 2,
          "the waiter did not print `wait-for-ci: verify capacity-pending record.missing` on each waiting cycle: %s"
          % seen)
    check(seen[-1:] == [("local-valid", "local.valid")], "the waiter's last verify line is %s, expected local-valid"
          % seen[-1:])
    text = norm(r.out + r.err)
    check("local-macos-evidence.sh run 7" in text and "orchestrat" in text,
          "the waiting text does not say that the orchestrating session runs `local-macos-evidence.sh run 7`")
    check(not [c for c in r.calls if c["argv"][:2] in (["pr", "comment"], ["repo", "clone"])
               or "POST" in c["argv"]], "the waiter started `run` or wrote to GitHub")
    checks_calls = [c for c in r.calls if c["argv"][:2] == ["pr", "checks"]]
    check(len(checks_calls) <= len(seen) + 1,
          "%d `gh pr checks` calls for %d verify cycles: the waiter polls checks beside verify"
          % (len(checks_calls), len(seen)))
    check(r.elapsed >= 1 + 2 * (len(seen) - 1) - 0.5,
          "the waiter did not keep its cadence (initial 1 s, then 2 s): %d cycles in %.1f s" % (len(seen), r.elapsed))
    # (a2) the head moved after `run`: a stale record is waiting-with-a-hint, then a new record ends it
    ev2 = evidence("s930-stale")
    old = ev2.runs[0]["comments"]
    h2, b2, m2 = ev2.move(head=ev2.H2)
    new = ev2.run()["comments"]
    w = World("s930-stale", ev2)
    w.set_pr(7, h2, b2, m2)
    w.set_jobs(["capacity", "success", "success"])
    w.set_comments(old)
    w.s["phases"] = [{"counter": "verify", "from": 3, "set": {"comments": {"7": old + new}}}]
    r = waiter(w, proj, initial="1", poll="2")
    seen = cycles(r)
    check(r.rc == 0 and seen[-1:] == [("local-valid", "local.valid")],
          "stale record then a new one: the waiter exited %s with cycles %s, expected local-valid and exit 0"
          % (r.rc, seen))
    check([c for c in seen if c == ("capacity-pending", "record.stale")].__len__() >= 2,
          "the waiter did not print `wait-for-ci: verify capacity-pending record.stale` on each waiting cycle: %s"
          % seen)
    text = norm(r.out + r.err)
    check("local-macos-evidence.sh run 7" in text and "orchestrat" in text,
          "the stale-record waiting text does not say that the orchestrating session runs "
          "`local-macos-evidence.sh run 7`: %s" % tail(r.out + r.err))
    check(not [c for c in r.calls if c["argv"][:2] in (["pr", "comment"], ["repo", "clone"])
               or "POST" in c["argv"]], "the waiter started `run` or wrote to GitHub on a stale record")
    # (b) invalid record first, then a valid one
    w = valid_world("s930-b")
    w.set_comments(chunks + [with_record(rc, dict(rec, case_count=4), recompute=False)])
    w.s["phases"] = [{"counter": "verify", "from": 3, "set": {"comments": {"7": full}}}]
    r = waiter(w, proj)
    seen = cycles(r)
    check(r.rc == 0 and [c for c in seen if c[1] == "record.digest"].__len__() >= 2,
          "an invalid record then a valid one: exit %s, cycles %s (expected record.digest twice, then exit 0)"
          % (r.rc, seen))
    # (c) another check pending keeps it waiting
    w = valid_world("s930-c")
    w.set_jobs(["capacity", "success", "success"], linux="pending")
    w2 = valid_world("s930-c2")
    w.s["phases"] = [{"counter": "verify", "from": 3, "set": {"checks": w2.s["checks"]}}]
    r = waiter(w, proj)
    seen = cycles(r)
    check(r.rc == 0 and seen[:2] == [("capacity-pending", "checks.pending")] * 2 and seen[-1][0] == "local-valid",
          "Linux pending beside a covered job: exit %s, cycles %s" % (r.rc, seen))
    # (d)(e) terminal failures end it as today
    for label, kw, code in (("a started macOS failure", dict(kinds=["failed", "success", "success"]),
                             "jobs.started-failed"),
                            ("another red check", dict(kinds=["capacity", "success", "success"], linux="fail"),
                             "checks.red")):
        w = valid_world("s930-" + code)
        w.set_jobs(**kw)
        r = waiter(w, proj)
        seen = cycles(r)
        check(r.rc == 1 and seen == [("blocked", code)],
              "%s: the waiter exited %s after cycles %s, expected exit 1 after one blocked %s" % (label, r.rc, seen, code))
    # (f) hosted green, under each SDG origin form
    for i, origin in enumerate(("https://github.com/TiesL/spec-driven-guardrails",
                                "https://github.com/TiesL/spec-driven-guardrails.git",
                                "git@github.com:TiesL/spec-driven-guardrails.git",
                                "ssh://git@github.com/TiesL/spec-driven-guardrails.git")):
        p = Project("s930-origin-%d" % i, origin)
        w = valid_world("s930-green-%d" % i, ["success"] * 3)
        r = waiter(w, p)
        check(r.rc == 0 and cycles(r) == [("hosted-green", "hosted.green")],
              "origin %s: hosted green did not end the waiter through verify (exit %s, cycles %s)"
              % (origin, r.rc, cycles(r)))
    # unaccepted verifier output, and a missing verifier
    d = mirror("s930-stub", module=stub_module(UNACCEPTED[0][1], UNACCEPTED[0][2]))
    w = valid_world("s930-stubw")
    r = waiter(w, proj, tree=d)
    check(r.rc == 1, "an unaccepted verifier result: the waiter exited %s, expected 1" % r.rc)
    d = mirror("s930-nomod", module=None)
    w = valid_world("s930-nomodw")
    r = waiter(w, proj, tree=d, initial="30")
    check(r.rc == 1 and r.elapsed < 20, "a missing verifier: the waiter exited %s after %.0f s, expected 1 before "
          "its 30 s initial wait" % (r.rc, r.elapsed))


def s933():
    """AC14: every other repository is unaffected (byte comparison with cd508b5)."""
    for name, blob in PRECHANGE_BLOBS.items():
        got = sh(["git", "hash-object", os.path.join(PRECHANGE, name)])
        check(got == blob, "prechange copy %s is blob %s, not the cd508b5 blob %s" % (name, got, blob))
    ev = evidence()
    tree = os.path.join(SANDBOX, "s933-tree")
    mirror("s933-tree")
    install_prechange(tree)
    states = [
        ("all green", dict(kinds=["success"] * 3)),
        ("capacity cancel", dict(kinds=["capacity", "success", "success"])),
        ("queued 19 min", dict(kinds=["success", "queued:19", "success"])),
        ("queued 31 min", dict(kinds=["success", "queued:31", "success"])),
        ("started pending", dict(kinds=["success", "success", "running"])),
        ("started failed", dict(kinds=["failed", "success", "success"])),
        ("cancelled with steps", dict(kinds=["steps", "success", "success"])),
        ("rerun after local", dict(kinds=["capacity", "success", "success"], rerun=["running", "success", "success"])),
        ("mixed success and capacity", dict(kinds=["success", "capacity", "queued:31"])),
        ("Linux red", dict(kinds=["capacity", "success", "success"], linux="fail")),
        ("CI unavailable", "unavailable"),
        ("no checks reported", "none"),
    ]
    origins = ["https://github.com/fixture-owner/fixture-repo.git"]
    near = ["https://github.com/TiesL/spec-driven-guardrails-fork.git",
            "git@github.com:someone/spec-driven-guardrails.git"]

    def world(i, spec):
        w = valid_world("s933-w%d" % i)
        if spec == "unavailable":
            w.s["fail"] = {"checks": {"stderr": "error connecting to api.github.com", "exit": 1}}
        elif spec == "none":
            w.s["checks"]["7"] = []
        else:
            w.set_jobs(**spec)
        final = valid_world("s933-f%d" % i, ["capacity", "success", "success"])
        w.s["phases"] = [{"counter": "checks", "from": 3, "set": {"checks": final.s["checks"]}}]
        return w

    runs = []
    all_callers = ("hook", "preflight", "waiter")
    for oi, origin in enumerate(origins + near):
        proj = Project("s933-proj%d" % oi, origin)
        for si, (label, spec) in enumerate(states if oi == 0 else states[1:2]):
            w = world(oi * 100 + si, spec)
            runs.append((origin, label, w, proj, "gh pr merge 7", None, all_callers))
    # A88 addendum (OR20): a URL target of another repository, and an inherited GH_REPO, behave as at cd508b5,
    # down to the GH_REPO/GH_HOST that each gh call sees
    proj = Project("s933-proj-url", origins[0])
    foreign = "github.com/Other-Owner/other-repo/pull/7"
    for ui, (label, spec) in enumerate((states[0], states[9])):
        for scheme in ("https://", "http://"):
            target = scheme + foreign
            w = world(500 + ui * 10 + len(scheme), spec)
            w.s["prs"][target] = copy.deepcopy(w.pull())
            w.s["checks"][target] = copy.deepcopy(w.s["checks"]["7"])
            runs.append((origins[0], "%s, gh pr merge %s" % (label, target), w, proj, "gh pr merge " + target,
                         None, ("hook",)))
        for gi, repo in enumerate(("Other-Owner/other-repo", "fixture-owner/fixture-repo")):
            w = world(600 + ui * 10 + gi, spec)
            runs.append((origins[0], "%s, inherited GH_REPO=%s" % (label, repo), w, proj, "gh pr merge 7",
                         {"GH_REPO": repo}, all_callers))
    results = {}
    for phase in ("old", "new"):
        (install_prechange if phase == "old" else install_current)(tree)
        for origin, label, w, proj, cmd, extra, callers in runs:
            out = []
            for caller in callers:
                if caller == "hook":
                    r = run_caller(w, [os.path.join(tree, "hooks", "git-guardrails")], proj.dir,
                                   data=hook_input(proj, cmd), extra=extra)
                elif caller == "preflight":
                    r = run_caller(w, [os.path.join(tree, "merge-preflight.sh"), "7"], proj.dir, extra=extra)
                else:
                    r = run_caller(w, [os.path.join(tree, "wait-for-ci.sh"), "7"], proj.dir,
                                   extra=dict(extra or {}, WAIT_FOR_CI_INITIAL_WAIT="0", WAIT_FOR_CI_POLL_INTERVAL="0"),
                                   timeout=60)
                out.append((caller, r.rc, r.out, r.err, [(c["argv"], c.get("env")) for c in r.calls]))
                if phase == "new":
                    kinds = set(c.get("kind") for c in r.calls)
                    check(not kinds & {"switch", "runs", "jobs", "annotations", "user", "comments", "branches",
                                       "rules", "commit", "tree"},
                          "%s, %s, %s: a non-SDG repository made a verify read (%s)"
                          % (origin, label, caller, sorted(k for k in kinds if k)))
            results.setdefault((origin, label), {})[phase] = out
    for (origin, label), by in results.items():
        for old, new in zip(by["old"], by["new"]):
            caller = old[0]
            for what, i in (("exit code", 1), ("stdout", 2), ("stderr", 3)):
                check(old[i] == new[i], "%s, %s: %s %s differs from cd508b5 (old %s, new %s)"
                      % (origin, label, caller, what, tail(str(old[i])), tail(str(new[i]))))
            first = next((k for k, (a, b) in enumerate(zip(old[4], new[4])) if a != b), min(len(old[4]), len(new[4])))
            check(old[4] == new[4], "%s, %s: %s gh call sequence with its GH_REPO/GH_HOST differs from cd508b5 at "
                  "call %d (old %s, new %s)" % (origin, label, caller, first, old[4][first:first + 1],
                                                new[4][first:first + 1]))
    # positive control: the same layout and state with SDG's origin takes the new path
    proj = Project("s933-sdg", SDG_ORIGIN)
    w = valid_world("s933-control")
    install_current(tree)
    new = hook(w, proj, tree=tree)
    install_prechange(tree)
    old = hook(w, proj, tree=tree)
    check(old.rc == 2, "control: the cd508b5 hook did not block a capacity-cancelled macOS job (exit %s)" % old.rc)
    check(new.rc == 0 and "local.valid" in new.err,
          "control: with origin SDG, switch on and a valid record, the current hook did not pass as local-valid "
          "(exit %s): %s" % (new.rc, tail(new.err)))
    # no adoption surface
    for rel in ("adopt.sh", "install.sh"):
        with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
            body = f.read()
        check("local-macos" not in body, "%s mentions local-macos (an adoption step)" % rel)
    for base, _, files in os.walk(os.path.join(ROOT, "templates")):
        for f in files:
            check(f != "local-macos-fallback" and not f.startswith("local-macos-evidence"),
                  "templates/ carries %s" % os.path.join(base, f))
    bundle = os.path.join(ROOT, "adapters", "codex", "guard-bundle.list")
    if os.path.exists(bundle):
        with open(bundle, encoding="utf-8") as f:
            check("local-macos" not in f.read(), "the Codex guard bundle lists a local-macos file")


def s934():
    """F80 traceability, the verify Interface documented, existing pins kept (AC12)."""
    with open(os.path.join(ROOT, "TEST-SCENARIOS.md"), encoding="utf-8") as f:
        scen = f.read()
    with open(os.path.join(ROOT, "PRD.md"), encoding="utf-8") as f:
        prd = f.read()
    m = re.search(r"(?ms)^### F80 — .*?(?=^### |\Z)", prd)
    if check(m, "PRD.md has no F80 heading"):
        check("**Covered by:**" not in m.group(0), "F80 still carries a Covered by marker")
    for n in range(920, 934):
        sec = re.search(r"(?ms)^### S%d — (.*?)$(.*?)(?=^### |^## |\Z)" % n, scen)
        if not check(sec, "TEST-SCENARIOS.md has no ### S%d heading" % n):
            continue
        check("#858 AC" in sec.group(1) and "A88" in sec.group(1), "S%d heading does not trace #858 and A88" % n)
        cov = re.search(r"(?m)^\*\*Covers:\*\* (.*)$", sec.group(2))
        check(cov and "F80" in [t.strip() for t in cov.group(1).split(",")], "S%d does not cover F80" % n)
    for sid in ["S219", "S229", "S839", "S841"] + ["S%d" % n for n in range(875, 891)]:
        check(re.search(r"(?m)^### %s — " % sid, scen), "the existing pin %s is gone from TEST-SCENARIOS.md" % sid)
        claimed = False
        for f in os.listdir(os.path.join(ROOT, "test", "cases")):
            with open(os.path.join(ROOT, "test", "cases", f), encoding="utf-8", errors="replace") as fh:
                fh.readline()
                head = fh.readline()
            if re.search(r"\b%s\b" % sid, head):
                claimed = True
                break
        check(claimed, "no case file claims the existing pin %s" % sid)
    r = subprocess.run([MODULE, "--help"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    text = r.stdout.decode("utf-8", "replace") + r.stderr.decode("utf-8", "replace")
    check(r.returncode == 0, "--help exited %s" % r.returncode)
    check(re.search(r"verify <pr-number>", text), "--help does not document `verify <pr-number>`")
    check("local-macos-fallback" in text, "--help does not name the repository switch local-macos-fallback")
    for word in ("hosted-green", "local-valid", "capacity-pending", "blocked"):
        check(word in text, "--help does not name the verdict %s" % word)
    missing = [c for c in PINNED_CODES if c not in text]
    check(not missing, "--help does not list the reason codes %s" % " ".join(missing))
    r = subprocess.run([os.path.join(ROOT, "check-traceability.sh"), ROOT], stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT)
    check(r.returncode == 0, "strict check-traceability.sh exited %d: %s"
          % (r.returncode, tail(r.stdout.decode("utf-8", "replace"))))


# --- #884: verify does not recommend a run that `run` refuses (A88 addendum) --------------

NOT_RUNNABLE = "PR %d: no local macOS run for this pull request; the hosted macOS job is obligatory."
OTHER = "someone-else"
FORK = "someone/spec-driven-guardrails"
VERIFY_KINDS = {"repo", "pr", "checks", "runs", "jobs", "annotations", "switch", "branches", "rules", "commit",
                "tree", "user", "comments", "commits"}


def run_world(name, kinds, record="none", ev=None):
    """An own PR (D884-4 conditions hold) whose verdict today names `run`: no record, or only a stale one."""
    ev = ev or evidence()
    w = World(name, ev)
    if record == "stale":
        w.set_pr(7, ev.H2, ev.B, ev.commit(ev.tree, [ev.B, ev.H2], "merge H2 into B"))
        w.set_comments(ev.runs[0]["comments"])
    else:
        w.set_comments([])
    w.set_jobs(list(kinds))
    return w


def head_of(w):
    return w.pull()["head"]["sha"]


def commit_reads(r):
    return [c for c in r.calls if c.get("kind") == "commits"]


def expect_not_runnable(r, label, queued=False, pr=7):
    """#884 AC12: blocked pr.not-runnable, exit 5, the exact D884-6 reason, no run hint."""
    ok = expect(r, label, "blocked", "pr.not-runnable", waiter="continue" if queued else "stop")
    if ok:
        check(r.f["reason"] == NOT_RUNNABLE % pr, "%s: reason %r, expected exactly %r"
              % (label, r.f["reason"], NOT_RUNNABLE % pr))
    check("local-macos-evidence.sh run" not in r.out, "%s: the output names `local-macos-evidence.sh run`: %s"
          % (label, r.out[:300]))
    return ok


FAILS = [
    ("another repository's head", lambda w: w.pull()["head"].update(repo={"full_name": FORK})),
    ("another author", lambda w: w.pull().update(user={"login": OTHER, "type": "User"})),
    ("a commit authored by another account",
     lambda w: w.s.update(compare={"accounts": {head_of(w): {"author": OTHER}}})),
    ("a commit committed by another account",
     lambda w: w.s.update(compare={"accounts": {head_of(w): {"committer": OTHER}}})),
]


def s941():
    """#884 AC12: verify gives blocked pr.not-runnable where it would give the run hint."""
    for fi, (flabel, mutate) in enumerate(FAILS):
        for kinds, queued, jlabel in ((["capacity", "success", "success"], False, "a zero-step capacity cancel"),
                                      (["queued:25", "success", "success"], True, "a job queued 25 minutes")):
            for record in ("none", "stale"):
                w = run_world("s941-%d-%d-%s" % (fi, queued, record), kinds, record)
                mutate(w)
                label = "%s, %s, %s" % (flabel, jlabel, "no record" if record == "none" else "only a stale record")
                expect_not_runnable(verify(w), label, queued=queued)


def s942():
    """#884 AC13, AC14: verify fails closed, reads the commit list only on the run-hint path, and is otherwise
    unchanged."""
    ev = evidence()
    X = ev.fx.X
    fields = [
        ("head.repo null", lambda p: p["head"].update(repo=None)),
        ("head.repo.full_name missing", lambda p: p["head"]["repo"].pop("full_name")),
        ("base.repo.full_name missing", lambda p: p["base"]["repo"].pop("full_name")),
        ("user missing", lambda p: p.pop("user")),
        ("user.login not a string", lambda p: p.update(user={"login": 7})),
    ]
    for i, (label, mutate) in enumerate(fields):
        w = run_world("s942-f%d" % i, ["capacity", "success", "success"])
        mutate(w.pull())
        r = verify(w)
        expect_not_runnable(r, "AC13 " + label)
        check(not commit_reads(r), "AC13 %s: the commit list was read although the PR lookup refuses" % label)
    s100 = [L857.centry(L857.synth(i)) for i in range(100)]
    H = ev.H
    data = [
        ("the last commit is not H", {"1": L857.cpage(1, [L857.centry(X)])}),
        ("ahead_by is not the number of commits", {"1": L857.cpage(2, [L857.centry(H)])}),
        ("more than 250 commits", {"1": L857.cpage(251, s100)}),
        ("page 2 is missing (truncated list)", {"1": L857.cpage(101, s100), "2": L857.cpage(101, [])}),
        ("the pages disagree on ahead_by", {"1": L857.cpage(101, s100), "2": L857.cpage(102, [L857.centry(H)])}),
        ("a non-final page holds fewer than 100 commits",
         {"1": L857.cpage(101, s100[:99]), "2": L857.cpage(101, [L857.centry(L857.synth(99)), L857.centry(H)])}),
        ("a SHA repeats", {"1": L857.cpage(3, [L857.centry(X), L857.centry(X), L857.centry(H)])}),
        ("commits is missing", {"1": {"status": "ahead", "ahead_by": 1, "total_commits": 1}}),
        ("commits is not a list", {"1": {"ahead_by": 1, "total_commits": 1, "commits": {"0": L857.centry(H)}}}),
        ("a commit has author null", {"1": L857.cpage(1, [L857.centry(H, author=None)])}),
        ("a commit has committer null", {"1": L857.cpage(1, [L857.centry(H, committer=None)])}),
        ("a commit has no commit.author", {"1": L857.cpage(1, [L857.centry(H, commit_author=False)])}),
        ("a login is not a string", {"1": L857.cpage(1, [L857.centry(H, author={"login": 7})])}),
    ]
    for i, (label, pages) in enumerate(data):
        w = run_world("s942-d%d" % i, ["capacity", "success", "success"])
        w.s["compare"] = {"pages": pages}
        r = verify(w)
        expect_not_runnable(r, "AC13 " + label)
        if label == "more than 250 commits":
            check(len(commit_reads(r)) == 1, "AC13 more than 250 commits: %d commit-list reads, expected page 1 "
                  "alone" % len(commit_reads(r)))
    for label, fault, code in (
            ("the commit-list call fails", {"stderr": "HTTP 502: Bad Gateway (https://api.github.com/)", "exit": 1},
             "lookup.commits"),
            ("the commit-list output is not JSON", {"stdout": "<html><body>Unicorn!</body></html>\n", "exit": 0},
             "lookup.commits")):
        w = run_world("s942-x-" + code + str(len(label)), ["capacity", "success", "success"])
        w.s["fail"] = {"commits": fault}
        r = verify(w, timeout=90)
        expect(r, "AC13 " + label, "blocked", code, waiter="stop")
        check(commit_reads(r), "AC13 %s: the commit list was never requested" % label)
        check(r.elapsed < 30, "AC13 %s: verify took %.0f s" % (label, r.elapsed))
    expired_read_arm("AC13 the commit-list read outlives the test deadline", "commits", "commit list", "{}\n",
                     lambda deadline: run_world("s942-x-timeout-%d" % deadline, ["capacity", "success", "success"]))
    # the commit list is read on the run-hint path only, once, for exactly B...H of the lookup
    w = run_world("s942-own", ["capacity", "success", "success"])
    r = verify(w)
    expect_missing(r, "AC14 an own PR without a record")
    reads = [c["argv"] for c in commit_reads(r)]
    want = "repos/%s/compare/%s...%s" % (REPO, ev.B, ev.H)
    check(len(reads) == 1 and any(a.split("?")[0].lstrip("/").endswith(want) and "per_page=100" in a
                                  and "page=1" in a for a in reads[0]) and "--paginate" not in reads[0],
          "AC13 an own PR without a record: commit-list reads %s, expected one read of %s?per_page=100&page=1"
          % (reads, want))
    w = run_world("s942-own-stale", ["capacity", "success", "success"], record="stale")
    r = verify(w)
    expect_stale(r, "AC14 an own PR with only a stale record")
    check(len(commit_reads(r)) == 1, "AC13 an own PR with only a stale record: %d commit-list reads, expected 1"
          % len(commit_reads(r)))
    no_read = []
    w = valid_world("s942-n0", ["success"] * 3)
    w.pull()["head"]["repo"] = None
    w.pull().pop("user")
    no_read.append(("a hosted-green PR with malformed origin fields", w, "hosted-green", "hosted.green"))
    w = valid_world("s942-n1", ["success"] * 3)
    w.pull()["head"]["repo"] = {"full_name": FORK}
    no_read.append(("AC14 a hosted-green PR from another repository", w, "hosted-green", "hosted.green"))
    w = valid_world("s942-n2")
    w.pull()["head"]["repo"] = {"full_name": FORK}
    no_read.append(("AC14 a PR from another repository with a current valid record", w, "local-valid", "local.valid"))
    w = run_world("s942-n3", ["capacity", "success", "success"])
    w.pull()["head"]["repo"] = {"full_name": FORK}
    no_read.append(("condition 1 failing", w, "blocked", "pr.not-runnable"))
    w = run_world("s942-n4", ["capacity", "success", "success"])
    w.pull()["user"] = {"login": OTHER}
    no_read.append(("condition 2 failing", w, "blocked", "pr.not-runnable"))
    w = run_world("s942-n5", ["queued:19", "success", "success"])
    no_read.append(("no coverable job (queued 19 minutes)", w, "capacity-pending", "jobs.queued"))
    w = run_world("s942-n6", ["failed", "success", "success"])
    no_read.append(("no coverable job (a started failure)", w, "blocked", "jobs.started-failed"))
    for label, w, verdict, code in no_read:
        r = verify(w)
        expect(r, label, verdict, code)
        check(not commit_reads(r), "AC13 %s: the commit list was read off the run-hint path" % label)


def s943():
    """#884 AC15: the waiter and the guard relay pr.not-runnable and start nothing."""
    proj = Project("s943-proj", SDG_ORIGIN)
    green = valid_world("s943-green", ["success"] * 3)
    failed = valid_world("s943-failed", ["failed", "success", "success"])

    def cycles(r):
        return re.findall(r"(?m)^wait-for-ci: verify (\S+) (\S+):", r.out + r.err)

    def started(r):
        return [c for c in r.calls if c["argv"][:2] in (["pr", "comment"], ["repo", "clone"]) or "POST" in c["argv"]]

    line = "wait-for-ci: verify blocked pr.not-runnable: " + NOT_RUNNABLE % 7
    # waiter=stop: one cycle, exit 1 at once (a later phase would end a waiter that keeps polling)
    w = run_world("s943-stop", ["capacity", "success", "success"])
    w.pull()["head"]["repo"] = {"full_name": FORK}
    w.s["phases"] = [{"counter": "verify", "from": 3, "set": {"jobs": failed.s["jobs"], "checks": failed.s["checks"],
                                                              "annotations": {}}}]
    r = waiter(w, proj)
    check(r.rc == 1 and cycles(r) == [("blocked", "pr.not-runnable")],
          "waiter, waiter=stop: exit %s after cycles %s, expected exit 1 after one blocked pr.not-runnable"
          % (r.rc, cycles(r)))
    check(line in (r.out + r.err).split("\n"), "waiter: no line %r; output: %s" % (line, tail(r.out + r.err)))
    check("local-macos-evidence.sh run" not in r.out + r.err, "waiter: the output still carries the run hint")
    check(not started(r), "waiter: it started `run` or wrote to GitHub")
    # waiter=continue while a coverable job is queued: it waits, then the hosted job ends it
    w = run_world("s943-continue", ["queued:25", "success", "success"])
    w.pull()["head"]["repo"] = {"full_name": FORK}
    w.s["phases"] = [{"counter": "verify", "from": 3, "set": {"jobs": green.s["jobs"], "checks": green.s["checks"],
                                                              "annotations": {}}}]
    r = waiter(w, proj)
    seen = cycles(r)
    check(r.rc == 0 and seen[:2] == [("blocked", "pr.not-runnable")] * 2 and seen[-1:] == [("hosted-green", "hosted.green")],
          "waiter, waiter=continue: exit %s after cycles %s, expected pr.not-runnable twice, then hosted green"
          % (r.rc, seen))
    check("local-macos-evidence.sh run" not in r.out + r.err, "waiter (queued): the output still carries the run hint")
    check(not started(r), "waiter (queued): it started `run` or wrote to GitHub")
    # the merge guard and merge-preflight.sh block with the code and the reason
    w = run_world("s943-guard", ["capacity", "success", "success"])
    w.pull()["head"]["repo"] = {"full_name": FORK}
    h = hook(w, proj)
    p = preflight(w, proj)
    check(h.rc == 2 and "blocked" in h.err and "pr.not-runnable" in h.err and NOT_RUNNABLE % 7 in h.err,
          "guard: exit %s, expected 2 naming blocked, pr.not-runnable and the reason: %s" % (h.rc, tail(h.err)))
    check("local-macos-evidence.sh run" not in h.err, "guard: the block still carries the run hint")
    check((p.rc, p.out, p.err) == (h.rc, h.out, h.err), "merge-preflight.sh and the hook differ (exit %s vs %s)"
          % (p.rc, h.rc))
    check(not started(h) and not started(p), "guard: it started `run` or wrote to GitHub")


SDG_ORIGINS = ["https://github.com/TiesL/spec-driven-guardrails", "https://github.com/TiesL/spec-driven-guardrails.git",
               "git@github.com:TiesL/spec-driven-guardrails", "git@github.com:TiesL/spec-driven-guardrails.git",
               "ssh://git@github.com/TiesL/spec-driven-guardrails",
               "ssh://git@github.com/TiesL/spec-driven-guardrails.git"]
REWRITES = [None, ("url.git@github.com:.insteadOf", "https://github.com/"),
            ("url.https://github.com/.insteadOf", "git@github.com:"),
            ("url.https://github.com/.insteadOf", "ssh://git@github.com/"),
            ("url.git@github.com:.insteadOf", "https://example.invalid/")]


def s944():
    """#884 AC18, AC20: the waiter recognises SDG as the guard does under url.<base>.insteadOf; the origin
    forms are counted correctly."""
    stub_tree, stub_log = logged_stub("s944-stub", GOOD_HOSTED[0], GOOD_HOSTED[1])
    for oi, origin in enumerate(SDG_ORIGINS):
        for ri, rw in enumerate(REWRITES):
            proj = Project("s944-p%d-%d" % (oi, ri), origin)
            if rw:
                sh(["git", "-C", proj.dir, "config", "--add", rw[0], rw[1]])
            want = not (rw and origin.startswith(rw[1]))
            w = valid_world("s944-w%d-%d" % (oi, ri), ["success"] * 3)
            r = run_caller(w, [os.path.join(stub_tree, "wait-for-ci.sh"), "7"], proj.dir,
                           extra={"WAIT_FOR_CI_INITIAL_WAIT": "0", "WAIT_FOR_CI_POLL_INTERVAL": "0"}, timeout=60)
            waiter_sdg = bool(stub_calls(stub_log))
            h = run_caller(w, [os.path.join(stub_tree, "hooks", "git-guardrails")], proj.dir,
                           data=hook_input(proj, "gh pr merge 7"))
            hook_sdg = bool(stub_calls(stub_log))
            label = "origin %s, rewrite %s" % (origin, "%s %s" % rw if rw else "none")
            check(waiter_sdg == hook_sdg == want,
                  "AC18 %s: the waiter says SDG=%s, the hook SDG=%s, expected both %s (the hook's insteadOf rule)"
                  % (label, waiter_sdg, hook_sdg, want))
    # the finding's arm: an https origin rewritten to ssh, a coverable job and a valid record
    proj = Project("s944-finding", "https://github.com/TiesL/spec-driven-guardrails.git")
    sh(["git", "-C", proj.dir, "config", "--add", "url.git@github.com:.insteadOf", "https://github.com/"])
    w = valid_world("s944-finding-w")
    r = waiter(w, proj)
    check("the CI verdict is green (local-valid)" not in r.out + r.err,
          "AC18 an insteadOf-rewritten origin: the waiter reported the local-valid green verdict")
    check(not [c for c in r.calls if c.get("kind") in ("pr", "user", "comments", "switch", "runs", "jobs")],
          "AC18 an insteadOf-rewritten origin: the waiter called verify (%s)"
          % sorted(set(c.get("kind") for c in r.calls)))
    # AC20: no text calls the accepted origin forms "four"; both waiter copies stay byte-identical
    copies = [os.path.join(ROOT, "wait-for-ci.sh"), os.path.join(ROOT, "templates", "wait-for-ci.sh")]
    blobs = []
    for path in copies:
        with open(path, "rb") as f:
            blobs.append(f.read())
        for n, line in enumerate(blobs[-1].decode("utf-8").split("\n"), 1):
            if re.search(r"\bfour\b", line, re.I):
                check("four lines" in line, "AC20 %s:%d still counts four forms: %s"
                      % (os.path.relpath(path, ROOT), n, line.strip()))
    check(blobs[0] == blobs[1], "AC20/AC18: wait-for-ci.sh and templates/wait-for-ci.sh differ")


def collapse(text):
    return re.sub(r"\s+", " ", text)


# The reserved wording (D884-7) in two parts. The generic words are common English and code
# (`safe=` in urllib), so only the public texts below are held to them. The specific part
# steps over apostrophes, comment prefixes and line breaks (#892 AC4): up to six words between
# a form of "execute" and "code".
FORBIDDEN_GENERIC = r"\brisks?\b|\bunsafe\b|\bsafety\b|\bsafe\b"
FORBIDDEN_SPECIFIC = (r"\bforg(e|ed|ery|ing)\b|\battacker|\bmalicious|\buntrusted\b|guards against|"
                      r"execut\w*\W+(\w+\W+){0,6}code")
FORBIDDEN = re.compile(FORBIDDEN_GENERIC + "|" + FORBIDDEN_SPECIFIC, re.I)
FORBIDDEN_IN_FILES = re.compile(FORBIDDEN_SPECIFIC, re.I)
# #892 AC4: the files that carry #884 text, each read whole so a wrapped quote is found.
# A positive list, not a repository scan. Not listed, by D884-7: ARCHITECTURE.md (holds the
# reasoning), TEST-SCENARIOS.md (holds S945's own Then) and this file (holds the pattern).
NEUTRAL_FILES = ("local-macos-evidence.sh", "wait-for-ci.sh", os.path.join("templates", "wait-for-ci.sh"),
                 os.path.join("test", "fixtures", "lme-857.py"), os.path.join("test", "fixtures", "lme-857-gh.py"),
                 os.path.join("test", "fixtures", "lme-884-compare.py"), "WORKFLOW.md", "AGENTS.md",
                 os.path.join("policy", "WORKFLOW.md"), os.path.join("adapters", "codex", "AGENTS.md"),
                 os.path.join("skills", "release-branch-workflow", "SKILL.md"))
WORKFLOW_CLAUSE = ("; when it reports a missing record, the orchestrating session runs "
                   "`\"$SPEC_DRIVEN_GUARDRAILS_DIR/local-macos-evidence.sh\" run <pr-number>`, only for the "
                   "maintainer's own pull requests. For any other pull request the hosted macOS job is obligatory.")
SKILL_SENTENCE = ("Any role, or an orchestrating session on its own judgment, may merge a work-item PR into the "
                  "release branch once the CI verdict is green under WORKFLOW.md, including any valid A83 local "
                  "macOS replacement, and all tests pass.")
PRD_DELTA = [
    "`run` accepts only the maintainer's own pull requests: its head repository is its base repository, its "
    "author is the authenticated login, and every commit of the PR that is not on the base has the authenticated "
    "login as author and as committer (by GitHub account; committer `web-flow` is accepted when the author is "
    "the login). It refuses any other PR before any clone, and a PR whose origin or commit data is missing, "
    "incomplete or beyond 250 commits counts as refused (design A84; #884).",
    "`verify` never names a local run as the next step for a PR that `run` refuses; it reports `blocked` with its "
    "own reason code.",
    "Neither are local runs of other contributors' pull requests.",
]


def s945():
    """#884 AC16, AC17, AC21-AC26 and #892 AC4: `--help` and the public and reserved texts, in neutral words."""
    r = subprocess.run([MODULE, "--help"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    text = r.stdout.decode("utf-8", "replace")
    check(r.returncode == 0, "--help exited %s" % r.returncode)
    m = re.search(r"(?ms)^run <pr-number>$(.*?)^verify <pr-number>$", text)
    run_sec = collapse(m.group(1)) if m else ""
    check(m, "AC16 --help has no `run <pr-number>` section before `verify <pr-number>`")
    for what, pattern in (("the maintainer's own pull requests", r"maintainer's own pull requests"),
                          ("condition 1 (head repository is the base repository)", r"head repository.*base repository"),
                          ("condition 2 (author is the authenticated login)", r"author.*authenticated login"),
                          ("condition 3 (every commit's author and committer)", r"committer"),
                          ("the 250-commit bound", r"\b250\b"),
                          ("the fail-closed rule", r"fails? closed|incomplete"),
                          ("the exit 2 refusal", r"\bexits? (with )?2\b|\bexit (code )?2\b"),
                          ("nothing cloned for a refused PR",
                           r"before (anything|any \w+) is cloned|before any clone|nothing is cloned")):
        check(re.search(pattern, run_sec), "AC16 --help under `run` does not state %s" % what)
    ex = re.search(r"2 usage, prerequisite or malformed lookup([^;]*);", collapse(text))
    check(ex and re.search(r"maintainer|refus", ex.group(1)),
          "AC16 --help's exit-code line for 2 does not name the refusal: %r" % (ex.group(0) if ex else None))
    groups = collapse(text)
    q_grp = re.search(r"blocked, waiter=continue only while a coverable job is still queued(.*?)blocked, waiter=stop",
                      groups)
    s_grp = re.search(r"blocked, waiter=stop(.*)$", groups)
    check(q_grp and "pr.not-runnable" in q_grp.group(1).split(), "AC16 --help does not list pr.not-runnable in "
          "the blocked group that continues only while a coverable job is queued")
    check(s_grp and "lookup.commits" in s_grp.group(1).split(), "AC16 --help does not list lookup.commits with "
          "the blocked, waiter=stop lookup codes")
    bad = FORBIDDEN.search(text)
    check(not bad, "AC16 --help carries wording about risk, executing code, safety or forgery: %r"
          % (bad.group(0) if bad else None))
    # AC17: WORKFLOW.md and its copies carry D884-5 verbatim
    for rel in ("WORKFLOW.md", "AGENTS.md", os.path.join("policy", "WORKFLOW.md"),
                os.path.join("adapters", "codex", "AGENTS.md")):
        with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
            body = collapse(f.read())
        check(body.count(WORKFLOW_CLAUSE) == 1, "AC17 %s does not carry the D884-5 clause verbatim once" % rel)
    # AC21, AC24: CHANGELOG v0.11.0
    with open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8") as f:
        log = f.read()
    sec = re.search(r"(?ms)^## v0\.11\.0 .*?(?=^## )", log)
    sec = sec.group(0) if sec else ""
    check(sec, "CHANGELOG.md has no v0.11.0 section")
    check(not re.search(r"shipped\s+`?off`?", sec), "AC21 the v0.11.0 section still says the switch shipped off")
    bullets = re.findall(r"(?ms)^- (#[0-9]+)(.*?)(?=^- |^## |\Z)", sec)
    order = [b[0] for b in bullets]
    check(order.count("#884") == 1, "AC24 the v0.11.0 section holds %d #884 entries, expected 1" % order.count("#884"))
    if "#884" in order and "#860" in order:
        check(order.index("#884") > order.index("#860"), "AC24 the #884 entry is not after the #860 entry")
    entry = collapse("".join(b[1] for b in bullets if b[0] == "#884"))
    for what, pattern in (("the maintainer's own pull requests", r"maintainer's own pull requests"),
                          ("the exit 2 refusal", r"exit 2"), ("the new code", r"pr\.not-runnable"),
                          ("the waiter and the guard", r"wait-for-ci\.sh"), ("the insteadOf fix", r"insteadOf"),
                          ("the GH_REPO fix", r"GH_REPO")):
        check(re.search(pattern, entry), "AC24 the #884 entry does not state %s" % what)
    bad = FORBIDDEN.search(entry)
    check(not bad, "AC24 the #884 entry carries wording about risk, executing code or forgery: %r"
          % (bad.group(0) if bad else None))
    # AC22: the release-branch merge condition is one sentence (D884-8)
    with open(os.path.join(ROOT, "skills", "release-branch-workflow", "SKILL.md"), encoding="utf-8") as f:
        skill = collapse(f.read())
    check(SKILL_SENTENCE in skill, "AC22 skills/release-branch-workflow/SKILL.md does not carry D884-8 verbatim")
    check("once this holds:" not in skill, "AC22 the colon before a stand-alone sentence is still there")
    # AC23: A83-A89 headings carry `— Accepted <date>`
    with open(os.path.join(ROOT, "ARCHITECTURE.md"), encoding="utf-8") as f:
        arch = f.read()
    heads = re.findall(r"(?m)^### (A8[3-9]) .*$", arch)
    check(sorted(heads) == ["A83", "A84", "A85", "A86", "A87", "A88", "A89"], "AC23 A83-A89 headings: %s" % heads)
    for line in re.findall(r"(?m)^### A8[3-9] .*$", arch):
        check(re.search(r" — Accepted [0-9]{4}-[0-9]{2}-[0-9]{2}$", line) and not re.search(r"Planning|proposed", line),
              "AC23 heading without the `— Accepted <date>` label: %s" % line)
    # AC25: PRD F80 carries the delta, in neutral words
    with open(os.path.join(ROOT, "PRD.md"), encoding="utf-8") as f:
        prd = f.read()
    f80 = re.search(r"(?ms)^### F80 — .*?(?=^### |\Z)", prd)
    f80 = collapse(f80.group(0)) if f80 else ""
    for i, sentence in enumerate(PRD_DELTA):
        check(sentence in f80, "AC25 PRD F80 does not carry delta sentence %d (Product): %s..." % (i + 1, sentence[:60]))
    bad = FORBIDDEN.search(f80)
    check(not bad, "AC25 PRD F80 carries wording about risk, executing code or forgery: %r"
          % (bad.group(0) if bad else None))
    # AC26: ARCHITECTURE.md holds the D884-6 text and the new codes
    check("PR <n>: no local macOS run for this pull request; the hosted macOS job is obligatory." in arch,
          "AC26 ARCHITECTURE.md does not carry the D884-6 reason text")
    for code in ("pr.not-runnable", "lookup.commits"):
        check(code in arch, "AC26 ARCHITECTURE.md does not name %s" % code)
    # #892 AC4: each covered file, whole, against the specific part; a missing file fails.
    for rel in NEUTRAL_FILES:
        path = os.path.join(ROOT, rel)
        if not check(os.path.isfile(path), "AC4 %s is missing from the files S945 reads" % rel):
            continue
        with open(path, encoding="utf-8") as f:
            body = f.read()
        for m in FORBIDDEN_IN_FILES.finditer(body):
            check(False, "AC4 %s:%d carries wording that D884-7 keeps to ARCHITECTURE.md"
                  % (rel, body.count("\n", 0, m.start()) + 1))


# --- #1200: earlier attempts and older runs (A193 D1-D4) -------------------------

AGO = {1: 90, 2: 60, 3: 35}  # minutes before NOW at which an attempt is created


def att(shard, jid, kind, attempt=1, ago=None, run_id=300):
    """(job, annotation or None) of one execution of `macos (shard)` with GitHub's fields."""
    created = NOW - (AGO[attempt] if ago is None else ago) * 60
    setup = {"name": "Set up job", "status": "completed", "conclusion": "success", "number": 1}

    def suite(status, conclusion):
        return [setup, {"name": "Full test suite (bash 3.2)", "status": status, "conclusion": conclusion,
                        "number": 2}]

    steps, status, concl, ann = [], "completed", "cancelled", None
    started, completed = created, created + 20 * 60
    if kind == "success":
        concl, steps, started = "success", suite("completed", "success"), created + 60
    elif kind == "failed":
        concl, steps, started = "failure", suite("completed", "failure"), created + 60
    elif kind == "cancelled-steps":
        ann, steps, started = PHRASE, suite("completed", "cancelled"), created + 60
    elif kind == "capacity":
        ann = PHRASE
    elif kind == "nophrase":
        ann = "The operation was canceled."
    elif kind == "zero-failure":
        concl = "failure"
    elif kind.startswith("queued:"):
        status, concl = "queued", None
        created = NOW - int(kind.split(":")[1]) * 60
        started = completed = None
    elif kind in ("running", "running-nosteps"):
        status, concl, completed = "in_progress", None, None
        if kind == "running":
            steps, started = suite("in_progress", None), created + 60
    else:
        raise ValueError(kind)
    j = {"id": jid, "run_id": run_id, "run_attempt": attempt, "name": "macos (%d)" % shard,
         "workflow_name": "CI macOS", "status": status, "conclusion": concl, "created_at": iso(created),
         "started_at": None if started is None else iso(started),
         "completed_at": None if completed is None else iso(completed), "steps": steps,
         "html_url": "https://github.com/%s/actions/runs/%d/job/%d" % (REPO, run_id, jid)}
    return j, ann


def carry(entry, jid, attempt, ago=None):
    """The copy of `entry` that "rerun one job" puts into attempt `attempt`: the original's result and
    completed_at with a later created_at; a copy without steps also starts at its creation. No annotation."""
    j = copy.deepcopy(entry[0])
    created = NOW - (AGO[attempt] if ago is None else ago) * 60
    j.update(id=jid, run_attempt=attempt, created_at=iso(created),
             html_url="https://github.com/%s/actions/runs/%d/job/%d" % (REPO, j["run_id"], jid))
    if not j["steps"]:
        j["started_at"] = iso(created)
    return j, None


def stamp(entry, created, started, completed):
    """`entry` with these timestamp strings."""
    j = dict(entry[0], created_at=created, started_at=started, completed_at=completed)
    return j, entry[1]


def history(w, runs, meta=None):
    """Replace the world's macOS runs: runs is {run id: [jobs of attempt 1, of attempt 2, ...]}, each job an
    (job, annotation) pair; meta overrides run fields (head_sha, event). The PR checks follow the newest
    attempt of the newest pull_request run of the head."""
    meta = meta or {}
    head = w.pull()["head"]["sha"]
    w.set_jobs(["success"] * 3)
    linux = w.s["checks"][str(w.pr)][0]
    w.s["runs"], w.s["jobs"], w.s["jobs_all"], w.s["annotations"] = [], {}, {}, {}
    current = []
    for rid, attempts in sorted(runs.items()):
        run = {"id": rid, "head_sha": head, "event": "pull_request", "path": ".github/workflows/macos.yml",
               "name": "CI macOS", "status": "completed", "conclusion": "cancelled",
               "run_attempt": len(attempts), "created_at": iso(NOW - 100 * 60)}
        run.update(meta.get(rid, {}))
        w.s["runs"].append(run)
        if run["head_sha"] == head and run["event"] == "pull_request":
            current = attempts[-1]
        w.s["jobs"][str(rid)] = [copy.deepcopy(j) for j, _ in attempts[-1]]
        w.s["jobs_all"][str(rid)] = [copy.deepcopy(j) for a in attempts[:-1] for j, _ in a]
        for a in attempts:
            for j, ann in a:
                if ann is not None:
                    w.s["annotations"][str(j["id"])] = [{"path": ".github", "annotation_level": "failure",
                                                         "message": ann, "start_line": 1, "end_line": 1}]
    checks = [linux]
    for j, _ in current:
        state, bucket = bucket_of(j)
        checks.append({"name": j["name"], "state": state, "bucket": bucket, "link": j["html_url"]})
    w.s["checks"][str(w.pr)] = checks


def history_world(name, runs, meta=None):
    w = valid_world(name, ["success"] * 3)
    history(w, runs, meta)
    return w


def history_reads(r):
    """The run IDs whose filter=all jobs were read."""
    return [c.get("run") for c in r.calls if c.get("kind") == "jobs" and c.get("filter") == "all"]


def first_attempt(kind0, kind1="success", kind2="success", run_id=300, base=300):
    return [att(0, base + 1, kind0, run_id=run_id), att(1, base + 2, kind1, run_id=run_id),
            att(2, base + 3, kind2, run_id=run_id)]


def ac1_attempts():
    """AC1: attempt 1 has a capacity-cancelled shard 0 and a failed shard 1; only shard 1 is rerun."""
    a1 = first_attempt("capacity", "failed")
    return [a1, [carry(a1[0], 311, 2), att(1, 312, "success", 2), carry(a1[2], 313, 2)]]


def blocked_code(label, w, verdict, code):
    """One arm that must not be green: the verdict, the code, and no switch or comment read when blocked."""
    r = verify(w)
    expect(r, label, verdict, code)
    if verdict == "blocked" and r.f.get("verdict") == "blocked":
        check(not {"comments", "switch"} & set(r.kinds()), "%s: a blocked shard state still read the switch or "
              "the comments" % label)
    return r


def s1473():
    """#1200 AC1: a carried-over capacity cancel stays coverable, also as a copy of a copy."""
    # the shape of run 52256194036 (2026-12-28), with GitHub's own timestamps
    t = "2026-12-28T%sZ"
    a1 = [stamp(att(0, 161598747416, "capacity"), t % "08:23:59", t % "08:23:59", t % "08:43:28"),
          stamp(att(1, 161598747870, "failed"), t % "08:23:59", t % "08:48:32", t % "09:55:41"),
          stamp(att(2, 161598747735, "success"), t % "08:23:59", t % "08:33:30", t % "09:19:13")]
    a2 = [stamp(carry(a1[0], 161647210095, 2), t % "09:56:56", t % "09:56:56", t % "08:43:28"),
          stamp(att(1, 161647208686, "success", 2), t % "09:56:56", t % "09:56:59", t % "11:00:24"),
          stamp(carry(a1[2], 161647211697, 2), t % "09:56:57", t % "08:33:30", t % "09:19:13")]
    arms = [("run 52256194036: a carried-over capacity cancel", [a1, a2])]
    arms.append(("a carried-over capacity cancel", ac1_attempts()))
    # a copy of a copy: attempt 3 reruns only shard 2, so shard 0's attempt-2 job is copied again
    two = ac1_attempts()
    three = two + [[carry(two[1][0], 321, 3), carry(two[1][1], 322, 3), att(2, 323, "success", 3)]]
    arms.append(("a copy of a copy in attempt 3", three))
    for i, (label, attempts) in enumerate(arms):
        w = history_world("s1473-%d" % i, {300: attempts})
        r = verify(w)
        if expect(r, label, "local-valid", "local.valid"):
            check("300" in history_reads(r), "%s: the run's earlier attempts were never read (filter=all)" % label)


def s1474():
    """#1200 AC2: a reason counts only for the same execution: its own rerun and an unannotated original."""
    a1 = first_attempt("capacity")
    tail_jobs = [carry(a1[1], 312, 2), carry(a1[2], 313, 2)]
    own_rerun = att(0, 311, "nophrase", 2)
    instant = att(0, 311, "nophrase", 2)
    instant = stamp(instant, instant[0]["created_at"], instant[0]["created_at"], instant[0]["created_at"])
    # completed_at earlier than only one of created_at and started_at: not a copy (D2)
    copied = carry(a1[0], 311, 2)
    before, after = iso(NOW - 80 * 60), iso(NOW - AGO[2] * 60)
    only_created = stamp(copied, after, before, copied[0]["completed_at"])
    only_started = stamp(copied, before, after, copied[0]["completed_at"])
    # attempt 1 completed in that very second: "not earlier" must then decide, not a missing original
    same_second = [stamp(a1[0], a1[0][0]["created_at"], a1[0][0]["started_at"], instant[0]["completed_at"]),
                   a1[1], a1[2]]
    arms = [
        ("its own rerun, cancelled without the phrase; attempt 1 had it", [a1, [own_rerun] + tail_jobs]),
        ("its own rerun without any annotation", [a1, [(own_rerun[0], None)] + tail_jobs]),
        ("its own rerun cancelled at once (completed = created = started)",
         [same_second, [(instant[0], None)] + tail_jobs]),
        ("completed before created but not before started", [a1, [only_created] + tail_jobs]),
        ("completed before started but not before created", [a1, [only_started] + tail_jobs]),
    ]
    plain = first_attempt("nophrase")
    arms.append(("a copy whose original has no capacity annotation",
                 [plain, [carry(plain[0], 311, 2), carry(plain[1], 312, 2), carry(plain[2], 313, 2)]]))
    # attempt 1 had the reason, shard 0 was rerun (no reason), attempt 3 copies that rerun
    second = [own_rerun] + tail_jobs
    third = [carry(second[0], 321, 3), carry(second[1], 322, 3), carry(second[2], 323, 3)]
    arms.append(("a copy of a rerun without the reason, attempt 1 had it", [a1, second, third]))
    for i, (label, attempts) in enumerate(arms):
        blocked_code(label, history_world("s1474-%d" % i, {300: attempts}), "blocked", "jobs.uncoverable")


def s1475():
    """#1200 AC2: an original that ran, is missing or is not unique gives no cover."""
    def rest(a1, ids=(312, 313), attempt=2):
        return [carry(a1[1], ids[0], attempt), carry(a1[2], ids[1], attempt)]

    ran = first_attempt("cancelled-steps")
    copy_without_steps = carry(ran[0], 311, 2)
    copy_without_steps = (dict(copy_without_steps[0], steps=[],
                               started_at=copy_without_steps[0]["created_at"]), None)
    blocked_code("the original had executed steps", history_world("s1475-ran", {300: [ran, [copy_without_steps]
                 + rest(ran)]}), "blocked", "jobs.started-failed")

    a1 = first_attempt("capacity")
    good = carry(a1[0], 311, 2)
    done = a1[0][0]["completed_at"]
    off_by_one = stamp(a1[0], a1[0][0]["created_at"], a1[0][0]["started_at"], iso(NOW - (AGO[1] - 20) * 60 + 1))
    same_attempt = (dict(a1[0][0], id=309, run_attempt=2), PHRASE)
    other_shard = (dict(a1[0][0], name="macos (1)", id=309), PHRASE)
    failed_zero = (dict(a1[0][0], conclusion="failure"), PHRASE)
    not_a_number = (dict(a1[0][0], run_attempt="1"), PHRASE)
    copy_only = (carry(a1[0], 309, 2)[0], PHRASE)
    twin = (dict(a1[0][0], id=309, run_attempt=2, created_at=iso(NOW - 75 * 60),
                 started_at=iso(NOW - 75 * 60)), PHRASE)
    assert twin[0]["completed_at"] == done
    arms = [
        ("no job with the copy's completed_at (one second off)", [[off_by_one, a1[1], a1[2]]], 2),
        ("the only candidate is not in an earlier attempt", [[same_attempt, a1[1], a1[2]]], 2),
        ("the only candidate is another shard's job", [[other_shard, att(0, 301, "success"), a1[2]]], 2),
        ("the only candidate ended in failure, not cancelled", [[failed_zero, a1[1], a1[2]]], 2),
        ("the only candidate has no integer run_attempt", [[not_a_number, a1[1], a1[2]]], 2),
        ("the only candidate is itself a copy", [[a1[1], a1[2]], [copy_only, a1[1], a1[2]]], 3),
        ("two originals with the same name and completed_at", [a1, [twin, a1[1], a1[2]]], 3),
    ]
    for i, (label, earlier, attempt) in enumerate(arms):
        latest = [carry(a1[0], 331, attempt), carry(a1[1], 332, attempt), carry(a1[2], 333, attempt)]
        w = history_world("s1475-%d" % i, {300: earlier + [latest]})
        codes = ("jobs.uncoverable", "lookup.jobs") if "integer" in label else "jobs.uncoverable"
        blocked_code(label, w, "blocked", codes)
    # the original is in an older run of the head, not in the history of the run that holds the copy
    older = first_attempt("capacity", run_id=299, base=290)
    older_original = (dict(older[0][0], completed_at=done), PHRASE)
    newest = [[a1[1], a1[2]], [good, carry(a1[1], 312, 2), carry(a1[2], 313, 2)]]
    w = history_world("s1475-older", {299: [[older_original, older[1], older[2]]], 300: newest})
    blocked_code("the original is only in an older run", w, "blocked", "jobs.uncoverable")


def s1476():
    """#1200 AC2: a failed or incomplete read of the history or of the run list gives no cover."""
    a1 = first_attempt("capacity")
    a2 = [att(0, 311, "capacity", 2), carry(a1[1], 312, 2), carry(a1[2], 313, 2)]
    older = first_attempt("success", run_id=299, base=290)

    def world(name, attempts=None):
        return history_world("s1476-" + name, {299: [older], 300: attempts or [a1, a2]})

    w = world("control")
    r = verify(w)
    if expect(r, "the same world without a fault", "local-valid", "local.valid"):
        check({"299", "300"} <= set(history_reads(r)),
              "control: the history of both runs was not read (filter=all reads: %s)" % history_reads(r))

    def arm(name, label, code, fail_keys=None, shift=None, attempts=None, edit=None):
        w = world(name, attempts)
        w.s["fail"] = fail_keys or {}
        w.s["total_shift"] = shift or {}
        if edit:
            edit(w)
        blocked_code(label, w, "blocked", code)

    arm("502", "the history read fails", "lookup.jobs",
        {"jobs-all": {"stderr": "HTTP 502: Bad Gateway (https://api.github.com/)", "exit": 1}})
    arm("garbage", "the history read returns no JSON", "lookup.jobs",
        {"jobs-all": {"stdout": "<html>Unicorn!</html>\n", "exit": 0}})
    arm("nolist", "the history read returns no job list", "lookup.jobs",
        {"jobs-all": {"stdout": '{"total_count": 0}\n', "exit": 0}})
    arm("older", "the history read of an older run fails", "lookup.jobs",
        {"jobs-all:299": {"stderr": "HTTP 502: Bad Gateway", "exit": 1}})
    arm("more", "total_count above the jobs returned", "lookup.jobs", shift={"jobs-all": 1})
    arm("less", "total_count below the jobs returned", "lookup.jobs", shift={"jobs-all": -1})

    def without(field):
        def edit(w):
            del w.s["jobs_all"]["300"][1][field]
        return edit

    for field in ("id", "name", "status"):
        arm("no-" + field, "a history job without %s" % field, "lookup.jobs", edit=without(field))

    def bad_steps(w):
        w.s["jobs_all"]["300"][1]["steps"] = "none"

    arm("steps", "a history job whose steps are no list", "lookup.jobs", edit=bad_steps)
    stale = [j for j, _ in a1]
    arm("lacks", "the history lacks the latest jobs' IDs", "lookup.jobs",
        {"jobs-all": {"stdout": json.dumps({"total_count": len(stale), "jobs": stale}) + "\n", "exit": 0}})

    def many(w):
        w.s["jobs_all"]["300"] += [dict(a1[2][0], id=1000 + i) for i in range(101)]

    arm("over100", "more than 100 jobs in the run", "lookup.jobs", edit=many)
    arm("runs", "the run list's total_count is not the number of runs", "lookup.runs", shift={"runs": 1})
    arm("queued", "a queued shard and a failing history read", "lookup.jobs",
        {"jobs-all": {"stderr": "HTTP 502: Bad Gateway", "exit": 1}},
        attempts=[a1, [att(0, 311, "queued:25", 2), a2[1], a2[2]]])
    carried = ac1_attempts()
    arm("copy", "a carried-over copy and a failing history read", "lookup.jobs",
        {"jobs-all": {"stderr": "HTTP 502: Bad Gateway", "exit": 1}}, attempts=carried)


def s1477():
    """#1200 AC3: a shard that started and did not succeed in an earlier attempt is never covered later."""
    def rerun(a1, latest0, attempt=2):
        return [latest0, carry(a1[1], 300 + attempt * 10 + 2, attempt), carry(a1[2], 300 + attempt * 10 + 3,
                                                                                attempt)]

    failed = first_attempt("failed")
    stopped = first_attempt("cancelled-steps")
    green2 = [att(0, 311, "success", 2), carry(failed[1], 312, 2), carry(failed[2], 313, 2)]
    arms = [
        ("failed, then the rerun cancelled for capacity",
         [failed, rerun(failed, att(0, 311, "capacity", 2))]),
        ("failed, then the rerun queued for 20 minutes",
         [failed, rerun(failed, att(0, 311, "queued:20", 2))]),
        ("failed, passed once, then cancelled for capacity",
         [failed, green2, rerun(failed, att(0, 321, "capacity", 3), 3)]),
        ("cancelled with executed steps, then cancelled for capacity",
         [stopped, rerun(stopped, att(0, 311, "capacity", 2))]),
    ]
    for i, (label, attempts) in enumerate(arms):
        r = blocked_code(label, history_world("s1477-%d" % i, {300: attempts}), "blocked", "jobs.started-failed")
        reason = norm(r.f.get("reason", ""))
        check("macos (0)" in reason and re.search(r"hosted rerun", reason),
              "%s: the reason does not name macos (0) and a hosted rerun of that shard as the way out: %s"
              % (label, r.f.get("reason", "")[:300]))
    # a history finding beats a pending shard
    a2 = [att(0, 311, "capacity", 2), att(1, 312, "queued:19", 2), carry(failed[2], 313, 2)]
    blocked_code("an earlier failure beside a shard queued 19 minutes",
                 history_world("s1477-pend", {300: [failed, a2]}), "blocked", "jobs.started-failed")
    # preservation: a shard whose latest job succeeded is not examined
    cap1 = first_attempt("failed", "capacity")
    latest = [att(0, 311, "success", 2), att(1, 312, "capacity", 2), carry(cap1[2], 313, 2)]
    blocked_w = history_world("s1477-green-shard", {300: [cap1, latest]})
    r = verify(blocked_w)
    expect(r, "an earlier failure of a shard whose latest job passed, another shard covered", "local-valid",
           "local.valid")
    w = history_world("s1477-all-green", {300: [failed, green2]})
    r = verify(w)
    expect(r, "an earlier failure, every latest shard green", "hosted-green", "hosted.green")
    check(not history_reads(r), "all latest shards green: the history was read (%s)" % history_reads(r))


def s1478():
    """#1200 AC3: a shard that did not succeed, or still runs, in an older run of the head is not covered."""
    newest = [first_attempt("capacity")]

    def old(kind0, run_id=299, base=290, kind1="success"):
        return first_attempt(kind0, kind1, run_id=run_id, base=base)

    def rerun(a1, kind0, run_id=299, jid=296):
        return [att(0, jid, kind0, 2, run_id=run_id), carry(a1[1], jid + 1, 2), carry(a1[2], jid + 2, 2)]

    failed = old("failed")
    arms = [
        ("an older run failed shard 0", {299: [failed]}, "blocked", "jobs.started-failed"),
        ("an older run failed, then passed on its own rerun", {299: [failed, rerun(failed, "success")]},
         "blocked", "jobs.started-failed"),
        ("an older run is still running shard 0", {299: [old("running")]}, "capacity-pending", "jobs.running"),
        ("an older run's shard 0 is in progress without steps", {299: [old("running-nosteps")]},
         "capacity-pending", "jobs.running"),
        ("the failure is in the oldest of two older runs",
         {298: [old("failed", 298, 280)], 299: [old("success")]}, "blocked", "jobs.started-failed"),
    ]
    for i, (label, older, verdict, code) in enumerate(arms):
        runs = dict(older)
        runs[300] = newest
        blocked_code(label, history_world("s1478-%d" % i, runs), verdict, code)
    queued = [[att(0, 301, "queued:25"), att(1, 302, "success"), att(2, 303, "success")]]
    blocked_code("an older run failed, the newest shard queued 25 minutes",
                 history_world("s1478-queued", {299: [failed], 300: queued}), "blocked", "jobs.started-failed")
    # preservation: other shards, other heads and other events do not block; all green reads no older run
    green_cases = [
        ("an older run failed a shard that is green now", {299: [old("success", kind1="failed")], 300: newest},
         None),
        ("a failed run of another head", {299: [failed], 300: newest}, {299: {"head_sha": evidence().H2}}),
        ("a failed run of a push event", {299: [failed], 300: newest}, {299: {"event": "push"}}),
    ]
    for i, (label, runs, meta) in enumerate(green_cases):
        expect(verify(history_world("s1478-ok%d" % i, runs, meta)), label, "local-valid", "local.valid")
    w = history_world("s1478-all-green", {299: [failed], 300: [first_attempt("success")]})
    r = verify(w)
    expect(r, "every shard of the newest run green", "hosted-green", "hosted.green")
    check(not history_reads(r), "all latest shards green: older runs were read (%s)" % history_reads(r))


def main():
    if not os.path.isfile(MODULE):
        fail("local-macos-evidence.sh is absent at the repository root")
    fn = globals().get("s" + SCEN)
    if fn is None:
        fail("no such scenario")
    else:
        try:
            fn()
        except SetupError as e:
            fail("setup: %s" % e)
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()

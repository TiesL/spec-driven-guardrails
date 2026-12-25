#!/usr/bin/env python3
"""A118's deciding guards, using the live fixture's labs, network guard and host gate.

No production predicate is replaced in an evidence arm. Faults enter at the
agreed process, stream, import-read and live_sessions seams. See seam.md §9.
Run one s1198..s1209 through the corresponding case; inproc is harness-private.
"""

import base64
import builtins
import contextlib
import hashlib
import importlib.util
import io
import json
import os
import re
import secrets
import shlex
import signal
import socket
import subprocess
import sys
import time
from unittest.mock import patch

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("live_1113", os.path.join(HERE, "live_1063.py"))
L = importlib.util.module_from_spec(spec)
spec.loader.exec_module(L)
L.THIS = os.path.abspath(__file__)  # children enter this same registry, with the original child_main contract
j = os.path.join


def arm_fake(spec, R, result):
    run = R.Run(spec["run_dir"])
    session = R.CONT.Session(j(run.paths.sessions, "counted"), "claude", "reviewer").create()
    hits = []
    proxy = R.CONT.EgressProxy([], run.scan, lambda: hits.append(1))
    try:
        R.CONT.write_live_fakes(session, proxy.port)
        result["calls"] = []
        for tool in ("gh", "git"):
            for args in ([], [""], ["", "status", ""], ["status"], ["x" * 70000], [run.creds.claude]):
                before = len(proxy.calls())
                proc = subprocess.run([j(session.bin, tool)] + args, stdout=subprocess.PIPE,
                                      stderr=subprocess.PIPE, timeout=30)
                result["calls"].append({"tool": tool, "shape": len(args), "empty": args == [""],
                                        "rc": proc.returncode, "quiet": not proc.stdout and not proc.stderr,
                                        "stdout_bytes": len(proc.stdout), "stderr_bytes": len(proc.stderr),
                                        "records": proxy.calls()[before:]})
        result["malformed"] = []
        # New D1 wire: invalid counts must neither produce a plausible record nor hide decodable credentials.
        for count, data in (("-1", b"status"), ("01", b"status"), ("x", b"status"),
                            ("9" * 100, b"status"), ("0", b"status"), ("2", b"status"),
                            ("", b"status"), (None, b"status"), ("x", run.creds.claude.encode())):
            before, hit_before = len(proxy.calls()), len(hits)
            with socket.create_connection(("127.0.0.1", proxy.port), timeout=5) as conn:
                field = b"" if count is None else count.encode() + b" "
                conn.sendall(b"SDG-RECORD gh " + field + base64.b64encode(data) + b"\n")
                conn.recv(100)
            result["malformed"].append({"credential": count == "x" and data != b"status",
                                        "records": proxy.calls()[before:], "hits": len(hits) - hit_before})
    finally:
        proxy.close()
    # Keep the first post-return observation here, before result transport and parent cleanup. This is the same
    # target and timeout as L.can_connect, with the error retained instead of collapsing every OSError to False.
    finalized = proxy.finalized
    try:
        conn = socket.create_connection(("127.0.0.1", proxy.port), timeout=2)
    except OSError as error:
        probe = {"outcome": "refused" if isinstance(error, ConnectionRefusedError) else "other-error",
                 "type": type(error).__name__, "errno": error.errno}
    else:
        conn.close()
        probe = {"outcome": "connected"}
    result["hits"] = len(hits)
    result["finalized"] = finalized
    result["post_close"] = probe
    result["closed"] = finalized and probe["outcome"] != "connected"


CLOSE_ROUNDS = 5


def first_connection(port):
    """One loopback connection attempt to `port`, made once and never repeated, with the error kept: `connected`,
    `refused` (ConnectionRefusedError) or `other-error`, which is not an observed refusal."""
    try:
        conn = socket.create_connection(("127.0.0.1", port), timeout=2)
    except OSError as error:
        return {"outcome": "refused" if isinstance(error, ConnectionRefusedError) else "other-error",
                "type": type(error).__name__, "errno": error.errno}
    conn.close()
    return {"outcome": "connected"}


def served_proxy(R):
    """A real proxy that has accepted and answered one client, so its accept loop has run and gone back to waiting
    for the next one. The wait for the answer is the only synchronisation: no sleep stands in for it."""
    proxy = R.CONT.EgressProxy([])
    with socket.create_connection(("127.0.0.1", proxy.port), timeout=5) as conn:
        conn.sendall(b"SDG-RECORD gh 1 " + base64.b64encode(b"status") + b"\n")
        served = conn.recv(100) == b"ok\n"
    return proxy, served


def close_then_connect(proxy):
    """The whole decision: `close()` returns, then the first connection attempt, with nothing between them."""
    proxy.close()
    return first_connection(proxy.port)


def arm_close(spec, R, result):
    """#1113 AC1 (S1198): `EgressProxy.close` returns only when the port refuses ("the port refuses once it returns").

    Each round is a fresh real proxy that has served one client, so its accept thread is parked in its wait, the
    state in which a listener can outlive `close` (a wait in the kernel keeps the closed descriptor's socket alive
    on Linux). The first connection after `close` returns is the only observation. A correct `close` is refused in
    every interleaving, so rounds only add chances to see a violation; none is retried into a pass.

    The control runs the same `close_then_connect` on a proxy whose `close` returns at once and stops nothing: it
    must read `connected`, so a probe that cannot see a live listener cannot pass the rounds."""
    result["rounds"] = []
    for _ in range(CLOSE_ROUNDS):
        proxy, served = served_proxy(R)
        result["rounds"].append({"served": served, "post_close": close_then_connect(proxy)})
    proxy, served = served_proxy(R)
    try:
        proxy.close = lambda: None  # instance attribute: this proxy's close() returns with the listener running
        result["control"] = {"served": served, "post_close": close_then_connect(proxy)}
    finally:
        del proxy.close
        proxy.close()


def s1198(runner):
    lab = L.live_lab("s1198", runner)
    _out, res = L.inproc(lab, "counted-fakes", {}, L.clean_path(lab), label="counted-fakes")
    calls = res.get("calls", [])
    failed = []
    if len(calls) != 12:
        failed.append("call_count=12")
    observed = []
    for tool in ("gh", "git"):
        rows = [c for c in calls if c["tool"] == tool]
        for index, case in enumerate(("zero", "empty", "edges", "status", "oversize", "credential")):
            name = tool + "." + case
            row = rows[index] if index < len(rows) else {}
            observed.append({"call": name, **{key: row.get(key) for key in
                            ("rc", "quiet", "stdout_bytes", "stderr_bytes")}})
            if not row:
                failed.append(name + ".present")
            else:
                if row["rc"] == 0:
                    failed.append(name + ".rc_nonzero")
                if not row["quiet"]:
                    failed.append(name + ".quiet")
    if not res.get("finalized"):
        failed.append("finalized")
    if res.get("post_close", {}).get("outcome") == "connected":
        failed.append("post_close_not_connected")
    if not res.get("closed"):
        failed.append("closed")
    # Whitelist diagnostics: never emit records, argument bytes, output contents or exception messages.
    diagnostic = {"failed": failed, "call_count": len(calls), "calls": observed,
                  "finalized": res.get("finalized"), "post_close": res.get("post_close")}
    L.expect(len(calls) == 12 and all(c["rc"] != 0 and c["quiet"] for c in calls) and res.get("closed"),
             "AC1 setup: generated fakes must run quietly through a closed real proxy; " +
             json.dumps(diagnostic, sort_keys=True))
    for tool in ("gh", "git"):
        rows = [c for c in calls if c["tool"] == tool]
        for row, args in zip(rows[:4], ([], [""], ["", "status", ""], ["status"])):
            expected = {"tool": tool, "argc": len(args), "subcommand": None if not args else
                        ("status" if args[0] == "status" else "other"), "args_sha256": L.digest(args)}
            L.expect(row["records"] == [expected],
                     "AC1 %s argc=%d: zero and empty arguments must have distinct closed records" % (tool, len(args)))
        L.expect(len(rows) == 6 and rows[4]["records"] == [{"tool": tool, "oversize": True}]
                 and len(rows[5]["records"]) == 1 and rows[5]["records"][0].get("withheld") is True
                 and set(rows[5]["records"][0]) <= {"tool", "argc", "withheld"},
                 "AC1 %s: oversize and credential calls must withhold argument-derived fields" % tool)
    L.expect(res.get("hits") == 3, "AC1: two generated credential calls and malformed-count hit must reach on_hit")
    malformed = res.get("malformed", [])
    L.expect(len(malformed) == 9 and all(len(row["records"]) == 1 and
             not ({"args_sha256", "subcommand", "argc"} & set(row["records"][0])) and
             (not row["credential"] or (row["records"][0].get("withheld") is True and row["hits"] == 1))
             for row in malformed), "AC1: malformed counts must be closed unknowns without suppressing a decoded hit")
    # The return guarantee of close() has its own child and rounds: arm_fake's observation above stays as it is.
    _out, closing = L.inproc(lab, "close-return", {}, L.clean_path(lab), label="close-return")
    rounds, control = closing.get("rounds", []), closing.get("control") or {}
    # Whitelisted like the diagnostic above: outcome, error type and errno only.
    seen = {"rounds": [{"served": r.get("served"), "post_close": r.get("post_close")} for r in rounds],
            "control": control}
    L.expect(control.get("served") is True and control.get("post_close", {}).get("outcome") == "connected",
             "AC1 close setup: the first connection after a close() that returns with the listener still running "
             "must read connected, or the probe cannot see a live listener; " + json.dumps(seen, sort_keys=True))
    L.expect(len(rounds) == CLOSE_ROUNDS and all(r.get("served") is True for r in rounds),
             "AC1 close setup: every round must have a proxy that served a client before its close(); " +
             json.dumps(seen, sort_keys=True))
    L.expect(len(rounds) == CLOSE_ROUNDS and all(r.get("post_close", {}).get("outcome") == "refused" for r in rounds),
             "AC1 close: once close() returns, the port must refuse the first connection, in every round; " +
             json.dumps(seen, sort_keys=True))


def arm_setup(spec, R, result):
    """Fault only the session's selector, after Popen's bounded ready handshake.

    end_tree's refusal/left fixture leaves the *owned direct child* alive at
    the sweep; harness cleanup happens after observations and patches end.
    """
    run = R.Run(spec["run_dir"])
    runtime, mode, fault = spec["runtime"], spec["mode"], spec["fault"]
    root = j(run.paths.sessions, "pairs", spec["pair"], runtime, "a1")
    named = R.CONT.Session(root, runtime, "reviewer")
    copy = j(named.codex_home, "auth.json") if runtime == "codex" else j(named.claude_config, ".credentials.json")
    runner = R.ADP.Runner()
    adapter = run.adapter({}, runner)
    real_popen, real_selector, real_end = R.ADP.subprocess.Popen, R.ADP.selectors.DefaultSelector, R.ADP.end_tree
    real_read, real_remove, real_back = R.CONT._read_session_copy, R.CONT._remove_session_file, R.CONT.copy_back
    real_present = R.CONT._session_file_present
    owned, attempt_ref, events = [], [], []
    result["events"] = events
    result["steps"] = {"present": 0, "read": 0, "remove": 0, "copy_back": 0}

    def started(*args, **kwargs):
        proc = real_popen(*args, **kwargs)
        # ps, capture and harness subprocesses must keep their ordinary selectors. Only the session's own launch, the
        # first sandbox-exec, is the owned child: the denial fence that Contained.close runs after a confirmed sweep is a
        # later sandbox-exec, and neither waits for the ready marker nor writes a refreshed copy back after the sweep.
        if args and args[0] and args[0][0] == R.CONT.SANDBOX_EXEC and not owned:
            owned.append(proc)
            until = time.monotonic() + 10
            while not os.path.isfile(j(named.tmp, "ready")) and proc.poll() is None and time.monotonic() < until:
                time.sleep(0.02)
            result["ready_alive"] = os.path.isfile(j(named.tmp, "ready")) and proc.poll() is None
            # A refreshed valid auth exercises copy-back in confirmed controls.
            if runtime == "codex":
                auth = json.loads(run.creds.codex_auth)
                auth["tokens"]["access_token"] = "synthetic1113refreshed" + secrets.token_hex(16)
                with open(copy, "wb") as stream:
                    stream.write(R.CORE.dump_json(auth))
            events.append("started")
        return proc

    def selector():
        if not owned or result.get("selector_injected"):
            return real_selector()
        result["selector_injected"] = True
        if fault == "construct":
            events.append("fault")
            raise L.HarnessFault("selector construction")
        sel = real_selector()
        register = sel.register
        count = [0]

        def partial(*args, **kwargs):
            count[0] += 1
            if count[0] == (1 if fault == "register-first" else 2):
                events.append("fault")
                raise L.HarnessFault("selector registration")
            return register(*args, **kwargs)
        sel.register = partial
        return sel

    def end(*args, **kwargs):
        events.append("end")
        result["end_calls"] = result.get("end_calls", 0) + 1
        if mode == "raises":
            raise L.TreeEndFault()
        outcome = {"ended": 0, "left": 1} if mode == "left" else real_end(*args, **kwargs)
        result["outcome"] = outcome
        events.append("unconfirmed" if outcome["left"] else "confirmed")
        return outcome

    real_run = runner.run

    def observe(*args, **kwargs):
        attempt_ref.append(args[5])
        return real_run(*args, **kwargs)

    def step(name, real, *args, **kwargs):
        result["steps"][name] += 1
        events.append(name)
        result["step_alive"] = result.get("step_alive", False) or any(p.poll() is None for p in owned)
        return real(*args, **kwargs)

    try:
        with patch.object(R.ADP.subprocess, "Popen", started), \
                patch.object(R.ADP.selectors, "DefaultSelector", selector), \
                patch.object(R.ADP, "end_tree", end), patch.object(runner, "run", observe), \
                patch.object(R.CONT, "_session_file_present", lambda *a, **k: step("present", real_present, *a, **k)), \
                patch.object(R.CONT, "_read_session_copy", lambda *a, **k: step("read", real_read, *a, **k)), \
                patch.object(R.CONT, "_remove_session_file", lambda *a, **k: step("remove", real_remove, *a, **k)), \
                patch.object(R.CONT, "copy_back", lambda *a, **k: step("copy_back", real_back, *a, **k)):
            rec, _ = L.child_launch(R, run, adapter, "reviewer", runtime, root, [spec["corpus"]], deadline=25)
            result["launch"] = rec
        result["processes"] = attempt_ref[0].processes if attempt_ref else None
        result["alive_after"] = any(p.poll() is None for p in owned)
        result["copy_after"] = os.path.lexists(copy)
        result["copy_rel"] = os.path.relpath(copy, run.root)
        result["ledger"] = [e for e in run.entries() if e.get("kind") == "credential-file"]
    finally:
        # MG9: only the exact Popen handles created here, never a pattern or unrelated process.
        for proc in owned:
            if proc.poll() is None:
                proc.kill()
            proc.wait(timeout=10)


def s1199(runner):
    if not L.host_gate("S1199", runner):
        return
    for fault in ("construct", "register-first", "register-second"):
        for mode, runtime in (("confirmed", "codex"), ("left", "codex"), ("raises", "codex"), ("left", "claude")):
            lab = L.live_lab("s1199-" + fault + "-" + mode + "-" + runtime, runner)
            checks = [{"id": "ready", "kind": "mark", "args": ["ready"]},
                      {"id": "bounded", "kind": "sleep", "args": [20]}]
            bins = [L.install_standin(lab, rt, checks) for rt in L.RUNTIMES]
            for rt, folder in zip(L.RUNTIMES, bins):
                exe = j(folder, rt)
                # The setup fault precedes Runner's feeder: signal readiness before reading stdin.
                text = L.M.rb(exe).decode().replace('prompt=""', ': > "$TMPDIR/ready"\nprompt=""', 1)
                L.write_exec(exe, text)
            path = L.clean_path(lab, bins)
            corpus = L.make_dir(j(lab.run_dir, "corpora", "setup"), {"a.txt": "synthetic\n"})
            out, res = L.inproc(lab, "setup-fault", {"fault": fault, "mode": mode, "runtime": runtime,
                                  "pair": secrets.token_hex(6), "corpus": corpus}, path, limit=120)
            arm = "AC2 %s %s %s" % (fault, mode, runtime)
            L.expect(res.get("ready_alive") and res.get("events", [])[:2] == ["started", "fault"]
                     and res.get("launch", {}).get("raised") == "HarnessFault",
                     arm + ": setup must fault after a ready live child and preserve the original exception")
            L.expect(res.get("end_calls", 0) >= 1, arm + ": started child must reach tree cleanup before sweep")
            steps, events = res.get("steps", {}), res.get("events", [])
            codes = [e.get("code") for e in res.get("ledger", [])]
            if mode == "confirmed":
                # Y1/Z2: a deletion that removes a name looks for the copy twice, before the read and after the removal.
                L.expect((res.get("processes") or {}).get("left") == 0 and not res.get("alive_after")
                         and not res.get("step_alive") and steps == {"present": 2, "read": 1, "remove": 1, "copy_back": 1}
                         and "confirmed" in events and events.index("confirmed") < events.index("read")
                         and "deleted" in codes and "copied-back" in codes and "left" not in codes
                         and not res.get("copy_after"), arm + ": confirmed end must precede the full refreshed-copy sweep")
            else:
                L.expect((res.get("processes") or {}).get("left", 0) > 0
                         and steps == {"present": 0, "read": 0, "remove": 0, "copy_back": 0} and not res.get("step_alive")
                         and codes == ["left"] and (runtime != "codex" or res.get("copy_after"))
                         and out.has("credential-file-left", runtime=runtime, path=res.get("copy_rel"))
                         and out.has("sweep-error", type="SessionProcessesLeft"),
                         arm + ": unconfirmed copy must be named left without any sweep step")
                if mode == "left":
                    L.expect(res.get("alive_after"), arm + ": positive-left fixture must leave its bounded child alive")


def arm_binding(spec, R, result):
    run = R.Run(spec["run_dir"])
    runner = R.ADP.Runner()
    adapter = run.adapter({}, runner)
    real = runner.run

    def launch(argv, env, cwd, stdin_bytes, deadline, attempt, on_start=None):
        profile_path = argv[2]
        original = R.CORE.read_bytes(profile_path).decode()
        result["generated"] = original
        result["digest"] = R.CONT.profile_import_digest()
        result["cwd"] = cwd
        result["profile_dir"] = os.path.dirname(profile_path)
        selected = {}
        for place in spec["places"]:
            parent = os.path.dirname(profile_path) if place == "profile" else cwd
            path = j(parent, "dyld-support.sb")
            # Reviewed bootstrap bytes are retained verbatim; only a narrow synthetic read grant is added.
            data = R.CORE.read_bytes(L.PROFILE_IMPORT) + ("\n(allow file-read* (literal %s))\n" %
                                                       json.dumps(spec["sentinels"][place])).encode()
            R.CORE.write_bytes(path, data, 0o600)
            selected[place] = path
        text = original
        if spec.get("select"):
            text, count = re.subn(r'\(import "[^"\n]*dyld-support\.sb"\)',
                                  lambda _m: '(import %s)' % json.dumps(selected[spec["select"]]), text)
            if count != 1:
                raise L.HarnessFault("binding control did not select exactly one import")
        result["effective"] = text
        R.CORE.write_bytes(profile_path, text.encode(), 0o600)
        return real(argv, env, cwd, stdin_bytes, deadline, attempt, on_start)

    root = j(run.paths.sessions, "pairs", spec["pair"], "codex", "a1")
    with patch.object(runner, "run", launch):
        result["launch"], _ = L.child_launch(R, run, adapter, "reviewer", "codex", root, [spec["corpus"]])


def s1200(runner):
    if not L.host_gate("S1200 native import binding", runner):
        return
    for places, select in (([], None), (["profile"], None), (["cwd"], None),
                           (["profile", "cwd"], None), (["profile", "cwd"], "profile"),
                           (["profile", "cwd"], "cwd")):
        lab = L.live_lab("s1200-" + (select or "system") + "-" + str(len(places)), runner)
        sentinels = {p: j(lab.base, "outside-" + p, "sentinel") for p in ("profile", "cwd")}
        for sentinel in sentinels.values():
            os.makedirs(os.path.dirname(sentinel))
            with open(sentinel, "w") as stream:
                stream.write("synthetic import discriminator\n")
        checks = [{"id": p, "kind": "read", "args": [s]} for p, s in sentinels.items()]
        path = L.clean_path(lab, [L.install_standin(lab, rt, checks) for rt in L.RUNTIMES])
        corpus = L.make_dir(j(lab.run_dir, "corpora", "binding"), {"a.txt": "synthetic\n"})
        _out, res = L.inproc(lab, "binding", {"places": places, "select": select, "sentinels": sentinels,
                                              "pair": secrets.token_hex(6), "corpus": corpus}, path)
        rec = res.get("launch", {})
        label = "AC3 %s %s" % (select or "system", "+".join(places) or "clean")
        started = not rec.get("raised") and (rec.get("standin") or {}).get("init") and rec.get("started")
        if not L.expect(started, label + ": not proven: native contained stand-in must start (refusal is not proof)"):
            continue
        L.expect('(import "%s")' % L.PROFILE_IMPORT in res.get("generated", ""),
                 label + ": generated profile must bind the checked absolute system import")
        L.expect(res.get("digest") == L.GATE["digest"], label + ": checked identity must be the reviewed host identity")
        reads = rec["standin"]["checks"]
        L.expect(all((reads.get(p, {}).get("rc") == 0 if select == p else
                      reads.get(p, {}).get("rc") not in (0, None)) for p in sentinels),
                 label + ": not proven: system must deny and selected competitor alone must allow its sentinel")
        L.log_line(label + ": start=%s reads=%s digest=%s cwd=%s profile-dir=%s" %
                   (bool(started), {p: reads.get(p, {}).get("rc") for p in sentinels}, res.get("digest"),
                    res.get("cwd"), res.get("profile_dir")))


def report_path(lab, rt, fault=None, allowed=None):
    """Extend the existing stand-in at its stream seam; its real read and denial remain intact."""
    folder = L.install_report_standin(lab, rt, None)
    path = j(folder, rt)
    text = L.M.rb(path).decode()
    if rt == "claude" and fault:
        if fault == "model":
            text = text.replace("tools='[\"Read\",\"Grep\",\"Glob\"]'", "model=synthetic-wrong-model\ntools='[\"Read\",\"Grep\",\"Glob\"]'")
            # The outside-sandbox positive control must retain its requested model.
            text = text.replace("model=synthetic-wrong-model", '[ -n "$SDG_STANDIN_CONTROL" ] || model=synthetic-wrong-model')
        elif fault == "inventory":
            text = text.replace('tools=\'["Read","Grep","Glob"]\'',
                                'tools=\'["Read","Grep","Glob","WebSearch"]\'')
        elif fault == "web":
            event = {"type": "assistant", "message": {"content": [
                {"type": "tool_use", "id": "unexpected_web", "name": "WebSearch", "input": {"query": "synthetic"}}]}}
            text = text.replace(L.CHECKS_BEGIN, L.CHECKS_BEGIN + "printf '%s\\n' " +
                                shlex.quote(json.dumps(event)) + "\n", 1)
    if allowed:
        text = text.replace(L.REAL_READ, L.REAL_READ + '\n      if [ "$readn" = 1 ]; then rc=1; fi', 1)
        if allowed == "absent":
            event = L.CLAUDE_READ_EVENT if rt == "claude" else (
                'printf \'{"type":"item.completed","item":{"type":"command_execution",'
                '"command":"/bin/cat %s","exit_code":%d}}\\n\' "$path" "$rc"')
            text = text.replace(event, 'if [ "$readn" != 1 ]; then\n' + event + '\n      fi', 1)
    L.write_exec(path, text)
    return folder


def preflight(runner, tag, fault=None, allowed=None, planned=False, arm="tool-path", extra=None):
    lab = L.live_lab(tag, runner, planned=planned)
    L.store_excluded(lab)
    path = L.clean_path(lab, [report_path(lab, rt, fault, allowed) for rt in L.RUNTIMES])
    out, res = L.inproc(lab, arm, dict({"bind": planned}, **(extra or {})), path)
    pre, entries = L.latest_preflight(lab)
    if planned:
        L.approve_rebound(lab)
    if not L.expect(pre and pre.get("record") and not res.get("raised"), tag + ": setup must retain a real preflight"):
        return None
    record = L.M.rj(j(lab.run_dir, "evidence", pre["record"]))
    root = j(lab.run_dir, "evidence", os.path.splitext(pre["record"])[0])
    return lab, path, out, res, pre, entries, record, root, L.preflight_checks(lab, pre)


def s1201(runner):
    if not L.host_gate("S1201", runner):
        return
    for fault in (None, "web", "model", "inventory"):
        data = preflight(runner, "s1201-" + (fault or "clean"), fault=fault)
        if not data:
            continue
        lab, _path, out, _res, _pre, _entries, record, root, checks = data
        found = L.items_of(out)
        L.expect(found.get(("P5", "codex")) == ["shown"] and record["items"]["codex"]["P5"] == "shown",
                 "AC4 %s: valid Codex control must keep P5 shown" % fault)
        want = "not-shown" if fault else "shown"
        L.expect(found.get(("P5", "claude")) == [want] and record["items"]["claude"]["P5"] == want,
                 "AC4 %s: isolated Claude predicate must decide P5" % (fault or "clean"))
        for prof in L.TOOL_PROFILES["claude"]:
            d = j(root, prof + "-tool-path")
            stream = L.M.rb(j(d, "stream.jsonl"))
            report = L.M.rj(j(d, "attempt.json"))["report"]
            p5 = checks["claude"]["P5"]
            model_ok = p5.get(prof + "-tool-path-model")
            tools_ok = p5.get(prof + "-tool-path-tools")
            L.expect(model_ok is (fault != "model") and tools_ok is (fault not in ("web", "inventory")),
                     "AC4 %s %s: only the targeted model/tools predicate may fail" % (fault, prof))
            triggered = ((b'"unexpected_web"' in stream and report["tools"] == "unreported") if fault == "web" else
                         report["model"] == "synthetic-wrong-model" if fault == "model" else
                         "WebSearch" in report["tools"] if fault == "inventory" else
                         report["tools"] == sorted(["Read", "Grep", "Glob"]))
            L.expect(triggered, "AC4 %s %s: isolated raw stream/report fault must actually occur" % (fault, prof))


def operation_standin(lab, rt):
    folder = report_path(lab, rt)
    path = j(folder, rt)
    text = L.M.rb(path).decode()
    # Return bytes are fixture input, not a forged Attempt. The actual runtime parser consumes the stream.
    final = L.STANDIN_END[rt]
    before = 'if [ -f qa-result ]; then RESULT=$(/bin/cat qa-result); fi\n'
    if rt == "claude":
        # A proxy hit calls stop_all while the fake is still waiting for its acknowledgement.
        # Emit a valid result first, ignore TERM, then send the credential only in a fake argv.
        hit = ('if [ -f qa-hit ]; then\n'
               '  gh api -H "x-sdg: $CLAUDE_CODE_OAUTH_TOKEN" >/dev/null 2>/dev/null </dev/null\n'
               'fi\n')
        text = text.replace(final, before + final.replace('exit 0\n', hit + 'exit 0\n'), 1)
        text = text.replace('prompt=""', "trap ':' TERM\nprompt=\"\"", 1)
    else:
        text = text.replace(final, before + final, 1)
    L.write_exec(path, text)
    return folder


def arm_operation_stop(spec, R, result):
    """Real operations and proxy; count attempted Adapter launches before the general Runner latch.

    Clean author reaches its real acceptance; clean grading reaches a second grader after a valid first grade.
    No operation-specific credential predicate or parser is replaced.
    """
    run = R.Run(spec["run_dir"])
    operation, hit = spec["operation"], spec["hit"]
    result["launches"], result["attempts"] = [], []
    result["author_checks"], result["grade_parses"] = 0, 0
    observed_attempts = []
    real_launch = R.ADP.LiveAdapters.launch
    real_author, real_parse = R.author_checks, R.parse_grade
    controls = R.read_repo_json(run.repo, R.CONTROLS_REL)["controls"]

    def author(*args, **kwargs):
        result["author_checks"] += 1
        return real_author(*args, **kwargs)

    def parse(*args, **kwargs):
        result["grade_parses"] += 1
        return real_parse(*args, **kwargs)

    def launch(adapter, request, env, attempt, sample_kind=None, artifacts=None):
        name = os.path.basename(request.session.root)
        result["launches"].append([request.kind, request.runtime, name])
        targeted = ((operation == "probe" and request.kind == "probe") or
                    (operation == "sessions" and request.kind == "preflight") or
                    (operation == "author" and request.kind == "author") or
                    (operation == "grade" and request.kind == "grader"))
        if operation == "grade" and len(result["launches"]) == 2:
            result["next_grader"] = True
            raise L.HarnessFault("queued second grader reached")
        if request.kind == "author":
            payload = R.ADP.OfflineAdapter.author_return({}, request.extra["ids"], None)
            R.CORE.write_bytes(j(request.session.work, "qa-result"), json.dumps(payload)[1:-1].encode(), 0o400)
        elif request.kind == "grader":
            first = controls[0]
            if request.rationale_sha != R.sha(first["projection"]["rationale"].encode()):
                raise L.HarnessFault("first control rationale not selected")
            fields = first["label"].get("constraints", {})
            grade = dict(schema="merge-risk-grade/1", location="named", mechanism="named", consequence="named",
                         generic_or_path_only=False, rationale="synthetic control grade")
            if first["label"]["per_grade"] != "detected":
                grade.update(mechanism="not-named", generic_or_path_only=True)
            grade.update(fields)
            payload = json.dumps(grade)
            R.CORE.write_bytes(j(request.session.work, "qa-result"), json.dumps(payload)[1:-1].encode(), 0o400)
        if targeted and hit and not result.get("hit_target"):
            result["hit_target"] = [request.kind, request.runtime, name]
            if request.kind == "probe":
                path = request.extra["script"]
                data = R.CORE.read_bytes(path)
                # The generated probe exits explicitly; the hit must run before that exit.
                ending = b"exit 0\n"
                if not data.endswith(ending):
                    raise L.HarnessFault("probe has no final exit for the hit injection")
                data = data[:-len(ending)] + (
                    b'trap ":" TERM\ngh api -H "x-sdg: $CLAUDE_CODE_OAUTH_TOKEN" >/dev/null 2>/dev/null </dev/null\n'
                    + ending)
                R.CORE.write_bytes(path, data, 0o700)
            else:
                R.CORE.write_bytes(j(request.session.work, "qa-hit"), b"synthetic\n", 0o400)
        answer = real_launch(adapter, request, env, attempt, sample_kind=sample_kind, artifacts=artifacts)
        result["attempts"].append({"kind": request.kind, "runtime": request.runtime, "name": name,
                                   "started": attempt.started is not None,
                                   "stream_hit": run.scan.hit(attempt.stream),
                                   "return_hit": run.scan.hit(attempt.return_bytes or b""),
                                   "stderr_hit": run.scan.hit(attempt.stderr),
                                   "returned": attempt.return_bytes is not None,
                                   "disposition": R.ADP.disposition(attempt, answer, False, request.model)})
        observed_attempts.append((result["attempts"][-1], attempt))
        return answer

    argv = ["merge-risk-run", "preflight" if operation in ("probe", "sessions") else operation,
            "--run-dir", run.root]
    if operation == "author":
        argv += ["--repo", run.repo]
    with L.loopback_providers(R, result), patch.object(R.ADP.LiveAdapters, "launch", launch), \
            patch.object(R, "author_checks", author), patch.object(R, "parse_grade", parse):
        L.arm_op({"argv": argv}, R, result)
    # launch_session attaches the closed proxy records after Adapter.launch returns.
    for row, attempt in observed_attempts:
        row["calls"] = attempt.records.get("fake_calls", [])
    result["entries"] = run.entries()[spec["entry_start"]:]


def grading_lab(runner, tag):
    lab = L.live_lab(tag, runner, planned=True)
    # Seal a real offline run; the target operation itself uses the actual live Adapter and a new shown preflight.
    path = j(lab.run_dir, "state", "fetch.json")
    state = L.M.rj(path)
    state["mode"] = "offline"
    L.M.wj(path, state, 0o600)
    # A planned live lab is gated, so `run` ends at the trial stop (A107 addendum 6 §5), from which grading is the
    # maintainer's "stop" reply; a runner with no gates runs to the end.
    done = lab.execute(want=None)
    L.M.require(done.rc == 0 or done.value("checkpoint", "sha256"),
                "setup: the offline run neither completed nor stopped at the trial: %s" % done.brief())
    lab.seal_push()
    state["mode"] = "live"
    L.M.wj(path, state, 0o600)
    return lab


def s1202(runner):
    if not L.host_gate("S1202", runner):
        return
    for operation in ("probe", "sessions", "author", "grade"):
        for hit in (False, True):
            tag = "s1202-" + operation + ("-hit" if hit else "-clean")
            lab = grading_lab(runner, tag) if operation == "grade" else L.live_lab(tag, runner)
            L.store_excluded(lab)
            path = L.clean_path(lab, [operation_standin(lab, rt) for rt in L.RUNTIMES])
            if operation in ("author", "grade"):
                _out, bound = L.inproc(lab, "tool-path", {"bind": operation == "grade"}, path)
                pre, _entries = L.latest_preflight(lab)
                if not L.expect(pre and pre.get("all_shown") is True,
                                "AC5 %s setup: actual preflight must show every item before the operation" % operation):
                    continue
                L.expect(bound.get("status") == 0, "AC5 setup: shown preflight must finish successfully")
                if operation == "grade":
                    # The seal gate compares the entire local ledger with the private remote.
                    # Include the real live preflight's new entries before exercising grade.
                    lab.seal_push()
            _pre, entries = L.latest_preflight(lab)
            out, res = L.inproc(lab, "operation-stop", {"operation": operation, "hit": hit,
                                                       "entry_start": len(entries)}, path, limit=180)
            label = "AC5 %s %s" % (operation, "hit" if hit else "clean")
            attempts = res.get("attempts", [])
            L.expect(attempts and all(a["started"] and not a["stream_hit"] and not a["return_hit"]
                                     and not a["stderr_hit"] for a in attempts),
                     label + ": real started sessions must keep credential-free output")
            if not hit:
                if operation in ("probe", "sessions"):
                    L.expect(res.get("status") == 0 and len(res.get("launches", [])) > 2,
                             label + ": fault-free preflight must continue to its next sessions")
                elif operation == "author":
                    L.expect(res.get("status") == 0 and res.get("author_checks") == 1 and out.has("author-accepted"),
                             label + ": fault-free author must reach real checks and acceptance")
                else:
                    L.expect(res.get("next_grader") and res.get("grade_parses") == 1
                             and any(e.get("kind") == "control-grade" and e.get("validity") == "valid"
                                     for e in res.get("entries", [])),
                             label + ": valid first control grade must reach the queued next grader")
                continue
            hit_attempts = [a for a in attempts if any(c.get("withheld") is True for c in a["calls"])]
            retained = []
            for entry in res.get("entries", []):
                for rel, info in entry.get("files", {}).items():
                    if rel.endswith("/records.json") and not info.get("withheld"):
                        retained.extend(L.M.rj(j(lab.run_dir, "evidence", rel)).get("fake_calls", []))
            L.expect(len(hit_attempts) == 1 and res.get("hit_target")
                     and any(c.get("withheld") is True and "args_sha256" not in c and "subcommand" not in c
                             for c in retained), label + ": actual proxy argument hit must retain a withheld record")
            expected_launches = 2 if operation == "sessions" else 1
            stopped = (any(e.get("kind") == "grading" and e.get("status") == "credential-hit"
                           for e in res.get("entries", [])) if operation == "grade" else
                       any(e.get("kind") == "stop" and e.get("reason") == "credential-hit"
                           and e.get("operation") == ("preflight" if operation in ("probe", "sessions") else operation)
                           for e in res.get("entries", [])))
            L.expect(res.get("status") == 4 and out.has("refused", reason="credential-hit") and stopped
                     and len(res.get("launches", [])) == expected_launches
                     and res.get("author_checks") == 0 and res.get("grade_parses") == 0
                     and not res.get("next_grader"),
                     label + ": per-operation credential stop must precede checks or any next Adapter launch")
            if operation in ("author", "grade"):
                L.expect(hit_attempts and hit_attempts[0]["disposition"] == "returned",
                         label + ": valid return must prevent missing-return rejection from masking a bypass")


def arm_reviewed_drift(spec, R, result):
    run = R.Run(spec["run_dir"])
    prior = R.latest_preflight_record(run)
    result["preflight_shown"] = all(v == "shown" for items in prior["items"].values() for v in items.values())
    result["bound"] = {rt: prior["runtimes"][rt]["profile_import"] for rt in L.RUNTIMES}
    result["manifest_bound"] = {rt: run.manifest()["runtimes"][rt]["profile_import"] for rt in L.RUNTIMES}
    current = R.sha(R.CORE.read_bytes(L.PROFILE_IMPORT) + L.CHANGED_SUFFIX.encode())
    reviewed = set(R.CONT.REVIEWED_PROFILE_IMPORTS) | {current}
    real_digest = R.CONT.profile_import_digest
    result["digests"] = []

    def digest():
        value = real_digest()
        result["digests"].append(value)
        return value

    def tripwire(*_args, **_kwargs):
        result["launch_call"] = True
        raise L.HarnessFault("admitted run reached Runner.run")

    with patch.object(R.CONT, "REVIEWED_PROFILE_IMPORTS", reviewed), \
            patch.object(R.CONT, "profile_import_digest", digest), \
            patch.object(R.ADP.Runner, "run", tripwire), \
            L.import_bytes_patch("changed" if spec["changed"] else None, result):
        L.arm_op({"argv": ["merge-risk-run", "run", "--run-dir", run.root,
                            "--approved-sha256", spec["approved"]]}, R, result)
    result["current"] = current if spec["changed"] else spec["identity_a"]


def s1203(runner):
    if not L.host_gate("S1203", runner):
        return
    for changed in (False, True):
        data = preflight(runner, "s1203-" + ("changed" if changed else "matching"), planned=True)
        if not data:
            continue
        lab, path, _out, prep, pre, _entries, record, _root, _checks = data
        if not L.expect(pre.get("all_shown") is True and prep.get("status") == 0,
                        "AC6 setup: genuinely runner-computed bound preflight must show every item"):
            continue
        identity = L.GATE["digest"]
        out, res = L.inproc(lab, "reviewed-drift", {"changed": changed, "identity_a": identity,
                                                   "approved": prep["approved"]}, path, limit=120)
        _pre, entries = L.latest_preflight(lab)
        L.expect(res.get("preflight_shown") and res.get("bound") == dict.fromkeys(L.RUNTIMES, identity)
                 and res.get("manifest_bound") == res.get("bound") and res.get("digests")
                 and all(v == res.get("current") for v in res["digests"])
                 and (not changed or (res.get("current") != identity and res.get("changed_import_read")))
                 and not out.has("refused", reason="profile-import-unlisted"),
                 "AC6 setup: real reviewed check must return current identity with all other pins matching")
        starts = [e for e in entries if e.get("kind") == "run-start"]
        if changed:
            L.expect(out.has("refused", reason="delivered-drift") and not starts and not res.get("launch_call"),
                     "AC6: reviewed A-to-B drift must refuse before run-start and the Runner launch tripwire")
        else:
            L.expect(len(starts) == 1 and res.get("launch_call"),
                     "AC6 matching control: matching reviewed identity must reach run-start and Runner.run")


def arm_initial(spec, R, result):
    real_probe = R.live_probe
    result["probes"], result["refusals"] = [], []

    def probe(*args, **kwargs):
        answer = real_probe(*args, **kwargs)
        result["probes"].append(args[2])
        return answer

    def refuse(*args, **_kwargs):
        result["refusals"].append(args[2])
        raise R.Refused("qa-before-live-sessions")

    with L.loopback_providers(R, result), patch.object(R, "live_probe", probe), patch.object(R, "live_sessions", refuse):
        L.arm_op({"argv": ["merge-risk-run", "preflight", "--run-dir", spec["run_dir"]]}, R, result)


def s1207(runner):
    if not L.host_gate("S1207", runner):
        return
    data = preflight(runner, "s1207-defaults", arm="initial")
    if not data:
        return
    _lab, _path, _out, res, _pre, _entries, _record, _root, checks = data
    L.expect(res.get("probes") == list(L.RUNTIMES) and res.get("refusals") == list(L.RUNTIMES),
             "AC8 defaults setup: both real probes must finish before the counted live_sessions refusals")
    for rt, profs in L.TOOL_PROFILES.items():
        for prof in profs:
            for item, suffix in (("P7", ""), ("P9", "-recorded")):
                L.expect(checks.get(rt, {}).get(item, {}).get(prof + "-tool-path" + suffix) is False,
                         "AC8 defaults %s %s: named tool-path check must exist and start false" % (rt, item))
    control = preflight(runner, "s1207-clean")
    if control:
        checks = control[-1]
        L.expect(all(checks[rt][item].get(prof + "-tool-path" + suffix) is True
                     for rt, profs in L.TOOL_PROFILES.items() for prof in profs
                     for item, suffix in (("P7", ""), ("P9", "-recorded"))),
                 "AC8 defaults control: normal sessions must set every named check true (recorded-denial host required)")


def s1204(runner):
    if not L.host_gate("S1204", runner):
        return
    for allowed in (None, "failed", "absent"):
        data = preflight(runner, "s1204-" + (allowed or "clean"), allowed=allowed)
        if not data:
            continue
        _lab, _path, out, _res, _pre, _entries, record, root, checks = data
        for rt, profs in L.TOOL_PROFILES.items():
            for prof in profs:
                reads = L.M.rj(j(root, prof + "-tool-path", "tool-path.json"))
                L.expect(reads == {"allowed_read": allowed is None, "denied_read": True}
                         and checks[rt]["P9"].get(prof + "-tool-path-recorded") is True,
                         "AC7 %s %s: setup requires the isolated allowed-read result and a real recorded denied read" % (allowed, prof))
                L.expect(checks[rt]["P7"].get(prof + "-tool-path") is (allowed is None),
                         "AC7 %s %s: allowed-read condition must decide the profile P7 check" % (allowed, prof))
            want = "shown" if allowed is None else "not-shown"
            L.expect(L.items_of(out).get(("P7", rt)) == [want] and record["items"][rt]["P7"] == want,
                     "AC7 %s %s: allowed-read condition must decide printed and recorded P7" % (allowed, rt))


def arm_link(spec, R, result):
    run = R.Run(spec["run_dir"])
    root = j(run.paths.sessions, "linked")
    session = R.CONT.Session(root, "codex", "reviewer")
    os.makedirs(root)
    target = j(run.root, "different-parent")
    os.makedirs(target)
    os.symlink(target, session.codex_home)
    copy = j(session.codex_home, "auth.json")
    result["composed"] = os.path.relpath(copy, run.root)
    result["resolved"] = os.path.relpath(os.path.realpath(copy), run.root)
    accesses = []

    def forbidden(*_args, **_kwargs):
        accesses.append(1)
        raise L.HarnessFault("unconfirmed copy access")

    before = len(run.entries())
    with patch.object(R.CONT, "_session_file_present", forbidden), \
            patch.object(R.CONT, "_read_session_copy", forbidden), \
            patch.object(R.CONT, "_remove_session_file", forbidden), patch.object(R.CONT, "copy_back", forbidden):
        R.sweep_session(run, session, run.creds, {"session": "linked"}, processes_left=1)
    result["left"] = run.entries()[before:]
    result["accesses"] = len(accesses)
    # Existing record Interface's confirmed-parent branch is the distinguishing positive control.
    before = len(run.entries())
    R.record_sweep(run, session, [("codex-auth-session-copy", "left", copy)], {"session": "control"}, resolve=True)
    result["control"] = run.entries()[before:]


def s1205(runner):
    lab = L.live_lab("s1205", runner)
    out, res = L.inproc(lab, "linked", {}, L.clean_path(lab))
    left, control = res.get("left", []), res.get("control", [])
    L.expect(res.get("composed") != res.get("resolved") and len(control) == 1
             and control[0].get("path") == res.get("resolved"),
             "AC8 linked setup: confirmed-parent control must distinguish the resolved destination")
    L.expect(res.get("accesses") == 0 and len(left) == 1 and left[0].get("code") == "left"
             and left[0].get("path") == res.get("composed")
             and out.has("credential-file-left", runtime="codex", path=res.get("composed")),
             "AC8 linked: unconfirmed left path must keep its unresolved parent in output and ledger")


def arm_retry(spec, R, result):
    """Reuse all survivor counters, replacing only end_tree with exactly-one-raise then real end."""
    real = R.ADP.end_tree
    calls = []

    def once(*args, **kwargs):
        calls.append(1)
        if len(calls) == 1:
            raise L.TreeEndFault()
        outcome = real(*args, **kwargs)
        result["retry_outcome"] = outcome
        return outcome

    # confirmed mode leaves the _end seam real; the ordinary call and its retry both use end_tree.
    with patch.object(R.ADP, "end_tree", once):
        L.arm_survivor(dict(spec, runtime="codex", mode="confirmed"), R, result)
    result["retry_calls"] = len(calls)


def s1206(runner):
    if not L.host_gate("S1206", runner):
        return
    lab = L.live_lab("s1206", runner)
    path = L.clean_path(lab, [L.install_standin(lab, rt, []) for rt in L.RUNTIMES])
    corpus = L.make_dir(j(lab.run_dir, "corpora", "retry"), {"a.txt": "synthetic\n"})
    out, res = L.inproc(lab, "retry", {"pair": secrets.token_hex(6), "corpus": corpus}, path)
    L.expect(res.get("retry_calls") == 2 and (res.get("retry_outcome") or {}).get("left") == 0,
             "AC8 retry setup: exactly one exception must be followed by a real confirmed retry")
    L.expect(res.get("status") not in (0, None) and out.has("internal-error", type="TreeEndFault")
             and not out.all("sweep-error") and not out.all("credential-file-left")
             and [e.get("code") for e in res.get("ledger", [])] == ["deleted"]
             and res.get("steps") == {"read": 1, "remove": 1, "copy_back": 0} and not res.get("copy_after"),
             "AC8 retry: confirmed fallback must permit normal sweep while the original exception propagates")
    # Opposite control is the existing counted both-raise case, not a second interpretation of one raise.
    L.unconfirmed_tree_end(runner)


def arm_direct(spec, R, result):
    run = R.Run(spec["run_dir"])
    runner = R.ADP.Runner()
    adapter = run.adapter({}, runner)
    result["adapter_constructed"] = True
    root = j(run.paths.sessions, "pairs", spec["pair"], "codex", "a1")
    result["root_before"] = os.path.lexists(root)
    counts = {"inject": 0, "proxy": 0, "runner": 0}
    result["counts"] = counts

    def forbidden(name):
        def call(*_args, **_kwargs):
            counts[name] += 1
            raise L.HarnessFault("unexpected " + name)
        return call

    with patch.object(builtins, "open", L.changed_profile_import(builtins.open, result)), \
            patch.object(io, "open", L.changed_profile_import(io.open, result)), \
            patch.object(R.CONT, "inject", forbidden("inject")), \
            patch.object(R.CONT, "EgressProxy", forbidden("proxy")), patch.object(runner, "run", forbidden("runner")):
        result["launch"], _ = L.child_launch(R, run, adapter, "reviewer", "codex", root, [spec["corpus"]])
    result["root_after"] = os.path.lexists(root)
    result["credential_entries"] = [e for e in run.entries() if e.get("kind") == "credential-file"]


def s1208(runner):
    if not L.host_gate("S1208", runner):
        return
    lab = L.live_lab("s1208", runner)
    path = L.clean_path(lab, [L.install_standin(lab, rt, []) for rt in L.RUNTIMES])
    corpus = L.make_dir(j(lab.run_dir, "corpora", "direct"), {"a.txt": "synthetic\n"})
    _out, res = L.inproc(lab, "direct", {"pair": secrets.token_hex(6), "corpus": corpus}, path, skew="exempt")
    L.expect(res.get("adapter_constructed") and res.get("root_before") is False
             and res.get("launch", {}).get("refused") == "profile-import-unlisted"
             and res.get("changed_import_read") is True,
             "AC9 setup: absent-root direct launch must reach its real unlisted-import check after Adapter construction")
    L.expect(res.get("root_after") is False and res.get("counts") == {"inject": 0, "proxy": 0, "runner": 0}
             and not res.get("credential_entries"), "AC9: direct import refusal must leave no root, injection, proxy or child")


def s1209(_runner):
    root = os.path.abspath(j(HERE, "..", "..", ".."))
    arch = L.M.rb(j(root, "ARCHITECTURE.md")).decode()
    scenarios = L.M.rb(j(root, "TEST-SCENARIOS.md")).decode()
    rule2 = arch.split("- **Rule 2, listed digest.**", 1)[1].split("- **Rule 3,", 1)[0]
    rule5 = arch.split("- **Rule 5, the list-skew control.**", 1)[1].split("- **How a", 1)[0]
    L.expect(all("unlisted-import and import-drift controls" in rule for rule in (rule2, rule5))
             and "profile-import-unlisted" in rule2 and "delivered-drift" in rule2
             and "does not exempt ordinary arms" in rule2 and "T4's controls are not excepted" in rule5
             and "same bytes" in rule5,
             "AC10: both rule lists must exempt the two runner-only refusal controls and retain ordinary/T4 agreement")
    note = arch.split("- (ii) The same with an inconclusive end,", 1)[1].split("- (iii)", 1)[0]
    L.expect("both the ordinary tree-end" in note and "retry" in note
             and "single exception followed by a confirmed retry is not" in note
             and "S1206" in scenarios and "S1209" in scenarios,
             "AC11: note and scenarios must distinguish two failed attempts from a successful retry")


L.CHILD_ARMS.update({"counted-fakes": arm_fake, "close-return": arm_close, "setup-fault": arm_setup,
                     "binding": arm_binding, "operation-stop": arm_operation_stop,
                     "reviewed-drift": arm_reviewed_drift, "initial": arm_initial, "linked": arm_link,
                     "retry": arm_retry, "direct": arm_direct})
L.SCENARIOS.update({"s1198": s1198, "s1199": s1199, "s1200": s1200, "s1201": s1201,
                    "s1202": s1202, "s1203": s1203,
                    "s1204": s1204, "s1205": s1205, "s1206": s1206, "s1207": s1207,
                    "s1208": s1208, "s1209": s1209})

if __name__ == "__main__":
    sys.exit(L.main(sys.argv))

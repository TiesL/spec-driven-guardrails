#!/usr/bin/env python3
"""In-process harness for #1096 AC1 (A107 addendum 5 amendment 11 B5), run by matrix.py as

    python3 -I test/fixtures/merge-risk-run-1035/runner_tree_1096.py s1151 RUNNER

It loads RUNNER (test/behavior/merge-risk-run, or a copy given with matrix.py --runner) as a module, the way the
runner loads its own siblings, and drives the Runner's own Interface with a child this file writes: what a session's
process tree does to the Runner is placed by that child, never by an offline behavior the runner would first have to
build. seam.md section 7.1 describes it. One line per problem; exit 0 when there is none, 1 otherwise. No model call,
no network, no credential but a canary made here, under a fresh directory below $TMPDIR.

It first makes itself lead its own process group, as every session-launching operation does (B5), so that the
Runner's strays (members of the runner's own group whose parent chain does not reach it) are only this harness's.

s1151:
  (t1) natural end, single fork: the child prints its model and final events and exits; its descendant keeps stdout
       and stderr open and sleeps 60 s. The Runner returns without the deadline (5 s) and well before the descendant
       would end; the stream holds the final event; no process of the tree runs after the return; the attempt record
       has `processes` with `ended` at least 1 and `left` 0, and `stream` with `overflow` false.
  (t2) natural end, double fork: as (t1), the descendant a grandchild whose parent exited at once (an orphan of the
       runner's group).
  (t3) deadline: the child sleeps 60 s after its final event; deadline 3 s. The Runner returns the deadline, and no
       process of the tree runs after the return.
  (t4) stop: the child and its descendant ignore SIGTERM and sleep. `stop_all` comes; 5 s later the child still runs
       (its grace, STOP_GRACE 10 s); the Runner returns after the grace and before the child would end by itself, and
       no process of the tree runs after the return. A launch after the stop is refused: it starts nothing.
  (t5) the sweep: `launch_session` with a stub Adapter that runs the (t1) child through the Runner; `sweep_session`
       is wrapped for that call only. When the sweep starts, no process of the session's tree runs (amendment 9 Y1).
Each arm checks its own precondition (the descendant's pid file exists, the descendant was alive when the child
ended, the child ignores SIGTERM); without it the arm reports a setup problem, never a pass.
"""

import contextlib
import importlib.machinery
import importlib.util
import io
import json
import os
import secrets
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time

sys.dont_write_bytecode = True

PROBLEMS = []
SID = ["S0000"]
PS = "/bin/ps"
STARTED = []  # every pid this harness learnt of: children and descendants


def problem(message):
    PROBLEMS.append("%s — %s" % (SID[0], message))


def expect(condition, message):
    if not condition:
        problem(message)
    return bool(condition)


def j(*parts):
    return os.path.join(*parts)


def load_runner(path):
    loader = importlib.machinery.SourceFileLoader("merge_risk_run_t1096", path)
    spec = importlib.util.spec_from_file_location(loader.name, path, loader=loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


CHILD = r'''
import json, os, signal, sys, time
mode, after, desc_seconds, ignore, pidfile = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), sys.argv[4] == "1", sys.argv[5]
if ignore:
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
sys.stdout.write(json.dumps({"type": "model", "model": "harness-model", "effort": "none"}) + "\n")
sys.stdout.flush()
pid = os.fork()
if pid == 0:
    if mode == "double" and os.fork() != 0:
        os._exit(0)
    tmp = pidfile + ".tmp"
    with open(tmp, "w") as stream:
        stream.write(json.dumps({"pid": os.getpid(), "pgid": os.getpgrp(),
                                 "term_ignored": signal.getsignal(signal.SIGTERM) == signal.SIG_IGN}))
    os.rename(tmp, pidfile)
    time.sleep(desc_seconds)
    os._exit(0)
if mode == "double":
    os.waitpid(pid, 0)
while not os.path.exists(pidfile):
    time.sleep(0.01)
sys.stdout.write(json.dumps({"type": "final", "text": "harness return"}) + "\n")
sys.stdout.flush()
time.sleep(after)
sys.exit(0)
'''


def alive(pid):
    """Whether pid runs: it exists and ps does not show it as a zombie."""
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    out = subprocess.run([PS, "-o", "stat=", "-p", str(pid)], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    stat = out.stdout.decode("ascii", "replace").strip()
    return bool(stat) and not stat.startswith("Z")


def still_alive(pids):
    """The pids that still run; a pid seen running is checked again 0.5 s later, so a process the Runner already
    killed and that the kernel is still taking down is not reported."""
    first = [p for p in pids if alive(p)]
    if not first:
        return []
    time.sleep(0.5)
    return [p for p in first if alive(p)]


class Case(object):
    """One child run through the Runner: its files, argv and the pids it reveals."""

    def __init__(self, base, tag, mode, after, desc_seconds, ignore=False):
        self.dir = j(base, tag)
        os.makedirs(self.dir)
        self.script = j(self.dir, "child.py")
        with open(self.script, "w") as stream:
            stream.write(CHILD)
        self.pidfile = j(self.dir, "descendant.json")
        self.argv = [sys.executable, "-I", self.script, mode, str(after), str(desc_seconds), "1" if ignore else "0",
                     self.pidfile]
        self.env = {"PATH": "/usr/bin:/bin", "HOME": self.dir, "LANG": "C"}
        self.child = None

    def on_start(self, pid):
        self.child = pid
        STARTED.append(pid)

    def descendant(self, wait=5.0):
        end = time.time() + wait
        while True:
            if os.path.exists(self.pidfile):
                try:
                    with open(self.pidfile) as stream:
                        rec = json.load(stream)
                except (OSError, ValueError):
                    rec = None
                if isinstance(rec, dict) and isinstance(rec.get("pid"), int):
                    if rec["pid"] not in STARTED:
                        STARTED.append(rec["pid"])
                    return rec
            if time.time() >= end:
                return None
            time.sleep(0.05)


def run_case(R, case, deadline, on_start=None):
    """Runner.run in this thread; returns (timed_out, attempt, seconds, raised)."""
    runner = R.ADP.Runner()
    attempt = R.ADP.Attempt()
    start = time.time()
    raised = None
    timed_out = None
    try:
        timed_out = runner.run(case.argv, case.env, case.dir, b"", deadline, attempt,
                               on_start=on_start or case.on_start)
    except Exception as exc:  # reported by the arm
        raised = exc
    return timed_out, attempt, time.time() - start, raised, runner


def record_checks(R, arm, attempt, disposition):
    """The attempt record's `processes` and `stream` (seam.md section 6)."""
    try:
        record = R.attempt_record(attempt, disposition, "reviewer", 1)
    except Exception as exc:
        problem("#1096 AC1 %s: attempt_record raised %s" % (arm, type(exc).__name__))
        return
    procs = record.get("processes")
    expect(isinstance(procs, dict) and isinstance(procs.get("ended"), int) and procs["ended"] >= 1
           and procs.get("left") == 0,
           "#1096 AC1 %s: the attempt record has no processes {ended >= 1, left 0} after the Runner ended the session's "
           "tree (processes: %s)" % (arm, json.dumps(procs, sort_keys=True)))
    stream = record.get("stream")
    expect(isinstance(stream, dict) and stream.get("overflow") is False and isinstance(stream.get("bytes"), int)
           and stream.get("kept") == stream.get("bytes"),
           "#1096 AC4 %s: the attempt record has no stream {bytes, kept equal to bytes, overflow false} for a short "
           "stream (stream: %s)" % (arm, json.dumps(stream, sort_keys=True)))


def natural_end(R, base, mode):
    arm = "(t1)" if mode == "single" else "(t2)"
    case = Case(base, arm.strip("()"), mode, 0, 60)
    timed_out, attempt, took, raised, _r = run_case(R, case, 5)
    rec = case.descendant(0)
    if raised is not None:
        problem("#1096 AC1 %s: Runner.run raised %s for a session that ended by itself" % (arm, type(raised).__name__))
        return
    if rec is None or case.child is None:
        problem("setup %s: the child never started, or its descendant wrote no pid file, so no descendant held the "
                "session's pipes (took %.1f s)" % (arm, took))
        return
    left = still_alive([case.child, rec["pid"]])
    expect(timed_out is False,
           "#1096 AC1 %s: a session that exited by itself while its %s descendant held its stdout was ended as a "
           "deadline: Runner.run returned timed_out=%s after %.1f s (deadline 5 s; the descendant sleeps 60 s)"
           % (arm, "forked" if mode == "single" else "double-forked", timed_out, took))
    expect(b'"type": "final"' in (attempt.stream or b""),
           "#1096 AC1 %s: the stream of a session that exited by itself was not kept: its final event is not in "
           "attempt.stream (%d bytes kept)" % (arm, len(attempt.stream or b"")))
    expect(not left, "#1096 AC1 %s: after Runner.run returned, %d process(es) of the session's tree still run (the %s "
           "descendant pid %d)" % (arm, len(left), mode, rec["pid"]))
    record_checks(R, arm, attempt, "returned")


def deadline_end(R, base):
    arm = "(t3)"
    case = Case(base, "t3", "single", 60, 60)
    timed_out, attempt, took, raised, _r = run_case(R, case, 3)
    rec = case.descendant(0)
    if raised is not None:
        problem("#1096 AC1 %s: Runner.run raised %s at the deadline" % (arm, type(raised).__name__))
        return
    if rec is None or case.child is None:
        problem("setup %s: the child never started, or its descendant wrote no pid file" % arm)
        return
    left = still_alive([case.child, rec["pid"]])
    expect(timed_out is True, "#1096 AC1 %s: a session still running at its 3 s deadline was not ended as a deadline "
           "(timed_out=%s after %.1f s)" % (arm, timed_out, took))
    expect(not left, "#1096 AC1 %s: after Runner.run returned at the deadline (%.1f s), %d process(es) of the "
           "session's tree still run (pids %s)" % (arm, took, len(left), ", ".join(map(str, left))))


def stop_end(R, base):
    arm = "(t4)"
    case = Case(base, "t4", "single", 40, 45, ignore=True)
    runner = R.ADP.Runner()
    attempt = R.ADP.Attempt()
    out = {}

    def go():
        start = time.time()
        try:
            out["timed_out"] = runner.run(case.argv, case.env, case.dir, b"", 200, attempt, on_start=case.on_start)
        except Exception as exc:
            out["raised"] = exc
        out["end"] = time.time()
        out["start"] = start

    thread = threading.Thread(target=go, daemon=True)
    thread.start()
    rec = case.descendant(10)
    if rec is None or case.child is None or not rec.get("term_ignored"):
        problem("setup %s: the child never started, its descendant wrote no pid file, or SIGTERM is not ignored in "
                "it, so no session outlived the stop's SIGTERM (record: %s)" % (arm, json.dumps(rec, sort_keys=True)))
        thread.join(120)
        return
    stopped_at = time.time()
    runner.stop_all()
    time.sleep(5)
    in_grace = alive(case.child)
    thread.join(120)
    if thread.is_alive():
        problem("#1096 AC1 %s: Runner.run did not return within 125 s of the stop" % arm)
        return
    if "raised" in out:
        problem("#1096 AC1 %s: Runner.run raised %s after the stop" % (arm, type(out["raised"]).__name__))
        return
    after = out["end"] - stopped_at
    left = still_alive([case.child, rec["pid"]])
    expect(in_grace, "#1096 AC1 %s (R3): the child, which ignores SIGTERM, did not get its grace: it no longer ran "
           "5 s after the stop" % arm)
    expect(9.0 <= after < 35.0,
           "#1096 AC1 %s: Runner.run returned %.1f s after the stop; expected the session's tree ended once its 10 s "
           "grace passed, before the child (40 s) or its descendant (45 s) would end by itself" % (arm, after))
    expect(not left, "#1096 AC1 %s: after Runner.run returned from the stop, %d process(es) of the session's tree "
           "still run (pids %s)" % (arm, len(left), ", ".join(map(str, left))))
    late = R.ADP.Attempt()
    second = Case(base, "t4b", "single", 0, 1)
    try:
        runner.run(second.argv, second.env, second.dir, b"", 5, late, on_start=second.on_start)
    except Exception as exc:
        problem("#1096 AC1 %s (R3): a launch after the stop raised %s" % (arm, type(exc).__name__))
        return
    expect(late.started is None and second.child is None,
           "#1096 AC1 %s (amendment 6 R3): a launch after the stop started a child" % arm)


class StubRun(object):
    def __init__(self, root, scan):
        self.root = root
        self.home = j(root, "..", "home")
        self.scan = scan
        self.lock = threading.RLock()
        self.ledger = []

    def append(self, kind, **fields):
        self.ledger.append(dict(fields, kind=kind))


class StubCreds(object):
    def __init__(self):
        self.claude = "cnry-t1096-" + secrets.token_hex(16)
        self.codex_auth = None


class RunnerAdapter(object):
    """A stub Adapter whose launch runs the (t1) child through a real Runner."""

    def __init__(self, R, case):
        self.R, self.case = R, case
        self.runner = R.ADP.Runner()
        self.called = 0

    def launch(self, launch, env, attempt, sample_kind=None, artifacts=None, **_):
        self.called += 1
        return self.runner.run(self.case.argv, self.case.env, self.case.dir, b"", 5, attempt,
                               on_start=self.case.on_start)


def sweep_after_tree(R, base):
    arm = "(t5)"
    root = os.path.realpath(j(base, "t5", "run"))
    os.makedirs(root)
    case = Case(base, "t5c", "single", 0, 60)
    run = StubRun(root, R.CORE.ScanSet())
    session = R.CONT.Session(j(root, "sessions", "s1"), "claude", "reviewer").create()
    adapter = RunnerAdapter(R, case)
    seen = {}
    real = R.sweep_session

    def wrapped(*args, **kwargs):
        rec = case.descendant(0)
        seen["rec"] = rec
        seen["alive"] = [p for p in ([case.child] if case.child else []) + ([rec["pid"]] if rec else []) if alive(p)]
        return real(*args, **kwargs)

    R.sweep_session = wrapped
    buf = io.StringIO()
    try:
        with contextlib.redirect_stdout(buf):
            try:
                R.launch_session(run, adapter, "reviewer", "claude", j(root, "sessions", "unused"), "harness-model",
                                 "none", "", "harness prompt\n", 5, StubCreds(),
                                 {"pair": "0123456789ab", "slot": "claude", "attempt": 1}, slot="claude",
                                 session=session)
            except Exception as exc:
                seen["raised"] = exc
    finally:
        R.sweep_session = real
    if not adapter.called or "alive" not in seen or seen.get("rec") is None:
        problem("setup %s: the launch never ran through the Runner, the sweep was never called, or the descendant "
                "wrote no pid file before it (raised: %s)" % (arm, type(seen.get("raised")).__name__
                                                              if seen.get("raised") else "nothing"))
        return
    expect(not seen["alive"], "#1096 AC1 %s (amendment 9 Y1): when the sweep started, %d process(es) of the "
           "session's tree still ran (pids %s): the tree is not ended before the sweep"
           % (arm, len(seen["alive"]), ", ".join(map(str, seen["alive"]))))


def s1151(R, base):
    natural_end(R, base, "single")
    natural_end(R, base, "double")
    deadline_end(R, base)
    stop_end(R, base)
    sweep_after_tree(R, base)


PARTS = {"s1151": s1151}


def teardown():
    """MG9: only pids this harness learnt of, each only while it is still in this harness's own process group."""
    mine = os.getpgrp()
    for pid in STARTED:
        try:
            if os.getpgid(pid) == mine and alive(pid):
                os.kill(pid, signal.SIGKILL)
        except OSError:
            pass


def main(argv):
    if len(argv) != 3 or argv[1] not in PARTS:
        sys.stderr.write("usage: runner_tree_1096.py <s1151> RUNNER\n")
        return 2
    SID[0] = argv[1].upper()
    # B5: lead an own process group before any child starts, so the Runner's strays are only this harness's.
    if os.getpgrp() != os.getpid():
        os.setpgid(0, 0)
    base = os.path.realpath(tempfile.mkdtemp(prefix="mrr-t1096-"))
    try:
        try:
            R = load_runner(os.path.abspath(argv[2]))
        except Exception as exc:  # a runner that does not load leaves every arm red
            problem("#1096 (H): the runner could not be loaded as a module (%s), so no in-process arm ran"
                    % type(exc).__name__)
            R = None
        if R is not None:
            try:
                PARTS[argv[1]](R, base)
            except Exception as exc:  # reported, never hidden
                problem("#1096 (H): the harness stopped on %s: %s" % (type(exc).__name__, exc))
    finally:
        teardown()
        shutil.rmtree(base, ignore_errors=True)
    for line in PROBLEMS:
        print(line)
    return 1 if PROBLEMS else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

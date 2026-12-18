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

(t6)-(t9), note 2 D1 (two ends of one Runner): two sessions of ONE Runner, each `Runner.run` in a thread of its own
named after the session. The seams (seam.md section 7.1): `on_start`, which the harness holds until each child has
exited, so the ends start when the test says; and `ADP._snapshot`, the end's read of the process table, wrapped for the
arm so that each session's tables are recorded and, in (t6) and (t7), each session's first read waits (at most
RENDEZVOUS seconds) until the other session has read too. Two ends that are not serialized therefore both read the
table before either signals anything; serialized ends make the first one wait out its bound. A session's child forks
an orphan ("closed": it points its stdin, stdout and stderr at /dev/null; "held": it keeps them), waits for its own
go file and exits; "none" forks nothing.
  (t6) both sessions "closed", both children exited before either end starts (the Architect's falsifying check):
       when each Runner.run returns (its sweep comes next), no orphan its own snapshots found still runs, and the two
       `processes.ended` sum to exactly 2.
  (t7) both sessions "held", the same: the two `processes.ended` sum to exactly 2 (each orphan counted once, by
       whichever end ran first), and no orphan a session's snapshots found runs at its return.
  (t8) order: P "none", Q "held"; Q's child exits first, then P's; Q's end is held (`on_start`) for ORDER_HOLD s
       after P's release. P, whose pipes reached end of file, returns only after Q's end could run; no orphan P's
       snapshots found runs at P's return; Q's own end counts Q's orphan (Q 1, P 0), as D1 rule 3 orders it.
  (t9) bound: as (t8), with Q's end held for DRAIN_SECONDS + BOUND_EXTRA s. P returns within DRAIN_SECONDS +
       BOUND_SLACK s of its release, while Q is still held; no orphan P's snapshots found runs at P's return; the two
       `processes.ended` sum to exactly 1.
Without a child, an orphan's pid file, or an exited child before the release, these arms report a setup problem.

(t10)-(t11), #1098 AC2 (note 3 E2: the exit sweep reports, it never replaces the outcome): `R.main` runs a stub
operation put in `R.HANDLERS["run"]`, with `ADP._snapshot` wrapped so that only the exit sweep's reads, after the
operation's own end, are faulted (seam.md section 7.1.3). The harness is a session leader (matrix.py starts it in a new
session), so the stub's group lead starts no process; otherwise the arms report a setup problem and do not run.
  (t10) the sweep's read raises OSError. For an operation that returns its status, raises Ended, refuses, or fails with
       its own exception: main returns the operation's own status, and the output is its own lines, then
       `exit-sweep-failed type=OSError`, then its own `refused reason=harness-refusal` or `internal-error
       type=HarnessFault` if it has one.
  (t11) a real double-forked orphan in the harness's group is the sweep's stray, and the sweep's reads keep listing it
       as running after its SIGKILL: main returns the operation's own status, and the output is its own lines, then
       `exit-sweep-left count=1`. The sweep still ends the orphan.
Without the stub reaching its end, its own read succeeding, a faulted sweep read, or (t11)'s orphan listed as running
at the sweep's first read, these arms report a setup problem.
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


# --------------------------------------------- note 2 D1: two ends of one Runner, (t6)-(t9)

CHILD_D1 = r'''
import json, os, sys, time
mode, pidfile, gofile = sys.argv[1], sys.argv[2], sys.argv[3]
sys.stdout.write(json.dumps({"type": "model", "model": "harness-model", "effort": "none"}) + "\n")
sys.stdout.flush()
if mode != "none":
    if os.fork() == 0:
        if mode == "closed":
            null = os.open(os.devnull, os.O_RDWR)
            for fd in (0, 1, 2):
                os.dup2(null, fd)
            os.close(null)
        tmp = pidfile + ".tmp"
        with open(tmp, "w") as stream:
            stream.write(json.dumps({"pid": os.getpid(), "pgid": os.getpgrp()}))
        os.rename(tmp, pidfile)
        time.sleep(60)
        os._exit(0)
    while not os.path.exists(pidfile):
        time.sleep(0.01)
sys.stdout.write(json.dumps({"type": "final", "text": "harness return"}) + "\n")
sys.stdout.flush()
end = time.time() + 60
while not os.path.exists(gofile) and time.time() < end:
    time.sleep(0.01)
sys.exit(0)
'''

RENDEZVOUS = 5.0     # the longest a session's first table read waits for the other session's (t6, t7)
D1_HOLD = 40.0       # the longest an on_start hold lasts, whatever the arm does
D1_JOIN = 30.0       # the longest the harness waits for a Runner.run thread after its release
ORDER_HOLD = 3.0     # (t8): Q's end is held this long after P's release
BOUND_EXTRA = 8.0    # (t9): Q's end is held DRAIN_SECONDS + this long after P's release
BOUND_SLACK = 6.0    # (t9): P must return within DRAIN_SECONDS + this long of its release


def zombie(pid):
    out = subprocess.run([PS, "-o", "stat=", "-p", str(pid)], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    return out.stdout.decode("ascii", "replace").strip().startswith("Z")


def wait_for(test, seconds):
    end = time.monotonic() + seconds
    while True:
        if test():
            return True
        if time.monotonic() >= end:
            return False
        time.sleep(0.02)


class Snapshots(object):
    """The D1 arms' seam on the end (seam.md section 7.1): `ADP._snapshot`, the end's one read of the process table
    ({pid: (ppid, pgid, zombie)}, B5 steps 1 and 4), replaced for one arm. Every call reads the real table. A call
    made in a session's thread records its table under that session; with `rendezvous`, the session's first call then
    waits, at most RENDEZVOUS seconds, until every other session of the arm has made a call too."""

    def __init__(self, ADP, names, rendezvous):
        self.ADP, self.real = ADP, ADP._snapshot
        self.tables = dict((n, []) for n in names)
        self.rendezvous = rendezvous
        self.cond = threading.Condition()
        self.met = False

    def __call__(self, *args, **kwargs):
        table = self.real(*args, **kwargs)
        name = threading.current_thread().name
        if name not in self.tables:
            return table
        with self.cond:
            self.tables[name].append(table)
            self.cond.notify_all()
            if self.rendezvous and len(self.tables[name]) == 1:
                end = time.monotonic() + RENDEZVOUS
                waited = False
                while any(not t for t in self.tables.values()):
                    left = end - time.monotonic()
                    if left <= 0:
                        break
                    waited = True
                    self.cond.wait(left)
                if waited and all(self.tables.values()):
                    self.met = True
        return table

    def __enter__(self):
        self.ADP._snapshot = self
        return self

    def __exit__(self, *_exc):
        self.ADP._snapshot = self.real
        return False

    def found(self, name, pids):
        """The pids among `pids` that a table read in session `name`'s thread lists as not a zombie."""
        out = set()
        for table in self.tables.get(name, []):
            for pid in pids:
                entry = table.get(pid) if hasattr(table, "get") else None
                if entry is None:
                    continue
                if not (isinstance(entry, (tuple, list)) and len(entry) > 2 and entry[2]):
                    out.add(pid)
        return out


class EndSession(object):
    """One session of the shared Runner in (t6)-(t9): its child, its orphan's pid file, its go file and its hold."""

    def __init__(self, base, tag, mode):
        self.tag, self.mode = tag, mode
        self.dir = j(base, tag)
        os.makedirs(self.dir)
        self.script = j(self.dir, "child.py")
        with open(self.script, "w") as stream:
            stream.write(CHILD_D1)
        self.pidfile = j(self.dir, "orphan.json")
        self.gofile = j(self.dir, "go")
        self.argv = [sys.executable, "-I", self.script, mode, self.pidfile, self.gofile]
        self.env = {"PATH": "/usr/bin:/bin", "HOME": self.dir, "LANG": "C"}
        self.child = self.orphan = None
        self.release = threading.Event()
        self.attempt = self.raised = self.returned = None
        self.left_running = []
        self.thread = None

    def on_start(self, pid):
        self.child = pid
        STARTED.append(pid)
        self.release.wait(D1_HOLD)

    def start(self, R, runner, snaps, strays):
        self.attempt = R.ADP.Attempt()

        def go():
            try:
                runner.run(self.argv, self.env, self.dir, b"", 60, self.attempt, on_start=self.on_start)
            except Exception as exc:  # reported by the arm
                self.raised = exc
            self.returned = time.monotonic()
            # What its own snapshots found and still runs now, when its session's sweep would start.
            self.left_running = sorted(p for p in snaps.found(self.tag, strays()) if alive(p))

        self.thread = threading.Thread(target=go, name=self.tag, daemon=True)
        self.thread.start()

    def read_orphan(self, wait):
        if self.mode == "none":
            return True
        end = time.time() + wait
        while time.time() < end:
            try:
                with open(self.pidfile) as stream:
                    rec = json.load(stream)
                if isinstance(rec, dict) and isinstance(rec.get("pid"), int):
                    self.orphan = rec["pid"]
                    STARTED.append(self.orphan)
                    return True
            except (OSError, ValueError):
                pass
            time.sleep(0.02)
        return False

    def exit_child(self):
        """Lets the child exit and waits until it is a zombie (exited, not reaped: its Runner.run is held)."""
        with open(self.gofile, "w") as stream:
            stream.write("go\n")
        return wait_for(lambda: zombie(self.child), 10)

    def ended(self):
        procs = getattr(self.attempt, "processes", None)
        if isinstance(procs, dict) and isinstance(procs.get("ended"), int) and procs.get("left") == 0:
            return procs["ended"]
        return None


class EndArm(object):
    """The frame of one D1 arm: the sessions, their Runner, the table seam, the bounded waits and the cleanup."""

    def __init__(self, R, base, arm, specs, rendezvous):
        self.R, self.arm = R, arm
        self.sessions = [EndSession(base, tag, mode) for tag, mode in specs]
        self.by = dict((s.tag, s) for s in self.sessions)
        self.snaps = Snapshots(R.ADP, [s.tag for s in self.sessions], rendezvous)
        self.runner = R.ADP.Runner()

    def strays(self):
        return [s.orphan for s in self.sessions if s.orphan]

    def __enter__(self):
        teardown()
        self.snaps.__enter__()
        for s in self.sessions:
            s.start(self.R, self.runner, self.snaps, self.strays)
        return self

    def __exit__(self, *_exc):
        for s in self.sessions:
            s.release.set()
        for s in self.sessions:
            s.thread.join(D1_JOIN)
        self.snaps.__exit__()
        teardown()
        wait_for(lambda: not [p for p in self.strays() if alive(p)], 3)
        return False

    def ready(self):
        """Every child started and every orphan wrote its pid file, or a setup problem."""
        ok = all(wait_for(lambda s=s: s.child is not None, 10) for s in self.sessions)
        ok = ok and all(s.read_orphan(10) for s in self.sessions)
        if not ok:
            problem("setup %s: a child never started or its orphan wrote no pid file (children %s, orphans %s), so no "
                    "stray was there for the ends" % (self.arm, [s.child for s in self.sessions],
                                                       [s.orphan for s in self.sessions]))
        return ok

    def exit_children(self, tags):
        for tag in tags:
            if not self.by[tag].exit_child():
                problem("setup %s: session %s's child did not exit within 10 s of its go file" % (self.arm, tag))
                return False
        return True

    def join(self, tag, seconds):
        s = self.by[tag]
        s.thread.join(seconds)
        if s.thread.is_alive():
            problem("#1096 note 2 D1 %s: Runner.run of session %s had not returned %d s after its release: an end "
                    "waited for another without bound" % (self.arm, tag, seconds))
            return False
        if s.raised is not None:
            problem("#1096 note 2 D1 %s: Runner.run of session %s raised %s" % (self.arm, tag, type(s.raised).__name__))
            return False
        return True

    def none_left(self, tags):
        for tag in tags:
            s = self.by[tag]
            expect(not s.left_running,
                   "#1096 note 2 D1 %s: when Runner.run of session %s returned (its sweep comes next), %d stray(s) its "
                   "own snapshots had found still ran (pids %s): an end left a stray it found"
                   % (self.arm, tag, len(s.left_running), ", ".join(map(str, s.left_running))))

    def counts(self):
        return dict((s.tag, s.ended()) for s in self.sessions)


def snapshot_seam(R, arm):
    if not callable(getattr(R.ADP, "_snapshot", None)):
        problem("setup %s: the runner has no ADP._snapshot, the end's read of the process table that the arm wraps "
                "(seam.md section 7.1)" % arm)
        return False
    return True


def ends_together(R, base, mode):
    """(t6) both "closed", (t7) both "held": both children exit before either end starts; the first table reads meet."""
    arm = "(t6)" if mode == "closed" else "(t7)"
    tag = arm.strip("()")
    if not snapshot_seam(R, arm):
        return
    with EndArm(R, base, arm, [(tag + "a", mode), (tag + "b", mode)], True) as e:
        if not (e.ready() and e.exit_children([tag + "a", tag + "b"])):
            return
        for s in e.sessions:
            s.release.set()
        if not (e.join(tag + "a", D1_JOIN) and e.join(tag + "b", D1_JOIN)):
            return
        e.none_left([tag + "a", tag + "b"])
        got = e.counts()
        total = sum(v for v in got.values() if isinstance(v, int))
        expect(None not in got.values() and total == 2,
               "#1096 note 2 D1 %s: the two sessions' processes.ended sum to %d, expected exactly 2 for the 2 orphans "
               "that %s their stdout and stderr, each counted once (%s; first table reads met: %s)"
               % (arm, total, "closed" if mode == "closed" else "held",
                  ", ".join("%s %s" % (k, v) for k, v in sorted(got.items())), "yes" if e.snaps.met else "no"))


def ends_ordered(R, base, bound):
    """(t8) order and (t9) bound: P ("none") and Q ("held"); Q's child exits first, then P's; Q's end is held."""
    arm = "(t9)" if bound else "(t8)"
    tag = arm.strip("()")
    if not snapshot_seam(R, arm):
        return
    drain = getattr(R.ADP, "DRAIN_SECONDS", None)
    if bound and not isinstance(drain, (int, float)):
        problem("setup %s: the runner has no numeric ADP.DRAIN_SECONDS, the bound of the wait" % arm)
        return
    p, q = tag + "p", tag + "q"
    with EndArm(R, base, arm, [(p, "none"), (q, "held")], False) as e:
        if not (e.ready() and e.exit_children([q, p])):
            return
        P, Q = e.by[p], e.by[q]
        released = time.monotonic()
        P.release.set()
        if bound:
            # Q's end stays held until P returned or DRAIN_SECONDS + BOUND_EXTRA passed, whichever comes first.
            wait_for(lambda: P.returned is not None, drain + BOUND_EXTRA)
        else:
            # Q's end stays held ORDER_HOLD s whatever P does: before then no end of Q can have run.
            time.sleep(ORDER_HOLD)
        q_free = time.monotonic()
        Q.release.set()
        if bound:
            expect(P.returned is not None and P.returned - released <= drain + BOUND_SLACK,
                   "#1096 note 2 D1 %s: Runner.run of session %s had not returned %.1f s after its release, while "
                   "session %s's end was still held: the wait for another end is not bounded by DRAIN_SECONDS (%s s)"
                   % (arm, p, q_free - released, q, drain))
        if not (e.join(p, D1_JOIN) and e.join(q, D1_JOIN)):
            return
        e.none_left([p])
        got = e.counts()
        if bound:
            total = sum(v for v in got.values() if isinstance(v, int))
            expect(None not in got.values() and total == 1,
                   "#1096 note 2 D1 %s: the two sessions' processes.ended sum to %d, expected exactly 1 for the one "
                   "orphan (%s)" % (arm, total, ", ".join("%s %s" % (k, v) for k, v in sorted(got.items()))))
            return
        expect(P.returned >= q_free,
               "#1096 note 2 D1 %s: the end of session %s, whose child exited and whose pipes reached end of file, did "
               "not wait for the end of session %s, whose child had exited while its orphan held its pipes: %s's "
               "Runner.run returned %.1f s after its release, before %s's end could start (%.1f s)"
               % (arm, p, q, p, P.returned - released, q, q_free - released))
        expect(got.get(q) == 1 and got.get(p) == 0,
               "#1096 note 2 D1 %s: the orphan that held session %s's pipes was not counted by %s's own end alone "
               "(processes.ended %s %s, %s %s; expected 1 and 0)" % (arm, q, q, q, got.get(q), p, got.get(p)))


# --------------------------------------------- note 3 E2: the exit sweep reports, (t10) and (t11)

SWEEP_STATUS = 6     # the stub operation's own status; no code of the runner's (seam.md section 2) uses it
ORPHAN = r'''
import json, os, sys, time
if os.fork() == 0:
    null = os.open(os.devnull, os.O_RDWR)
    for fd in (0, 1, 2):
        os.dup2(null, fd)
    os.close(null)
    tmp = sys.argv[1] + ".tmp"
    with open(tmp, "w") as stream:
        stream.write(json.dumps({"pid": os.getpid(), "pgid": os.getpgrp()}))
    os.rename(tmp, sys.argv[1])
    time.sleep(60)
os._exit(0)
'''


class HarnessFault(Exception):
    """The stub operation's own failure in (t10) `failed`."""


class SweepSeam(object):
    """(t10) and (t11)'s seams (seam.md section 7.1.3): `R.HANDLERS["run"]`, the table `main` dispatches from,
    replaced by a stub operation for one `R.main(["merge-risk-run", "run"])`, and `ADP._snapshot` wrapped for that
    call. The stub leads the process group (`CORE.lead_process_group`, which prints `process-group`), prints
    `harness-step variant=<v>`, reads the process table once through the wrapper (the operation's own read), marks
    its end (`done`) and then returns SWEEP_STATUS (`return`), raises `Ended(SWEEP_STATUS)` (`ended`),
    `Refused("harness-refusal", SWEEP_STATUS)` (`refused`) or HarnessFault (`failed`). Every read before `done` is
    the real one; every read after it, the exit sweep's, is faulted: with `fail` it raises OSError, as `_snapshot`
    does when `ps` fails; with `left` it returns the real table with `orphan` listed as running (ppid 1, this
    harness's group, not a zombie), whatever the real table says."""

    def __init__(self, R, variant, mode, orphan=None):
        self.R, self.variant, self.mode, self.orphan = R, variant, mode, orphan
        self.real = R.ADP._snapshot
        self.done = False
        self.own_read = None
        self.faulted = 0
        self.listed = None

    def snapshot(self, *args, **kwargs):
        if not self.done:
            return self.real(*args, **kwargs)
        self.faulted += 1
        if self.mode == "fail":
            raise OSError("ps")
        table = dict(self.real(*args, **kwargs))
        if self.listed is None:
            entry = table.get(self.orphan)
            self.listed = bool(entry) and not entry[2]
        table[self.orphan] = (1, os.getpgrp(), False)
        return table

    def handler(self, _args):
        CORE = self.R.CORE
        CORE.lead_process_group()
        CORE.emit("harness-step", variant=self.variant)
        try:
            self.own_read = isinstance(self.R.ADP._snapshot(), dict)
        except Exception:
            self.own_read = False
        self.done = True
        if self.variant == "ended":
            raise CORE.Ended(SWEEP_STATUS)
        if self.variant == "refused":
            raise CORE.Refused("harness-refusal", SWEEP_STATUS)
        if self.variant == "failed":
            raise HarnessFault()
        return SWEEP_STATUS

    def call(self):
        """R.main for the stub; returns (status, output lines, what main raised or None)."""
        handlers = self.R.HANDLERS
        old_handler, old_hook = handlers.get("run"), threading.excepthook
        handlers["run"] = self.handler
        self.R.ADP._snapshot = self.snapshot
        buf = io.StringIO()
        status = raised = None
        try:
            with contextlib.redirect_stdout(buf):
                try:
                    status = self.R.main(["merge-risk-run", "run"])
                except BaseException as exc:  # reported by the arm
                    raised = exc
        finally:
            handlers["run"] = old_handler
            self.R.ADP._snapshot = self.real
            threading.excepthook = old_hook
        return status, buf.getvalue().splitlines(), raised


def sweep_seam_ready(R, arm):
    """The seams and the precondition of (t10) and (t11): the harness is a session leader, so the stub's group lead
    takes no new group and starts no process (note 3 E1 cases 1 and 2), and the runner has HANDLERS["run"], main
    and ADP._snapshot."""
    if not snapshot_seam(R, arm):
        return False
    if not (isinstance(getattr(R, "HANDLERS", None), dict) and "run" in R.HANDLERS and callable(getattr(R, "main", None))):
        problem("setup %s: the runner has no HANDLERS[\"run\"] or no main, the operation table the arm replaces "
                "(seam.md section 7.1.3)" % arm)
        return False
    if os.getsid(0) != os.getpid():
        problem("setup %s: the harness is not a session leader (session %d, pid %d), so the stub's group lead could "
                "start a new group; the arm did not run" % (arm, os.getsid(0), os.getpid()))
        return False
    return True


def sweep_reports(R, base):
    """(t10) #1098 AC2 (note 3 E2): the exit sweep's table read fails (OSError) only after the operation's own end.
    For each variant, main returns the operation's own status, and its output is the operation's own lines, then
    `exit-sweep-failed type=OSError`, then the operation's own `refused` or `internal-error` line if it has one."""
    if not sweep_seam_ready(R, "(t10)"):
        return
    teardown()
    pg, esf = "process-group id=%d" % os.getpid(), "exit-sweep-failed type=OSError"
    want = {"return": ([], SWEEP_STATUS), "ended": ([], SWEEP_STATUS),
            "refused": (["refused reason=harness-refusal"], SWEEP_STATUS),
            "failed": (["internal-error type=HarnessFault"], R.CORE.EXIT_INTERNAL)}
    for variant in ("return", "ended", "refused", "failed"):
        arm = "(t10) %s" % variant
        seam = SweepSeam(R, variant, "fail")
        status, lines, raised = seam.call()
        if raised is not None:
            problem("#1098 AC2 %s: main raised %s instead of returning a status" % (arm, type(raised).__name__))
            continue
        if not (seam.done and seam.own_read and seam.faulted):
            problem("setup %s: the stub operation did not reach its end (%s), its own table read failed (%s), or the "
                    "exit sweep never read the process table (faulted reads: %d), so no fault hit the exit sweep alone"
                    % (arm, seam.done, seam.own_read, seam.faulted))
            continue
        tail, own_status = want[variant]
        expected = [pg, "harness-step variant=%s" % variant, esf] + tail
        expect(status == own_status and lines == expected,
               "#1098 AC2 %s (note 3 E2): with the exit sweep's process-table read failing (OSError) after the "
               "operation's own end, main returned %s and printed [%s]; expected the operation's own status %s and "
               "[%s]" % (arm, status, " | ".join(lines), own_status, " | ".join(expected)))


def sweep_left(R, base):
    """(t11) #1098 AC2 (note 3 E2): a real double-forked orphan is a stray of the harness's group at the exit sweep,
    and the sweep's table reads keep listing it as running after the sweep's SIGKILL. main returns the operation's
    own status, and its output is the operation's own lines, then `exit-sweep-left count=1`."""
    arm = "(t11)"
    if not sweep_seam_ready(R, arm):
        return
    teardown()
    pidfile = j(base, "t11", "orphan.json")
    os.makedirs(os.path.dirname(pidfile))
    subprocess.run([sys.executable, "-I", "-c", ORPHAN, pidfile], stdin=subprocess.DEVNULL,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
    rec = None
    if wait_for(lambda: os.path.exists(pidfile), 5):
        with open(pidfile) as stream:
            rec = json.load(stream)
        STARTED.append(rec["pid"])
    if not (isinstance(rec, dict) and rec.get("pgid") == os.getpgrp() and alive(rec["pid"])):
        problem("setup %s: no orphan of the harness's own group ran before the operation (record: %s)"
                % (arm, json.dumps(rec, sort_keys=True)))
        teardown()
        return
    seam = SweepSeam(R, "t11", "left", orphan=rec["pid"])
    status, lines, raised = seam.call()
    still = still_alive([rec["pid"]])
    teardown()
    if raised is not None:
        problem("#1098 AC2 %s: main raised %s instead of returning a status" % (arm, type(raised).__name__))
        return
    if not (seam.done and seam.own_read and seam.listed and seam.faulted):
        problem("setup %s: the stub operation did not reach its end (%s), its own table read failed (%s), or the exit "
                "sweep's first table read did not list the orphan %d as running (%s), so no stray was there for it"
                % (arm, seam.done, seam.own_read, rec["pid"], seam.listed))
        return
    expected = ["process-group id=%d" % os.getpid(), "harness-step variant=t11", "exit-sweep-left count=1"]
    expect(status == SWEEP_STATUS and lines == expected,
           "#1098 AC2 %s (note 3 E2): with a stray still listed as running after the exit sweep's SIGKILL, main "
           "returned %s and printed [%s]; expected the operation's own status %s and [%s]"
           % (arm, status, " | ".join(lines), SWEEP_STATUS, " | ".join(expected)))
    expect(not still, "#1096 AC1 %s (B5): the exit sweep did not end the orphan %d, a stray of the operation's group"
           % (arm, rec["pid"]))


def s1151(R, base):
    natural_end(R, base, "single")
    natural_end(R, base, "double")
    deadline_end(R, base)
    stop_end(R, base)
    sweep_after_tree(R, base)
    ends_together(R, base, "closed")
    ends_together(R, base, "held")
    ends_ordered(R, base, False)
    ends_ordered(R, base, True)
    sweep_reports(R, base)
    sweep_left(R, base)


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

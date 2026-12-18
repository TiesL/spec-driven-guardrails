"""S1151 / F74: A116 D6 3b deterministic acceptance-cutoff regression (#1105).

Run from the checkout: python3 -I test/fixtures/merge-risk-run-1035/await_cutoff_1105.py
Only the offline session's local clock and I/O timing are controlled. Its actual
tagged reader, waiter and atomic writer run without main; there is no replacement
waiter. Integer milliseconds drive all schedules; no real sleep is used.
Probe directories are retained under TMPDIR for the role-resource handoff.
"""

import builtins
import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace


ROOT = Path(__file__).resolve().parents[3]
SESSION = ROOT / "test/behavior/eval-run-offline-session.py"
SCHEDULES = (
    ("oversleep", False),
    ("crossing-poll", False),
    ("exact-cutoff", False),
    ("timely-delayed-writer", True),
    ("no-match", False),
)


def run_schedule(name, expected):
    spec = importlib.util.spec_from_file_location("offline_cutoff", SESSION)
    session = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(session)
    folder = Path(tempfile.mkdtemp(prefix="s1151-cutoff-%s-" % name))
    descendant = folder / ("descendant-%d.json" % os.getpid())
    wait = folder / ("await-%d.json" % os.getpid())
    trace, polls, failures = [], [], []
    tick = [0]
    clock_started = [False]
    expiry_observed = [False]
    writes, renames = [], []

    def check(condition, message):
        if not condition:
            failures.append(message)

    def publish():
        temporary = Path(str(descendant) + ".tmp")
        temporary.write_text(json.dumps({"pid": os.getpid(), "tag": "d4"}))
        os.rename(temporary, descendant)
        trace.append("publish@%d" % tick[0])

    def monotonic():
        now = tick[0]
        trace.append("clock@%d" % now)
        if not clock_started[0]:
            clock_started[0] = True
            # Start is zero; the process next runs at logical 4.980 s.
            tick[0] = 4980
        elif now >= 5000:
            expiry_observed[0] = True
        return now / 1000

    def sleep(seconds):
        check(0 < seconds <= 0.05, "sleep must be positive and at most 50 ms")
        check(seconds <= (5000 - tick[0]) / 1000 + 1e-12,
              "sleep must be capped by the remaining budget")
        trace.append("sleep@%d request=%d" % (tick[0], round(seconds * 1000)))
        if name == "oversleep":
            tick[0] = 5010
            publish()
            tick[0] = 5020
        else:
            tick[0] += round(seconds * 1000)
        trace.append("resume@%d" % tick[0])

    reader = session.tagged_record

    def timed_reader(record_dir, tag):
        polls.append(tick[0])
        check(not expiry_observed[0], "poll after observed expiry")
        check(tick[0] < 5000, "poll began at or after cutoff")
        trace.append("poll-begin@%d" % tick[0])
        if len(polls) > 3:
            raise AssertionError("probe invalid: waiter did not terminate")
        if name in ("crossing-poll", "exact-cutoff", "timely-delayed-writer"):
            tick[0] = {"crossing-poll": 5020, "exact-cutoff": 5000,
                       "timely-delayed-writer": 4999}[name]
            publish()
        candidate = reader(record_dir, tag)
        trace.append("poll-end@%d candidate=%s" % (tick[0], json.dumps(candidate)))
        return candidate

    def observed_open(path, mode="r", *args, **kwargs):
        if os.fspath(path).startswith(str(wait)) and "w" in mode:
            writes.append(os.fspath(path))
            check(os.fspath(path) == str(wait) + ".tmp", "wait writer bypassed temporary file")
        return builtins.open(path, mode, *args, **kwargs)

    def writer_pid():
        # getpid is the first operation of the existing record writer, after
        # the wait's decision. Delay there, retaining its real PID and writer.
        if name == "timely-delayed-writer":
            tick[0] = 6010
            trace.append("writer-delayed@6010")
        return os.getpid()

    def observed_rename(source, target):
        if os.fspath(target) == str(wait):
            renames.append((os.fspath(source), os.fspath(target)))
            check(not wait.exists(), "wait record rewritten")
            check(os.fspath(source) == str(wait) + ".tmp", "wait rename has wrong source")
            if name == "timely-delayed-writer":
                tick[0] = 6020
            trace.append("wait-rename@%d" % tick[0])
        return os.rename(source, target)

    session.time = SimpleNamespace(monotonic=monotonic, sleep=sleep)
    session.tagged_record = timed_reader
    session.open = observed_open
    # Do not mutate the interpreter's shared os or time modules.
    session.os = SimpleNamespace(**{key: getattr(os, key) for key in
                                   ("environ", "path", "listdir")},
                                 getpid=writer_pid, rename=observed_rename)
    session.await_descendant({"record_dir": str(folder), "tag": "d4", "seconds": 5})
    check(wait.is_file(), "actual wait record missing")
    record = json.loads(wait.read_text())
    check(record.get("pid") == os.getpid() and record.get("home") == os.environ.get("HOME")
          and record.get("tag") == "d4", "actual wait record identity/tag invalid")
    check(record.get("matched") is expected,
          "actual wait record matched=%s, expected %s" %
          (json.dumps(record.get("matched")), json.dumps(expected)))
    check(len(writes) == len(renames) == 1, "wait record must be written and renamed exactly once")
    if name == "timely-delayed-writer":
        check(record.get("waited_ms", 0) > 5000, "delayed-writer control did not cross the cutoff")
    check(not Path(str(wait) + ".tmp").exists(), "wait temporary file remains")
    if name != "no-match":
        check(reader(str(folder), "d4"), "real reader cannot see published tagged record")
    else:
        check(not reader(str(folder), "d4"), "no-match schedule unexpectedly has a tag")
    # Late arrival after expiry/terminal success cannot cause another poll or
    # rewrite; advance the clock and publish through real files after return.
    before = wait.read_bytes()
    tick[0] = 7000
    publish()
    check(wait.read_bytes() == before and len(writes) == len(renames) == 1,
          "terminal wait record changed after later publication")
    print("%s: %s" % (name, "FAIL" if failures else "PASS"))
    print("  trace: " + "; ".join(trace))
    print("  record: " + json.dumps(record, sort_keys=True))
    print("  evidence: " + str(folder))
    for failure in failures:
        print("  FAIL S1151 %s: %s" % (name, failure))
    return bool(failures)


if __name__ == "__main__":
    failed = sum(run_schedule(name, expected) for name, expected in SCHEDULES)
    print("S1151 cutoff: %d/5 schedules failed" % failed)
    sys.exit(1 if failed else 0)

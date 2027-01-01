#!/usr/bin/env python3
"""Scenario driver for S1420-S1423 (#1199; A168 and its addendum 1): S942's and
S923's deadline arms under a slow machine.

Usage: python3 -I lme-1199.py <tracked copy of the repository> <scenario id>
Needs $SANDBOX (test/lib.sh sandbox_create). Prints `FAIL:` lines to stderr and
exits 1 on any failure.

In the copy only, the fake `gh` (test/fixtures/lme-858-gh.py) is moved aside and
replaced by a wrapper that runs it after a delay. The wrapper acts only while the
deadline arm's fault is set (`fail.<kind>` holds `sleep`), so every other arm of
the scenario is served as before. A delay therefore comes before the served fake
records the request. The copy's own lme-858.py then runs the whole scenario.

The wrapper logs one line per event of the arm: `run` (one per `verify` run, its
`repo view` read), `delayed` (the injected fault) and `forward` (the arm's own
read reached the served fake).
"""
import os
import subprocess
import sys

COPY = os.path.abspath(sys.argv[1])
SCEN = sys.argv[2]
SANDBOX = os.environ["SANDBOX"]

# id: (lme-858.py scenario, fault kind of the arm, read that is delayed, seconds, only the first one)
FAULTS = {
    "S1420": ("942", "commits", "commits", 5, True),
    "S1421": ("923", "comments", "comments", 5, True),
    # above the last rung's 48 s deadline, so no verify run of the arm gets past this read
    "S1422": ("923", "comments", "user", 60, False),
    # above the first deadline in every verify run of the arm, within the second
    "S1423": ("942", "commits", "user", 4, False),
}

WRAPPER = '''#!/usr/bin/env python3
import fcntl
import json
import os
import re
import runpy
import sys
import time

SERVED = %(served)r
EVENTS = %(events)r
KIND, READ, SECONDS, ONCE = %(kind)r, %(read)r, %(seconds)r, %(once)r


def is_read(name, argv):
    if argv[:1] != ["api"]:
        return False
    if name == "commits":
        return any("/compare/" in a and "page=" in a for a in argv)
    if name == "comments":
        return any(re.search(r"/issues/[0-9]+/comments", a) for a in argv)
    return name in argv


def event(line):
    """Append `line`; returns the lines logged before it."""
    with open(EVENTS, "a+", encoding="utf-8") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        f.seek(0)
        seen = f.read().split()
        f.write(line + "\\n")
    return seen


state_path, argv = sys.argv[1], sys.argv[2:]
with open(state_path + ".lock", "w") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    with open(state_path, encoding="utf-8") as f:
        state = json.load(f)
if (state.get("fail", {}).get(KIND) or {}).get("sleep"):
    if argv[:2] == ["repo", "view"]:
        event("run")
    if is_read(READ, argv):
        # the marker is in the events file: each verify run of the arm has a fresh world
        if not ONCE or "delayed" not in event("seen-" + READ):
            event("delayed")
            time.sleep(SECONDS)
    if is_read(KIND, argv):
        event("forward")
runpy.run_path(SERVED, run_name="__main__")
'''

failures = []


def check(cond, msg):
    if not cond:
        failures.append(msg)
        sys.stderr.write("    FAIL: %s — %s\n" % (SCEN, msg))
    return bool(cond)


def main():
    scenario, kind, read, seconds, once = FAULTS[SCEN]
    fixtures = os.path.join(COPY, "test", "fixtures")
    fake = os.path.join(fixtures, "lme-858-gh.py")
    served = os.path.join(fixtures, "lme-858-gh-served.py")
    events_path = os.path.join(SANDBOX, "lme-1199.events")
    os.rename(fake, served)
    with open(fake, "w", encoding="utf-8") as f:
        f.write(WRAPPER % {"served": served, "events": events_path, "kind": kind, "read": read,
                           "seconds": seconds, "once": once})
    inner = os.path.join(SANDBOX, "inner")
    os.makedirs(inner)
    p = subprocess.run([sys.executable, "-I", os.path.join(fixtures, "lme-858.py"), COPY, scenario],
                       env=dict(os.environ, SANDBOX=inner), stderr=subprocess.PIPE)
    err = p.stderr.decode("utf-8", "replace")
    lines = [l.strip() for l in err.split("\n") if l.strip()]
    failed = [l for l in lines if l.startswith("FAIL: S%s " % scenario)]
    shown = " | ".join(failed) if failed else (" | ".join(lines[-5:]) or "no FAIL line")
    events = []
    if os.path.exists(events_path):
        with open(events_path, encoding="utf-8") as f:
            events = f.read().split()
    runs = events.count("run")

    if not check("delayed" in events, "the %s read of S%s's deadline arm was never delayed (exit %d; %s)"
                 % (read, scenario, p.returncode, shown)):
        return
    if SCEN == "S1422":
        check(p.returncode == 1 and any("comments read was never requested" in l for l in failed),
              "S923 did not fail for a comments read that was never requested: exit %d after %d verify run(s) of "
              "the arm; %s" % (p.returncode, runs, shown))
        check(all("comments read" in l for l in failed), "S923 also failed outside its comments arm: %s" % shown)
        return
    check(p.returncode == 0, "S%s failed with its %s read %d s slow to reach the fake: exit %d; %s"
          % (scenario, read, seconds, p.returncode, shown))
    check("forward" in events, "S%s's deadline arm ended without the served fake receiving its %s read "
          "(%d verify run(s) of the arm, exit %d)" % (scenario, kind, runs, p.returncode))
    check(runs >= 2, "S%s's deadline arm made %d verify run(s): a delay longer than its first deadline needs "
          "another" % (scenario, runs))


if __name__ == "__main__":
    main()
    sys.exit(1 if failures else 0)

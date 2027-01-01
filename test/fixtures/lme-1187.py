#!/usr/bin/env python3
"""Scenario driver for S1384 and S1385 (#1187; A158 Decision 1): a failed local evidence run keeps its suite output.

Usage: python3 -I lme-1187.py <repo root> <scenario number>
Needs $SANDBOX (test/lib.sh sandbox_create). Prints `FAIL:` lines to stderr and exits 1 on any failure.

Seam: the public `local-macos-evidence.sh run <pr>` with the A84 adapters of test/fixtures/lme-857.py (fake gh and
sw_vers on PATH, a fixture HOME whose git config points at a bare repository). This driver only replaces the simulated
suite. Every expected output is written here as literal bytes, and nothing reads the script's source.
"""
import collections
import importlib.util
import os
import re
import signal
import stat
import subprocess
import sys
import time

# lme-857.py reads the same two arguments and $SANDBOX when it is imported; its main() does not run.
sys.dont_write_bytecode = True
_spec = importlib.util.spec_from_file_location(
    "lme857", os.path.join(os.path.dirname(os.path.abspath(__file__)), "lme-857.py"))
lme = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(lme)
check = lme.check

# More than 40 lines, with bytes that are not UTF-8, on stdout and stderr, so neither the printed tail of 40 lines nor
# a text round trip passes for the copy. No NUL: the run's `grep` would then read the summary lines as a binary match.
BODY = (b"lme1187 first line\n"
        b"lme1187 raw \x01\xff bytes\r\n"
        + b"".join(b"lme1187 line %02d\n" % i for i in range(1, 61))
        + b"lme1187 on stderr\n")
FAILED = BODY + b"Tests: 2 passed, 1 failed - c\nCases run: 3\n"
SHORT = BODY + b"Tests: 2 passed.\nCases run: 2\n"
PASSED = BODY + b"Tests: 3 passed.\nCases run: 3\n"
STOPPED = BODY + b"lme1187 written at stop\n"

SHAPE = re.compile(r"^[0-9]{8}T[0-9]{6}Z-pr[1-9][0-9]*-[0-9a-f]{12}-[0-9]+\.log$")
SEEDS = ["20200101T000000Z-pr3-aaaaaaaaaaaa-101.log", "20200201T000000Z-pr7-bbbbbbbbbbbb-102.log",
         "20200301T000000Z-pr900-cccccccccccc-103.log", "20200401T000000Z-pr7-dddddddddddd-104.log",
         "20200501T000000Z-pr12-eeeeeeeeeeee-105.log", "20200601T000000Z-pr7-ffffffffffff-106.log"]
FOREIGN = ["notes.txt", "suite.out", "20190101T000000Z-pr7-aaaaaaaaaaaa-100.log.bak",
           "20190101T000000Z-prx-aaaaaaaaaaaa-100.log", "20190101T000000Z-notes.log"]
SIBLING = "20190101T000000Z-pr7-aaaaaaaaaaaa-100.log"  # the name shape, one directory up
PREFIX = "local-macos-evidence: "


class Fixture(lme.Fixture):
    """lme-857's fixture repository and caller environment with this driver's simulated suite."""

    def _suite(self, mode, lines):
        out = lme.q(self.out)
        body = "#!/bin/bash\n# Fixture suite (S1384, S1385).\n" + self._meta("suite")
        if mode == "stop":
            body += "trap 'printf \"lme1187 written at stop\\n\"; exit 143' TERM\n"
        body += ("printf 'lme1187 first line\\n'\n"
                 "printf 'lme1187 raw \\001\\377 bytes\\r\\n'\n"
                 "i=1\nwhile [ \"$i\" -le 60 ]; do printf 'lme1187 line %02d\\n' \"$i\"; i=$((i + 1)); done\n"
                 "printf 'lme1187 on stderr\\n' >&2\n")
        if mode == "stop":
            # The shell's own "Terminated" notices must not reach the file: the expected bytes are exact.
            body += ("exec 2>/dev/null\n/bin/sleep 300 &\necho $! > %s/sleeper.pid\n: > %s/suite.ready\nwait\n"
                     % (out, out))
            return body
        summary, status = {"fail": ("Tests: 2 passed, 1 failed - c|Cases run: 3", 1),
                           "short": ("Tests: 2 passed.|Cases run: 2", 0),
                           "ok": ("Tests: 3 passed.|Cases run: 3", 0)}[mode]
        body += "".join("echo %s\n" % lme.q(line) for line in summary.split("|"))
        return body + "exit %d\n" % status


def log_dir(fx):
    return os.path.join(fx.home, "Library", "Logs", "local-macos-evidence")


def tmp_dir(fx):
    path = os.path.join(fx.dir, "tmp")
    os.makedirs(path, exist_ok=True)
    return path


def start(fx, extra=None):
    """(Popen, the whole second before the start); the run's TMPDIR is the fixture's own."""
    env = dict(extra or {}, TMPDIR=tmp_dir(fx))
    before = int(time.time())
    # Umask 0: the modes A158 names must come from the script, not from the caller's umask.
    old = os.umask(0)
    try:
        p = fx.start(["run", str(lme.PR)], env)
    finally:
        os.umask(old)
    if isinstance(p, OSError):
        raise AssertionError("the run could not start: %s" % p)
    return p, before


def finish(p, before, label, timeout=120):
    try:
        out, err = p.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        out, err = p.communicate()
        lme.fail("%s: the run did not finish within %ds" % (label, timeout))
    return {"rc": p.returncode, "out": out.decode("utf-8", "replace"), "err": err.decode("utf-8", "replace"),
            "pid": p.pid, "before": before, "after": int(time.time()) + 1}


def run(fx, label, extra=None):
    p, before = start(fx, extra)
    return finish(p, before, label)


def err_lines(r):
    return [re.sub(r"output in \S+/suite\.out", "output in <work>/suite.out", line)
            for line in r["err"].split("\n") if line]


def head_line(fx):
    return "%s%s PR %d, head %s, base %s" % (PREFIX, lme.REPO, lme.PR, fx.H, fx.B)


def started_lines(fx):
    return [head_line(fx), PREFIX + "/bin/bash test/platform-identity.sh",
            PREFIX + "/bin/bash test/run.sh (76 to 80 minutes; output in <work>/suite.out)"]


def failed_suite_lines(fx):
    """The stderr of a run whose suite exited 1, as the script prints it today."""
    tail = [line.decode("utf-8", "replace") for line in FAILED.split(b"\n")[:-1][-40:]]
    return (started_lines(fx) + [PREFIX + "last lines of '/bin/bash test/run.sh':"] + [t for t in tail if t]
            + [PREFIX + "the suite failed (exit 1)", PREFIX + "the run left no valid record."])


def added_lines(fx, r, label):
    """The stderr lines a failed-suite run printed beyond today's; today's must all still be there."""
    got, want = collections.Counter(err_lines(r)), collections.Counter(failed_suite_lines(fx))
    check(not (want - got), "%s: stderr lost today's lines: %r" % (label, list((want - got).elements())[:4]))
    return list((got - want).elements())


def names(path):
    return sorted(os.listdir(path)) if os.path.isdir(path) else []


def check_no_record(fx, r, label, code):
    check(r["rc"] == code, "%s: exit %s, expected %d; stderr: %s" % (label, r["rc"], code, lme.tail(r["err"])))
    check(not fx.records(), "%s: a v1 record was posted for a run that did not publish one" % label)
    check("record_comment_url=" not in r["out"], "%s: stdout printed record_comment_url=" % label)


def check_cleaned(fx, label):
    left = [n for n in names(tmp_dir(fx)) if n.startswith("local-macos-evidence.")]
    check(not left, "%s: the work directory was not removed: %r" % (label, left))
    check(not os.path.exists(fx.lock), "%s: the run left its lock behind" % label)


def check_kept(fx, r, expected, label):
    """Exactly one new file of the name shape: its name, bytes, modes, and the stderr line naming it."""
    directory = log_dir(fx)
    new = [n for n in names(directory) if n not in SEEDS and n not in FOREIGN]
    if not check(len(new) == 1, "%s: expected one kept suite output in %s, found %r"
                 % (label, "$HOME/Library/Logs/local-macos-evidence", names(directory))):
        return None
    name = new[0]
    want = r"^([0-9]{8}T[0-9]{6}Z)-pr%d-%s-%d\.log$" % (lme.PR, fx.H[:12], r["pid"])
    match = re.match(want, name)
    if check(match, "%s: the kept file is %s, expected <start UTC>-pr%d-%s-%d.log"
             % (label, name, lme.PR, fx.H[:12], r["pid"])):
        stamp = match.group(1)
        low, high = [time.strftime("%Y%m%dT%H%M%SZ", time.gmtime(t)) for t in (r["before"], r["after"])]
        check(low <= stamp <= high, "%s: the name's time %s is not the run's start (%s..%s)" % (label, stamp, low, high))
    path = os.path.join(directory, name)
    with open(path, "rb") as f:
        data = f.read()
    check(data == expected, "%s: the kept file is not a byte-exact copy of the suite output: %d bytes, expected %d; "
          "starts %r, ends %r" % (label, len(data), len(expected), data[:60], data[-60:]))
    mode = stat.S_IMODE(os.stat(path).st_mode)
    check(mode == 0o600, "%s: the kept file has mode %o, expected 600" % (label, mode))
    mode = stat.S_IMODE(os.stat(directory).st_mode)
    check(mode == 0o700, "%s: the directory has mode %o, expected 700" % (label, mode))
    said = [line for line in r["err"].split("\n")
            if os.path.join("Library", "Logs", "local-macos-evidence", name) in line]
    check(len(said) == 1, "%s: %d stderr lines name the kept file, expected one; stderr: %s"
          % (label, len(said), lme.tail(r["err"])))
    return name


def seed(fx):
    """Six older kept files, files of other names, and one of the name shape outside the directory."""
    directory = log_dir(fx)
    os.makedirs(directory)
    paths = [os.path.join(directory, n) for n in SEEDS + FOREIGN]
    paths.append(os.path.join(os.path.dirname(directory), SIBLING))
    for path in paths:
        lme.write(path, "seed %s\n" % os.path.basename(path))
        stamp = os.path.basename(path)
        when = time.mktime(time.strptime(stamp[:8], "%Y%m%d")) if stamp[:4].isdigit() else 0
        os.utime(path, (when, when))


def s1384():
    fx = Fixture("s1384", suite="fail")
    r = run(fx, "failing suite")
    check(fx.order() == ["identity", "suite"], "the commands did not run as set up (%r)" % fx.order())
    check_no_record(fx, r, "failing suite", 1)
    check(r["out"] == "", "failing suite: stdout is %r, expected nothing as before" % r["out"][:200])
    check_cleaned(fx, "failing suite")
    extra = added_lines(fx, r, "failing suite")
    check(len(extra) == 1, "failing suite: stderr gained %d lines, expected the one naming the kept file: %r"
          % (len(extra), extra[:3]))
    check_kept(fx, r, FAILED, "failing suite")


def stopped_arm(label, code, extra, interrupt):
    fx = Fixture("s1385-" + label.split()[0], suite="stop")
    p, before = start(fx, extra)
    ready = os.path.join(fx.out, "suite.ready")
    if interrupt:
        if check(lme.wait_for(ready, 60), "%s: the suite never got ready" % label):
            os.killpg(p.pid, signal.SIGINT)
    r = finish(p, before, label)
    # The deadline arm is only meaningful when the suite had written its output before the deadline.
    check(os.path.exists(ready), "%s: the suite never got ready, so there was no output to keep" % label)
    check_no_record(fx, r, label, code)
    lme.after_stop(fx, label)
    check_cleaned(fx, label)
    check_kept(fx, r, STOPPED, label)


def s1385():
    stopped_arm("timeout (deadline)", 124, {"LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS": "15"}, False)
    stopped_arm("interrupt (SIGINT)", 130, None, True)

    fx = Fixture("s1385-publish", gh={"fail_record_post": True})
    r = run(fx, "failed publication")
    check(fx.order() == ["identity", "suite"], "failed publication: the commands did not run (%r)" % fx.order())
    check_no_record(fx, r, "failed publication", 1)
    check_cleaned(fx, "failed publication")
    check_kept(fx, r, PASSED, "failed publication")

    fx = Fixture("s1385-short", suite="short")
    r = run(fx, "short case count")
    check_no_record(fx, r, "short case count", 1)
    check_cleaned(fx, "short case count")
    check_kept(fx, r, SHORT, "short case count (the suite itself exited 0)")

    library = lambda fx: os.path.join(fx.home, "Library")

    fx = Fixture("s1385-early", identity="fail")
    r = run(fx, "failure before the suite")
    check(fx.order() == ["identity"], "failure before the suite: order %r" % fx.order())
    check_no_record(fx, r, "failure before the suite", 1)
    check(not os.path.exists(library(fx)), "failure before the suite: $HOME/Library was made")

    fx = Fixture("s1385-pass")
    r = run(fx, "passing run")
    check(r["rc"] == 0 and len(fx.records()) == 1, "passing run: exit %s, %d records; stderr: %s"
          % (r["rc"], len(fx.records()), lme.tail(r["err"])))
    check(not os.path.exists(library(fx)), "passing run: $HOME/Library was made")
    check_cleaned(fx, "passing run")
    check(err_lines(r) == started_lines(fx) + [PREFIX + "publishing the log and the record on PR %d" % lme.PR],
          "passing run: stderr differs from today's: %r" % err_lines(r))
    check(re.match(r"\Arecord_comment_url=https://\S+\nlog_url=https://\S+\n\Z", r["out"]),
          "passing run: stdout differs from today's two lines: %r" % r["out"][:300])

    fx = Fixture("s1385-pass-seeded")
    seed(fx)
    listing = names(log_dir(fx))
    r = run(fx, "passing run over older kept files")
    check(r["rc"] == 0, "passing run over older kept files: exit %s" % r["rc"])
    check(names(log_dir(fx)) == listing, "a passing run changed the kept files: %r" % names(log_dir(fx)))

    fx = Fixture("s1385-five", suite="fail")
    seed(fx)
    r = run(fx, "failing run over six older kept files")
    check_no_record(fx, r, "failing run over six older kept files", 1)
    name = check_kept(fx, r, FAILED, "failing run over six older kept files")
    shaped = [n for n in names(log_dir(fx)) if SHAPE.match(n) and n not in FOREIGN]
    want = sorted(SEEDS[2:] + ([name] if name else []))
    check(shaped == want, "after a failing run the kept files are %r, expected the new one and the four newest "
          "older ones %r" % (shaped, want))
    check(all(n in names(log_dir(fx)) for n in FOREIGN), "a file without the name shape was removed: %r"
          % names(log_dir(fx)))
    check(os.path.exists(os.path.join(os.path.dirname(log_dir(fx)), SIBLING)),
          "a file outside the directory was removed")

    fx = Fixture("s1385-unwritable", suite="fail")
    lme.write(library(fx), "a file, so no directory can be made below it\n")
    r = run(fx, "unwritable location")
    check_no_record(fx, r, "unwritable location", 1)
    check_cleaned(fx, "unwritable location")
    extra = added_lines(fx, r, "unwritable location")
    check(len(extra) == 1, "unwritable location: stderr gained %d lines, expected one warning: %r"
          % (len(extra), extra[:3]))
    with open(library(fx)) as f:
        check(f.read().startswith("a file, "), "unwritable location: $HOME/Library was changed")


def main():
    fn = globals().get("s" + lme.SCEN)
    if fn is None:
        lme.fail("no such scenario")
    elif not os.path.isfile(lme.MODULE):
        lme.fail("local-macos-evidence.sh is absent at the repository root")
    else:
        fn()
    sys.exit(1 if lme.failures else 0)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Offline checks for #1075: the MRR lab's git failures name themselves (S1125-S1129).

Run by test/cases/s1125_lab_git_failure_names_itself.sh as

    python3 -I test/fixtures/merge-risk-run-1035/lab_git_failure.py

It loads matrix.py as a module (no scenario of the matrix runs), assigns its
REAL_GIT seam (A112 D1) an executable stand-in that fails chosen git commands
on demand and logs every call it gets, and drives the two public paths a lab
git failure takes: the git() helper and Lab.setup(). It looks only at what
those raise or return: the text of the Stop, the process, and the calls the
stand-in saw. It names no function of matrix.py beyond the ones the matrix's
own scenarios already use (git, Lab, Stop, LABS, REAL_GIT, RUNNER,
canary_values, new_canaries, all_forms, and each lab's all_canaries).

Prints one line per problem, "S11xx/<check> -- <what is wrong>"; exit 0 when
there is none, 1 otherwise. No network, no real credential: every canary is a
random value the matrix makes.
"""

import base64
import importlib.util
import json
import os
import re
import shlex
import shutil
import sys
import tempfile
import subprocess

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
PROBLEMS = []
SID = ["S0000"]
SCRATCH = []

# A112 D1: the bound on the stderr text of one message, in characters.
LIMIT = 800
REDACTED = "<redacted>"
LACKS = "setup: this checkout lacks the real-PR commits; the matrix needs full history"


def load_matrix():
    spec = importlib.util.spec_from_file_location("mrr_matrix", os.path.join(HERE, "matrix.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


m = load_matrix()
REAL = m.REAL_GIT


def problem(check, text):
    PROBLEMS.append("%s/%s — %s" % (SID[0], check, text))


def expect(condition, check, text):
    if not condition:
        problem(check, text)
    return bool(condition)


def shown(text):
    text = str(text)
    return repr(text if len(text) <= 300 else text[:300] + "...")


def scratch(prefix):
    path = os.path.realpath(tempfile.mkdtemp(prefix="gf1075-%s-" % prefix))
    SCRATCH.append(path)
    return path


# ------------------------------------------------------------------ the stand-in

# Written into the stand-in's own directory. It logs argv and cwd, then either
# answers as the rule for argv[0] says or runs the real git unchanged. It reads
# no environment variable for its behaviour: the lab's git environment is only
# HOME, PATH, GIT_CONFIG_NOSYSTEM, LANG and TMPDIR (A112 D1, Seam).
STANDIN = r'''
import json, os, sys
here = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(here, "rules.json")) as stream:
    cfg = json.load(stream)
args = sys.argv[1:]
with open(os.path.join(here, "calls.jsonl"), "a") as log:
    log.write(json.dumps({"args": args, "cwd": os.getcwd()}) + "\n")
rule = cfg["rules"].get(args[0]) if args else None
if rule is None:
    os.execv(cfg["real"], [cfg["real"]] + args)
out = bytes.fromhex(rule.get("stdout", ""))
report = rule.get("report")
if report == "stdin":
    out = sys.stdin.buffer.read()
elif report == "cwd":
    out = os.getcwd().encode()
elif report and report.startswith("env:"):
    out = os.environ.get(report[4:], "").encode()
sys.stdout.buffer.write(out)
sys.stdout.buffer.flush()
sys.stderr.buffer.write(bytes.fromhex(rule.get("stderr", "")))
sys.stderr.buffer.flush()
sys.exit(rule.get("rc", 0))
'''


def rule(rc, stderr=b"", stdout=b"", report=None):
    return {"rc": rc, "stderr": stderr.hex(), "stdout": stdout.hex(), "report": report}


class Standin(object):
    """An executable that stands in for git: rules by subcommand, a log of every call."""

    def __init__(self, rules=None):
        self.dir = scratch("standin")
        self.path = os.path.join(self.dir, "git")
        with open(os.path.join(self.dir, "standin.py"), "w") as stream:
            stream.write(STANDIN)
        with open(self.path, "w") as stream:
            stream.write("#!/bin/sh\nexec %s -I %s \"$@\"\n"
                         % (shlex.quote(sys.executable), shlex.quote(os.path.join(self.dir, "standin.py"))))
        os.chmod(self.path, 0o755)
        self.set(rules or {})

    def set(self, rules):
        log = os.path.join(self.dir, "calls.jsonl")
        if os.path.exists(log):
            os.remove(log)
        with open(os.path.join(self.dir, "rules.json"), "w") as stream:
            json.dump({"real": REAL, "rules": rules}, stream)

    def install(self):
        m.REAL_GIT = self.path
        return self

    def calls(self):
        log = os.path.join(self.dir, "calls.jsonl")
        if not os.path.exists(log):
            return []
        with open(log) as stream:
            return [json.loads(line) for line in stream if line.strip()]


def failure(check, call):
    """The text of the Stop that call() raises; a problem and None otherwise."""
    try:
        call()
    except m.Stop as stop:
        return str(stop)
    except Exception as exc:
        problem(check, "raised %s instead of the Stop: %s" % (type(exc).__name__, exc))
        return None
    problem(check, "the failing call returned without raising the Stop")
    return None


def cut_of(message):
    """N of a trailing '[+N more characters]', or None."""
    found = re.search(r"\[\+(\d+) more characters\]$", message)
    return int(found.group(1)) if found else None


# ---------------------------------------------------------------------- S1125

def s1125():
    """AC1: the Stop names the full command, the directory, the exit code and the stderr, on one line."""
    SID[0] = "S1125"
    work = scratch("cwd")
    elsewhere = scratch("inherited")
    site1 = ("clone", "-q", "--shared", "--no-checkout", "/lab/the checkout", "/lab/src")
    site2 = ("clone", "-q", "--bare", "/lab/src", "/lab/origin.git")
    push = ("push", "-q", "origin", "HEAD:refs/heads/main")
    Standin({"clone": rule(128, b"fatal: first line\nhint: second line\n\n"),
             "push": rule(3, b"error: rejected\n")}).install()
    msg1 = failure("explicit-cwd", lambda: m.git(*site1, cwd=work))
    if msg1 is not None:
        cmd1 = " ".join(shlex.quote(a) for a in site1)
        expect("\n" not in msg1 and "\r" not in msg1, "one-line", "the message spans several lines: %s" % shown(msg1))
        expect(cmd1 in msg1, "args", "the message does not show the full command, shell-quoted (%s): %s" % (cmd1, shown(msg1)))
        expect(re.search(r"\bexited 128\b", msg1) is not None, "exit-code", "the message does not say 'exited 128': %s" % shown(msg1))
        expect(work in msg1 and "(inherited)" not in msg1, "cwd",
               "the message does not name the explicit directory %s without '(inherited)': %s" % (work, shown(msg1)))
        expect("fatal: first line | hint: second line" in msg1, "stderr",
               "the message does not carry the stderr lines joined by ' | ': %s" % shown(msg1))
        expect(not msg1.rstrip().endswith("|"), "blank-lines", "a blank stderr line left a trailing separator: %s" % shown(msg1))
        spots = [msg1.find(cmd1), msg1.find("exited 128"), msg1.find(work), msg1.find("fatal: first line")]
        expect(all(s >= 0 for s in spots) and spots == sorted(spots), "order",
               "the parts are not in the order command, exit code, directory, stderr: %s" % shown(msg1))
    msg3 = failure("other-exit-code", lambda: m.git(*push, cwd=work))
    if msg3 is not None:
        expect(re.search(r"\bexited 3\b", msg3) is not None and "exited 128" not in msg3, "other-exit-code",
               "an exit code other than 128 is not the one shown: %s" % shown(msg3))
        expect("error: rejected" in msg3 and "push" in msg3, "other-command",
               "a failing push does not show its own command and stderr: %s" % shown(msg3))
    old = os.getcwd()
    os.chdir(elsewhere)
    try:
        here = os.getcwd()
        msg2 = failure("inherited-cwd", lambda: m.git(*site2))
    finally:
        os.chdir(old)
    if msg2 is not None:
        expect((here + " (inherited)") in msg2, "inherited-cwd",
               "a call without cwd does not name the process directory %s followed by '(inherited)': %s" % (here, shown(msg2)))
    if msg1 is not None and msg2 is not None:
        expect(msg1 != msg2 and "--shared" in msg1 and "--bare" not in msg1 and "--bare" in msg2 and "--shared" not in msg2,
               "sites-differ", "two clone sites do not give two different messages: %s and %s" % (shown(msg1), shown(msg2)))


# ---------------------------------------------------------------------- S1126

def s1126():
    """The stderr text is bounded, in characters, and an empty or invalid stderr still gives one line."""
    SID[0] = "S1126"
    work = scratch("cwd")
    standin = Standin().install()

    def message(check, stderr):
        standin.set({"clone": rule(128, stderr)})
        return failure(check, lambda: m.git("clone", "-q", "--bare", "src", "origin.git", cwd=work))

    msg = message("long", b"#" * 2000)
    if msg is not None:
        expect(msg.count("#") == LIMIT, "long-cut", "2000 characters of stderr show %d of them, not %d: %s" % (msg.count("#"), LIMIT, shown(msg)))
        expect(cut_of(msg) == 2000 - LIMIT, "long-marker",
               "the message does not end with '[+%d more characters]': %s" % (2000 - LIMIT, shown(msg[-80:])))
        expect("\n" not in msg, "long-one-line", "the long message spans several lines")
    msg = message("exact", b"#" * LIMIT)
    if msg is not None:
        expect(msg.count("#") == LIMIT and "more characters" not in msg, "exact-limit",
               "stderr of exactly %d characters was cut or marked: %s" % (LIMIT, shown(msg[-80:])))
    msg = message("one-over", b"#" * (LIMIT + 1))
    if msg is not None:
        expect(msg.count("#") == LIMIT and cut_of(msg) == 1, "one-over",
               "stderr of %d characters does not show %d of them and '[+1 more characters]': %s" % (LIMIT + 1, LIMIT, shown(msg[-80:])))
    msg = message("characters", ("é" * 1000).encode("utf-8"))
    if msg is not None:
        expect(msg.count("é") == LIMIT and cut_of(msg) == 1000 - LIMIT, "characters-not-bytes",
               "1000 two-byte characters do not show %d of them and '[+%d more characters]': %s" % (LIMIT, 1000 - LIMIT, shown(msg[-80:])))
    msg = message("many-lines", (b"#" * 100 + b"\n") * 20)
    if msg is not None:
        expect("\n" not in msg and 0 < msg.count("#") <= LIMIT and cut_of(msg) is not None, "many-lines",
               "20 lines of 100 characters are not one line cut at %d characters of text: %s" % (LIMIT, shown(msg[-80:])))
    msg = message("empty", b"")
    if msg is not None:
        expect("(no stderr)" in msg and "exited 128" in msg, "empty-stderr", "an empty stderr does not give '(no stderr)': %s" % shown(msg))
    msg = message("invalid-utf8", b"fatal: bad \xff\xfe bytes\n")
    if msg is not None:
        expect("fatal: bad" in msg and "bytes" in msg and "\n" not in msg, "invalid-utf8",
               "stderr with invalid UTF-8 does not still show its readable text on one line: %s" % shown(msg))


# ---------------------------------------------------------------------- S1127

def forms_of(value):
    """The value raw and its base64 runs at three alignments (the definition S1098 scans)."""
    raw = value.encode("utf-8")
    out = [value]
    for skip in (0, 1, 2):
        part = raw[skip:]
        part = part[: len(part) - len(part) % 3]
        if len(part) >= 12:
            out.append(base64.b64encode(part).decode("ascii"))
    return out


def leaked(message, text, window=10):
    """True when any run of `window` characters of text is in message (a part of it, not only all of it)."""
    return any(text[i:i + window] in message for i in range(len(text) - window + 1))


def s1127():
    """AC2: no canary of any live lab, in any form, reaches the message; the useful text around it stays."""
    SID[0] = "S1127"
    work = scratch("cwd")
    first = m.Lab("s1127a", m.RUNNER)
    # Both labs live: the check is that the canaries of every live lab are redacted.
    labs = [first, m.Lab("s1127b", m.RUNNER, alongside=[first])]
    # A live lab holds its planted set and every set the matrix appends to all_canaries (a renewed login,
    # as the renewal scenarios do). The withdrawn rehearsal (#1067) is not in it, so lab.rehearsal is None here.
    for lab in labs:
        lab.all_canaries.append(m.new_canaries())
    # LABS also holds stubs without canaries (matrix.py hook_mode); a failure must still be reported.
    m.LABS.append(type("L", (), {"base": labs[0].base})())
    names = ("claude", "codex-id", "codex-access", "codex-refresh")
    secrets = []
    for number, lab in enumerate(labs):
        for index, can in enumerate(lab.all_canaries):
            for name, value in zip(names, m.canary_values(can)):
                secrets.append(("lab%d set%d %s" % (number, index, name), value))
    known = set(m.all_forms([v for _, v in secrets]))
    for label, value in secrets:
        if not all(f.encode("utf-8") in known for f in forms_of(value)):
            problem("fixture", "the forms this check plants for %s are not in the forms the matrix scans" % label)
    standin = Standin().install()

    # In stderr: every canary of every live lab, raw and in each base64 run.
    for number, (label, value) in enumerate(secrets):
        forms = forms_of(value)
        lines = [b"fatal: form %d %s rejected" % (i, f.encode("utf-8")) for i, f in enumerate(forms)]
        standin.set({"clone": rule(128, b"\n".join(lines) + b"\n")})
        msg = failure("stderr-" + label.replace(" ", "-"), lambda: m.git("clone", "-q", "src", "origin.git", cwd=work))
        if msg is None:
            continue
        found = [i for i, f in enumerate(forms) if f in msg]
        expect(not found, "stderr-leak", "%s: form(s) %s of the value are in the message: %s" % (label, found, shown(msg)))
        if number == 0:
            expect("fatal: form 0 " in msg and " rejected" in msg, "stderr-context",
                   "the readable text around a canary is gone from the message: %s" % shown(msg))
            expect(REDACTED in msg, "stderr-marker", "a canary was removed without the '%s' marker: %s" % (REDACTED, shown(msg)))

    # In an argument, raw and as a base64 run.
    value = secrets[0][1]
    forms = forms_of(value)
    standin.set({"config": rule(1, b"error: could not lock config file\n")})
    msg = failure("argument", lambda: m.git("config", "--add", "http.extraheader", "Authorization: Bearer " + forms[0],
                                            "-c", "x=" + forms[1], cwd=work))
    if msg is not None:
        expect(forms[0] not in msg and forms[1] not in msg, "argument-leak", "a canary in an argument is in the message: %s" % shown(msg))
        expect("http.extraheader" in msg and "exited 1" in msg and REDACTED in msg, "argument-context",
               "the command is not shown with only the canary replaced by '%s': %s" % (REDACTED, shown(msg)))

    # In the directory.
    secret_dir = os.path.join(work, secrets[len(secrets) - 1][1])
    os.makedirs(secret_dir)
    standin.set({"status": rule(1, b"fatal: not a git repository\n")})
    msg = failure("directory", lambda: m.git("status", cwd=secret_dir))
    if msg is not None:
        expect(secrets[len(secrets) - 1][1] not in msg, "directory-leak", "a canary in the directory is in the message: %s" % shown(msg))
        expect("fatal: not a git repository" in msg and "exited 1" in msg and REDACTED in msg, "directory-context",
               "the message does not keep its text with only the canary replaced by '%s': %s" % (REDACTED, shown(msg)))

    # Straddling the cut: redacted before it is cut, so no part of the value survives.
    for form in forms_of(secrets[0][1]):
        standin.set({"clone": rule(128, b"#" * (LIMIT - 30) + form.encode("utf-8") + b"#" * 200)})
        msg = failure("straddle", lambda: m.git("clone", "-q", "src", "origin.git", cwd=work))
        if msg is not None:
            expect(not leaked(msg, form), "straddle-leak",
                   "a part of a canary that straddles the cut at %d characters is in the message: %s" % (LIMIT, shown(msg[-160:])))


# ---------------------------------------------------------------------- S1128

def s1128():
    """AC4: a deterministic clone failure stops Lab.setup() at the first clone, with no second attempt and no later git call."""
    SID[0] = "S1128"
    lab = m.Lab("s1128", m.RUNNER)
    standin = Standin({"clone": rule(128, b"fatal: could not read from remote repository\n")}).install()
    msg = failure("stop", lab.setup)
    if msg is not None:
        expect(msg.startswith("setup: git clone") and re.search(r"\bexited 128\b", msg) is not None, "stop",
               "Lab.setup() does not stop with a message that names the clone and exit 128: %s" % shown(msg))
    calls = standin.calls()
    clones = [c for c in calls if c["args"] and c["args"][0] == "clone"]
    expect(len(clones) == 1, "one-clone", "the failing clone was run %d times, not once (%d git calls in all)" % (len(clones), len(calls)))
    expect(bool(calls) and calls[-1]["args"][0] == "clone", "nothing-after",
           "a git call followed the failing clone: %s" % shown([c["args"][0] for c in calls]))


# ---------------------------------------------------------------------- S1129

def s1129():
    """Success and ok=False are unchanged: the real process comes back; nothing is built or raised."""
    SID[0] = "S1129"
    work = scratch("real")
    # Real git, no stand-in: the returned process is what git itself gave.
    proc = m.git("init", "-q", work)
    expect(proc.returncode == 0, "real-init", "a real git init did not return rc 0 (rc %s)" % proc.returncode)
    reference = subprocess.run([REAL, "rev-parse", "--git-dir"], cwd=work, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    proc = m.git("rev-parse", "--git-dir", cwd=work)
    expect((proc.returncode, proc.stdout, proc.stderr) == (reference.returncode, reference.stdout, reference.stderr), "real-success",
           "a succeeding real call does not return git's own rc, stdout and stderr: %s" % shown((proc.returncode, proc.stdout, proc.stderr)))
    bad = ("cat-file", "-e", "0123456789abcdef0123456789abcdef01234567")
    reference = subprocess.run([REAL] + list(bad), cwd=work, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        proc = m.git(*bad, cwd=work, ok=False)
        expect(reference.returncode != 0 and (proc.returncode, proc.stdout, proc.stderr) == (reference.returncode, reference.stdout, reference.stderr),
               "real-ok-false", "ok=False does not return git's own failing rc, stdout and stderr: %s" % shown((proc.returncode, proc.stderr)))
    except Exception as exc:
        problem("real-ok-false", "ok=False raised %s: %s" % (type(exc).__name__, exc))

    # A stand-in: what comes back is what the process gave, untouched.
    lab = m.Lab("s1129", m.RUNNER)
    canary = lab.canary["claude"]
    noisy = ("warning: %s is noise\n" % canary).encode("utf-8")
    standin = Standin({
        "rev-parse": rule(0, b"warning: noise\n", b"abc123\n"),
        "fetch": rule(5, noisy, b"partial\n"),
        "hash-object": rule(0, report="stdin"),
        "ls-files": rule(0, report="cwd"),
        "var": rule(0, report="env:FOO"),
    }).install()
    try:
        proc = m.git("rev-parse", "HEAD", cwd=work)
        expect((proc.returncode, proc.stdout, proc.stderr) == (0, b"abc123\n", b"warning: noise\n"), "success",
               "a succeeding call does not return its rc, stdout and stderr as the process gave them: %s" % shown((proc.returncode, proc.stdout, proc.stderr)))
    except Exception as exc:
        problem("success", "a succeeding call raised %s: %s" % (type(exc).__name__, exc))
    try:
        proc = m.git("fetch", "-q", cwd=work, ok=False)
        expect((proc.returncode, proc.stdout, proc.stderr) == (5, b"partial\n", noisy), "ok-false",
               "ok=False does not return the failing process as it was, stderr included: %s" % shown((proc.returncode, proc.stdout, proc.stderr)))
    except Exception as exc:
        problem("ok-false", "ok=False raised %s: %s" % (type(exc).__name__, exc))
    try:
        got = m.git("hash-object", "--stdin", data=b"payload").stdout
        expect(got == b"payload", "data", "the data argument does not reach the process's stdin: %s" % shown(got))
        got = m.git("ls-files", cwd=work).stdout.decode("utf-8").strip()
        expect(got == work, "cwd", "the cwd argument is not the process's directory: %s, not %s" % (shown(got), shown(work)))
        got = m.git("var", env={"FOO": "bar-value"}).stdout
        expect(got == b"bar-value", "env", "the env argument does not reach the process: %s" % shown(got))
    except Exception as exc:
        problem("plumbing", "a succeeding call raised %s: %s" % (type(exc).__name__, exc))

    # The one Stop the lab raises for itself keeps its text.
    standin.set({"cat-file": rule(1, b"fatal: bad object\n")})
    msg = failure("lacks-real-pr-commits", lab.setup)
    if msg is not None:
        expect(msg == LACKS, "lacks-real-pr-commits", "the Stop for a checkout without the real-PR commits changed: %s" % shown(msg))
    names = [c["args"][0] for c in standin.calls()]
    expect(names and set(names) == {"cat-file"}, "lacks-stops-early", "git calls other than the cat-file probe ran before that Stop: %s" % shown(names))


def main():
    for check in (s1125, s1126, s1127, s1128, s1129):
        try:
            check()
        except Exception as exc:  # report, never hide, an unexpected stop of a check
            problem("check", "the check stopped on %s: %s" % (type(exc).__name__, exc))
        finally:
            m.REAL_GIT = REAL
    m.cleanup()
    for path in SCRATCH:
        shutil.rmtree(path, ignore_errors=True)
    for line in PROBLEMS:
        print(line)
    return 1 if PROBLEMS else 0


if __name__ == "__main__":
    sys.exit(main())

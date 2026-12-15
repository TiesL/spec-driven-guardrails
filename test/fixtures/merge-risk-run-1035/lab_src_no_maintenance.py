#!/usr/bin/env python3
"""Offline check for #1075 addendum 1: the lab's commit in `src` starts no background maintenance (S1136).

Run by test/cases/s1136_lab_src_starts_no_background_maintenance.sh as

    python3 -I test/fixtures/merge-risk-run-1035/lab_src_no_maintenance.py

It loads matrix.py as a module (no scenario of the matrix runs), assigns its
REAL_GIT seam (A112 D1) an executable pass-through that turns git's trace2
event log on and then runs the real git, points the module's ROOT at a scratch
checkout (full history, one untracked file, so the lab commits what it copies
into `src`), and runs Lab.setup(). It reads only the trace: which process ran
which git command in which worktree. It asserts the spawn, not the race (the
clone failure of A112 addendum 1 is a timing accident and not deterministic),
and not the text of any configuration key.

Prints one line per problem, "S1136/<check> -- <what is wrong>", and one line
"NOT-APPLICABLE ..." when the check cannot say anything about the cause;
exit 0 when there is no problem, 1 otherwise. No network, no real credential.
"""

import importlib.util
import json
import os
import shlex
import shutil
import subprocess
import sys
import tempfile
import time

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
PROBLEMS = []
NOTES = []
SCRATCH = []

# The git commands whose child process is background maintenance (A112 addendum 1, H7).
BACKGROUND = ("maintenance", "gc", "commit-graph")
LAB_COMMIT_MESSAGE = "lab: this working tree"


def load_matrix():
    spec = importlib.util.spec_from_file_location("mrr_matrix", os.path.join(HERE, "matrix.py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


m = load_matrix()
REAL = m.REAL_GIT
REAL_ROOT = m.ROOT


def problem(check, text):
    PROBLEMS.append("S1136/%s — %s" % (check, text))


def scratch(prefix):
    path = os.path.realpath(tempfile.mkdtemp(prefix="s1136-%s-" % prefix))
    SCRATCH.append(path)
    return path


def run(args, cwd=None, env=None):
    proc = subprocess.run(args, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if proc.returncode != 0:
        raise RuntimeError("%s exited %d: %s" % (" ".join(shlex.quote(a) for a in args), proc.returncode,
                                                  proc.stderr.decode("utf-8", "replace").strip()))
    return proc


# ------------------------------------------------------------ the trace pass-through

def tracing_git(directory):
    """An executable `git` that writes trace2 events to <directory>/trace.jsonl and runs the real git.

    Every git process the lab starts, and every process those start (a detached
    one included), inherits the variable and appends to the same file.
    """
    path = os.path.join(directory, "git")
    trace = os.path.join(directory, "trace.jsonl")
    with open(path, "w") as stream:
        stream.write("#!/bin/sh\nGIT_TRACE2_EVENT=%s\nexport GIT_TRACE2_EVENT\nexec %s \"$@\"\n"
                     % (shlex.quote(trace), shlex.quote(REAL)))
    os.chmod(path, 0o755)
    return path, trace


def settle(trace):
    """Wait, bounded, until the trace stops growing (a detached process may still be writing)."""
    last = -1
    deadline = time.time() + 3.0
    while time.time() < deadline:
        size = os.path.getsize(trace) if os.path.exists(trace) else 0
        if size == last:
            return
        last = size
        time.sleep(0.25)


def read_trace(trace):
    """{process id: {"argv", "name", "worktree", "children"}} from a trace2 event file.

    The process id is the event's `sid`, which is the parent's sid plus a slash
    plus the process's own, so a child's id starts with its parent's.
    """
    procs = {}
    if not os.path.exists(trace):
        return procs
    with open(trace) as stream:
        for line in stream:
            try:
                event = json.loads(line)
            except ValueError:
                continue
            sid = event.get("sid")
            if not sid:
                continue
            proc = procs.setdefault(sid, {"argv": None, "name": None, "worktree": None, "children": []})
            kind = event.get("event")
            if kind == "start" and proc["argv"] is None:
                proc["argv"] = event.get("argv")
            elif kind == "cmd_name" and proc["name"] is None:
                proc["name"] = event.get("name")
            elif kind == "def_repo" and proc["worktree"] is None and event.get("worktree"):
                proc["worktree"] = os.path.realpath(event["worktree"])
            elif kind == "child_start":
                proc["children"].append(event.get("argv") or [])
    return procs


def command_of(argv):
    """The git subcommand of an argv: skips argv[0] and the options git takes before it."""
    args = list(argv[1:])
    while args:
        head = args[0]
        if head in ("-c", "-C", "--git-dir", "--work-tree", "--namespace", "--exec-path"):
            args = args[2:]
        elif head.startswith("-"):
            args = args[1:]
        else:
            return head
    return None


def background_in(procs, worktree):
    """Descriptions of every background-maintenance process of `worktree`, or a child that one would start.

    A process counts when its worktree is the one asked for and its command is
    maintenance, gc or commit-graph; a process of that worktree that starts such
    a child (the `child_start` line) counts as well, so the spawn is seen at once,
    without waiting for the child to write its own first event.
    """
    found = []
    for sid, proc in sorted(procs.items()):
        if proc["worktree"] != worktree:
            continue
        if proc["name"] in BACKGROUND:
            found.append("%s (process %s)" % (proc["name"], sid.rsplit("/", 1)[-1]))
        for argv in proc["children"]:
            if command_of(argv) in BACKGROUND:
                found.append("child: %s (started by a %s in the same worktree)" % (" ".join(argv), proc["name"]))
    return found


def committed(procs, worktree):
    """True when a `git commit` of the lab's own message ran in `worktree`."""
    for proc in procs.values():
        argv = proc["argv"] or []
        if proc["worktree"] == worktree and command_of(argv) == "commit" and LAB_COMMIT_MESSAGE in argv:
            return True
    return False


# ---------------------------------------------------------------------- the check

def lab_checkout(env):
    """A scratch checkout of this repository: full history through alternates, one untracked file."""
    root = os.path.join(scratch("root"), "checkout")
    run([REAL, "clone", "-q", "--shared", REAL_ROOT, root], env=env)
    with open(os.path.join(root, "UNTRACKED-FOR-S1136.txt"), "w") as stream:
        stream.write("a file the checkout does not track, so the lab commits what it copies\n")
    return root


def control(directory, tool, trace, env):
    """Does a plain commit, in a fresh repository with default configuration, start background maintenance?"""
    repo = os.path.join(directory, "control")
    run([REAL, "init", "-q", repo], env=env)
    run([tool, "commit", "-q", "--allow-empty", "-m", "control"], cwd=repo, env=env)
    settle(trace)
    return background_in(read_trace(trace), os.path.realpath(repo))


def s1136():
    home = scratch("home")
    with open(os.path.join(home, ".gitconfig"), "w") as stream:
        stream.write("[user]\n\tname = S1136\n\temail = s1136@example.invalid\n[init]\n\tdefaultBranch = main\n")
    env = {"HOME": home, "PATH": os.environ.get("PATH", "/usr/bin:/bin"), "GIT_CONFIG_NOSYSTEM": "1",
           "LANG": os.environ.get("LANG", "C"), "TMPDIR": scratch("tmp")}

    # The control, first: this git must start background maintenance after a commit by default.
    cdir = scratch("control")
    ctool, ctrace = tracing_git(cdir)
    if not control(cdir, ctool, ctrace, env):
        NOTES.append("NOT-APPLICABLE S1136 — this git starts no auto-maintenance after a commit, so the cause cannot occur here")
        return

    # The lab: Lab.setup() on a scratch checkout, through the tracing pass-through.
    ldir = scratch("trace")
    tool, trace = tracing_git(ldir)
    m.REAL_GIT = tool
    m.ROOT = lab_checkout(env)
    lab = m.Lab("s1136", m.RUNNER)
    try:
        lab.setup()
    except m.Stop as stop:
        if "lacks the real-PR commits" in str(stop):
            NOTES.append("NOT-APPLICABLE S1136 — this checkout lacks the real-PR commits the lab needs (full history)")
            return
        problem("setup", "Lab.setup() stopped before the check could run: %s" % stop)
        return
    finally:
        m.REAL_GIT = REAL
        m.ROOT = REAL_ROOT
    settle(trace)
    procs = read_trace(trace)
    src = os.path.realpath(lab.src)
    if not committed(procs, src):
        problem("vacuous", "the trace holds no `git commit -m '%s'` run in the lab's src (%s): the check would pass for the wrong reason"
                % (LAB_COMMIT_MESSAGE, src))
        return
    found = background_in(procs, src)
    if found:
        problem("background-process", "a git command run in the lab's src started background maintenance (%d): %s"
                % (len(found), "; ".join(found)))


def main():
    try:
        s1136()
    except Exception as exc:  # report, never hide, an unexpected stop of the check
        problem("check", "the check stopped on %s: %s" % (type(exc).__name__, exc))
    finally:
        m.REAL_GIT = REAL
        m.ROOT = REAL_ROOT
    m.cleanup()
    for path in SCRATCH:
        shutil.rmtree(path, ignore_errors=True)
    for line in NOTES:
        print(line)
    for line in PROBLEMS:
        print(line)
    return 1 if PROBLEMS else 0


if __name__ == "__main__":
    sys.exit(main())

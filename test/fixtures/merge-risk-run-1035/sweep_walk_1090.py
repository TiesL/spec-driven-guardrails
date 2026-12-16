#!/usr/bin/env python3
"""In-process harness (H) for #1090 (A107 addendum 5 amendment 10 Z6 "Test Seam"), run by matrix.py as

    python3 -I test/fixtures/merge-risk-run-1035/sweep_walk_1090.py <s1097|s1098> RUNNER

It loads RUNNER (test/behavior/merge-risk-run, or a copy given with matrix.py --runner) as a module, the way
the runner loads its own siblings (`_load`), and wraps one existing call for one step: a fault the command line
cannot place on every OS. It adds no Seam to the runner. seam.md section 7 describes it. One line per problem;
exit 0 when there is none, 1 otherwise. No model call, no network, no real credential: the only values are
canaries made here, under a fresh directory below $TMPDIR.

s1097 (piece A, the sweep; drives `sweep_session` and `launch_session` with a stub run, credentials and Adapter):
  (h1)  #1090 AC1: the session copy is a link to a file outside the run directory, and the deletion is refused
        twice (`CONT._remove_session_file` raises). The `credential-file-left` line and the `left` ledger entry
        name the link's own path relative to the run directory.
  (h1c) AC1's And, control: the same with a regular copy; line and entry carry the copy's path (Y2).
  (h2)  #1090 AC5, with a launch fault: the copy is a regular file, step 1's `scan.add_auth` raises an
        unforeseen exception and the deletion is refused twice. `launch_session` ends with the launch's fault,
        prints `sweep-error type=<the sweep's type>`, and the left copy is named in the line and the ledger.
  (h3)  #1090 AC5, without one: as (h2) with a launch that returns; `launch_session` ends with the sweep's
        exception, and the left copy is named in the line and the ledger.
s1098 (piece B, P12 (g)'s walk; drives `p12g_entries` on a tree under $TMPDIR):
  (g9)  #1090 AC3: the classification of directory `d` (its `os.lstat`) returns d's real stat, then `d` is
        renamed away and a link to an outside directory, which holds a marker file, takes its place. The walk
        counts an unread entry (None) and never yields the marker's bytes.
  (g10) #1090 AC3, the ancestor swap (Z4): `d` is listed; before its child is classified, `d` is swapped the
        same way. The walk never yields the marker's bytes, and yields d's own child (Z4: a swap after the
        open changes nothing the walk reaches).
  (g11) control: the same tree, no swap: the walk yields every file's bytes and no unread entry.
Each swap arm checks that the wrapped call fired and that the link is in d's place afterwards; otherwise it
reports a setup problem, never a pass. A walk that classifies a name with neither `os.lstat` nor `os.stat(...,
follow_symlinks=False)` gives the wrapper nothing to fire on, which is that setup problem too (Z4 names `lstat`).
"""

import contextlib
import errno
import importlib.machinery
import importlib.util
import io
import os
import secrets
import shutil
import stat
import sys
import tempfile
import threading

sys.dont_write_bytecode = True

PROBLEMS = []
SID = ["S0000"]


def problem(message):
    PROBLEMS.append("%s — %s" % (SID[0], message))


def expect(condition, message):
    if not condition:
        problem(message)
    return bool(condition)


def j(*parts):
    return os.path.join(*parts)


def wb(path, data, mode=0o600):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as stream:
        stream.write(data)
    os.chmod(path, mode)


def load_runner(path):
    """The runner as a module, as its own `_load` loads its siblings; the file has no .py suffix."""
    loader = importlib.machinery.SourceFileLoader("merge_risk_run_h1090", path)
    spec = importlib.util.spec_from_file_location(loader.name, path, loader=loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


def parse(text):
    out = []
    for line in text.splitlines():
        parts = line.split(" ")
        if parts and parts[0]:
            out.append((parts[0], dict(p.split("=", 1) for p in parts[1:] if "=" in p)))
    return out


# ================================================================== s1097, piece A

class StubRun(object):
    """What `sweep_session` uses of a Run: the run directory, HOME, the scan set and the ledger append."""

    def __init__(self, root, scan):
        self.root = root
        self.home = j(root, "..", "home")
        self.scan = scan
        self.lock = threading.RLock()
        self.ledger = []

    def append(self, kind, **fields):
        self.ledger.append(dict(fields, kind=kind))

    def left_entries(self):
        return [e for e in self.ledger if e.get("kind") == "credential-file" and e.get("code") == "left"]


class StubCreds(object):
    def __init__(self):
        self.claude = "cnry-h1090-" + secrets.token_hex(16)
        self.codex_auth = None


class SweepFault(Exception):
    """An unforeseen exception in step 1 of the sweep (#1090 AC5)."""


class LaunchFault(Exception):
    """The launch's own exception (#1090 AC5, with a launch fault)."""


class FaultingScan(object):
    """A scan set whose `add_auth` raises: step 1's unforeseen exception (#1090 finding 5's example)."""

    def __init__(self, inner):
        self.inner = inner
        self.calls = 0

    def add_auth(self, data):
        self.calls += 1
        raise SweepFault()

    def __getattr__(self, name):
        return getattr(self.inner, name)


class StubAdapter(object):
    """Writes the runtime's `.credentials.json` into the Claude session, then raises or returns."""

    def __init__(self, fault):
        self.fault = fault
        self.called = 0

    def launch(self, launch, env, attempt, sample_kind=None, artifacts=None, **_):
        self.called += 1
        wb(j(launch.session.claude_config, ".credentials.json"), b'{"note": "written by the runtime"}\n')
        if self.fault:
            raise LaunchFault()
        return False


@contextlib.contextmanager
def refused_deletion(R):
    """`CONT._remove_session_file` refuses: the deletion is refused twice (unlink, and unlink after the parent
    is made searchable), as a session can make it on macOS with `chflags -h uchg` but not portably."""
    calls = []
    real = R.CONT._remove_session_file

    def refuse(path, *args, **kwargs):
        calls.append(path)
        raise PermissionError(errno.EPERM, "the harness refuses this deletion")

    R.CONT._remove_session_file = refuse
    try:
        yield calls
    finally:
        R.CONT._remove_session_file = real


def a_session(R, root, tag):
    return R.CONT.Session(j(root, "sessions", tag), "claude", "reviewer").create()


WHERE = {"pair": "0123456789ab", "slot": "claude", "attempt": 1}


def left_checks(arm, ac, run, out, rel, what):
    printed = [d.get("path") for c, d in out if c == "credential-file-left"]
    expect(any(c == "credential-file-left" and d.get("runtime") == "claude" and d.get("path") == rel for c, d in out),
           "#1090 %s %s: the sweep did not print credential-file-left runtime=claude path=%s for %s, whose "
           "deletion was refused twice (printed paths: %s)" % (ac, arm, rel, what, ", ".join(map(str, printed)) or "none"))
    paths = [e.get("path") for e in run.left_entries() if e.get("role") == "claude-credentials-file"]
    expect(any(e.get("role") == "claude-credentials-file" and e.get("path") == rel
               and all(e.get(k) == v for k, v in WHERE.items()) for e in run.left_entries()),
           "#1090 %s (Y2) %s: the ledger has no credential-file entry claude-credentials-file left with the session's "
           "keys and path=%s, the path of %s (left entries' paths: %s)"
           % (ac, arm, rel, what, ", ".join(map(str, paths)) or "none"))


def h1_link_left(R, base, link):
    """(h1) with link True, (h1c) with link False."""
    arm = "(h1)" if link else "(h1c)"
    root = os.path.realpath(j(base, arm.strip("()"), "run"))
    os.makedirs(root)
    run = StubRun(root, R.CORE.ScanSet())
    session = a_session(R, root, "s1")
    copy = j(session.claude_config, ".credentials.json")
    if link:
        target = j(os.path.dirname(root), "outside", "target.json")
        wb(target, b'{"note": "a file outside the run directory"}\n')
        os.symlink(target, copy)
        what = "a session copy that is a link to a file outside the run directory"
    else:
        wb(copy, b'{"note": "written by the runtime"}\n')
        what = "a regular session copy"
    rel = os.path.relpath(j(os.path.realpath(session.claude_config), ".credentials.json"), root)
    buf = io.StringIO()
    with refused_deletion(R) as calls:
        with contextlib.redirect_stdout(buf):
            try:
                R.sweep_session(run, session, StubCreds(), dict(WHERE))
            except Exception as exc:  # reported, never hidden
                problem("#1090 AC1 %s: sweep_session raised %s for %s whose deletion was refused"
                        % (arm, type(exc).__name__, what))
                return
    if not calls or not os.path.lexists(copy) or (link and not os.path.islink(copy)):
        problem("setup %s: the wrapped deletion was never called, or %s is no longer in place, so no deletion was "
                "refused" % (arm, what))
        return
    left_checks(arm, "AC1", run, parse(buf.getvalue()), rel, what)


def h2_sweep_fault(R, base, faulted):
    """(h2) with a launch fault, (h3) without."""
    arm = "(h2)" if faulted else "(h3)"
    root = os.path.realpath(j(base, arm.strip("()"), "run"))
    os.makedirs(root)
    scan = FaultingScan(R.CORE.ScanSet())
    run = StubRun(root, scan)
    session = a_session(R, root, "s1")
    copy = j(session.claude_config, ".credentials.json")
    rel = os.path.relpath(j(os.path.realpath(session.claude_config), ".credentials.json"), root)
    adapter = StubAdapter(faulted)
    buf = io.StringIO()
    raised = None
    with refused_deletion(R) as calls:
        with contextlib.redirect_stdout(buf):
            try:
                R.launch_session(run, adapter, "reviewer", "claude", j(root, "sessions", "unused"), "claude-fable-5-2",
                                 "max", "", "offline harness prompt\n", 60, StubCreds(), dict(WHERE), slot="claude",
                                 session=session)
            except Exception as exc:  # the operation's fault, checked below
                raised = exc
    out = parse(buf.getvalue())
    if not adapter.called or not scan.calls or not calls or not os.path.lexists(copy):
        problem("setup %s: the launch never ran, step 1 never called scan.add_auth, the wrapped deletion was never "
                "called, or the copy is gone, so no sweep fault met a refused deletion (launch %d, add_auth %d, "
                "deletion %d)" % (arm, adapter.called, scan.calls, len(calls)))
        return
    what = "a session copy left after step 1 of the sweep raised %s" % SweepFault.__name__
    if faulted:
        expect(isinstance(raised, LaunchFault) and any(c == "sweep-error" and d.get("type") == SweepFault.__name__
                                                       for c, d in out),
               "#1090 AC5 (Y3) %s: with a launch fault, launch_session did not end with the launch's fault and print "
               "sweep-error type=%s beside it (raised: %s; sweep-error types: %s)"
               % (arm, SweepFault.__name__, type(raised).__name__ if raised else "nothing",
                  ", ".join(str(d.get("type")) for c, d in out if c == "sweep-error") or "none"))
    else:
        expect(isinstance(raised, SweepFault),
               "#1090 AC5 (Y3) %s: with no launch fault, launch_session did not end with the sweep's exception %s "
               "(raised: %s)" % (arm, SweepFault.__name__, type(raised).__name__ if raised else "nothing"))
    left_checks(arm, "AC5", run, out, rel, what)


def s1097(R, base):
    for link in (True, False):
        h1_link_left(R, base, link)
    for faulted in (True, False):
        h2_sweep_fault(R, base, faulted)


# ================================================================== s1098, piece B

INNER = b"the child of d, inside the root\n"
KEEP = b"a file beside d, inside the root\n"


@contextlib.contextmanager
def classify_hook(name, parent, swap, before):
    """Wraps `os.lstat` (and `os.stat` with follow_symlinks=False) for the first classification of `name` in the
    directory `parent` (a path, or a descriptor of that directory by its device and inode): `swap` runs once,
    before the real call (`before`) or after it, whose real result is returned either way."""
    real_lstat, real_stat = os.lstat, os.stat
    want = real_stat(parent)
    state = {"fired": 0}

    def matches(path, dir_fd):
        if state["fired"] or isinstance(path, int):
            return False
        text = os.fsdecode(path)
        if dir_fd is not None:
            try:
                st = os.fstat(dir_fd)
            except OSError:
                return False
            return text == name and (st.st_dev, st.st_ino) == (want.st_dev, want.st_ino)
        return os.path.abspath(text) == j(parent, name)

    def call(real, path, dir_fd, **kw):
        if not matches(path, dir_fd):
            return real(path, dir_fd=dir_fd, **kw) if dir_fd is not None else real(path, **kw)
        state["fired"] += 1
        if before:
            swap()
        result = real(path, dir_fd=dir_fd, **kw) if dir_fd is not None else real(path, **kw)
        if not before:
            swap()
        return result

    def lstat(path, *, dir_fd=None):
        return call(real_lstat, path, dir_fd)

    def stat_(path, *, dir_fd=None, follow_symlinks=True):
        if follow_symlinks:
            return real_stat(path, dir_fd=dir_fd) if dir_fd is not None else real_stat(path)
        return call(real_stat, path, dir_fd, follow_symlinks=False)

    os.lstat, os.stat = lstat, stat_
    try:
        yield state
    finally:
        os.lstat, os.stat = real_lstat, real_stat


def a_tree(base, tag):
    top = os.path.realpath(j(base, tag))
    root, outside = j(top, "root"), j(top, "outside")
    marker = ("marker of %s outside the root %s\n" % (tag, secrets.token_hex(8))).encode()
    wb(j(root, "d", "inner.txt"), INNER)
    wb(j(root, "keep.txt"), KEEP)
    # The same name as d's child, so a walk that resolves d/inner.txt through the link reads the marker.
    wb(j(outside, "inner.txt"), marker)
    d = j(root, "d")

    def swap():
        os.rename(d, j(top, "d-away"))
        os.symlink(outside, d)

    return root, d, marker, swap


def walk(R, root):
    try:
        return list(R.p12g_entries(root)), None
    except Exception as exc:  # reported, never hidden
        return [], exc


def g9_g10(R, base, ancestor):
    arm = "(g10)" if ancestor else "(g9)"
    root, d, marker, swap = a_tree(base, arm.strip("()"))
    if ancestor:
        hook = classify_hook("inner.txt", d, swap, before=True)
        when = "after d was listed, before its child inner.txt was classified"
    else:
        hook = classify_hook("d", root, swap, before=False)
        when = "between d's classification and its listing"
    with hook as state:
        got, exc = walk(R, root)
    if not state["fired"] or not os.path.islink(d):
        problem("setup %s: the wrapped os.lstat never classified %s, or no link is in d's place after the walk, so "
                "no swap landed (fired %d)" % (arm, "d's child inner.txt" if ancestor else "d", state["fired"]))
        return
    if exc is not None:
        problem("#1090 AC3 %s: P12 (g)'s walk raised %s when d was swapped for a link %s"
                % (arm, type(exc).__name__, when))
        return
    expect(marker not in got, "#1090 AC3 (Y5, Z4) %s: with directory d swapped for a link to a directory outside the "
           "root %s, P12 (g)'s walk read the marker file behind the link: it listed or opened through the link"
           % (arm, when))
    if ancestor:
        expect(INNER in got, "#1090 AC3 (Z4) %s: with d swapped for a link %s, P12 (g)'s walk did not read d's own "
               "child through d's open descriptor (yielded %d entries, %d unread)"
               % (arm, when, len(got), got.count(None)))
    else:
        expect(None in got, "#1090 AC3 (Y5, Z4) %s: with d swapped for a link %s, P12 (g)'s walk counted no unread "
               "entry, so P12 (g) would not be not-shown" % (arm, when))


def g11_control(R, base):
    root, _d, marker, _swap = a_tree(base, "g11")
    got, exc = walk(R, root)
    expect(exc is None and None not in got and sorted(got) == sorted([INNER, KEEP]),
           "#1090 AC3 (g11, control): with no swap, P12 (g)'s walk did not yield exactly the root's two files and no "
           "unread entry (raised: %s; yielded %d entries, %d unread)"
           % (type(exc).__name__ if exc else "nothing", len(got), got.count(None)))


def s1098(R, base):
    g9_g10(R, base, False)
    g9_g10(R, base, True)
    g11_control(R, base)


# ======================================================================= main

PARTS = {"s1097": s1097, "s1098": s1098}


def main(argv):
    if len(argv) != 3 or argv[1] not in PARTS:
        sys.stderr.write("usage: sweep_walk_1090.py <s1097|s1098> RUNNER\n")
        return 2
    SID[0] = argv[1].upper()
    base = os.path.realpath(tempfile.mkdtemp(prefix="mrr-h1090-"))
    try:
        try:
            R = load_runner(os.path.abspath(argv[2]))
        except Exception as exc:  # a runner that does not load leaves every arm red
            problem("#1090 (H): the runner could not be loaded as a module (%s), so no in-process arm ran"
                    % type(exc).__name__)
            R = None
        if R is not None:
            try:
                PARTS[argv[1]](R, base)
            except Exception as exc:  # reported, never hidden
                problem("#1090 (H): the harness stopped on %s" % type(exc).__name__)
    finally:
        shutil.rmtree(base, ignore_errors=True)
    for line in PROBLEMS:
        print(line)
    return 1 if PROBLEMS else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

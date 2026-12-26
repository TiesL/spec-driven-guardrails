#!/usr/bin/env python3
"""The removal rules of the merge-risk fixtures for S1335 and S1339 (#1160 AC6, AC9; A143 E5, E6, E7), at
matrix.py's and safety_1148.py's own functions. It builds Lab objects only: no repository, no session, no process.
One line per problem on stdout; exit 0.

    python3 -I test/fixtures/run1160_labs.py one-lab <workdir>
    python3 -I test/fixtures/run1160_labs.py modes <workdir> <outside>
    python3 -I test/fixtures/run1160_labs.py refused <workdir>
"""

import contextlib
import importlib.machinery
import importlib.util
import io
import os
import shutil
import stat
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))


def problem(message):
    print(message, flush=True)


def load(name, filename):
    path = os.path.join(HERE, "merge-risk-run-1035", filename)
    loader = importlib.machinery.SourceFileLoader(name, path)
    spec = importlib.util.spec_from_file_location(name, path, loader=loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


def use(work):
    os.makedirs(work, exist_ok=True)
    os.environ["TMPDIR"] = work
    tempfile.tempdir = work
    for name in ("MRR_KEEP", "TEST_KEEP_SANDBOX"):
        os.environ.pop(name, None)


def write(path, text="x\n"):
    with open(path, "w") as stream:
        stream.write(text)


def arm(name, fn, *args):
    """One arm; whatever stops it is its own problem and the other arms still run."""
    try:
        fn(*args)
    except Exception as exc:
        problem("%s: stopped on %s: %s" % (name, type(exc).__name__, exc))


def run_scenario(m, name, fn):
    """fn as a scenario of the matrix, through its own driver: (exit status, stdout, stderr)."""
    del m.PROBLEMS[:]
    m.SCENARIOS[name] = fn
    out, err = io.StringIO(), io.StringIO()
    try:
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            status = m.main(["matrix.py", name])
    finally:
        del m.SCENARIOS[name]
        del m.PROBLEMS[:]
    return status, out.getvalue(), err.getvalue()


# ---------------------------------------------------------------- S1335: one lab at a time

def removed(m):
    first = m.Lab("s1335a", m.RUNNER)
    base, canary = first.base, first.canary["claude"]
    write(os.path.join(base, "file"))
    os.mkdir(base + "-snapshot")
    write(os.path.join(base + "-snapshot", "file"))
    second = m.Lab("s1335b", m.RUNNER)
    if os.path.lexists(base):
        problem("the earlier lab is still there when the next one is built")
    if os.path.lexists(base + "-snapshot"):
        problem("the earlier lab's snapshot is still there when the next one is built")
    if not os.path.isdir(second.base):
        problem("the new lab itself is missing")
    if m.redact("a " + canary) != "a " + m.REDACTED:
        problem("control: the earlier lab's canary is no longer redacted")


def read_stops(m):
    def reads(runner):
        first = m.Lab("s1335c", runner)
        write(os.path.join(first.base, "file"))
        m.Lab("s1335d", runner)
        os.path.exists(os.path.join(first.base, "file"))

    status, out, _err = run_scenario(m, "s1335r", reads)
    if status == 0:
        problem("a scenario that reads a removed lab passes: an arm would find its files \"absent\" (stdout %r)" % out)

    def current(runner):
        only = m.Lab("s1335e", runner)
        os.path.exists(only.base)

    status, out, _err = run_scenario(m, "s1335s", current)
    if status != 0:
        problem("control: a scenario that reads only its current lab fails: %s" % out)


def alongside(m):
    one = m.Lab("s1335f", m.RUNNER)
    two = m.Lab("s1335g", m.RUNNER, alongside=[one])
    base_one, base_two = one.base, two.base
    if not (os.path.isdir(base_one) and os.path.isdir(base_two)):
        problem("alongside=[lab] did not keep the named lab beside the new one")
    three = m.Lab("s1335h", m.RUNNER, alongside=[two])
    if os.path.lexists(base_one) or not os.path.isdir(base_two):
        problem("a lab built alongside one of two: the named one must stay and the other go (named there: %s, other "
                "there: %s)" % (os.path.isdir(base_two), os.path.lexists(base_one)))
    base_three = three.base
    m.Lab("s1335i", m.RUNNER)
    if os.path.lexists(base_two) or os.path.lexists(base_three):
        problem("a lab named in alongside once is still there after the next lab built without it")


def lab_like(m):
    # A fixture's own lab-like base, registered as hook_mode registers it: the same order applies to it.
    base = os.path.realpath(tempfile.mkdtemp(prefix="mrr-hook-"))
    write(os.path.join(base, "file"))
    m.LABS.append(type("L", (), {"base": base})())
    m.Lab("s1335j", m.RUNNER)
    if os.path.lexists(base):
        problem("a lab-like base made with mkdtemp is still there when the next lab is built")
    m.redact("a")


def keep(m, name):
    os.environ[name] = "1"
    try:
        first = m.Lab("s1335k", m.RUNNER)
        base_first = first.base
        second = m.Lab("s1335l", m.RUNNER)
        if not os.path.isdir(base_first):
            problem("%s set: the earlier lab was removed when the next one was built" % name)
        base_second = second.base
        m.cleanup()
        if not (os.path.isdir(base_first) and os.path.isdir(base_second)):
            problem("%s set: cleanup() removed a lab" % name)
    finally:
        del os.environ[name]


def one_lab(work):
    use(work)
    m = load("matrix_1160", "matrix.py")
    for name, fn, args in (("removed", removed, ()), ("read", read_stops, ()), ("alongside", alongside, ()),
                           ("lab-like", lab_like, ()), ("keep MRR_KEEP", keep, ("MRR_KEEP",)),
                           ("keep TEST_KEEP_SANDBOX", keep, ("TEST_KEEP_SANDBOX",))):
        arm(name, fn, m, *args)
        arm("cleanup after " + name, m.cleanup)
        del m.LABS[:]


# ---------------------------------------------------------------- S1339: modes and links

def tree(root, outside, root_mode):
    """Directories of mode 0 holding links to a directory and a file outside and a hard link to an outside file,
    and a link to the outside directory beside them."""
    os.makedirs(os.path.join(root, "locked", "inner"))
    write(os.path.join(root, "locked", "inner", "deep"))
    os.symlink(os.path.join(outside, "dir"), os.path.join(root, "locked", "dirlink"))
    os.symlink(os.path.join(outside, "file"), os.path.join(root, "locked", "filelink"))
    os.link(os.path.join(outside, "hard"), os.path.join(root, "locked", "hard"))
    os.symlink(os.path.join(outside, "dir"), os.path.join(root, "toplink"))
    os.chmod(os.path.join(root, "locked", "inner"), 0)
    os.chmod(os.path.join(root, "locked"), 0)
    if root_mode is not None:
        os.chmod(root, root_mode)


def snapshot(outside):
    state = {}
    for name in ("dir", "dir/inside", "file", "hard"):
        path = os.path.join(outside, name)
        try:
            info = os.lstat(path)
        except OSError:
            state[name] = "missing"
            continue
        content = ""
        if stat.S_ISREG(info.st_mode):
            try:
                with open(path) as stream:
                    content = stream.read()
            except OSError:
                content = "unreadable"
        state[name] = "%04o %d %r" % (stat.S_IMODE(info.st_mode), int(info.st_mtime), content)
    return state


def open_up(path):
    if os.path.isdir(path) and not os.path.islink(path):
        os.chmod(path, 0o700)
        for name in os.listdir(path):
            open_up(os.path.join(path, name))


def check(outside, before, what, target):
    """target is gone and nothing outside changed; then both are put right for the next site."""
    if os.path.lexists(target):
        problem("%s: the tree is still there" % what)
        open_up(target)
        shutil.rmtree(target)
    after = snapshot(outside)
    changed = ["%s was %s, is %s" % (k, before[k], after[k]) for k in before if before[k] != after[k]]
    if changed:
        problem("%s: outside the tree changed: %s" % (what, "; ".join(changed)))
    os.chmod(os.path.join(outside, "dir"), 0o500)
    os.chmod(os.path.join(outside, "dir", "inside"), 0o400)
    os.chmod(os.path.join(outside, "file"), 0o400)
    os.chmod(os.path.join(outside, "hard"), 0o400)


def modes(work, outside):
    use(work)
    m = load("matrix_1160", "matrix.py")
    safety = load("safety_1160", "safety_1148.py")
    before = snapshot(outside)

    def cleanup_site(root_mode):
        lab = m.Lab("s1339a", m.RUNNER)
        base = lab.base
        tree(os.path.join(base, "t"), outside, None)
        if root_mode is not None:
            os.chmod(base, root_mode)
        m.cleanup()
        check(outside, before, "matrix cleanup(), lab directory mode %s" % root_mode, base)

    def next_lab_site(root_mode):
        lab = m.Lab("s1339b", m.RUNNER)
        base = lab.base
        tree(os.path.join(base, "t"), outside, None)
        if root_mode is not None:
            os.chmod(base, root_mode)
        m.Lab("s1339c", m.RUNNER)
        check(outside, before, "matrix, the earlier lab at the next one, lab directory mode %s" % root_mode, base)

    def scratch_site(root_mode):
        with safety.scratch("s1339d") as base:
            tree(os.path.join(base, "t"), outside, None)
            if root_mode is not None:
                os.chmod(base, root_mode)
        check(outside, before, "safety_1148 scratch(), directory mode %s" % root_mode, base)

    def snapshot_site(root_mode):
        base = os.path.join(work, "snap")
        os.mkdir(base)
        tree(os.path.join(base, "t"), outside, None)
        if root_mode is not None:
            os.chmod(base, root_mode)
        safety.Snapshot.remove(base)
        check(outside, before, "safety_1148 Snapshot.remove(), directory mode %s" % root_mode, base)

    for site in (cleanup_site, next_lab_site, scratch_site, snapshot_site):
        for root_mode in (None, 0):
            arm("%s mode %s" % (site.__name__, root_mode), site, root_mode)
            arm("cleanup after " + site.__name__, m.cleanup)
            del m.LABS[:]


# ---------------------------------------------------------------- S1339: a removal that fails

def refused(work):
    use(work)
    if os.geteuid() == 0:
        sys.stderr.write("    note: running as root, so a read-only parent stops no removal; arm not run\n")
        return
    m = load("matrix_1160", "matrix.py")
    parent = os.path.join(work, "read-only")
    os.mkdir(parent)
    tempfile.tempdir = parent
    for fails in (False, True):
        state = {}

        def scenario(runner):
            lab = m.Lab("s1339r", runner)
            state["base"] = lab.base
            write(os.path.join(lab.base, "file"))
            os.chmod(parent, 0o500)  # the lab directory can be emptied, not removed
            if fails:
                m.problem("the scenario's own problem")

        try:
            status, out, err = run_scenario(m, "s1339s", scenario)
        finally:
            os.chmod(parent, 0o700)
        what = "a removal that fails, %s scenario" % ("failing" if fails else "passing")
        if not os.path.isdir(state.get("base", "")):
            problem("fixture: %s: the lab directory was removed, so no removal failed" % what)
            continue
        if status != (1 if fails else 0) or ("own problem" in out) != fails or (not fails and out):
            problem("%s: the verdict changed: exit %s, stdout %r" % (what, status, out))
        if state["base"] not in err:
            problem("%s: the directory left behind is not named on stderr (stderr %r)" % (what, err[-300:]))
        shutil.rmtree(state["base"], ignore_errors=True)
        del m.LABS[:]


def main(argv):
    if len(argv) == 3 and argv[1] == "one-lab":
        one_lab(os.path.realpath(argv[2]))
        return 0
    if len(argv) == 4 and argv[1] == "modes":
        modes(os.path.realpath(argv[2]), os.path.realpath(argv[3]))
        return 0
    if len(argv) == 3 and argv[1] == "refused":
        refused(os.path.realpath(argv[2]))
        return 0
    sys.stderr.write(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))

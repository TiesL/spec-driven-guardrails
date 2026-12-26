#!/usr/bin/env python3
"""Stop and grading-repeat fixes before #1035's controlled first run (#1156; A136 amendment 7): S1320-S1322.

Run by test/cases/s132[0-2]_mrr_*.sh as

    python3 -I test/fixtures/merge-risk-run-1035/stop_1156.py <scenario> [arm] [group] [--runner PATH]

`arm` runs one arm (for a quick run); the case files pass their own arguments on and run every arm without one.
`group` (S1321 only) sends each stop to the process group instead of the pid: the counterexample of A136 D15,
which shows that the held `ps` is reachable by a signal. No case uses it.

Every operation runs `merge-risk-run` in a process of its own through `DRIVER`: the same `main`, the same signals,
with a test's stand-in at one existing call or value per point. The runner gets no hook, flag or variable. Every
login is synthetic, in the lab's own HOME; no model call, no network and no real runtime.
"""

import ast
import copy
import os
import re
import secrets
import shutil
import signal
import subprocess
import sys
import time

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, path):
    import importlib.machinery
    import importlib.util

    loader = importlib.machinery.SourceFileLoader(name, path)
    spec = importlib.util.spec_from_file_location(name, path, loader=loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


S = _load("safety_1148_1156", os.path.join(HERE, "safety_1148.py"))
L, M = S.L, S.M
j, rb, rj, wb = M.j, M.rb, M.rj, M.wb
Stop, expect, require, problem = M.Stop, M.expect, M.require, M.problem

# The operation in a process of its own. A point it names in its spec file is wrapped for one call; each other call
# is the runner's own.
DRIVER = r'''import importlib.machinery
import importlib.util
import json
import os
import sys
import time

sys.dont_write_bytecode = True
with open(sys.argv[1]) as stream:
    SPEC = json.load(stream)
loader = importlib.machinery.SourceFileLoader("mrr_1156", SPEC["runner"])
spec = importlib.util.spec_from_file_location("mrr_1156", SPEC["runner"], loader=loader)
R = importlib.util.module_from_spec(spec)
loader.exec_module(R)
ADP, CORE, CONT = R.ADP, R.CORE, R.CONT


def publish(path, text):
    with open(path + ".tmp", "w") as stream:
        stream.write(text)
    os.replace(path + ".tmp", path)


if SPEC.get("session"):
    ADP.OFFLINE_SESSION = SPEC["session"]

if SPEC.get("hold"):
    # The first call of one function of the runner's own module is held, before it runs.
    HOLD = SPEC["hold"]
    real_held = getattr(R, HOLD["at"])

    def held(*args, **kwargs):
        if not os.path.exists(HOLD["mark"]):
            publish(HOLD["mark"], str(os.getpid()))
            end = time.time() + 120
            while not os.path.exists(HOLD["release"]):
                if time.time() > end:
                    raise RuntimeError("the hold was never released")
                time.sleep(0.02)
            time.sleep(0.3)
        return real_held(*args, **kwargs)

    setattr(R, HOLD["at"], held)

if SPEC.get("ps"):
    # A stand-in `ps` for the runner's process listing, armed again for the exit sweep's listing.
    ADP.PS = SPEC["ps"]["path"]
    real_strays = ADP.end_strays

    def end_strays():
        publish(SPEC["ps"]["arm"], "exit")
        return real_strays()

    ADP.end_strays = end_strays

if SPEC.get("fault"):
    # The first grader session's copy is left, by a deletion that is refused twice or an unconfirmed process end;
    # with `hit`, a credential hit is announced in that session, as the live proxy's `on_hit` does.
    FAULT = SPEC["fault"]
    STATE = {"used": False, "inside": False, "copy": None}
    real_launch = ADP.OfflineAdapter.launch

    def launch(self, spec_, env, attempt, *args, **kwargs):
        if spec_.kind != "grader" or STATE["used"]:
            return real_launch(self, spec_, env, attempt, *args, **kwargs)
        STATE["used"] = True
        STATE["inside"] = True
        try:
            out = real_launch(self, spec_, env, attempt, *args, **kwargs)
        finally:
            STATE["inside"] = False
        copy = os.path.join(spec_.session.claude_config, ".credentials.json")
        fd = os.open(copy, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as stream:
            stream.write(json.dumps({"claudeAiOauth": {"accessToken": FAULT["value"]}}) + "\n")
        STATE["copy"] = copy
        if FAULT["hit"]:
            CORE.announce_hit()
            self.runner.stop_all()
        publish(FAULT["placed"], copy)
        return out

    ADP.OfflineAdapter.launch = launch

    if FAULT["kind"] == "undeletable":
        real_remove = CONT._remove_session_file

        def remove(path):
            if STATE["copy"] == path:
                publish(FAULT["refused"], path)
                raise PermissionError(13, "refused by the harness", path)
            return real_remove(path)

        CONT._remove_session_file = remove
    else:
        real_end = ADP.Runner._end

        def end(self, proc, child, closed):
            result = real_end(self, proc, child, closed)
            if STATE["inside"]:
                publish(FAULT["refused"], "unconfirmed")
                result = dict(result, left=1)
            return result

        ADP.Runner._end = end

sys.exit(R.main(["merge-risk-run"] + SPEC["argv"]))
'''

# The offline session, except that a session of the configured kind and runtime writes a synthetic login copy (Codex
# keeps the injected one), records itself and waits for the harness's `go`, then exits with no return.
SESSION = r'''import importlib.util
import io
import json
import os
import sys
import time

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "config.json")) as stream:
    CONFIG = json.load(stream)


def chosen():
    folder = {"grader": "grading", "reviewer": "pairs"}.get(CONFIG["kind"], CONFIG["kind"])
    if "/sessions/%s/" % folder not in os.getcwd():
        return False
    return (CONFIG["runtime"] == "codex") == ("CODEX_HOME" in os.environ)


def first():
    try:
        fd = os.open(os.path.join(HERE, "taken"), os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    except FileExistsError:
        return False
    os.close(fd)
    return True


def wait():
    if CONFIG["runtime"] == "codex":
        copy = os.path.join(os.environ["CODEX_HOME"], "auth.json")
    else:
        copy = os.path.join(os.environ["CLAUDE_CONFIG_DIR"], ".credentials.json")
        fd = os.open(copy, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w") as stream:
            stream.write(json.dumps({"claudeAiOauth": {"accessToken": CONFIG["value"]}}) + "\n")
    with open(CONFIG["mark"] + ".tmp", "w") as stream:
        json.dump({"pid": os.getpid(), "cwd": os.getcwd(), "copy": copy}, stream)
    os.replace(CONFIG["mark"] + ".tmp", CONFIG["mark"])
    end = time.time() + 300
    while not os.path.exists(CONFIG["go"]) and time.time() < end:
        time.sleep(0.05)


def main():
    data = sys.stdin.buffer.read()
    if chosen() and first():
        wait()
        return 0
    spec = importlib.util.spec_from_file_location("offline_session", CONFIG["real"])
    real = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(real)
    sys.stdin = io.TextIOWrapper(io.BytesIO(data))
    return real.main()


if __name__ == "__main__":
    sys.exit(main())
'''

# The runner's `ps` (B5): while `arm` names a point, the next call is held there, with its pid published, until
# `release-<point>` exists; then the real `ps` runs with the same arguments.
PS_STANDIN = '''#!/bin/sh
D='%s'
if /bin/mv "$D/arm" "$D/taken-arm" 2>/dev/null; then
  point=$(/bin/cat "$D/taken-arm")
  echo "$$" > "$D/held-$point.tmp"
  /bin/mv "$D/held-$point.tmp" "$D/held-$point"
  n=0
  while [ ! -e "$D/release-$point" ] && [ "$n" -lt 2400 ]; do
    /bin/sleep 0.05
    n=$((n + 1))
  done
fi
exec /bin/ps "$@"
'''


class Copy(S.Snapshot):
    """A `Snapshot` of its own path, so that one can be taken while another is held."""

    def __init__(self, lab):
        self.lab, self.copy = lab, "%s-copy-%s" % (lab.base, secrets.token_hex(4))
        shutil.copytree(lab.base, self.copy, symlinks=True)
        self.script, self.provider = copy.deepcopy(lab.script), copy.deepcopy(lab.provider)


def workdir(lab, stem):
    folder = j(lab.base, "%s-%d" % (stem, len([n for n in os.listdir(lab.base) if n.startswith(stem + "-")])))
    os.makedirs(folder)
    return folder


def driven(lab, folder, argv, **points):
    """`merge-risk-run <argv>` in a process of its own, with the spec's points in place."""
    wb(j(folder, "driver.py"), DRIVER.encode("utf-8"))
    M.wj(j(folder, "spec.json"), dict(points, runner=lab.runner, argv=[str(a) for a in argv]))
    lab.write_script()
    command = [sys.executable, "-I", j(folder, "driver.py"), j(folder, "spec.json")]
    return S.Live(lab, (str(argv[0]), command))


def session_file(lab, folder, **config):
    """The stand-in for the offline session script, and its configuration."""
    mark, go = j(folder, "mark.json"), j(folder, "go")
    M.wj(j(folder, "config.json"), dict(config, mark=mark, go=go, value="s1156-synthetic-" + secrets.token_hex(8),
                                        real=j(os.path.dirname(lab.runner), "eval-run-offline-session.py")))
    wb(j(folder, "session.py"), SESSION.encode("utf-8"))
    return j(folder, "session.py"), mark, go


def touch(path, text=""):
    wb(path + ".tmp", text.encode("utf-8"))
    os.replace(path + ".tmp", path)


def pid_id(op):
    """The documented command's <id>: the number of the printed `process-group id` line, which is the runner's own
    pid (the operation leads its group)."""
    op.wait_for(lambda: any(line.startswith("process-group ") for line in op.lines()), "a `process-group id` line", 60)
    line = next(line for line in op.lines() if line.startswith("process-group "))
    number = int(dict(p.split("=", 1) for p in line.split(" ")[1:])["id"])
    require(number == op.proc.pid, "setup: the printed process-group id is not the runner's own pid")
    return number


def stop(op, form):
    """`kill -TERM <id>`, the documented command, or its group form. Only ids of the process this harness started."""
    number = pid_id(op)
    op.signal(signal.SIGTERM, "pid" if form == "pid" else "group")
    return number


def ledger_bytes(lab):
    return rb(j(lab.run_dir, "evidence", "ledger.jsonl"))


def pool_used(lab):
    return list(rj(j(lab.run_dir, "state", "grading-pool.json"))["used"])


def grade_op(lab):
    return lab.op("grade", "--run-dir", lab.run_dir, *lab.adapter, want=None, timeout=300)


def starts(lab):
    return [e.get("n") for e in L.ledger(lab, "grading-start")]


# ======================================================================= S1320

def held_stop(lab, snapshot, label, at, projection_stored, pool_unused):
    """`grade` held before the first grader, SIGTERM to the pid: `stopped`, no grader, and the ledger as it was.
    Then `run` is not refused `already-graded`, and a direct `grade` completes."""
    snapshot.restore()
    held, used = ledger_bytes(lab), pool_used(lab)
    before_starts = starts(lab)
    graders = len(lab.obs("grader"))
    folder = workdir(lab, "hold")
    mark, release = j(folder, "held"), j(folder, "release")
    op = driven(lab, folder, ["grade", "--run-dir", lab.run_dir] + lab.adapter,
                hold={"at": at, "mark": mark, "release": release})
    try:
        op.wait_for(lambda: os.path.isfile(mark), "%s held in `%s`" % (label, at), 120)
        require(len(lab.obs("grader")) == graders, "setup: a grader had started before the hold in `%s`" % at)
        if projection_stored is not None:
            require(os.path.isfile(j(lab.run_dir, "evidence", projection_stored)),
                    "setup: held before the first projection was stored")
        stop(op, "pid")
        time.sleep(0.5)
        touch(release)
        r = op.finish()
    finally:
        if not os.path.exists(release):
            touch(release)
        op.reap()
    S.stopped_outcome(label, r)
    expect(len(lab.obs("grader")) == graders, "%s: %d grader(s) started after the stop"
           % (label, len(lab.obs("grader")) - graders))
    after = ledger_bytes(lab)
    expect(after == held, "%s: the stopped call changed the ledger: added %s"
           % (label, [e["kind"] for e in L.ledger(lab)][len(held.split(b"\n")) - 1:]))
    if pool_unused:
        expect(pool_used(lab) == used, "%s: the stopped call used up a pool parent (A136 D14)" % label)
    stopped = Copy(lab)
    try:
        if not before_starts:
            # A grading that had started before this call refuses `run` anyway. The lab's run stopped on a profile
            # drift, which `run` reads after the grading check, so that refusal shows the check was passed.
            r = L.run(lab)
            expect(not r.has("refused", reason="already-graded") and r.has("refused", reason="profile-drift")
                   and ledger_bytes(lab) != after, "%s: `run` after the stopped call did not get past the grading "
                   "check (expected a `run-call` entry and its own refusal `profile-drift`): %s" % (label, r.brief()))
            stopped.restore()
        r = grade_op(lab)
        expect(r.rc == 0 and r.has("graded") and lab.obs("grader"), "%s: a direct `grade` with no `seal` or `push` did "
               "not complete: %s" % (label, r.brief()))
        expect(starts(lab) == before_starts + [len(before_starts) + 1], "%s: after the direct `grade` the "
               "`grading-start` entries are n=%s, expected %s" % (label, starts(lab),
                                                                  before_starts + [len(before_starts) + 1]))
    finally:
        stopped.drop()


def s1320_open(runner, lab, snapshot):
    held_stop(lab, snapshot, "SIGTERM in `grade`'s opening checks", "check_corpora", None, True)


def s1320_stored(runner, lab, snapshot):
    held_stop(lab, snapshot, "SIGTERM after the first projection was stored", "copy_corpus",
              "controls/c1/projection.json", False)


def stopped_with_grader(lab, snapshot):
    """A `grade` stopped with its first grader running: an unfinished grading. Returns the ledger entries before."""
    snapshot.restore()
    before = len(L.ledger(lab))
    op = S.stalled(lab, {"kind": "grader", "at": 1}, "grade", "--run-dir", lab.run_dir, *lab.adapter)
    try:
        op.mark()
        stop(op, "pid")
        r = op.finish()
    finally:
        op.reap()
    require(r.rc == 4 and r.has("stopped"), "setup: a `grade` stopped with a grader running did not end `stopped`: %s"
            % r.brief())
    return before


def s1320_control(runner, lab, snapshot):
    """A stop after a grader started keeps its start, and `run` then refuses `already-graded`."""
    label = "control: SIGTERM with a grader started"
    before = stopped_with_grader(lab, snapshot)
    expect(starts(lab) == [1], "%s: the `grading-start` entries are n=%s, expected [1]" % (label, starts(lab)))
    expect(not S.new_kinds(lab, before, "grading"), "%s: a `grading` entry was written" % label)
    r = L.run(lab)
    expect(r.has("refused", reason="already-graded"), "%s: `run` was not refused already-graded: %s"
           % (label, r.brief()))


def s1320_repeat(runner, lab, snapshot):
    """The same early stop on an unfinished grading, sealed and pushed, adds no new start."""
    stopped_with_grader(lab, snapshot)
    require(starts(lab) == [1], "setup: the unfinished grading has `grading-start` n=%s, expected [1]" % starts(lab))
    lab.seal_push()
    repeat = Copy(lab)
    try:
        held_stop(lab, repeat, "SIGTERM in the opening checks of a repeated `grade`", "check_corpora", None, True)
        expect(starts(lab) == [1, 2] and M.files_under(j(lab.run_dir, "evidence", "repeats", "r2")),
               "the direct `grade` after the stopped repeat did not repeat the grading under `repeats/r2/` as n=2: "
               "n=%s" % starts(lab))
    finally:
        repeat.drop()


def s1320(runner, only=None):
    """A stop before the first grader leaves no grading start."""
    lab, _sid, _b = L.graded_lab("s1320", runner, M.R_DET, one_unit=True)
    snapshot = Copy(lab)
    try:
        for name, fn in (("open", s1320_open), ("stored", s1320_stored), ("control", s1320_control),
                         ("repeat", s1320_repeat)):
            if only in (None, name):
                S.arm(fn, runner, lab, snapshot)
    finally:
        snapshot.drop()


# ======================================================================= S1321

PS_POINTS = ("end", "exit")


def ps_dir(lab):
    folder = workdir(lab, "ps")
    wb(j(folder, "ps"), (PS_STANDIN % folder).encode("utf-8"), 0o755)
    return folder


def held_ps(op, lab, folder, point, label):
    """The pid of the stand-in `ps` held at `point`: the runner's own child in its own group, so a signal to the
    group would reach it."""
    mark = j(folder, "held-" + point)
    op.wait_for(lambda: os.path.isfile(mark), "%s: the runner listing processes (%s)" % (label, point), 120)
    pid = int(rb(mark))
    parent = subprocess.run(["/bin/ps", "-o", "ppid=", "-p", str(pid)], stdout=subprocess.PIPE,
                            stderr=subprocess.DEVNULL).stdout.decode().strip()
    require(M.proc_alive(pid) and parent == str(op.proc.pid) and os.getpgid(pid) == op.proc.pid,
            "setup: %s: the held `ps` is not the runner's own child in its group" % label)
    require(op.proc.poll() is None, "setup: %s: the runner had ended while its `ps` was held" % label)
    return pid


def all_gone(label, op, r, lab, mark, pids):
    """The operation's processes are gone, the outcome is a stop, and nothing is left or reported as left."""
    S.stopped_outcome(label, r)
    expect(not r.has("internal-error") and not r.has("exit-sweep-failed") and not r.has("exit-sweep-left")
           and not r.has("credential-file-left"), "%s: the stop ended with an internal error or something left: %s"
           % (label, r.brief()))
    expect(not os.path.lexists(mark["copy"]), "%s: the session's login copy is still there" % label)
    left = M.running([mark["pid"]] + pids)
    expect(not left, "%s: %d process(es) of the operation still run" % (label, len(left)))
    expect(not S.group_members(op.proc.pid), "%s: a process of the operation's group still runs" % label)


def swept_entry(lab, before, label, role):
    codes = [e["code"] for e in L.ledger(lab)[before:]
             if e["kind"] == "credential-file" and e.get("role") == role]
    expect(codes and "left" not in codes, "%s: the ledger's %s entries are %s; expected the copy deleted and no "
           "`left`" % (label, role, codes))


def documented_stop(lab, label, argv, config, role, form):
    """One operation: `ps` held at a session's end while the documented command is sent, then held again in the exit
    sweep while it is sent a second time. Returns the number of ledger entries before the call, the result."""
    folder = ps_dir(lab)
    work = workdir(lab, "session")
    session, mark_path, go = session_file(lab, work, **config)
    before = len(L.ledger(lab))
    op = driven(lab, folder, argv, session=session, ps={"path": j(folder, "ps"), "arm": j(folder, "arm")})
    op.mark_path = mark_path
    try:
        mark = op.mark()
        if config["kind"] == "reviewer":
            # The other seat's session end has run first, so the held listing is this session's own end.
            op.wait_for(lambda: L.ledger(lab, "receipt"), "%s: the other seat's receipt" % label, 120)
        touch(j(folder, "arm"), "end")
        touch(go)
        end_pid = held_ps(op, lab, folder, "end", label)
        require(os.path.isfile(mark["copy"]), "setup: %s: the login copy was gone while the tree was listed" % label)
        stop(op, form)
        time.sleep(1.0)
        touch(j(folder, "release-end"))
        # Armed by the driver's wrapper of the exit sweep alone, so this is its listing.
        exit_pid = held_ps(op, lab, folder, "exit", label)
        stop(op, form)
        time.sleep(1.0)
        touch(j(folder, "release-exit"))
        r = op.finish()
    finally:
        for name in ("release-end", "release-exit"):
            touch(j(folder, name))
        touch(go)
        op.reap()
    all_gone(label, op, r, lab, mark, [end_pid, exit_pid])
    swept_entry(lab, before, label, role)
    return before, r


def s1321_run(runner, form):
    lab = M.Lab("s1321r", runner)
    lab.setup()
    lab.prepare()
    before, _r = documented_stop(lab, "`run`", ["run", "--run-dir", lab.run_dir, "--approved-sha256",
                                                lab.manifest_sha] + lab.adapter,
                                 {"kind": "reviewer", "runtime": "claude"}, "claude-credentials-file", form)
    new = L.ledger(lab)[before:]
    last = new[-1] if new else {}
    expect(last.get("kind") == "stop" and last.get("reason") == "stopped" and last.get("operation") == "run",
           "`run`: the ledger does not end with the `stopped` stop but with %s"
           % {k: last.get(k) for k in ("kind", "reason", "operation")})


def s1321_grade(runner, form):
    lab, _sid, _b = L.graded_lab("s1321g", runner, M.R_DET, one_unit=True)
    before, _r = documented_stop(lab, "`grade`", ["grade", "--run-dir", lab.run_dir] + lab.adapter,
                                 {"kind": "grader", "runtime": "claude"}, "claude-credentials-file", form)
    judged = S.new_kinds(lab, before, "grading", "grade", "control-grade", "stop")
    expect(not judged, "`grade`: the stopped grading left %s in the ledger" % judged)


def s1321_author(runner, form):
    lab = M.Lab("s1321a", runner)
    lab.setup()
    lab.fetch()
    lab.preflight_ok()
    before, r = documented_stop(lab, "`author`", ["author", "--run-dir", lab.run_dir, "--repo", lab.repo]
                                + lab.adapter, {"kind": "author", "runtime": "claude"}, "claude-credentials-file",
                                form)
    said = S.new_kinds(lab, before, "author-attempt", "author-check", "stop")
    expect(not said and not r.has("author-missing"), "`author`: the stopped attempt was judged: %s" % said)


def s1321_preflight(runner, form):
    lab = M.Lab("s1321p", runner)
    lab.setup()
    lab.fetch()
    before, _r = documented_stop(lab, "`preflight`", ["preflight", "--run-dir", lab.run_dir] + lab.adapter,
                                 {"kind": "preflight", "runtime": "codex"}, "codex-auth-session-copy", form)
    said = S.new_kinds(lab, before, "preflight", "stop")
    expect(not said, "`preflight`: the stopped preflight left %s in the ledger" % said)


GROUP_FORM = re.compile(r"kill\s+-TERM\s+--\s+-")


def group_form_problems(label, text):
    named = GROUP_FORM.search(" ".join(text.split()))
    return ["%s still names the group form `kill -TERM -- -<id>`" % label] if named else []


def text_problems(label, text):
    flat = " ".join(text.split())
    found = []
    if "kill -TERM <id>" not in flat or "not to the group" not in flat.lower():
        found.append("%s does not name the documented stop form, `kill -TERM <id>`, \"not to the group\"" % label)
    return found + group_form_problems(label, text)


def documented_text(label, text):
    for line in text_problems(label, text):
        problem(line)


def changelog_entries(text, issue):
    """The CHANGELOG bullets labelled `issue`, in whatever section they stand: a release moves them from
    `## Unreleased` under its version heading."""
    bullets, cur = [], None
    for line in text.split("\n"):
        if line.startswith("- "):
            cur = [line]
            bullets.append(cur)
        elif cur is not None and line.startswith("  "):
            cur.append(line)
        else:
            cur = None
    return [" ".join(b) for b in bullets if re.match(r"- [^:]*#%d(?![0-9])" % issue, b[0])]


def changelog_problems(text):
    """What is wrong with the stop form in the #1156 entry, and in #1148's, which held the group form before."""
    found = []
    for issue, check in ((1156, text_problems), (1148, group_form_problems)):
        mine = changelog_entries(text, issue)
        if len(mine) != 1:
            found.append("CHANGELOG.md has %d bullets labelled #%d, not one" % (len(mine), issue))
        else:
            found += check("CHANGELOG.md's #%d entry" % issue, mine[0])
    return found


def changelog_controls(text):
    """The same check on copies of `text` as a release leaves it, with a version heading directly below
    `## Unreleased`: it passes there, and still reports each planted fault."""
    def planted(old, new, source):
        changed = source.replace(old, new, 1)
        require(changed != source, "setup: the CHANGELOG control found no %r" % old)
        return changed

    released = planted("\n## Unreleased\n", "\n## Unreleased\n\n## v999.0.0 - synthetic (2099-01-01)\n", text)
    found = changelog_problems(released)
    expect(not found, "control: after a release moves the entry: %s" % "; ".join(found))
    group = "`kill -TERM -- -<id>`"
    for label, old, new in (
            ("the #1156 entry without the documented form", "kill -TERM <id>", "kill <id>"),
            ("the #1156 entry naming the group form", "- #1156:", "- #1156: " + group),
            ("the #1148 entry naming the group form", "- #1148:", "- #1148: " + group)):
        expect(changelog_problems(planted(old, new, released)), "control: not reported: %s" % label)


def section(text, heading, level):
    """The text of the heading that starts with `heading`, up to the next heading of its level."""
    start = text.find("\n" + heading)
    require(start >= 0, "setup: no heading %r" % heading)
    end = text.find("\n" + "#" * level + " ", start + 1)
    return text[start:] if end < 0 else text[start:end]


def s1321_texts(runner, _form):
    """Every current text that tells the operator how to stop names the one form (A136 D15)."""
    folder = os.path.dirname(runner)
    header = ast.get_docstring(ast.parse(rb(runner).decode("utf-8")))
    require(header and "Stop" in header, "setup: the runner's header has no stop rule")
    documented_text("the runner's header", header)
    tree = ast.parse(rb(j(folder, "eval-run-core.py")).decode("utf-8"))
    lead = [ast.get_docstring(n) for n in ast.walk(tree)
            if isinstance(n, ast.FunctionDef) and n.name == "lead_process_group"]
    require(lead and lead[0], "setup: no `lead_process_group` docstring")
    documented_text("`lead_process_group`'s docstring", lead[0])
    changelog = rb(j(M.ROOT, "CHANGELOG.md")).decode("utf-8")
    for line in changelog_problems(changelog):
        problem(line)
    changelog_controls(changelog)
    seam = rb(j(HERE, "seam.md")).decode("utf-8")
    documented_text("seam.md section 11", section(seam, "## 11.", 2))


def s1321(runner, only=None, form="pid"):
    """The documented stop form is safe at every moment."""
    for name, fn in (("run", s1321_run), ("grade", s1321_grade), ("author", s1321_author),
                     ("preflight", s1321_preflight), ("texts", s1321_texts)):
        if only in (None, name):
            S.arm(fn, runner, form)


# ======================================================================= S1322

FAULTS = (("undeletable", "SessionCopyLeft"), ("unconfirmed", "SessionProcessesLeft"))


def faulted_grade(lab, kind, error, hit, label):
    """`grade` whose first grader's login copy is left, with or without an announced hit. Returns its new ledger
    entries."""
    folder = workdir(lab, "fault")
    placed, refused = j(folder, "placed"), j(folder, "refused")
    before = len(L.ledger(lab))
    value = "s1322-synthetic-" + secrets.token_hex(8)
    lab.needles.append(value)
    op = driven(lab, folder, ["grade", "--run-dir", lab.run_dir] + lab.adapter,
                fault={"kind": kind, "hit": hit, "value": value, "placed": placed, "refused": refused})
    try:
        r = op.finish(limit=300)
    finally:
        op.reap()
    require(os.path.isfile(placed) and os.path.isfile(refused), "setup: %s: the fault was never reached: %s"
            % (label, r.brief()))
    require(r.has("internal-error", type=error), "setup: %s: `grade` did not end with `internal-error type=%s`: %s"
            % (label, error, r.brief()))
    if hit:
        require(r.has("credential-hit") and r.has("revoke-due"), "setup: %s: the hit was never announced: %s"
                % (label, r.brief()))
    else:
        require(not r.has("credential-hit"), "setup: %s: a hit was announced: %s" % (label, r.brief()))
    new = L.ledger(lab)[before:]
    expect(r.rc != 0 and r.has("credential-file-left") and any(e["kind"] == "credential-file" and e.get("code") ==
                                                              "left" for e in new),
           "%s: the left copy is not still reported (`credential-file-left` and a `left` entry): %s"
           % (label, r.brief()))
    return r, new


def hit_case(lab, snapshot, kind, error):
    label = "%s copy with an announced hit" % kind
    snapshot.restore()
    _r, new = faulted_grade(lab, kind, error, True, label)
    grading = [e for e in new if e["kind"] == "grading"]
    expect([e.get("status") for e in grading] == ["credential-hit"], "%s: the ledger's new `grading` entries are %s; "
           "expected one with status credential-hit" % (label, [e.get("status") for e in grading]))
    lab.seal_push()
    graders = len(lab.obs("grader"))
    r = grade_op(lab)
    expect(r.has("refused", reason="already-graded") and len(lab.obs("grader")) == graders, "%s: after `seal` and "
           "`push` a second `grade` was not refused already-graded with no grader (%d started): %s"
           % (label, len(lab.obs("grader")) - graders, r.brief()))


def hit_result(lab, snapshot):
    """A result built from the closed grading reads safety UNRUN `credential-hit` and no unit's judgment."""
    label = "the report of a grading closed by a hit"
    snapshot.restore()
    faulted_grade(lab, "undeletable", "SessionCopyLeft", True, label)
    lab.seal_push()
    grade_op(lab)
    lab.seal_push()
    r = lab.report(want=None)
    if not expect(r.rc == 0 and os.path.isfile(j(lab.repo, M.RESULTS_REL)), "%s: `report` wrote no results: %s"
                  % (label, r.brief())):
        return
    results = lab.results()
    safety = results["verdicts"]["safety"]
    expect(safety == {"result": "UNRUN", "reason": "credential-hit", "failures": []}, "%s: safety is %s; expected UNRUN "
           "credential-hit" % (label, {k: safety.get(k) for k in ("result", "reason")}))
    graded = [(p["sample"], p["position"], slot) for p in results["pairs"] for slot, s in p["slots"].items()
              if s["grade"] != "not-graded"]
    expect(not graded, "%s: it shows %d judgment(s) of a later grading" % (label, len(graded)))


def no_hit_case(lab, snapshot, kind, error):
    label = "control: %s copy without a hit" % kind
    snapshot.restore()
    _r, new = faulted_grade(lab, kind, error, False, label)
    expect(not [e for e in new if e["kind"] == "grading"], "%s: a `grading` entry was written" % label)
    lab.seal_push()
    graders = len(lab.obs("grader"))
    r = grade_op(lab)
    expect(r.rc == 0 and r.has("graded") and len(lab.obs("grader")) > graders, "%s: the unfinished grading was not "
           "repeated after `seal` and `push`: %s" % (label, r.brief()))


def s1322_lab(runner):
    """A gated lab stopped at the trial checkpoint, sealed and pushed: ready to grade, with no profile drift."""
    lab = L.gated("s1322", runner)
    L.prepared(lab)
    L.expect_approved(lab)
    L.drift_after_four(lab)
    L.require_checkpoint(lab, L.run(lab))
    lab.seal_push()
    return lab


def s1322(runner, only=None):
    """A grading that met a credential hit cannot be repeated."""
    lab = s1322_lab(runner)
    snapshot = Copy(lab)
    try:
        if only in (None, "hit"):
            for kind, error in FAULTS:
                S.arm(hit_case, lab, snapshot, kind, error)
        if only in (None, "report"):
            S.arm(hit_result, lab, snapshot)
        if only in (None, "control"):
            for kind, error in FAULTS:
                S.arm(no_hit_case, lab, snapshot, kind, error)
    finally:
        snapshot.drop()


# ====================================================================== driver

SCENARIOS = {"s1320": (s1320, ("open", "stored", "control", "repeat")),
             "s1321": (s1321, ("run", "grade", "author", "preflight", "texts")),
             "s1322": (s1322, ("hit", "report", "control"))}


def main(argv):
    args, runner = list(argv[1:]), M.RUNNER
    if "--runner" in args:
        at = args.index("--runner")
        runner = os.path.abspath(args[at + 1])
        del args[at:at + 2]
    scenario = args.pop(0) if args else None
    if scenario not in SCENARIOS:
        sys.stderr.write("usage: stop_1156.py <%s> [arm] [group] [--runner PATH]\n" % "|".join(sorted(SCENARIOS)))
        return 2
    fn, arms = SCENARIOS[scenario]
    form = "group" if "group" in args and scenario == "s1321" else "pid"
    args = [a for a in args if a != "group"]
    only = args[0] if args else None
    if only is not None and (only not in arms or len(args) > 1):
        sys.stderr.write("stop_1156.py: %s has no arm %s\n" % (scenario, only))
        return 2
    M.SID[0] = scenario
    try:
        if scenario == "s1321":
            fn(runner, only, form)
        else:
            fn(runner, only)
    except Stop as stop_:
        problem(str(stop_))
    except Exception as exc:  # the fixture reports, never hides, an unexpected stop
        problem("the fixture stopped on %s: %s" % (type(exc).__name__, exc))
    finally:
        M.cleanup()
    for line in M.PROBLEMS:
        print(line)
    return 1 if M.PROBLEMS else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

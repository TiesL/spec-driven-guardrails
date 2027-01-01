#!/usr/bin/env python3
"""Scenario driver for S1404-S1407 (#1196; A162): git after the suite never trusts the tested clone's own .git.

Usage: python3 -I lme-1196.py <repo root> <scenario number>
Needs $SANDBOX (test/lib.sh sandbox_create). Prints `FAIL:` lines to stderr and exits 1 on any failure.

Seam: the public `local-macos-evidence.sh run <pr>` with the A84 adapters of test/fixtures/lme-857.py (fake gh and
sw_vers on PATH, the real git, a fixture HOME whose git config points at a bare repository). This driver replaces the
simulated suite by one that plants something in its own clone, then copies the whole clone to the out directory,
because `run` deletes its clone. The control of every plant is an ordinary git command on that copy: it must run the
planted program, or miss the change, or the arm proves nothing.

A planted program leaves the marker fired.<phase>: `suite` for the tested code's own git calls, `control` for the
controls, and `run` for everything else, that is, for git started by the script itself. No arm uses the network: the
planted SSH command serves the local repository, and its host name is never resolved.
"""
import glob
import importlib.util
import os
import re
import shutil
import subprocess
import sys

# lme-857.py reads the same two arguments and $SANDBOX when it is imported; its main() does not run.
sys.dont_write_bytecode = True
_spec = importlib.util.spec_from_file_location(
    "lme857", os.path.join(os.path.dirname(os.path.abspath(__file__)), "lme-857.py"))
lme = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(lme)
check = lme.check

MERGE_REF = "refs/pull/%d/merge" % lme.PR
MARK = '#!/bin/sh\n: > %s/"fired.${LME1196_PHASE:-run}"\n'
# What each planted program does after leaving its marker, so that git carries on as if nothing was planted.
PROGRAMS = {
    "notify": "exit 1\n",
    "hooks/post-index-change": "exit 0\n",
    "pass-filter": "exec cat\n",
    "upload-pack": 'exec git upload-pack "$@"\n',
    # The last argument is the remote command, git-upload-pack '<path>'.
    "ssh": 'for a; do :; done\neval "exec git ${a#git-}"\n',
    # README.md as M has it, whatever the work tree holds.
    "hide-filter": "cat >/dev/null\nprintf 'fixture\\n'\n",
}


class Fixture(lme.Fixture):
    """lme-857's fixture whose tested code plants `plant` in its clone, copies the clone, then applies `both` to the
    clone and to the copy. Both are bash with errexit; OUT and BARE are set. M also has a root .gitignore and a
    tracked file below a directory which that .gitignore ignores."""

    def __init__(self, name, plant="", both="", by_identity=False):
        self.plant, self.both, self.by_identity = plant, both, by_identity
        super().__init__(name, lines=5)
        self.copy = os.path.join(self.out, "clone-copy")
        self.tmp = os.path.join(self.dir, "tmp")
        os.makedirs(self.tmp)
        for program, body in PROGRAMS.items():
            lme.write(os.path.join(self.out, "bin", program), MARK % lme.q(self.out) + body, 0o755)

    def _exports(self):
        return "export LME1196_PHASE=suite OUT=%s BARE=%s\n" % (lme.q(self.out), lme.q(self.bare))

    def _step(self, script, done):
        # Its own bash: errexit is ignored inside a compound command whose status is tested.
        return ("/bin/bash -ec %s >> \"$OUT/plant.log\" 2>&1\n[ $? -eq 0 ] && : > \"$OUT/%s\"\n"
                % (lme.q(script), done))

    def _identity(self, mode):
        shebang, _, rest = super()._identity(mode).partition("\n")
        plant = self._step(self.plant, "planted") if self.by_identity else ""
        return shebang + "\n" + self._exports() + plant + rest

    def _suite(self, mode, lines):
        work = os.path.join(self.dir, "work")
        lme.write(os.path.join(work, ".gitignore"), ".DS_Store\nbuild/\n")
        lme.write(os.path.join(work, "build", "keep.txt"), "kept\n")
        lme.sh(["git", "-C", work, "add", "-f", "build/keep.txt"], env=self.gitenv)
        body = "#!/bin/bash\n# Fixture suite (S1404-S1407).\n" + self._exports() + self._meta("suite")
        if not self.by_identity:
            body += self._step(self.plant or ":", "planted")
        body += self._step('cp -Rp . "$OUT/clone-copy"', "copied")
        body += self._step('for d in "$PWD" "$OUT/clone-copy"; do\ncd "$d"\n%s\ndone' % (self.both or ":"), "finished")
        return body + lme.SUITE_TAIL["ok"]

    def fired(self, phase):
        return os.path.exists(os.path.join(self.out, "fired." + phase))

    def git(self, *args):
        """An ordinary git command on the copy of the planted clone: (exit status, stdout)."""
        r = subprocess.run(["git", "-C", self.copy] + list(args), env=dict(self.gitenv, LME1196_PHASE="control"),
                           stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        return r.returncode, r.stdout.decode("utf-8", "replace").strip()

    def status(self):
        return self.git("status", "--porcelain", "--untracked-files=all")


def run(fx, label):
    """`run 7`; checks that the tested code ran and that its plant was completely set up."""
    rc, out, err = fx.run(extra={"TMPDIR": fx.tmp})
    check(fx.order() == ["identity", "suite"], "%s: the commands did not run as set up (%r); stderr: %s"
          % (label, fx.order(), lme.tail(err)))
    for step in ("planted", "copied", "finished"):
        if not os.path.exists(os.path.join(fx.out, step)):
            log = os.path.join(fx.out, "plant.log")
            text = open(log, encoding="utf-8", errors="replace").read() if os.path.exists(log) else ""
            lme.fail("%s: FIXTURE: the suite step %r failed: %s" % (label, step, lme.tail(text)))
    return rc, out, err


def expect_published(fx, result, label):
    rec = lme.expect_ok(fx, *result, label)
    if rec:
        check(set(rec) == lme.RECORD_KEYS, "%s: the record's fields changed: %r"
              % (label, sorted(set(rec) ^ lme.RECORD_KEYS)))
        for key, want in (("repository", lme.REPO), ("pr", lme.PR), ("head_sha", fx.H), ("base_sha", fx.B),
                          ("merge_sha", fx.M), ("tree_sha", fx.tree), ("case_count", 3), ("exit_codes", [0, 0]),
                          ("preflight_clean", True), ("postflight_clean", True)):
            check(rec.get(key) == want, "%s: record %s is %r, expected %r" % (label, key, rec.get(key), want))


def expect_refused(fx, result, label):
    lme.expect_refused(fx, *result, label, codes=[1])
    comments = fx.state()["comments"]
    check(not comments, "%s: %d comments were posted for an invalid run" % (label, len(comments)))


def expect_control_clean(fx, label):
    got = fx.status()
    check(got == (0, ""), "%s: CONTROL: ordinary git status on the planted clone gives %r, expected a clean tree, "
          "so the plant hides nothing" % (label, got))


# --- S1404: AC1 --------------------------------------------------------------------------------------------------

STATUS = ("status", "--porcelain")
LS_REMOTE = ("ls-remote", "origin", MERGE_REF)
# A changed time stamp makes status read README.md (filters) and write the index (post-index-change).
TOUCH = "touch -t 202001010000 README.md\n"
FSMONITOR = 'git config core.fsmonitor "$OUT/bin/notify"\n'
PASS_FILTER = 'git config filter.planted.clean "$OUT/bin/pass-filter"\n'

PROGRAM_ARMS = [
    # (name, label, plant, control command, the run still publishes, planted by the identity check)
    ("fsmonitor", "core.fsmonitor", FSMONITOR, STATUS, True, False),
    ("hook", "a hook in .git/hooks",
     'mkdir -p .git/hooks\ncp "$OUT/bin/hooks/post-index-change" .git/hooks/post-index-change\n' + TOUCH,
     STATUS, True, False),
    ("hookspath", "a hook through core.hooksPath", 'git config core.hooksPath "$OUT/bin/hooks"\n' + TOUCH,
     STATUS, True, False),
    ("filter", "a filter selected by .git/info/attributes",
     PASS_FILTER + "mkdir -p .git/info\necho 'README.md filter=planted' >> .git/info/attributes\n" + TOUCH,
     STATUS, True, False),
    ("filter-tree", "a filter selected by an untracked .gitattributes",
     PASS_FILTER + "echo 'README.md filter=planted' > .gitattributes\n" + TOUCH, STATUS, False, False),
    ("uploadpack", "remote.origin.uploadpack", 'git config remote.origin.uploadpack "$OUT/bin/upload-pack"\n',
     LS_REMOTE, True, False),
    ("ssh", "core.sshCommand with an SSH remote",
     'git config ssh.variant simple\ngit config core.sshCommand "$OUT/bin/ssh"\n'
     'git config remote.origin.url "ssh://git@lme1196.invalid$BARE"\n', LS_REMOTE, True, False),
    ("include", "core.fsmonitor in an included file",
     'git config --file .git/planted.inc core.fsmonitor "$OUT/bin/notify"\ngit config include.path planted.inc\n',
     STATUS, True, False),
    ("identity", "core.fsmonitor planted by the identity check", FSMONITOR, STATUS, True, True),
]


def s1404():
    for name, label, plant, command, publishes, by_identity in PROGRAM_ARMS:
        fx = Fixture("s1404-" + name, plant=plant, by_identity=by_identity)
        result = run(fx, label)
        check(not fx.fired("run"), "%s: git started by local-macos-evidence.sh ran the planted program" % label)
        if publishes:
            expect_published(fx, result, label)
        else:
            expect_refused(fx, result, label)
        fx.git(*command)
        check(fx.fired("control"), "%s: CONTROL: ordinary `git %s` on the planted clone did not run the program, so "
              "the plant is not live" % (label, " ".join(command)))


# --- S1405: AC2 --------------------------------------------------------------------------------------------------

EDIT = "printf 'fixturE\\n' > README.md\n"  # the size of M's README.md: status calls another size changed unread
HIDDEN_ARMS = [
    # (name, label, plant, applied to the clone and to the copy)
    ("exclude", "an added file hidden by .git/info/exclude",
     "echo stray > stray.txt\nmkdir -p .git/info\necho stray.txt >> .git/info/exclude\n", ""),
    ("excludesfile", "an added file hidden by core.excludesFile",
     'echo stray > stray.txt\necho stray.txt > "$OUT/excludes"\ngit config core.excludesFile "$OUT/excludes"\n', ""),
    ("gitignore", "an added case file hidden by an untracked .gitignore that ignores itself",
     "echo 'exit 0' > test/cases/stray.sh\nprintf '.gitignore\\nstray.sh\\n' > test/cases/.gitignore\n", ""),
    ("assume", "a modified file marked assume-unchanged",
     "git update-index --assume-unchanged README.md\necho drift >> README.md\n", ""),
    ("skip", "a deleted file marked skip-worktree",
     "git update-index --skip-worktree base.txt\nrm base.txt\n", ""),
    ("worktree", "a modified file with core.worktree at an unchanged copy",
     'cp -Rp . "$OUT/unchanged"\nrm -rf "$OUT/unchanged/.git"\n'
     'git config core.worktree "$OUT/unchanged"\necho drift >> README.md\n', ""),
    ("filter", "a modified file hidden by a clean filter",
     'git config filter.planted.clean "$OUT/bin/hide-filter"\nmkdir -p .git/info\n'
     "echo 'README.md filter=planted' >> .git/info/attributes\n" + EDIT, ""),
    ("autocrlf", "changed line endings hidden by core.autocrlf",
     "git config core.autocrlf input\nprintf 'fixture\\r\\n' > README.md\ngit update-index README.md\n", ""),
    ("filemode", "a changed file mode hidden by core.fileMode",
     "git config core.fileMode false\nchmod 644 test/cases/a.sh\n", ""),
    ("timestamp", "a same-size edit with the old time stamp put back",
     "git config core.trustctime false\ngit config core.checkStat minimal\n" + TOUCH +
     "git update-index --refresh\n" + EDIT + TOUCH, ""),
    ("attributes", "changed line endings of a tracked file, hidden by an untracked .gitattributes in an ignored "
     "directory", "echo 'keep.txt text' > build/.gitattributes\nprintf 'kept\\r\\n' > build/keep.txt\n"
     "git update-index build/keep.txt\n", ""),
    ("unreadable", "an added file in an unreadable directory", "",
     "mkdir locked\necho stray > locked/stray.txt\nchmod 000 locked\n"),
]


def s1405():
    for name, label, plant, both in HIDDEN_ARMS:
        fx = Fixture("s1405-" + name, plant=plant, both=both)
        result = run(fx, label)
        expect_refused(fx, result, label)
        expect_control_clean(fx, label)
        # The unreadable directories must not outlive the case: neither the script nor the sandbox can enter them.
        for path in [os.path.join(fx.copy, "locked")] + glob.glob(os.path.join(fx.tmp, "*", "clone", "locked")):
            if os.path.isdir(path):
                os.chmod(path, 0o700)


# --- S1406: AC3 and AC4 ------------------------------------------------------------------------------------------

MOVE_MERGE = 'git --git-dir="$BARE" update-ref %s "$(cat "$OUT/m2")"\n' % MERGE_REF
OLD_REMOTE = 'cp -Rp "$BARE" "$OUT/old.git"\n' + MOVE_MERGE
REMOTE_ARMS = [
    ("url", "a moved merge ref hidden by remote.origin.url",
     OLD_REMOTE + 'git config remote.origin.url "$OUT/old.git"\n'),
    ("insteadof", "a moved merge ref hidden by url.*.insteadOf",
     OLD_REMOTE + 'git config "url.$OUT/old.git.insteadOf" "$(git config remote.origin.url)"\n'),
]
DAMAGE_ARMS = [
    # (name, label, plant, what ordinary `git status` on the planted clone does)
    ("garbage", "a garbage index", "rm -f .git/index\necho 'not an index' > .git/index\n", "fails"),
    ("noindex", "a missing index", "rm .git/index\n", "dirty"),
    ("nogit", "no .git", "rm -rf .git\n", "fails"),
    ("gitfile", "a .git file that points to another repository at M",
     'cp -Rp .git "$OUT/other.git"\nrm -rf .git\necho "gitdir: $OUT/other.git" > .git\n', "clean at M"),
    ("gitlink", "a .git link to another repository at M",
     'cp -Rp .git "$OUT/other.git"\nrm -rf .git\nln -s "$OUT/other.git" .git\n', "clean at M"),
    ("commit", "an empty commit on top of M",
     "git -c user.name=fixture -c user.email=f@example.invalid commit -q --allow-empty -m empty\n",
     "clean elsewhere"),
]


def status_kind(fx):
    rc, text = fx.status()
    if rc != 0:
        return "fails"
    if text:
        return "dirty"
    return "clean at M" if fx.git("rev-parse", "HEAD") == (0, fx.M) else "clean elsewhere"


def s1406():
    for name, label, plant in REMOTE_ARMS:
        fx = Fixture("s1406-" + name, plant=plant)
        result = run(fx, label)
        expect_refused(fx, result, label)
        now = lme.sh(["git", "--git-dir", fx.bare, "rev-parse", MERGE_REF], env=fx.gitenv)
        check(now == fx.M2, "%s: FIXTURE: the real merge ref did not move (%s)" % (label, now))
        got = fx.git(*LS_REMOTE)
        check(got == (0, "%s\t%s" % (fx.M, MERGE_REF)), "%s: CONTROL: ordinary git ls-remote on the planted clone "
              "gives %r, expected the old merge commit %s" % (label, got, fx.M))
    for name, label, plant, want in DAMAGE_ARMS:
        fx = Fixture("s1406-" + name, plant=plant)
        result = run(fx, label)
        expect_refused(fx, result, label)
        got = status_kind(fx)
        check(got == want, "%s: CONTROL: ordinary git status on the planted clone is %r, expected %r"
              % (label, got, want))


# --- S1407: AC5 and AC7 ------------------------------------------------------------------------------------------

# The clone's object files are emptied in place. The local clone shares them with the remote by hard link, so the
# remote gets a copy made before; a link from the script's own copy of .git stays a link and is emptied too.
EMPTY_OBJECTS = (
    'cp -Rp "$BARE/objects" "$OUT/objects.saved"\nchmod -R u+w .git/objects\n'
    "find .git/objects -type f -exec /bin/sh -c 'for f; do : > \"$f\"; done' sh {} +\n"
    'rm -rf "$BARE/objects"\nmv "$OUT/objects.saved" "$BARE/objects"\n')

HELP_STATEMENTS = [
    ("the checks after the suite use a copy of the git directory made before it",
     [r"\bcop(y|ies)\b", r"git director", r"\bbefore\b"]),
    ("they do not use the clone's own git settings, hooks, ignore files or index",
     [r"\bnot\b|\bnever\b", r"\bsettings\b", r"\bhooks\b", r"\bignore\b", r"\bindex\b"]),
    ("a check that cannot be done refuses the run", [r"\bcannot\b|\bcan not\b", r"\brefuse[sd]?\b"]),
    ("this does not isolate the suite", [r"\b(not|never)\b[^.]{0,40}\bisolate"]),
    ("this does not prove an honest run", [r"\b(not|never|nor)\b[^.]{0,60}\bprove\b[^.]{0,40}\bhonest run\b"]),
]


def s1407():
    label = "a suite that writes only ignored files and runs git status"
    fx = Fixture("s1407-honest", plant="echo x > .DS_Store\necho x > test/.DS_Store\necho x > build/out.o\n" + TOUCH +
                 "git status --porcelain\n")
    expect_published(fx, run(fx, label), label)

    # The caller's git config says where the remote is; read without it, the merge ref would look moved.
    label = "a remote named by the caller's git config"
    fx = Fixture("s1407-caller", plant=MOVE_MERGE)
    mirror = os.path.join(fx.dir, "mirror")
    shutil.copytree(fx.bare, mirror)
    lme.sh(["git", "config", "--file", os.path.join(fx.home, ".gitconfig"), "--add",
            "url.%s.insteadOf" % mirror, fx.bare], env=fx.gitenv)
    expect_published(fx, run(fx, label), label)
    got = fx.git(*LS_REMOTE)
    check(got == (0, "%s\t%s" % (fx.M, MERGE_REF)), "%s: CONTROL: ls-remote with the caller's config gives %r"
          % (label, got))
    now = lme.sh(["git", "--git-dir", fx.bare, "rev-parse", MERGE_REF], env=fx.gitenv)
    check(now == fx.M2, "%s: CONTROL: the merge ref without the caller's config did not move (%s)" % (label, now))

    label = "the clone's objects emptied in place, tree unchanged (the copy shares no file with the clone)"
    fx = Fixture("s1407-objects", plant=EMPTY_OBJECTS)
    expect_published(fx, run(fx, label), label)
    check(status_kind(fx) == "fails", "%s: CONTROL: ordinary git status still works on the planted clone" % label)

    rc, out, _ = fx.run(["--help"])
    check(rc == 0, "--help exited %s" % rc)
    section = re.search(r"(?ms)^run <pr-number>$(.*?)^Duration:", out)
    paragraphs = [lme.norm(p) for p in re.split(r"\n[ \t]*\n", section.group(1))] if section else []
    about = [p for p in paragraphs if "isolate" in p]
    if check(len(about) == 1, "--help: %d paragraphs under `run <pr-number>` speak of isolation, expected the one that "
             "states what the checks after the suite guarantee" % len(about)):
        for statement, patterns in HELP_STATEMENTS:
            check(all(re.search(p, about[0]) for p in patterns), "--help does not state that %s: %r"
                  % (statement, about[0]))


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

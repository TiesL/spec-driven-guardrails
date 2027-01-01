#!/usr/bin/env python3
"""Scenario driver for S875-S890 (#857; A83 "Run and record", A84), S936-S940 (#884; A84 addendum) and
S1479-S1484 (#1200; A193).

Usage: python3 -I lme-857.py <repo root> <scenario number>
Needs $SANDBOX (test/lib.sh sandbox_create). Prints `FAIL:` lines to stderr
and exits 1 on any failure.

Every case acts only on the public Interface `local-macos-evidence.sh run
<pr>` (and `--help`), through the private adapter Seam A84 allows:

* `gh`: a stateful fake (lme-857-gh.py) first on the caller PATH.
* `git`: the real git, with the caller's global config (`$HOME/.gitconfig`)
  mapping `https://github.com/fixture-owner/`, `git@github.com:fixture-owner/`
  and `ssh://git@github.com/fixture-owner/` to a local bare repository that
  holds main (B), refs/pull/7/head (H) and refs/pull/7/merge (M, parents B
  then H, as GitHub creates it).
* `sw_vers`: a fake first on the caller PATH (macOS 15.1, build 24B83), so
  the same cases run on the Linux CI job.
* Two private test settings, never `run` flags:
  LOCAL_MACOS_EVIDENCE_TEST_LOCK_DIR (the lock directory the run creates
  with mkdir instead of the per-user /tmp one, so parallel cases and the
  nested suite of a real Mac run never contend with each other or with the
  outer run) and LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS (replaces the
  120-minute wall deadline).

The tested merge tree carries short simulated suites: its
test/platform-identity.sh and test/run.sh record what they observe in an
out directory outside the clone and print fixed identity lines and the real
runner's summary shape. The caller exports TEST_SHARD=1 and puts a `gnubin`
directory with an `awk` wrapper on PATH; neither may reach the suite.
"""
import base64
import hashlib
import json
import os
import platform
import re
import shutil
import signal
import subprocess
import sys
import time

ROOT = os.path.abspath(sys.argv[1])
SCEN = sys.argv[2]
MODULE = os.path.join(ROOT, "local-macos-evidence.sh")
SANDBOX = os.environ["SANDBOX"]
REPO = "fixture-owner/fixture-repo"
PR = 7
LOGIN = "fixture-maintainer"
SCHEMA = "sdg.local-macos-evidence/1"
FIXED_PATH_PREFIX = "/usr/bin:/bin:/usr/sbin:/sbin"
IDENTITY_LINES = [
    "awk:    awk version 20200816",
    "grep:   grep (BSD grep, GNU compatible) 2.6.0-FreeBSD",
    "bash:   GNU bash, version 3.2.57(1)-release (arm64-apple-darwin24) (running: 3.2.57(1)-release)",
    'locale: LANG="en_US.UTF-8" LC_COLLATE="en_US.UTF-8" LC_CTYPE="en_US.UTF-8" LC_ALL="en_US.UTF-8"',
    "locale charmap: UTF-8",
]
RECORD_KEYS = {
    "schema", "repository", "pr", "head_sha", "base_sha", "merge_sha", "tree_sha",
    "commands", "environment", "platform", "started_utc", "ended_utc", "case_count",
    "exit_codes", "preflight_clean", "postflight_clean", "runner_blob_sha",
    "log_sha256", "log_url", "log_chunk_count", "fields_sha256",
}
HEX40 = re.compile(r"^[0-9a-f]{40}$")
HEX64 = re.compile(r"^[0-9a-f]{64}$")
UTC = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$")

failures = []


def fail(msg):
    failures.append(msg)
    sys.stderr.write("    FAIL: S%s — %s\n" % (SCEN, msg))


def check(cond, msg):
    if not cond:
        fail(msg)
    return bool(cond)


def sh(args, cwd=None, env=None):
    return subprocess.run(args, cwd=cwd, env=env, check=True, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE).stdout.decode().strip()


def write(path, text, mode=0o644):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
    os.chmod(path, mode)


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def q(s):
    return "'" + s.replace("'", "'\\''") + "'"


SUITE_TAIL = {
    "ok": 'echo "Tests: 3 passed."\necho "Cases run: 3"\nexit 0\n',
    "exit1": 'echo "Tests: 2 passed, 1 failed — c" >&2\necho "Cases run: 3"\nexit 1\n',
    "short": 'echo "Tests: 2 passed."\necho "Cases run: 2"\nexit 0\n',
    "dup": 'echo "Tests: 3 passed."\necho "Cases run: 3"\necho "Tests: 3 passed."\necho "Cases run: 3"\nexit 0\n',
    "missing": 'echo "Tests: 3 passed."\nexit 0\n',
}
SUITE_TAIL["locked_exit1"] = SUITE_TAIL["exit1"]


class Fixture(object):
    """One bare fixture repository, PR 7, fake suite, caller environment."""

    def __init__(self, name, suite="ok", identity="ok", merge="github", blob="same",
                 lines=200, gh=None):
        self.dir = os.path.join(SANDBOX, name)
        self.out = os.path.join(self.dir, "out")
        self.home = os.path.join(self.dir, "home")
        self.lock = os.path.join(self.dir, "lock")
        self.fakebin = os.path.join(self.dir, "fakebin")
        self.gnubin = os.path.join(self.dir, "gnubin")
        remotes = os.path.join(self.dir, "remotes", "fixture-owner")
        self.bare = os.path.join(remotes, "fixture-repo")
        for d in (self.out, self.home, self.fakebin, self.gnubin, remotes):
            os.makedirs(d)
        gitenv = dict(os.environ, HOME=self.home)
        self.gitenv = gitenv
        sh(["git", "init", "-q", "--bare", self.bare], env=gitenv)
        os.symlink("fixture-repo", self.bare + ".git")
        cfg = os.path.join(self.home, ".gitconfig")
        for prefix in ("https://github.com/fixture-owner/", "git@github.com:fixture-owner/",
                       "ssh://git@github.com/fixture-owner/"):
            sh(["git", "config", "--file", cfg, "--add",
                "url.%s/.insteadOf" % remotes, prefix], env=gitenv)
        work = os.path.join(self.dir, "work")
        sh(["git", "init", "-q", "-b", "main", work], env=gitenv)
        g = lambda *a: sh(["git", "-C", work] + list(a), env=gitenv)
        write(os.path.join(work, "README.md"), "fixture\n")
        for c in ("a", "b", "c"):
            write(os.path.join(work, "test", "cases", c + ".sh"), "#!/usr/bin/env bash\nexit 0\n", 0o755)
        write(os.path.join(work, "test", "platform-identity.sh"), self._identity(identity), 0o755)
        write(os.path.join(work, "test", "run.sh"), self._suite(suite, lines), 0o755)
        if blob != "absent" and os.path.exists(MODULE):
            with open(MODULE, "rb") as f:
                data = f.read()
            if blob == "different":
                data += b"\n# fixture drift: not the running script\n"
            with open(os.path.join(work, "local-macos-evidence.sh"), "wb") as f:
                f.write(data)
            os.chmod(os.path.join(work, "local-macos-evidence.sh"), 0o755)
        g("add", "-A")
        g("commit", "-q", "-m", "base0")
        g("checkout", "-q", "-b", "feature")
        write(os.path.join(work, "feature.txt"), "head change\n")
        g("add", "-A")
        g("commit", "-q", "-m", "H")
        self.H = g("rev-parse", "HEAD")
        write(os.path.join(work, "feature.txt"), "moved head\n")
        g("commit", "-q", "-am", "H2")
        self.H2 = g("rev-parse", "HEAD")
        g("checkout", "-q", "main")
        write(os.path.join(work, "base.txt"), "base change\n")
        g("add", "-A")
        g("commit", "-q", "-m", "B")
        self.B = g("rev-parse", "HEAD")
        write(os.path.join(work, "base.txt"), "moved base\n")
        g("commit", "-q", "-am", "B2")
        self.B2 = g("rev-parse", "HEAD")
        g("reset", "-q", "--hard", self.B)
        g("checkout", "-q", "-b", "other", "HEAD~1")
        write(os.path.join(work, "other.txt"), "unrelated\n")
        g("add", "-A")
        g("commit", "-q", "-m", "X")
        self.X = g("rev-parse", "HEAD")
        g("checkout", "-q", "main")
        g("merge", "-q", "--no-ff", "--no-edit", "-m", "Merge H into B", self.H)
        self.M = g("rev-parse", "HEAD")
        self.tree = g("rev-parse", "HEAD^{tree}")
        write(os.path.join(work, "extra.txt"), "a different merge result\n")
        g("add", "-A")
        tree2 = g("write-tree")
        self.M2 = g("commit-tree", tree2, "-p", self.B, "-p", self.H, "-m", "Merge H into B again")
        g("reset", "-q", "--hard", self.M)
        write(os.path.join(self.out, "m2"), self.M2 + "\n")
        self.Mwrong = g("commit-tree", self.tree, "-p", self.B, "-p", self.X, "-m", "Merge X into B")
        g("reset", "-q", "--hard", self.B)
        merge_ref = {"github": self.M, "wrong": self.Mwrong, "head": self.H, "none": None}[merge]
        refs = ["%s:refs/heads/main" % self.B, "%s:refs/heads/feature" % self.H,
                "%s:refs/pull/%d/head" % (self.H, PR), "%s:refs/heads/moved-head" % self.H2,
                "%s:refs/heads/moved-base" % self.B2, "%s:refs/heads/other" % self.X,
                "%s:refs/heads/m2" % self.M2, "%s:refs/heads/mwrong" % self.Mwrong]
        if merge_ref:
            refs.append("%s:refs/pull/%d/merge" % (merge_ref, PR))
        g("push", "-q", "-f", self.bare, *refs)
        sh(["git", "--git-dir", self.bare, "symbolic-ref", "HEAD", "refs/heads/main"], env=gitenv)
        # The workstation checkout the run is started from: same repository,
        # dirty, and its own suite would leave a marker if it were used.
        self.decoy = os.path.join(self.dir, "decoy")
        sh(["git", "clone", "-q", self.bare, self.decoy], env=gitenv)
        write(os.path.join(self.decoy, "test", "run.sh"),
              "#!/bin/bash\n: > %s\nexit 0\n" % q(os.path.join(self.out, "decoy-ran")), 0o755)
        write(os.path.join(self.decoy, "test", "platform-identity.sh"),
              "#!/bin/bash\n: > %s\nexit 0\n" % q(os.path.join(self.out, "decoy-ran")), 0o755)
        self.state_path = os.path.join(self.dir, "gh-state.json")
        self.calls = os.path.join(self.dir, "calls.jsonl")
        state = {"repo": REPO, "pr": PR, "login": LOGIN, "base_ref": "main", "bare": self.bare,
                 "comments": [], "calls": self.calls, "moved_head": self.H2, "moved_base": self.B2}
        state.update(gh or {})
        with open(self.state_path, "w") as f:
            json.dump(state, f)
        write(os.path.join(self.fakebin, "gh"), "#!/bin/sh\nexec %s -I %s %s \"$@\"\n" % (
            q(sys.executable), q(os.path.join(ROOT, "test", "fixtures", "lme-857-gh.py")),
            q(self.state_path)), 0o755)
        write(os.path.join(self.fakebin, "sw_vers"),
              "#!/bin/sh\ncase \"${1:-}\" in\n"
              "  -productName) echo macOS ;;\n  -productVersion) echo 15.1 ;;\n"
              "  -buildVersion) echo 24B83 ;;\n"
              "  '') printf 'ProductName:\\t\\tmacOS\\nProductVersion:\\t\\t15.1\\nBuildVersion:\\t\\t24B83\\n' ;;\n"
              "  *) exit 1 ;;\nesac\n", 0o755)
        real_awk = "/usr/bin/awk" if os.path.exists("/usr/bin/awk") else "/bin/awk"
        write(os.path.join(self.gnubin, "awk"), "#!/bin/sh\nexec %s \"$@\"\n" % real_awk, 0o755)

    def _meta(self, kind):
        o = q(self.out)
        return (
            "OUT=%s\nn=$(ls \"$OUT\"/%s.*.meta 2>/dev/null | wc -l | tr -d ' ')\n"
            "{\n"
            "  echo \"ARGC=$#\"\n  echo \"ZERO=$0\"\n  echo \"BASHPATH=$BASH\"\n"
            "  echo \"PWD=$(pwd -P)\"\n  echo \"TOP=$(git rev-parse --show-toplevel)\"\n"
            "  echo \"REV=$(git rev-parse HEAD)\"\n  echo \"TREE=$(git rev-parse 'HEAD^{tree}')\"\n"
            "  echo \"HOME=$HOME\"\n  echo \"HOME_ENTRIES=$(ls -A \"$HOME\" 2>/dev/null | wc -l | tr -d ' ')\"\n"
            "  echo \"PATH=$PATH\"\n  echo \"AWK=$(command -v awk)\"\n"
            "  echo \"LANG=${LANG-<unset>}\"\n  echo \"LC_ALL=${LC_ALL-<unset>}\"\n"
            "  echo \"TEST_SHARD=${TEST_SHARD-<unset>}\"\n  echo \"TEST_JOBS=${TEST_JOBS-<unset>}\"\n"
            "} > \"$OUT/%s.$n.meta\"\necho %s >> \"$OUT/order\"\n" % (o, kind, kind, kind))

    def _identity(self, mode):
        body = "#!/bin/bash\n# Fixture platform identity (S875-S890).\n" + self._meta("identity")
        lines = list(IDENTITY_LINES)
        if mode == "fail":
            lines[0] = "awk:    GNU Awk 5.3.0, API 4.0"
        body += "".join("echo %s\n" % q(line) for line in lines)
        if mode == "fail":
            body += "echo \"FAIL: awk is not BWK awk (expected 'awk version <date>')\"\nexit 1\n"
        else:
            body += "exit 0\n"
        return body

    def _suite(self, mode, lines):
        o = q(self.out)
        body = "#!/bin/bash\n# Fixture suite (S875-S890).\n" + self._meta("suite")
        body += ": > %s/suite.started\n" % o
        body += "/bin/bash -c 'printf \"%%s\\n\" \"${TEST_SHARD-<unset>}\"' > %s/nested_shard\n" % o
        body += ("i=1\nwhile [ \"$i\" -le %d ]; do\n"
                 "  printf 'lme857-suite-line-%%05d abcdefghijklmnopqrstuvwxyz0123456789\\n' \"$i\"\n"
                 "  i=$((i + 1))\ndone\n" % lines)
        if mode == "untracked":
            body += "echo stray > stray.txt\n"
        elif mode == "tracked":
            body += "echo drift >> README.md\n"
        elif mode == "commit":
            body += ("echo drift >> README.md\n"
                     "git -c user.name=fixture -c user.email=f@example.invalid commit -q -am drift\n")
        elif mode == "sleep":
            body += "/bin/sleep 300 &\necho $! > %s/sleeper.pid\nwait\n" % o
        elif mode == "block":
            body += ("k=0\nwhile [ ! -e %s/release ] && [ \"$k\" -lt 1200 ]; do\n"
                     "  /bin/sleep 0.1\n  k=$((k + 1))\ndone\n" % o)
        elif mode == "move_merge":
            body += "git --git-dir=%s update-ref refs/pull/%d/merge \"$(cat %s/m2)\"\n" % (q(self.bare), PR, o)
        elif mode == "fifo":
            # #1200: a named pipe that the checks after the suite wait on.
            body += "mkfifo .gitattributes && : > %s/fifo.made\n" % o
        elif mode.startswith("locked"):
            # #1200: mode-000 directories in the clone, with links to a directory outside the work directory.
            t = q(os.path.join(self.dir, "target"))
            body += ("mkdir -p locked/inner && echo kept > locked/inner/file && ln -s %s locked/inner/link &&\n"
                     "  ln -s %s outlink && chmod 000 locked/inner && chmod 000 locked && : > %s/locked.made\n"
                     % (t, t, o))
            if mode == "locked_sleep":
                body += "/bin/sleep 300 &\necho $! > %s/sleeper.pid\nwait\n" % o
        body += "echo '  ok    a'\necho '  ok    b'\necho '  ok    c'\necho\n"
        body += SUITE_TAIL.get(mode, SUITE_TAIL["ok"])
        return body

    # --- running -------------------------------------------------------
    def env(self, extra=None, drop=()):
        env = dict(os.environ)
        for k in ("TEST_JOBS",) + tuple(drop):
            env.pop(k, None)
        env.update({
            "HOME": self.home,
            "PATH": "%s:%s:%s" % (self.fakebin, self.gnubin, os.environ.get("PATH", "")),
            "TEST_SHARD": "1",
            "LOCAL_MACOS_EVIDENCE_TEST_LOCK_DIR": self.lock,
        })
        env.update(extra or {})
        return env

    def start(self, args, extra=None):
        try:
            return subprocess.Popen([MODULE] + args,
                                    cwd=self.decoy, env=self.env(extra), stdin=subprocess.DEVNULL,
                                    stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                    start_new_session=True)
        except OSError as e:
            return e

    def run(self, args=None, extra=None, timeout=180):
        p = self.start(args if args is not None else ["run", str(PR)], extra)
        if isinstance(p, OSError):
            return 127, "", str(p)
        try:
            out, err = p.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            os.killpg(p.pid, signal.SIGKILL)
            out, err = p.communicate()
            fail("run did not finish within %ds" % timeout)
        return p.returncode, out.decode("utf-8", "replace"), err.decode("utf-8", "replace")

    # --- observing -----------------------------------------------------
    def state(self):
        with open(self.state_path) as f:
            return json.load(f)

    def records(self):
        found = []
        for c in self.state()["comments"]:
            for line in c["body"].split("\n"):
                if line.startswith("{"):
                    try:
                        obj = json.loads(line)
                    except ValueError:
                        continue
                    if isinstance(obj, dict) and obj.get("schema") == SCHEMA:
                        found.append((c, line, obj))
        return found

    def chunks(self):
        rec_ids = set(c["id"] for c, _, _ in self.records())
        return [c for c in self.state()["comments"] if c["id"] not in rec_ids]

    def meta(self, kind, n=0):
        path = os.path.join(self.out, "%s.%d.meta" % (kind, n))
        if not os.path.exists(path):
            return None
        out = {}
        with open(path, encoding="utf-8") as f:
            for line in f.read().splitlines():
                k, _, v = line.partition("=")
                out[k] = v
        return out

    def order(self):
        path = os.path.join(self.out, "order")
        if not os.path.exists(path):
            return []
        with open(path) as f:
            return f.read().split()

    def blob(self, path):
        return sh(["git", "hash-object", path])


def stdout_urls(out):
    rec = [l.split("=", 1)[1] for l in out.splitlines() if l.startswith("record_comment_url=")]
    log = [l.split("=", 1)[1] for l in out.splitlines() if l.startswith("log_url=")]
    return rec, log


def tail(text):
    text = text.strip().replace("\n", " | ")
    return text[-300:] if text else "(empty)"


def expect_ok(fx, rc, out, err, label):
    ok = check(rc == 0, "%s: run exited %s, expected 0; stderr: %s" % (label, rc, tail(err)))
    recs = fx.records()
    ok = check(len(recs) == 1, "%s: expected exactly one v1 record comment on PR %d, found %d"
               % (label, PR, len(recs))) and ok
    return recs[0][2] if recs else None


def expect_refused(fx, rc, out, err, label, codes=None, suite_absent=False, nothing_run=False):
    if codes:
        check(rc in codes, "%s: exit %s, expected one of %s" % (label, rc, codes))
    else:
        check(rc not in (0, 127), "%s: exit %s, expected a refusal exit (nonzero, the run evaluated)"
              % (label, rc))
    check(not fx.records(), "%s: a v1 record comment was posted for an invalid run" % label)
    rec, _ = stdout_urls(out)
    check(not rec, "%s: stdout printed record_comment_url= for an invalid run" % label)
    if nothing_run:
        check(not fx.order(), "%s: the suite environment ran (%s) although the run had to refuse first"
              % (label, " ".join(fx.order())))
    elif suite_absent:
        check("suite" not in fx.order(), "%s: test/run.sh ran although the run had to stop before it" % label)


def alive(pid):
    try:
        os.kill(pid, 0)
    except OSError:
        return False
    try:
        st = sh(["ps", "-o", "stat=", "-p", str(pid)])
    except subprocess.CalledProcessError:
        return False
    return not st.startswith("Z")


def wait_for(path, seconds):
    end = time.time() + seconds
    while time.time() < end:
        if os.path.exists(path):
            return True
        time.sleep(0.1)
    return False


def decode_chain(chunks):
    """Recover log bytes from chunk comments: per comment, the longest block of
    consecutive whole lines in the base64 alphabet (hex-only blocks of at most
    64 characters, such as a run ID, are skipped when anything else exists)."""
    data = b""
    for c in chunks:
        blocks, cur = [], []
        for line in c["body"].split("\n"):
            if re.match(r"^[A-Za-z0-9+/]+={0,2}$", line):
                cur.append(line)
            else:
                if cur:
                    blocks.append("".join(cur))
                cur = []
        if cur:
            blocks.append("".join(cur))
        real = [b for b in blocks if not (re.match(r"^[0-9a-f]+$", b) and len(b) <= 64)] or blocks
        if not real:
            return None
        try:
            data += base64.b64decode(max(real, key=len), validate=True)
        except (ValueError, TypeError):
            return None
    return data


def norm(text):
    return re.sub(r"\s+", " ", text).lower()


# --- scenarios -------------------------------------------------------------

def s875():
    fx = Fixture("s875")
    rc, out, err = fx.run()
    rec = expect_ok(fx, rc, out, err, "live H/B/M")
    for kind in ("identity", "suite"):
        m = fx.meta(kind)
        if not check(m, "%s did not run from the clone of M" % kind):
            continue
        check(m["REV"] == fx.M, "%s ran at %s, not at the merge ref M %s" % (kind, m["REV"], fx.M))
        check(m["TREE"] == fx.tree, "%s ran on tree %s, not M^{tree} %s" % (kind, m["TREE"], fx.tree))
        decoy = os.path.realpath(fx.decoy)
        check(not m["TOP"].startswith(decoy) and m["TOP"] != os.path.realpath(fx.bare),
              "%s ran in %s, not in a newly created clone" % (kind, m["TOP"]))
        check(os.path.realpath(m["PWD"]) == os.path.realpath(m["TOP"]),
              "%s did not run from the clone's top level" % kind)
    check(not os.path.exists(os.path.join(fx.out, "decoy-ran")),
          "the suite of the caller's own checkout ran")
    if rec:
        for key, want in (("repository", REPO), ("pr", PR), ("head_sha", fx.H), ("base_sha", fx.B),
                          ("merge_sha", fx.M), ("tree_sha", fx.tree)):
            check(rec.get(key) == want, "record %s is %r, expected %r" % (key, rec.get(key), want))


def s876():
    cases = [
        ("missing merge ref", {"merge": "none"}, True),
        ("merge ref without B and H as parents", {"merge": "wrong"}, True),
        ("merge ref equal to H alone", {"merge": "head"}, True),
        ("head moved after the first lookup", {"gh": {"head_after_queries": 1}}, True),
        ("base moved after the first lookup", {"gh": {"base_after_queries": 1}}, True),
    ]
    for i, (label, kw, before) in enumerate(cases):
        fx = Fixture("s876-%d" % i, **kw)
        rc, out, err = fx.run()
        expect_refused(fx, rc, out, err, label, nothing_run=before)
    fx = Fixture("s876-after", gh={"head_when_file": os.path.join(SANDBOX, "s876-after", "out", "suite.started")})
    rc, out, err = fx.run()
    expect_refused(fx, rc, out, err, "head moved while the suite ran")
    fx = Fixture("s876-merge", suite="move_merge")
    rc, out, err = fx.run()
    expect_refused(fx, rc, out, err, "merge ref moved while the suite ran")


def s877():
    fx = Fixture("s877")
    for args in ([], ["run"], ["run", "7", "8"], ["run", "abc"], ["run", "0"], ["run", "-7"],
                 ["run", "--pr", "7"], ["verify-nothing", "7"]):
        rc, out, err = fx.run(args)
        label = "arguments %r" % (args,)
        check(rc == 2, "%s: exit %s, expected 2 (usage)" % (label, rc))
        check(not fx.state()["comments"], "%s: a PR comment was posted" % label)
        check(not fx.order(), "%s: the suite environment ran" % label)


def s878():
    fx = Fixture("s878")
    rc, out, err = fx.run()
    rec = expect_ok(fx, rc, out, err, "controlled environment")
    check(fx.order() == ["identity", "suite"],
          "command order was %r, expected identity then suite, each once" % fx.order())
    metas = {k: fx.meta(k) for k in ("identity", "suite")}
    for kind, script in (("identity", "test/platform-identity.sh"), ("suite", "test/run.sh")):
        m = metas[kind]
        if not check(m, "%s did not run" % kind):
            continue
        check(m["BASHPATH"] == "/bin/bash", "%s ran under %s, not /bin/bash" % (kind, m["BASHPATH"]))
        check(m["ZERO"].endswith(script), "%s ran %s, not %s" % (kind, m["ZERO"], script))
        check(m["ARGC"] == "0", "%s got %s arguments (a filter or shard), expected none" % (kind, m["ARGC"]))
        check(m["HOME"] not in (fx.home, os.environ.get("HOME"), os.environ.get("TEST_REAL_HOME")),
              "%s HOME is the caller's HOME %s" % (kind, m["HOME"]))
        check(not m["HOME"].startswith(os.path.realpath(m["TOP"])) and not m["HOME"].startswith(m["TOP"]),
              "%s HOME lies inside the tested clone" % kind)
        check(m["PATH"].startswith(FIXED_PATH_PREFIX),
              "%s PATH %s does not start with %s" % (kind, m["PATH"], FIXED_PATH_PREFIX))
        entries = m["PATH"].split(":")
        check(fx.gnubin not in entries and fx.fakebin not in entries and
              not any("gnubin" in e for e in entries),
              "%s PATH carries a caller or GNU directory: %s" % (kind, m["PATH"]))
        check(not m["AWK"].startswith(fx.gnubin), "%s resolved the injected awk %s" % (kind, m["AWK"]))
        check(m["LANG"] == "en_US.UTF-8" and m["LC_ALL"] == "en_US.UTF-8",
              "%s locale LANG=%s LC_ALL=%s, expected en_US.UTF-8" % (kind, m["LANG"], m["LC_ALL"]))
        check(m["TEST_SHARD"] == "<unset>", "%s saw TEST_SHARD=%s exported by the caller" % (kind, m["TEST_SHARD"]))
        check(m["TEST_JOBS"] == "<unset>", "%s saw TEST_JOBS=%s, expected unset" % (kind, m["TEST_JOBS"]))
    if metas["identity"]:
        check(metas["identity"]["HOME_ENTRIES"] == "0", "HOME was not newly created (not empty at the first command)")
    if metas["identity"] and metas["suite"]:
        for k in ("HOME", "PATH", "LANG", "LC_ALL"):
            check(metas["identity"][k] == metas["suite"][k], "%s differs between the two commands" % k)
    nested = os.path.join(fx.out, "nested_shard")
    if check(os.path.exists(nested), "the nested run did not report"):
        with open(nested) as f:
            check(f.read().strip() == "<unset>", "TEST_SHARD leaked into a nested run")
    if rec and metas["suite"]:
        check(rec.get("commands") == ["/bin/bash test/platform-identity.sh", "/bin/bash test/run.sh"],
              "record commands are %r" % (rec.get("commands"),))
        want = {"HOME": "<temporary>", "PATH": metas["suite"]["PATH"], "LANG": "en_US.UTF-8",
                "LC_ALL": "en_US.UTF-8", "TEST_SHARD": "<unset>", "TEST_JOBS": "<unset>"}
        check(rec.get("environment") == want, "record environment is %r, expected %r"
              % (rec.get("environment"), want))


def s879():
    fx = Fixture("s879", identity="fail")
    rc, out, err = fx.run()
    expect_refused(fx, rc, out, err, "identity reports GNU awk", suite_absent=True)
    check(fx.order() == ["identity"], "order was %r, expected the identity check alone" % fx.order())
    check(err.strip() != "", "no reason on stderr for the identity failure")
    m = fx.meta("identity")
    if check(m, "the identity check did not run"):
        check(not m["AWK"].startswith(fx.gnubin), "identity resolved the caller-injected awk %s" % m["AWK"])


def s880():
    for mode, label in (("untracked", "suite created an untracked file"),
                        ("tracked", "suite modified a tracked file"),
                        ("commit", "suite committed, changing the revision and tree")):
        fx = Fixture("s880-" + mode, suite=mode)
        rc, out, err = fx.run()
        expect_refused(fx, rc, out, err, label)
        check(fx.order() == ["identity", "suite"], "%s: the commands did not run as set up (%r)" % (label, fx.order()))


def s881():
    for mode, label in (("exit1", "suite exited 1"), ("short", "Cases run: 2 of 3 case files"),
                        ("dup", "duplicate summaries"), ("missing", "no Cases run summary")):
        fx = Fixture("s881-" + mode, suite=mode)
        rc, out, err = fx.run()
        expect_refused(fx, rc, out, err, label)
        check(fx.order() == ["identity", "suite"], "%s: the commands did not run as set up (%r)" % (label, fx.order()))


def s882():
    fx = Fixture("s882-timeout", suite="sleep")
    t0 = time.time()
    rc, out, err = fx.run(extra={"LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS": "5"}, timeout=120)
    expect_refused(fx, rc, out, err, "wall deadline expired", codes=[124])
    check(time.time() - t0 < 90, "the run outlived its 5 s deadline by more than 85 s")
    after_stop(fx, "timeout")
    fx = Fixture("s882-signal", suite="sleep")
    p = fx.start(["run", str(PR)])
    if isinstance(p, OSError):
        fail("interrupt: the run could not start: %s" % p)
        rc, out, err = 127, "", ""
    else:
        if check(wait_for(os.path.join(fx.out, "sleeper.pid"), 60), "interrupt: the suite never started"):
            os.killpg(p.pid, signal.SIGINT)
        try:
            o, e = p.communicate(timeout=60)
        except subprocess.TimeoutExpired:
            os.killpg(p.pid, signal.SIGKILL)
            o, e = p.communicate()
            fail("interrupt: the run did not stop within 60 s of SIGINT")
        rc, out, err = p.returncode, o.decode("utf-8", "replace"), e.decode("utf-8", "replace")
    expect_refused(fx, rc, out, err, "interrupted run", codes=[130])
    after_stop(fx, "interrupt")
    default_deadline()


def default_deadline():
    """#1210 AC1, AC2: the default deadline, observed by moving the script's `date +%s` clock during the suite."""
    for moved, over in ((7000, False), (7200, True)):
        label = "default deadline, clock moved %d s" % moved
        fx = Fixture("s882-default-%d" % moved)
        clock = os.path.join(fx.out, "clock")
        write(os.path.join(fx.fakebin, "date"),
              "#!/bin/sh\n[ \"$*\" = +%%s ] || exec /bin/date \"$@\"\no=0\n[ -r %s ] && o=$(cat %s)\n"
              "echo $(($(/bin/date +%%s) + o))\n" % (q(clock), q(clock)), 0o755)
        # The suite moves the clock, then stays running long enough for the deadline poll to see it.
        suite = fx._suite("ok", 1).replace("#!/bin/bash\n", "#!/bin/bash\necho %d > %s\n/bin/sleep 3\n"
                                           % (moved, q(clock)), 1)
        work = os.path.join(fx.dir, "work")
        g = lambda *a: sh(["git", "-C", work] + list(a), env=fx.gitenv)
        g("checkout", "-q", "--detach", fx.H)
        write(os.path.join(work, "test", "run.sh"), suite, 0o755)
        g("commit", "-q", "-am", "clock suite")
        head = g("rev-parse", "HEAD")
        g("checkout", "-q", "--detach", fx.B)
        g("merge", "-q", "--no-ff", "--no-edit", "-m", "Merge head into B", head)
        g("push", "-q", "-f", fx.bare, "%s:refs/pull/%d/head" % (head, PR), "%s:refs/heads/feature" % head,
          "HEAD:refs/pull/%d/merge" % PR)
        rc, out, err = fx.run(timeout=120)
        check(os.path.exists(clock), "%s: the suite never moved the clock" % label)
        if over:
            expect_refused(fx, rc, out, err, label, codes=[124])
            check("7200-second wall deadline expired" in err,
                  "%s: stderr does not name the 7200-second limit: %s" % (label, tail(err)))
        else:
            expect_ok(fx, rc, out, err, label)


def after_stop(fx, label):
    pidfile = os.path.join(fx.out, "sleeper.pid")
    if os.path.exists(pidfile):
        with open(pidfile) as f:
            pid = int(f.read().strip())
        end = time.time() + 10
        while time.time() < end and alive(pid):
            time.sleep(0.2)
        if not check(not alive(pid), "%s: the suite's child process %d still runs" % (label, pid)):
            os.kill(pid, signal.SIGKILL)
    check(not os.path.exists(fx.lock), "%s: the run left its lock behind" % label)


def s883():
    fx = Fixture("s883", suite="block")
    first = fx.start(["run", str(PR)])
    if isinstance(first, OSError):
        fail("the first run could not start: %s" % first)
        first = None
    started = first is not None and wait_for(os.path.join(fx.out, "suite.started"), 60)
    check(started, "the first run never reached its suite")
    check(os.path.isdir(fx.lock), "the first run holds no lock at %s while its suite runs" % fx.lock)
    t0 = time.time()
    rc, out, err = fx.run(timeout=60)
    check(rc == 75, "a second run during the first exited %s, expected 75 (busy)" % rc)
    check(time.time() - t0 < 20, "the busy run took %.0f s to give up" % (time.time() - t0))
    check(fx.order().count("suite") == 1, "the second run started a suite: %r" % fx.order())
    check(not fx.records(), "a record was posted while the first run held the lock")
    write(os.path.join(fx.out, "release"), "")
    if first is not None:
        try:
            o, e = first.communicate(timeout=120)
        except subprocess.TimeoutExpired:
            os.killpg(first.pid, signal.SIGKILL)
            o, e = first.communicate()
        check(first.returncode == 0, "the first run exited %s after release; stderr: %s"
              % (first.returncode, tail(e.decode("utf-8", "replace"))))
    check(not os.path.exists(fx.lock), "the lock remains after the first run finished")
    check(len(fx.records()) == 1, "expected one record from the first run, found %d" % len(fx.records()))
    stale = Fixture("s883-stale")
    os.makedirs(stale.lock)
    write(os.path.join(stale.lock, "owner"), "pid 99999 from a crashed run\n")
    rc, out, err = stale.run(timeout=60)
    check(rc == 75, "a run facing a stale lock exited %s, expected 75" % rc)
    check(os.path.exists(os.path.join(stale.lock, "owner")), "the stale lock was removed or altered")
    check(not stale.order(), "a run facing a stale lock started the suite environment")


def s884():
    fx = Fixture("s884-two")
    rc, out, err = fx.run(extra={"TEST_JOBS": "2"})
    rec = expect_ok(fx, rc, out, err, "TEST_JOBS=2")
    m = fx.meta("suite")
    if check(m, "TEST_JOBS=2: the suite did not run"):
        check(m["TEST_JOBS"] == "2", "TEST_JOBS=2 reached the suite as %s" % m["TEST_JOBS"])
    if rec:
        check((rec.get("environment") or {}).get("TEST_JOBS") == "2",
              "record environment TEST_JOBS is %r, expected \"2\"" % ((rec.get("environment") or {}).get("TEST_JOBS"),))
    for value in ("7", "0", "abc", "4x"):
        fx = Fixture("s884-" + value)
        rc, out, err = fx.run(extra={"TEST_JOBS": value})
        recs = fx.records()
        m = fx.meta("suite")
        if rc != 0:
            check(not recs and not m, "TEST_JOBS=%s refused with exit %s but a record or suite exists" % (value, rc))
        else:
            check(m and m["TEST_JOBS"] == "<unset>",
                  "TEST_JOBS=%s reached the suite (%s) instead of the capped default" % (value, m and m["TEST_JOBS"]))
            check(recs and recs[0][2].get("environment", {}).get("TEST_JOBS") == "<unset>",
                  "TEST_JOBS=%s: the record does not state the default <unset>" % value)
    rc, out, err = fx.run(["--help"])
    text = norm(out + err)
    check(rc == 0, "--help exited %s" % rc)
    check(re.search(r"76(?: to |-to-|-| - )80[- ]minute", text),
          "--help does not state the measured duration of 76 to 80 minutes")
    check(re.search(r"120[- ]minute", text), "--help does not state the 120-minute wall timeout")
    check(re.search(r"test_jobs", text), "--help does not state the TEST_JOBS limit")


def s885():
    fx = Fixture("s885")
    rc, out, err = fx.run()
    recs = fx.records()
    check(rc == 0, "run exited %s; stderr: %s" % (rc, tail(err)))
    if not check(len(recs) == 1, "expected one v1 record comment, found %d" % len(recs)):
        return
    comment, line, rec = recs[0]
    check(line == canonical(rec), "record line is not canonical JSON (sorted keys, no whitespace)")
    check(line + "\n" in comment["body"], "record line lacks its single trailing newline")
    check(set(rec) == RECORD_KEYS, "record keys differ: extra %s, missing %s"
          % (sorted(set(rec) - RECORD_KEYS), sorted(RECORD_KEYS - set(rec))))
    rest = dict(rec)
    rest.pop("fields_sha256", None)
    check(rec.get("fields_sha256") == hashlib.sha256(canonical(rest).encode("utf-8")).hexdigest(),
          "fields_sha256 is not the SHA-256 of the canonical record without it")
    check(rec.get("schema") == SCHEMA, "schema is %r" % rec.get("schema"))
    check(type(rec.get("pr")) is int and rec.get("pr") == PR, "pr is %r, expected integer %d" % (rec.get("pr"), PR))
    for k in ("head_sha", "base_sha", "merge_sha", "tree_sha", "runner_blob_sha"):
        check(isinstance(rec.get(k), str) and HEX40.match(rec.get(k)), "%s is not 40 lowercase hex" % k)
    for k in ("log_sha256", "fields_sha256"):
        check(isinstance(rec.get(k), str) and HEX64.match(rec.get(k)), "%s is not 64 lowercase hex" % k)
    for k in ("started_utc", "ended_utc"):
        check(isinstance(rec.get(k), str) and UTC.match(rec.get(k)), "%s %r is not UTC RFC3339 seconds" % (k, rec.get(k)))
    if UTC.match(str(rec.get("started_utc"))) and UTC.match(str(rec.get("ended_utc"))):
        check(rec["started_utc"] <= rec["ended_utc"], "ended_utc precedes started_utc")
    check(type(rec.get("case_count")) is int and rec.get("case_count") == 3,
          "case_count is %r, expected 3 (every test/cases file of M)" % rec.get("case_count"))
    check(rec.get("exit_codes") == [0, 0] and all(type(x) is int for x in rec.get("exit_codes") or []),
          "exit_codes is %r" % rec.get("exit_codes"))
    check(rec.get("preflight_clean") is True and rec.get("postflight_clean") is True,
          "pre/postflight cleanliness is not boolean true")
    blob = fx.blob(MODULE) if os.path.exists(MODULE) else None
    check(rec.get("runner_blob_sha") == blob, "runner_blob_sha %r is not the running script's blob %r"
          % (rec.get("runner_blob_sha"), blob))
    try:
        in_m = sh(["git", "--git-dir", fx.bare, "rev-parse", "%s:local-macos-evidence.sh" % fx.M])
    except subprocess.CalledProcessError:
        in_m = None
    check(rec.get("runner_blob_sha") == in_m, "runner_blob_sha is not the script blob in M")
    chunks = fx.chunks()
    check(type(rec.get("log_chunk_count")) is int and rec.get("log_chunk_count") == len(chunks) >= 1,
          "log_chunk_count %r does not match the %d log comments" % (rec.get("log_chunk_count"), len(chunks)))
    if chunks:
        check(rec.get("log_url") == chunks[-1]["html_url"], "log_url is not the last log chunk's URL")
    plat = rec.get("platform")
    if check(isinstance(plat, dict), "platform is not an object"):
        check(plat.get("macos_version") == "15.1", "platform.macos_version is %r" % plat.get("macos_version"))
        check(plat.get("macos_build") == "24B83", "platform.macos_build is %r" % plat.get("macos_build"))
        check(plat.get("architecture") == platform.machine(),
              "platform.architecture %r is not %r" % (plat.get("architecture"), platform.machine()))
        values = []
        for k, v in plat.items():
            if k in ("macos_version", "macos_build", "architecture"):
                continue
            values.extend(v if isinstance(v, list) else [v])
        check(sorted(values) == sorted(IDENTITY_LINES),
              "platform identity lines %r are not the five lines the identity check printed" % (values,))


def s886():
    for blob, label in (("different", "M holds a different local-macos-evidence.sh"),
                        ("absent", "M has no local-macos-evidence.sh")):
        fx = Fixture("s886-" + blob, blob=blob)
        rc, out, err = fx.run()
        expect_refused(fx, rc, out, err, label)


def s887():
    fx = Fixture("s887", lines=2000)
    rc, out, err = fx.run()
    rec = expect_ok(fx, rc, out, err, "large log")
    if not rec:
        return
    record_comment = fx.records()[0][0]
    chunks = fx.chunks()
    rurls, lurls = stdout_urls(out)
    check(rurls == [record_comment["html_url"]], "stdout record_comment_url= lines %r, expected [%r]"
          % (rurls, record_comment["html_url"]))
    if not check(len(chunks) >= 2, "a log of more than 120 KB was not split over several comments"):
        return
    check(lurls == [chunks[-1]["html_url"]], "stdout log_url= lines %r, expected the last chunk's URL" % (lurls,))
    check(rec.get("log_url") == chunks[-1]["html_url"], "record log_url is not the last chunk's URL")
    check(rec.get("log_chunk_count") == len(chunks), "log_chunk_count %r, posted chunks %d"
          % (rec.get("log_chunk_count"), len(chunks)))
    check(all(c["id"] < record_comment["id"] for c in chunks), "the record was posted before every log chunk existed")
    for c in fx.state()["comments"]:
        check(len(c["body"]) <= 65536, "comment %d has %d characters, over GitHub's limit" % (c["id"], len(c["body"])))
    for prev, cur in zip(chunks, chunks[1:]):
        check(prev["html_url"] in cur["body"] or prev["url"] in cur["body"],
              "chunk %d does not link the previous chunk %d" % (cur["id"], prev["id"]))
    check(rec.get("log_sha256", "") in record_comment["body"] and rec.get("log_url", "") in record_comment["body"],
          "the record comment does not show the log digest and link")
    log = decode_chain(chunks)
    if not check(log is not None, "the log chunks carry no decodable base64 block"):
        return
    check(hashlib.sha256(log).hexdigest() == rec.get("log_sha256"),
          "SHA-256 of the recovered log differs from log_sha256 (lost or truncated bytes)")
    text = log.decode("utf-8", "replace")
    found = re.findall(r"lme857-suite-line-([0-9]{5}) abcdefghijklmnopqrstuvwxyz0123456789\n", text)
    check(found == ["%05d" % i for i in range(1, 2001)],
          "the recovered log does not hold all 2000 suite lines once, in order (%d found)" % len(found))
    first_suite = text.find("lme857-suite-line-00001")
    check(all(0 <= text.find(l) < first_suite for l in IDENTITY_LINES),
          "the identity output is not in the log before the suite output")


def s888():
    faults = [("a chunk lost on read-back", {"lost_post": 2}),
              ("a chunk replaced by another on read-back", {"swap_post": 2}),
              ("comments authored by another account", {"author": "someone-else"}),
              ("the final record comment cannot be posted", {"fail_record_post": True})]
    for i, (label, gh) in enumerate(faults):
        fx = Fixture("s888-%d" % i, lines=2000, gh=gh)
        rc, out, err = fx.run()
        expect_refused(fx, rc, out, err, label)
        _, lurls = stdout_urls(out)
        check(not lurls, "%s: stdout printed log_url= for an unpublished record" % label)


LIMIT_PHRASES = ["auditability", "accidental edit", "stale reuse", "honest run", "another mac",
                 "macos version", "dishonest maintainer"]


def s889():
    fx = Fixture("s889")
    rc, out, err = fx.run(["--help"])
    check(rc == 0, "--help exited %s" % rc)
    text = norm(out + err)
    for p in LIMIT_PHRASES:
        check(p in text, "--help does not state the evidence limit (missing %r)" % p)
    check(not fx.state()["comments"] and not fx.order(), "--help posted a comment or ran the suite")
    rc, out, err = fx.run()
    recs = fx.records()
    if check(rc == 0 and len(recs) == 1, "the run did not post one record (exit %s); stderr: %s" % (rc, tail(err))):
        body = norm(recs[0][0]["body"])
        for p in LIMIT_PHRASES:
            check(p in body, "the record comment does not state the evidence limit (missing %r)" % p)


def section(text, heading_re):
    m = re.search(heading_re, text, re.M)
    if not m:
        return None
    nxt = re.search(r"^#{2,3} ", text[m.end():], re.M)
    return text[m.start(): m.end() + (nxt.start() if nxt else len(text) - m.end())]


def s890():
    with open(os.path.join(ROOT, "PRD.md"), encoding="utf-8") as f:
        prd = f.read()
    with open(os.path.join(ROOT, "TEST-SCENARIOS.md"), encoding="utf-8") as f:
        scen = f.read()
    for fid in ("F80", "F43"):
        sec = section(prd, r"^### %s — " % fid)
        if check(sec, "PRD.md has no ### %s heading" % fid):
            check("**Covered by:**" not in sec, "PRD.md %s still carries a Covered by marker" % fid)
    f43 = 0
    for n in range(875, 891):
        sec = section(scen, r"^### S%d — " % n)
        if not check(sec, "TEST-SCENARIOS.md has no ### S%d heading" % n):
            continue
        head = sec.split("\n", 1)[0]
        covers = re.search(r"^\*\*Covers:\*\* (.*)$", sec, re.M)
        tokens = [t.strip() for t in covers.group(1).split(",")] if covers else []
        check("F80" in tokens, "S%d does not cover F80" % n)
        f43 += "F43" in tokens
        if n != 890:
            check(re.search(r"#857 AC(10|11|[1-9])\b", head) and "#855 AC" in head and "A83" in head,
                  "S%d heading does not trace #857, #855 AC7-AC9 and A83" % n)
    check(f43 > 0, "no S875-S890 scenario covers F43")
    r = subprocess.run([os.path.join(ROOT, "check-traceability.sh"), ROOT], stdout=subprocess.PIPE,
                       stderr=subprocess.STDOUT)
    check(r.returncode == 0, "strict check-traceability.sh exited %d: %s"
          % (r.returncode, tail(r.stdout.decode("utf-8", "replace"))))
    check(os.path.isfile(MODULE) and os.access(MODULE, os.X_OK),
          "F80's Interface local-macos-evidence.sh is not an executable file at the repository root")


# --- #884: `run` accepts only the maintainer's own pull requests (A84 addendum) ---------

SHARED = "PR %d: no local macOS run for this pull request; the hosted macOS job is obligatory."
OTHER = "someone-else"
FORK = "someone/fixture-repo"
PERSONAL = "fixture-maintainer@example.invalid"
NOREPLY = "fixture-maintainer@users.noreply.github.com"


def gh_set(fx, **kw):
    """Change the fake gh state of a fixture after it was built."""
    st = fx.state()
    st.update(kw)
    with open(fx.state_path, "w") as f:
        json.dump(st, f)


def gh_calls(fx):
    if not os.path.exists(fx.calls):
        return []
    with open(fx.calls) as f:
        return [json.loads(line) for line in f if line.strip()]


def compare_arg(argv):
    for a in argv:
        if "/compare/" in a:
            return a
    return None


def is_lookup(argv):
    return argv[:1] == ["api"] and any(re.search(r"(^|/)repos/[^/]+/[^/]+/pulls/%d$" % PR, a.split("?")[0])
                                       for a in argv[1:])


def is_write(argv):
    return argv[:2] == ["pr", "comment"] or "POST" in argv or any(a.lower() == "post" for a in argv)


def grow(fx, n, merge_base=False):
    """Give PR 7 a head of H plus n further commits (and, with merge_base, a merge of B into the branch);
    GitHub's merge ref follows (parents B then the new head). Returns the new head."""
    work = os.path.join(fx.dir, "work")
    g = lambda *a: sh(["git", "-C", work] + list(a), env=fx.gitenv)
    tree = g("rev-parse", fx.H + "^{tree}")
    head = fx.H
    for i in range(n):
        head = g("commit-tree", tree, "-p", head, "-m", "lme884 extra %d" % i)
    if merge_base:
        head = g("commit-tree", fx.tree, "-p", head, "-p", fx.B, "-m", "Merge main into feature")
    merge = g("commit-tree", fx.tree, "-p", fx.B, "-p", head, "-m", "Merge head into B")
    g("push", "-q", "-f", fx.bare, "%s:refs/pull/%d/head" % (head, PR), "%s:refs/heads/feature" % head,
      "%s:refs/pull/%d/merge" % (merge, PR))
    return head


def synth(i):
    return hashlib.sha1(("lme884-%d" % i).encode()).hexdigest()


def centry(sha, author=LOGIN, committer=LOGIN, commit_author=True):
    who = lambda w: {"login": w, "type": "User"} if isinstance(w, str) else w
    commit = {"author": {"name": "Fixture Maintainer", "email": NOREPLY, "date": "2026-12-04T10:00:00Z"},
              "committer": {"name": "Fixture Maintainer", "email": NOREPLY, "date": "2026-12-04T10:00:00Z"},
              "message": "fixture commit"}
    if not commit_author:
        commit.pop("author")
    return {"sha": sha, "commit": commit, "author": who(author), "committer": who(committer)}


def cpage(ahead, commits):
    return {"status": "ahead", "ahead_by": ahead, "behind_by": 0, "total_commits": ahead, "commits": commits}


def refusal_line(err):
    """The stderr line that leads with the shared sentence (after the usual `local-macos-evidence: ` prefix)."""
    for line in err.splitlines():
        text = line[len("local-macos-evidence: "):] if line.startswith("local-macos-evidence: ") else line
        if text.startswith(SHARED % PR):
            return text
    return None


def expect_not_runnable(fx, rc, out, err, label, names=(), compare_read=None, sentence=True):
    """A refused PR (#884 AC1-AC10): exit 2, the reason, and the shared call-log assertions."""
    check(rc == 2, "%s: exit %s, expected 2 (a refused pull request); stderr: %s" % (label, rc, tail(err)))
    line = refusal_line(err)
    if sentence:
        if check(line, "%s: no stderr line starts with the shared sentence %r; stderr: %s"
                 % (label, SHARED % PR, tail(err))):
            for name in names:
                alts = name if isinstance(name, tuple) else (name,)
                check(any(a in line for a in alts), "%s: the refusal does not name %s: %s"
                      % (label, " or ".join(repr(a) for a in alts), line))
    else:
        check(line is None, "%s: a failed commit-list lookup carries the shared sentence: %s" % (label, line))
        check(err.strip() != "", "%s: no reason on stderr" % label)
    calls = gh_calls(fx)
    if compare_read is False:
        check(not [c for c in calls if compare_arg(c)], "%s: the commit list was read (%s) although the PR "
              "lookup alone refuses" % (label, [compare_arg(c) for c in calls if compare_arg(c)]))
    check(not [c for c in calls if c[:2] == ["repo", "clone"]], "%s: `gh repo clone` ran for a refused PR" % label)
    check(not [c for c in calls if is_write(c)], "%s: a PR comment was posted for a refused PR: %s"
          % (label, [c for c in calls if is_write(c)][:2]))
    check(not fx.order(), "%s: the identity check or the suite ran (%s)" % (label, " ".join(fx.order())))
    check(not fx.records(), "%s: a v1 record comment was posted" % label)
    check(not stdout_urls(out)[0], "%s: stdout printed record_comment_url=" % label)


def expect_commit_list_read(fx, label, base, head, pages=1):
    """The commit list B...H of the lookup's SHAs, explicit pages of 100, after the lookup and before the clone."""
    calls = gh_calls(fx)
    idx = [i for i, c in enumerate(calls) if compare_arg(c)]
    got = []
    for i in idx:
        raw = compare_arg(calls[i])
        for prefix in ("https://api.github.com/", "/"):
            if raw.startswith(prefix):
                raw = raw[len(prefix):]
        path, _, qs = raw.partition("?")
        query = dict((k, v) for k, v in [kv.partition("=")[::2] for kv in qs.split("&") if kv])
        got.append((path, query.get("per_page"), query.get("page"), "--paginate" in calls[i]))
    want = [("repos/%s/compare/%s...%s" % (REPO, base, head), "100", str(k), False) for k in range(1, pages + 1)]
    check(got == want, "%s: commit-list reads %s, expected %s (gh api \"repos/<r>/compare/<B>...<H>?per_page=100"
          "&page=<k>\", once per page, never --paginate)" % (label, got, want))
    lookups = [i for i, c in enumerate(calls) if is_lookup(c)]
    clones = [i for i, c in enumerate(calls) if c[:2] == ["repo", "clone"]]
    if idx and lookups and clones:
        check(lookups[0] < idx[0] and idx[-1] < clones[0],
              "%s: the commit list is not read after the first PR lookup and before `repo clone` (lookup %s, "
              "compare %s, clone %s)" % (label, lookups[0], idx, clones[0]))


def expect_runs(fx, rc, out, err, label, base, head, pages=1):
    expect_ok(fx, rc, out, err, label)
    expect_commit_list_read(fx, label, base, head, pages)


def s936():
    """#884 AC1, AC2, AC8: the PR lookup alone refuses another repository's head, another author and
    missing or malformed origin fields, before any commit-list read."""
    arms = [
        ("AC1 head in another repository", [["head.repo.full_name", FORK]], [FORK, REPO]),
        ("AC2 PR by another author", [["user.login", OTHER]], [OTHER, LOGIN]),
        ("AC8 head.repo null (a deleted fork)", [["head.repo", None]], [("head.repo", "head repository")]),
        ("AC8 head.repo.full_name missing", [["head.repo.full_name", "__absent__"]], ["head.repo.full_name"]),
        ("AC8 base.repo.full_name missing", [["base.repo.full_name", "__absent__"]], ["base.repo.full_name"]),
        ("AC8 user missing", [["user", "__absent__"]], ["user"]),
        ("AC8 user.login not a string", [["user.login", 7]], ["user.login"]),
    ]
    for i, (label, edits, names) in enumerate(arms):
        fx = Fixture("s936-%d" % i, gh={"pr_edit": edits})
        rc, out, err = fx.run()
        expect_not_runnable(fx, rc, out, err, label, names=names, compare_read=False)


def s937():
    """#884 AC3, AC4, AC6, AC7: every commit of B...H by the login as author and committer, by account."""
    def fixture(name, accounts):
        fx = Fixture(name)
        e1 = grow(fx, 1)
        gh_set(fx, compare={"accounts": accounts(fx.H, e1)})
        return fx, e1

    refusals = [
        ("AC3 a commit authored by another account", lambda h, e: {h: {"author": OTHER}}, lambda h, e: [h[:7], "author", OTHER]),
        ("AC4 a commit committed by another account", lambda h, e: {e: {"committer": OTHER}},
         lambda h, e: [e[:7], "committer", OTHER]),
        ("AC6 committer web-flow, author another account", lambda h, e: {e: {"author": OTHER, "committer": "web-flow"}},
         lambda h, e: [e[:7], OTHER]),
        ("AC7 the maintainer's email text, another mapped account",
         lambda h, e: {e: {"author": OTHER, "author_email": PERSONAL, "committer_email": PERSONAL}},
         lambda h, e: [e[:7], OTHER]),
    ]
    for i, (label, accounts, names) in enumerate(refusals):
        fx, e1 = fixture("s937-r%d" % i, accounts)
        rc, out, err = fx.run()
        expect_not_runnable(fx, rc, out, err, label, names=names(fx.H, e1))
    runs = [
        ("AC6 committer web-flow, author the login", lambda h, e: {h: {"committer": "web-flow"},
                                                                   e: {"committer": "web-flow"}}),
        ("AC7 email text differs in form, accounts are the login",
         lambda h, e: {h: {"author_email": PERSONAL, "committer_email": NOREPLY},
                       e: {"author_email": NOREPLY, "committer_email": PERSONAL}}),
    ]
    for i, (label, accounts) in enumerate(runs):
        fx, e1 = fixture("s937-ok%d" % i, accounts)
        rc, out, err = fx.run()
        expect_runs(fx, rc, out, err, label, fx.B, e1)
    # AC7: no script, spec or fixture text holds an email address other than the fixture-only forms (the
    # git@github.com of an ssh remote or a url.git@github.com: config key is no address)
    texts = [MODULE] + [os.path.join(ROOT, "test", "fixtures", f) for f in
                        ("lme-857.py", "lme-857-gh.py", "lme-858.py", "lme-858-gh.py", "lme-884-compare.py")]
    with open(os.path.join(ROOT, "TEST-SCENARIOS.md"), encoding="utf-8") as f:
        scen = f.read()
    m = re.search(r"(?ms)^## #884 .*?(?=^## |\Z)", scen)
    check(m, "TEST-SCENARIOS.md has no ## #884 section")
    bodies = [(t, open(t, encoding="utf-8").read()) for t in texts if os.path.exists(t)]
    bodies.append(("TEST-SCENARIOS.md #884 section", m.group(0) if m else ""))
    for name, body in bodies:
        for addr in re.findall(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+", body):
            check(addr.endswith("git@github.com") or addr.endswith("@example.invalid")
                  or addr.endswith("@users.noreply.github.com"),
                  "AC7: %s holds the email address %r; fixture text uses only @example.invalid or the "
                  "users.noreply.github.com form" % (os.path.basename(name), addr))


def s938():
    """#884 AC5: the scope is B...H of the lookup: the base's commits are not the PR's code, a merge of the
    base into the branch is."""
    for i, (label, merge_author) in enumerate((("the merge commit by the login", None),
                                               ("the merge commit authored by another account", OTHER))):
        fx = Fixture("s938-%d" % i)
        head = grow(fx, 0, merge_base=True)
        accounts = {fx.B: {"author": OTHER, "committer": OTHER}}
        if merge_author:
            accounts[head] = {"author": merge_author}
        gh_set(fx, compare={"accounts": accounts})
        rc, out, err = fx.run()
        if merge_author:
            expect_not_runnable(fx, rc, out, err, "AC5 " + label, names=[head[:7], OTHER])
        else:
            expect_runs(fx, rc, out, err, "AC5 " + label + " (the base's commit B by another account)",
                        fx.B, head)


def s939():
    """#884 AC9: the commit list fails closed; a failed read is a failed lookup."""
    synth100 = [centry(synth(i)) for i in range(100)]
    data = [
        ("the last commit is not H", lambda fx: {"1": cpage(1, [centry(fx.X)])}, []),
        ("ahead_by is not the number of commits", lambda fx: {"1": cpage(2, [centry(fx.H)])}, []),
        ("page 2 is missing (truncated list)", lambda fx: {"1": cpage(101, synth100), "2": cpage(101, [])}, []),
        ("the pages disagree on ahead_by", lambda fx: {"1": cpage(101, synth100), "2": cpage(102, [centry(fx.H)])}, []),
        ("a non-final page holds fewer than 100 commits",
         lambda fx: {"1": cpage(101, synth100[:99]), "2": cpage(101, [centry(synth(99)), centry(fx.H)])}, []),
        ("a SHA repeats", lambda fx: {"1": cpage(3, [centry(fx.X), centry(fx.X), centry(fx.H)])},
         [lambda fx: fx.X[:7]]),
        ("commits is missing", lambda fx: {"1": {"status": "ahead", "ahead_by": 1, "total_commits": 1}}, []),
        ("commits is not a list", lambda fx: {"1": {"ahead_by": 1, "total_commits": 1, "commits": {"0": centry(fx.H)}}},
         []),
        ("a commit has author null", lambda fx: {"1": cpage(1, [centry(fx.H, author=None)])}, [lambda fx: fx.H[:7]]),
        ("a commit has committer null", lambda fx: {"1": cpage(1, [centry(fx.H, committer=None)])},
         [lambda fx: fx.H[:7]]),
        ("a commit has no commit.author", lambda fx: {"1": cpage(1, [centry(fx.H, commit_author=False)])},
         [lambda fx: fx.H[:7]]),
        ("a login is not a string", lambda fx: {"1": cpage(1, [centry(fx.H, author={"login": 7})])},
         [lambda fx: fx.H[:7]]),
    ]
    for i, (label, pages, names) in enumerate(data):
        fx = Fixture("s939-d%d" % i)
        gh_set(fx, compare={"pages": pages(fx)})
        rc, out, err = fx.run()
        expect_not_runnable(fx, rc, out, err, "AC9 " + label, names=[n(fx) for n in names])
    failed = [
        ("the commit-list call fails", {"exit": 1, "stderr": "HTTP 502: Bad Gateway (https://api.github.com/)"}, None),
        ("the commit-list output is not JSON", {"exit": 0, "stdout": "<html><body>Unicorn!</body></html>\n"}, None),
        ("the read deadline expires", {"sleep": 40, "exit": 0, "stdout": "{}\n"},
         {"LOCAL_MACOS_EVIDENCE_TEST_VERIFY_DEADLINE_SECONDS": "3"}),
    ]
    for i, (label, fault, extra) in enumerate(failed):
        fx = Fixture("s939-f%d" % i, gh={"compare_fault": fault})
        t0 = time.time()
        rc, out, err = fx.run(extra=extra)
        expect_not_runnable(fx, rc, out, err, "AC9 " + label, sentence=False)
        check([c for c in gh_calls(fx) if compare_arg(c)],
              "AC9 %s: the commit list was never requested" % label)
        if extra:
            check(time.time() - t0 < 30, "AC9 %s: the 3 s read deadline took %.0f s" % (label, time.time() - t0))
    # the bound: 250 commits run (three explicit pages); 251 refuse from page 1 with no further read
    fx = Fixture("s939-250")
    head = grow(fx, 249)
    rc, out, err = fx.run()
    expect_runs(fx, rc, out, err, "AC9 250 commits", fx.B, head, pages=3)
    fx = Fixture("s939-251")
    head = grow(fx, 250)
    rc, out, err = fx.run()
    expect_not_runnable(fx, rc, out, err, "AC9 251 commits", names=["251"])
    reads = [compare_arg(c) for c in gh_calls(fx) if compare_arg(c)]
    check(len(reads) == 1 and "page=1" in reads[0],
          "AC9 251 commits: commit-list reads %s, expected page 1 alone (ahead_by above 250 ends the read)" % reads)


def s940():
    """#884 AC10: lock, PR lookup, conditions 1 and 2, the closed check, condition 3, then `repo clone`."""
    for i, (label, gh) in enumerate((
            ("a closed PR from another repository", {"pr_state": "closed", "pr_edit": [["head.repo.full_name", FORK]]}),
            ("a closed PR by another author", {"pr_state": "closed", "pr_edit": [["user.login", OTHER]]}),
            ("a PR from another repository whose clone would fail",
             {"clone_fail": True, "pr_edit": [["head.repo.full_name", FORK]]}))):
        fx = Fixture("s940-r%d" % i, gh=gh)
        rc, out, err = fx.run()
        expect_not_runnable(fx, rc, out, err, "AC10 " + label, compare_read=False)
        check("closed" not in (refusal_line(err) or ""), "AC10 %s: the refusal reports the closed state" % label)
    fx = Fixture("s940-closed", gh={"pr_state": "closed"})
    rc, out, err = fx.run()
    check(rc == 1 and "closed" in err, "AC10 a closed own PR: exit %s, expected 1 \"is closed\" as today; stderr: %s"
          % (rc, tail(err)))
    check(not [c for c in gh_calls(fx) if compare_arg(c)], "AC10 a closed own PR: the commit list was read")
    check(not [c for c in gh_calls(fx) if c[:2] == ["repo", "clone"]] and not fx.order(),
          "AC10 a closed own PR: a clone or the suite ran")
    fx = Fixture("s940-lock", gh={"pr_edit": [["head.repo.full_name", FORK]]})
    os.makedirs(fx.lock)
    write(os.path.join(fx.lock, "owner"), "pid 99999 from another run\n")
    rc, out, err = fx.run(timeout=60)
    calls = gh_calls(fx)
    check(rc == 75, "AC10 a held lock: exit %s, expected 75 as today" % rc)
    check(not [c for c in calls if is_lookup(c) or compare_arg(c)],
          "AC10 a held lock: the PR lookup or the commit list was read before the lock (%s)" % calls[:4])
    fx = Fixture("s940-run")
    head = grow(fx, 149)
    rc, out, err = fx.run()
    expect_runs(fx, rc, out, err, "AC10 an own PR of 150 commits", fx.B, head, pages=2)


# --- #1200: signals, the deadline after the suite, cleanup and texts (A193 D5-D8) -----

MAYBE = "a record may be on pr %d" % PR


def default_signals():
    """The run gets the default dispositions, whatever the test runner's own shell ignores."""
    for s in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(s, signal.SIG_DFL)


def run_tmp(fx):
    """A TMPDIR of this run alone, so that its work directory and processes can be found."""
    path = os.path.join(fx.dir, "tmp")
    os.makedirs(path, exist_ok=True)
    return os.path.realpath(path)


def start_run(fx, extra):
    return subprocess.Popen([MODULE, "run", str(PR)], cwd=fx.decoy, env=fx.env(extra), stdin=subprocess.DEVNULL,
                            stdout=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=True,
                            preexec_fn=default_signals)


def stall_of(name, point, **kw):
    """The fake gh's `stall` setting for Fixture(name) (see lme-857-gh.py)."""
    out = os.path.join(SANDBOX, name, "out")
    cfg = {"point": point, "marker": os.path.join(out, "stall.marker"),
           "release": os.path.join(out, "stall.release"), "max": 25}
    cfg.update(kw)
    return cfg


def unblock(tmp):
    """Give every reader that still waits on a fixture pipe its end of file."""
    for name in os.listdir(tmp):
        try:
            os.close(os.open(os.path.join(tmp, name, "clone", ".gitattributes"), os.O_WRONLY | os.O_NONBLOCK))
        except OSError:
            pass


def collect(p, tmp, timeout, label):
    """(ended by itself, exit code, stdout, stderr); a run that outlives `timeout` is killed with its group."""
    hung = False
    try:
        out, err = p.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        hung = True
        os.killpg(p.pid, signal.SIGKILL)
        unblock(tmp)
        try:
            out, err = p.communicate(timeout=15)
        except subprocess.TimeoutExpired:
            out, err = b"", b""
        fail("%s: the run did not end by itself within %d s" % (label, timeout))
    return not hung, p.returncode, out.decode("utf-8", "replace"), err.decode("utf-8", "replace")


def signal_at(fx, p, marker, sig, label):
    """Once `marker` exists, send `sig` to the run's own process (not its group). Then let a held request
    go, so that a publisher which was left running would finish and show."""
    if check(wait_for(marker, 60), "%s: the run never reached the point of the signal" % label):
        os.kill(p.pid, sig)
        end = time.time() + 8
        while p.poll() is None and time.time() < end:
            time.sleep(0.1)
    write(os.path.join(fx.out, "stall.release"), "")


def processes_of(tmp):
    out = subprocess.run(["ps", "-Aww", "-o", "pid=,command="], stdout=subprocess.PIPE).stdout.decode(
        "utf-8", "replace")
    return [line.strip() for line in out.splitlines() if tmp in line]


def ended_clean(fx, tmp, label):
    """No lock, and no process of the run or of a held request is left."""
    check(not os.path.exists(fx.lock), "%s: the run left its lock behind" % label)
    pid = None
    marker = os.path.join(fx.out, "stall.marker")
    if os.path.exists(marker):
        with open(marker) as f:
            pid = int(f.read().strip() or 0) or None
    end = time.time() + 5
    while time.time() < end and (processes_of(tmp) or (pid and alive(pid))):
        time.sleep(0.2)
    left = processes_of(tmp)
    check(not left, "%s: processes of the run still run: %s" % (label, left[:2]))
    check(not (pid and alive(pid)), "%s: the held request (process %s) still runs" % (label, pid))


def no_record(fx, out, label):
    check(not fx.records(), "%s: a record comment was posted" % label)
    check(not stdout_urls(out)[0], "%s: stdout printed record_comment_url=" % label)


def maybe_record(err, label, verify_hint=True):
    text = norm(err)
    check(MAYBE in text, "%s: stderr does not say %r: %s" % (label, MAYBE, tail(err)))
    check("invalid" not in text, "%s: stderr calls the run invalid although the record may be on the PR: %s"
          % (label, tail(err)))
    if verify_hint:
        check("verify %d" % PR in text, "%s: stderr does not say to check with `verify %d`: %s"
              % (label, PR, tail(err)))


def posted_report(fx, rc, out, err, label):
    """A193 D6 `posted`: exit 0, both lines once, and the record on the PR."""
    check(rc == 0, "%s: exit %s, expected 0 (the record is on the PR); stderr: %s" % (label, rc, tail(err)))
    recs, chunks = fx.records(), fx.chunks()
    if not check(len(recs) == 1 and chunks, "%s: %d records and %d log comments on the PR"
                 % (label, len(recs), len(chunks))):
        return
    rurls, lurls = stdout_urls(out)
    check(rurls == [recs[0][0]["html_url"]], "%s: record_comment_url= lines %r" % (label, rurls))
    check(lurls == [chunks[-1]["html_url"]], "%s: log_url= lines %r" % (label, lurls))
    check("invalid" not in norm(err), "%s: stderr calls the run invalid with its record on the PR: %s"
          % (label, tail(err)))
    check("suite output kept" not in err, "%s: the suite output was kept as for an unpublished run" % label)


def s1479():
    """#1200 AC4: a signal to the run before the record is sent posts no record."""
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        name, label = "s1479-%d" % sig, "signal %d during publication, before the record is sent" % sig
        fx = Fixture(name, gh={"stall": stall_of(name, "chunk_get", max=40)})
        tmp = run_tmp(fx)
        p = start_run(fx, {"TMPDIR": tmp})
        signal_at(fx, p, os.path.join(fx.out, "stall.marker"), sig, label)
        _, rc, out, err = collect(p, tmp, 60, label)
        check(rc == 130, "%s: exit %s, expected 130; stderr: %s" % (label, rc, tail(err)))
        check(fx.chunks(), "%s: setup: no log chunk had been posted" % label)
        no_record(fx, out, label)
        check("invalid" in norm(err), "%s: stderr does not say that the run is invalid: %s" % (label, tail(err)))
        ended_clean(fx, tmp, label)


def hold_git_ls_remote(fx, seconds):
    """A `git` first on the caller PATH that holds the merge-ref lookup once."""
    marker = os.path.join(fx.out, "stall.marker")
    write(os.path.join(fx.fakebin, "git"),
          "#!/bin/sh\ncase \" $* \" in\n  *' ls-remote '*)\n    if [ ! -e %s ]; then echo $$ > %s; /bin/sleep %d; fi ;;\n"
          "esac\nexec %s \"$@\"\n" % (q(marker), q(marker), seconds, q(shutil.which("git"))), 0o755)


def s1480():
    """#1200 AC5: the wall deadline covers the tree checks, the live lookups and publication."""
    arms = [("fifo", "the tree checks on a named pipe .gitattributes"), ("pr", "the live PR lookup"),
            ("merge", "the merge-ref lookup"), ("publish", "publication before the record is sent")]
    for arm, label in arms:
        # a deadline that passes before the held step proves nothing: such a run is repeated with a longer one
        for deadline in (10, 45):
            name = "s1480-%s-%d" % (arm, deadline)
            kw = {}
            if arm == "fifo":
                kw["suite"] = "fifo"
            elif arm == "pr":
                kw["gh"] = {"stall": stall_of(name, "pr", max=deadline + 15,
                                              after=os.path.join(SANDBOX, name, "out", "suite.started"))}
            elif arm == "publish":
                kw["gh"] = {"stall": stall_of(name, "chunk_get", max=deadline + 15)}
            fx = Fixture(name, **kw)
            if arm == "merge":
                hold_git_ls_remote(fx, deadline + 15)
            tmp = run_tmp(fx)
            t0 = time.time()
            p = start_run(fx, {"TMPDIR": tmp, "LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS": str(deadline)})
            by_itself, rc, out, err = collect(p, tmp, deadline + 20, label)
            elapsed = time.time() - t0
            reached = os.path.exists(os.path.join(fx.out, "fifo.made" if arm == "fifo" else "stall.marker"))
            if reached or rc != 124:
                break
        check(reached, "%s: the run never reached the held step (exit %s); stderr: %s" % (label, rc, tail(err)))
        check(rc == 124, "%s: exit %s, expected 124; stderr: %s" % (label, rc, tail(err)))
        check(by_itself and elapsed < deadline + 13,
              "%s: the run ended %.0f s after its start, deadline %d s" % (label, elapsed, deadline))
        no_record(fx, out, label)
        check("deadline expired" in norm(err), "%s: stderr does not name the expired deadline: %s"
              % (label, tail(err)))
        if by_itself:
            ended_clean(fx, tmp, label)


def s1481():
    """#1200 AC6: once the record is sent and no URL came back, the report never says invalid."""
    for name, point, sig, stored, label in (
            ("s1481-term", "record_post_after", signal.SIGTERM, 1, "SIGTERM after the record was stored"),
            ("s1481-hup", "record_post_before", signal.SIGHUP, 0, "SIGHUP before the sent record was stored")):
        fx = Fixture(name, gh={"stall": stall_of(name, point, max=40)})
        tmp = run_tmp(fx)
        p = start_run(fx, {"TMPDIR": tmp})
        signal_at(fx, p, os.path.join(fx.out, "stall.marker"), sig, label)
        _, rc, out, err = collect(p, tmp, 60, label)
        check(rc == 130, "%s: exit %s, expected 130; stderr: %s" % (label, rc, tail(err)))
        check(len(fx.records()) == stored, "%s: %d record comments on the PR, expected %d"
              % (label, len(fx.records()), stored))
        maybe_record(err, label)
        ended_clean(fx, tmp, label)
    label = "the deadline after the record was stored"
    for deadline in (10, 45):
        name = "s1481-deadline-%d" % deadline
        fx = Fixture(name, gh={"stall": stall_of(name, "record_post_after", max=deadline + 15)})
        tmp = run_tmp(fx)
        p = start_run(fx, {"TMPDIR": tmp, "LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS": str(deadline)})
        _, rc, out, err = collect(p, tmp, deadline + 25, label)
        reached = os.path.exists(os.path.join(fx.out, "stall.marker"))
        if reached or rc != 124:
            break
    check(reached, "%s: setup: the record was never sent (exit %s); stderr: %s" % (label, rc, tail(err)))
    check(rc == 124, "%s: exit %s, expected 124; stderr: %s" % (label, rc, tail(err)))
    check(len(fx.records()) == 1, "%s: setup: the record is not on the PR" % label)
    maybe_record(err, label)
    ended_clean(fx, tmp, label)
    # without a signal: a POST or read-back that fails once the record was sent
    for i, (label, gh, stored) in enumerate((
            ("the record is stored and the POST fails", {"fail_record_after_store": True}, 1),
            ("the record POST fails", {"fail_record_post": True}, 0),
            ("the record cannot be read back", {"lost_post": 2}, 1))):
        fx = Fixture("s1481-fail%d" % i, gh=gh)
        tmp = run_tmp(fx)
        _, rc, out, err = collect(start_run(fx, {"TMPDIR": tmp}), tmp, 120, label)
        check(rc == 1, "%s: exit %s, expected 1; stderr: %s" % (label, rc, tail(err)))
        check(len(fx.records()) == stored, "%s: setup: %d record comments, expected %d"
              % (label, len(fx.records()), stored))
        maybe_record(err, label, verify_hint=False)
        if "lost_post" in gh and fx.records():
            url = fx.records()[0][0]["html_url"]
            check(url in err, "%s: stderr does not give the posted record's URL %s: %s" % (label, url, tail(err)))
        ended_clean(fx, tmp, label)


def s1482():
    """#1200 AC6: once the POST returned the record's URL, a signal or the deadline ends in exit 0."""
    label = "SIGTERM during the record's read-back"
    fx = Fixture("s1482-term", gh={"stall": stall_of("s1482-term", "record_get", max=40)})
    tmp = run_tmp(fx)
    p = start_run(fx, {"TMPDIR": tmp})
    signal_at(fx, p, os.path.join(fx.out, "stall.marker"), signal.SIGTERM, label)
    _, rc, out, err = collect(p, tmp, 60, label)
    posted_report(fx, rc, out, err, label)
    check("record" in norm(err) and "interrupt" in norm(err) and "posted" in norm(err),
          "%s: stderr does not say that the record was posted before the interruption: %s" % (label, tail(err)))
    ended_clean(fx, tmp, label)
    label = "the deadline during the record's read-back"
    for deadline in (10, 45):
        name = "s1482-deadline-%d" % deadline
        fx = Fixture(name, gh={"stall": stall_of(name, "record_get", max=deadline + 15)})
        tmp = run_tmp(fx)
        t0 = time.time()
        p = start_run(fx, {"TMPDIR": tmp, "LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS": str(deadline)})
        _, rc, out, err = collect(p, tmp, deadline + 25, label)
        elapsed = time.time() - t0
        reached = os.path.exists(os.path.join(fx.out, "stall.marker"))
        if reached or rc != 124:
            break
    check(reached, "%s: setup: the read-back was never reached (exit %s); stderr: %s" % (label, rc, tail(err)))
    posted_report(fx, rc, out, err, label)
    check(elapsed < deadline + 13, "%s: the run waited for the read-back, %.0f s with a %d s deadline"
          % (label, elapsed, deadline))
    check("record" in norm(err) and "deadline" in norm(err) and "posted" in norm(err),
          "%s: stderr does not say that the record was posted before the deadline: %s" % (label, tail(err)))
    ended_clean(fx, tmp, label)
    # a signal that arrives while the run cleans up after it has published
    label = "SIGTERM during the cleanup of a published run"
    fx = Fixture("s1482-cleanup")
    tmp = run_tmp(fx)
    marker = os.path.join(fx.out, "cleanup.marker")
    write(os.path.join(fx.fakebin, "rm"),
          "#!/bin/sh\nfor a in \"$@\"; do\n  case \"$a\" in\n"
          "    */local-macos-evidence.??????) : > %s; /bin/sleep 3 ;;\n  esac\ndone\nexec /bin/rm \"$@\"\n"
          % q(marker), 0o755)
    p = start_run(fx, {"TMPDIR": tmp})
    signal_at(fx, p, marker, signal.SIGTERM, label)
    _, rc, out, err = collect(p, tmp, 60, label)
    posted_report(fx, rc, out, err, label)
    check(not os.listdir(tmp), "%s: the work directory stayed: %s" % (label, os.listdir(tmp)))
    ended_clean(fx, tmp, label)


def s1483():
    """#1200 AC7: a mode-000 directory does not keep the work directory; a link's target is untouched."""
    for suite, sig, want in (("locked_exit1", None, 1), ("locked_sleep", signal.SIGTERM, 130)):
        label = "a failing run" if sig is None else "an interrupted run"
        fx = Fixture("s1483-" + suite, suite=suite)
        target = os.path.join(fx.dir, "target")
        write(os.path.join(target, "file"), "outside\n", 0o400)
        os.chmod(target, 0o500)
        tmp = run_tmp(fx)
        try:
            p = start_run(fx, {"TMPDIR": tmp})
            if sig is not None and check(wait_for(os.path.join(fx.out, "sleeper.pid"), 60),
                                         "%s: the suite never started" % label):
                os.kill(p.pid, sig)
            _, rc, out, err = collect(p, tmp, 60, label)
            check(rc == want, "%s: exit %s, expected %d; stderr: %s" % (label, rc, want, tail(err)))
            check(os.path.exists(os.path.join(fx.out, "locked.made")),
                  "%s: setup: the suite made no mode-000 directory" % label)
            left = os.listdir(tmp)
            check(not left, "%s: the run left %s under TMPDIR" % (label, left))
            modes = (os.stat(target).st_mode & 0o7777, os.stat(os.path.join(target, "file")).st_mode & 0o7777)
            check(modes == (0o500, 0o400), "%s: the link's target changed mode to %s, expected 500 and 400"
                  % (label, [oct(m) for m in modes]))
            with open(os.path.join(target, "file")) as f:
                check(f.read() == "outside\n", "%s: the link's target changed content" % label)
            ended_clean(fx, tmp, label)
        finally:
            # let the sandbox be removed
            for root, dirs, _ in os.walk(tmp):
                for d in dirs:
                    if not os.path.islink(os.path.join(root, d)):
                        os.chmod(os.path.join(root, d), 0o700)
            os.chmod(target, 0o700)


def s1484():
    """#1200 AC8: `--help` states the deadline coverage and what `verify` reads."""
    p = subprocess.run([MODULE, "--help"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    text = p.stdout.decode("utf-8", "replace")
    check(p.returncode == 0, "--help exited %s" % p.returncode)
    m = re.search(r"(?ms)^run <pr-number>$(.*?)^verify <pr-number>$(.*)", text)
    if not check(m, "--help has no `run <pr-number>` section before `verify <pr-number>`"):
        return
    run_sec, verify_sec = norm(m.group(1)), norm(m.group(2)).split("reason codes:")[0]
    check("covers clone through the suite" not in run_sec,
          "--help still says that the timeout covers clone through the suite")
    limit = [s for s in re.split(r"\. ", run_sec) if re.search(r"120[- ]minute", s)]
    check(any("publi" in s for s in limit),
          "--help does not say that the 120-minute timeout covers publication: %s" % limit)
    check("a timed-out or interrupted run leaves no record and must be redone" not in run_sec,
          "--help still says that every timed-out or interrupted run leaves no record")
    check("a record may be on" in run_sec, "--help does not say that a record may be on the PR after an "
          "interrupted or timed-out run")
    for what, pattern in (("that it reads all attempts", r"all attempts|every attempt"),
                          ("jobs.started-failed for an earlier failure", r"jobs\.started-failed"),
                          ("the carried-over copy", r"carried|copy"),
                          ("that the original's annotation counts", r"original")):
        check(re.search(pattern, verify_sec), "--help under `verify` does not state %s" % what)


def main():
    if not os.path.isfile(MODULE):
        fail("local-macos-evidence.sh is absent at the repository root; `run <pr>` cannot be exercised")
    fn = globals().get("s" + SCEN)
    if fn is None:
        fail("no such scenario")
    else:
        fn()
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()

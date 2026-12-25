#!/usr/bin/env python3
"""S1165-S1196, S1210-S1213: a release merge keeps main's ancestry (#1052; F93; A113 D13, D15, D19, D20, D21; A115 D8).

Usage: python3 -I release-ancestry-1052.py <repo root> <scenario number>
       python3 -I release-ancestry-1052.py --fake-gh <args...>   (the fake gh itself)
Needs $SANDBOX (test/lib.sh sandbox_create). Prints `FAIL:` lines to stderr and
exits 1 on any failure.

Seams (A113 D13; no new Seam):

* The hook's stdin JSON (Claude: no argument; Codex: `--merge-only`) and
  `merge-preflight.sh`, which builds that JSON. The guard runs from a copy of
  the guard layout (hooks/ and merge-preflight.sh copied, lib/ and skills/
  linked) whose `local-macos-evidence.sh` is a stub that logs each call and
  answers a fixed `verify` verdict (the layout of `mirror()` in lme-858.py).
* `gh` on PATH: this file run with --fake-gh, driven by a JSON state file. It
  logs every call (argv, GH_REPO, GH_HOST) and answers only the reads the merge
  checks make: `pr view`, `pr checks`, `api .../pulls` (the list),
  `api .../pulls/<n>` (base and head; title and body), `api .../pulls/<n>/commits`,
  `api .../compare/...` and `api .../git/ref/heads/<branch>` (a tip, or the 404
  body with exit 1). Anything else is a fixture error (exit 97), never a network call.
* Real git history. Each graph shape of #1052 AC1-AC3 is built in an upstream
  repository with real commits and `git merge --no-ff`, then cloned into a
  fixture project whose `origin` names spec-driven-guardrails (or another
  repository for AC8 row b). H, B and M are `git rev-parse` of `feature/work`,
  `release/40-epic` and `main` in the upstream; the fake gh reports them.
  `git` on the guard's PATH is a wrapper that logs each command line, then runs
  the real git.

"Unchanged" (#1052 Terms) is compared with the hook and preflight of the PR's
recorded main merge base REF (write-spec: preservation assertions run on the
merge base). Product observed main at 06b72d76; #1091 (A115) changed
hooks/git-guardrails on main after that, and WIP merged main at f6eee8ae, so
06b72d76's hook is no longer what main does. A later main merge that changes
hooks/git-guardrails or merge-preflight.sh moves REF (a QA edit).
"""
import hashlib
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

REF = "f6eee8ae96dd182af160f35e480a6081e4c6d5e5"
SDG_URL = "https://github.com/TiesL/spec-driven-guardrails.git"
OTHER_URL = "https://github.com/Example-Owner/other-repo.git"
REL = "release/40-epic"
PR = 41
ALLOW = ("bash", "sh", "env", "python3", "dirname", "basename", "mktemp", "rm", "cat", "grep", "sed",
         "awk", "sort", "tr", "head", "tail", "date", "readlink", "cut", "wc", "uname", "ls", "mkdir")
GREEN = ("verdict=hosted-green\ncode=hosted.green\nwaiter=stop\nreason=all checks green\n", 0)
BLOCKED = ("verdict=blocked\ncode=checks.red\nwaiter=stop\nreason=stub verdict for 1052\n", 5)
FETCHING = ("fetch", "pull", "clone", "push", "remote", "fetch-pack", "maintenance", "gc")


# ---------------------------------------------------------------------------------------------
# The fake gh (run as `release-ancestry-1052.py --fake-gh ...`)
# ---------------------------------------------------------------------------------------------

def fake_gh(args):
    state = json.loads(Path(os.environ["FX1052_STATE"]).read_text())
    with open(os.environ["FX1052_CALLS"], "a") as log:
        log.write(json.dumps({"argv": args, "GH_REPO": os.environ.get("GH_REPO"),
                              "GH_HOST": os.environ.get("GH_HOST")}) + "\n")
    fail = set(state.get("fail", []))
    prs = [state["pr"]] + state.get("other_prs", [])
    pr = state["pr"]
    # Optional independent PRs let a misread option operand resolve successfully.
    # Existing scenarios still use their original single-PR answers.
    if state.get("other_prs") and args[:2] in (["pr", "view"], ["pr", "checks"]):
        target = args[2] if len(args) > 2 and not args[2].startswith("-") else pr["head_ref"]
        matches = [p for p in prs if target in (str(p["number"]), p["head_ref"])]
        if len(matches) == 1:
            pr = matches[0]
    jq = args[args.index("--jq") + 1] if "--jq" in args else ""

    def answer(text, rc=0):
        sys.stdout.write(text + ("\n" if text else ""))
        sys.exit(rc)

    if args[:2] == ["pr", "view"] and args[-2:] == ["--json", "comments,headRefOid"]:
        if "pr_view" in fail:
            print("GraphQL: Could not resolve to a PullRequest", file=sys.stderr)
            sys.exit(1)
        sha = state.get("marker_sha", pr["head"])
        body = "<!-- pre-merge-review:done sha=%s -->" % sha if state.get("marker", True) else "no marker"
        answer(json.dumps({"headRefOid": pr["head"], "comments": [{"body": body}]}))
    if args[:2] == ["pr", "checks"] and args[-2:] == ["--json", "bucket,name"]:
        answer(json.dumps([{"name": "ci-1052", "bucket": "pass"}]))
    if args and args[0] == "api" and len(args) > 1:
        endpoint = args[1]
        prefix = "repos/{owner}/{repo}/"
        rest = endpoint[len(prefix):] if endpoint.startswith(prefix) else None
        if rest == "pulls" and "--paginate" in args:
            if "list" in fail:
                print("HTTP 502: Bad Gateway", file=sys.stderr)
                sys.exit(1)
            answer("\n".join("%s\t%s" % (n, ref) for n, ref in
                             state.get("list", [[p["number"], p["head_ref"]] for p in prs])))
        m = re.fullmatch(r"pulls/([0-9]+)", rest or "")
        if m:
            matches = [p for p in prs if p["number"] == int(m.group(1))]
            if not matches:
                answer('{"message":"Not Found","status":"404"}', 1)
            pr = matches[0]
            if jq.startswith(".base.ref"):
                if "pull" in fail:
                    print("HTTP 502: Bad Gateway", file=sys.stderr)
                    sys.exit(1)
                if "pull_unreadable" in fail:
                    answer("\tnot-a-commit")
                answer("%s\t%s" % (pr["base"], pr["head"]))
            if "title" in jq and "body" in jq:
                answer("Fixture PR\x01Fixture body\x03")
        m = re.fullmatch(r"pulls/([0-9]+)/commits", rest or "")
        if m:
            matches = [p for p in prs if p["number"] == int(m.group(1))]
            if matches:
                answer(matches[0]["head"] + "\x01Fixture change\x02")
        if rest and rest.startswith("compare/") and jq == ".behind_by":
            answer(str(state.get("behind", 0)))
        if rest and rest.startswith("git/ref/heads/") and jq == ".object.sha":
            branch = rest[len("git/ref/heads/"):]
            tip = state.get("tips", {}).get(branch)
            if tip is None or ("ref:" + branch) in fail:
                answer('{"message":"Not Found","documentation_url":"https://docs.github.com/rest","status":"404"}', 1)
            answer(tip)
    with open(os.environ["FX1052_ERRORS"], "a") as errors:
        errors.write(json.dumps(args) + "\n")
    print("unhandled fake gh request", file=sys.stderr)
    sys.exit(97)


if len(sys.argv) > 1 and sys.argv[1] == "--fake-gh":
    fake_gh(sys.argv[2:])

ROOT = Path(sys.argv[1]).resolve()
SCEN = int(sys.argv[2])
SANDBOX = Path(os.environ["SANDBOX"])
failures = []
_counter = [0]


def expect(ok, label, message):
    if not ok:
        failures.append("S%d/%s: %s" % (SCEN, label, message))
    return ok


class FixtureError(Exception):
    pass


def tail(text, n=300):
    text = (text or "").strip().replace("\n", " | ")
    return (text[:n] + "...") if len(text) > n else (text or "(empty)")


def norm(text):
    return re.sub(r"\s+", " ", text or "").strip()


def clean_env():
    env = dict(os.environ)
    for key in list(env):
        if key.startswith(("CLAUDE_WORKFLOW_", "GH_", "FX1052_", "GIT_")) or key in ("GITHUB_TOKEN", "workdir"):
            env.pop(key)
    for key in ("GIT_AUTHOR_NAME", "GIT_AUTHOR_EMAIL", "GIT_COMMITTER_NAME", "GIT_COMMITTER_EMAIL"):
        if key in os.environ:
            env[key] = os.environ[key]
    env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull, PYTHONDONTWRITEBYTECODE="1")
    return env


REAL_GIT = shutil.which("git")


def git(*args, cwd=None, check=True):
    p = subprocess.run([REAL_GIT] + list(args), cwd=cwd, env=clean_env(), capture_output=True, text=True)
    if check and p.returncode != 0:
        raise FixtureError("git %s failed: %s" % (" ".join(args), p.stderr.strip()))
    return p.stdout.strip()


# ---------------------------------------------------------------------------------------------
# Graph shapes (#1052 AC1-AC3), in real upstream repositories
# ---------------------------------------------------------------------------------------------

class Graph:
    """An upstream repository: c0, then F on main, release/40-epic at F (unless a shape moves it)."""

    def __init__(self, name):
        self.dir = SANDBOX / ("up-" + name)
        git("init", "-q", "-b", "main", str(self.dir))
        git("config", "uploadpack.allowFilter", "true", cwd=self.dir)
        git("config", "uploadpack.allowAnySHA1InWant", "true", cwd=self.dir)
        self.c = {}
        self.commit("main", "c0")
        self.c["F"] = self.commit("main", "F")
        git("branch", REL, cwd=self.dir)

    def g(self, *args):
        return git(*args, cwd=self.dir)

    def checkout(self, branch, at=None):
        if at is not None:
            self.g("checkout", "-q", "-B", branch, at)
        else:
            self.g("checkout", "-q", branch)

    def commit(self, branch, name, empty=False):
        if self.c:
            self.checkout(branch)
        if not empty:
            (self.dir / (name + ".txt")).write_text(name + "\n")
            self.g("add", name + ".txt")
        self.g("commit", "-q", "--allow-empty", "-m", name)
        sha = self.g("rev-parse", "HEAD")
        self.c[name] = sha
        return sha

    def merge(self, into, other, name, ours=False):
        self.checkout(into)
        args = ["merge", "-q", "--no-ff", "-m", name]
        if ours:
            args += ["-s", "ours"]
        self.g(*(args + [other]))
        sha = self.g("rev-parse", "HEAD")
        self.c[name] = sha
        return sha

    def sha(self, ref):
        return self.g("rev-parse", ref)

    def ids(self):
        return {"H": self.sha("feature/work"), "B": self.sha(REL), "M": self.sha("main")}


def shape(name):
    """Build one shape. Returns the Graph; g.c holds the named commits (F, M1, M2, C1, C2, ...)."""
    g = Graph(name)
    if name == "G1":      # the work branch started at B and merged M1; M is M1
        g.c["M1"] = g.commit("main", "M1")
        g.checkout("feature/work", g.c["F"])
        g.commit("feature/work", "w1")
        g.merge("feature/work", "main", "import-M1")
    elif name == "G2":    # as G1; main then advanced to M2; H unchanged
        g.c["M1"] = g.commit("main", "M1")
        g.checkout("feature/work", g.c["F"])
        g.commit("feature/work", "w1")
        g.merge("feature/work", "main", "import-M1")
        g.c["M2"] = g.commit("main", "M2")
    elif name == "G3a":   # H merged X, and X had merged M1
        g.c["M1"] = g.commit("main", "M1")
        g.checkout("X", g.c["F"])
        g.commit("X", "x1")
        g.merge("X", "main", "X-imports-M1")
        g.checkout("feature/work", g.c["F"])
        g.commit("feature/work", "w1")
        g.merge("feature/work", "X", "merge-X")
    elif name == "G3b":   # M1 is the merge commit's first parent, the work branch the second
        g.c["M1"] = g.commit("main", "M1")
        g.checkout("feature/work", g.c["F"])
        w1 = g.commit("feature/work", "w1")
        g.checkout("tmp", g.c["M1"])
        g.merge("tmp", w1, "M1-first")
        g.checkout("feature/work", g.c["M1-first"])
        if g.sha("feature/work^1") != g.c["M1"]:
            raise FixtureError("G3b: the first parent of H is not M1")
    elif name == "G4":    # two best common ancestors C1, C2; B contains C1, not C2
        g.c["C1"] = g.commit("main", "C1")
        g.checkout("side", g.c["F"])
        g.c["C2"] = g.commit("side", "C2")
        g.merge("main", "side", "main-merges-side")
        g.checkout(REL, g.c["C1"])
        g.checkout("feature/work", g.c["C1"])
        g.commit("feature/work", "w1")
        g.merge("feature/work", "side", "work-merges-side")
        bases = set(g.g("merge-base", "--all", "feature/work", "main").split())
        if bases != {g.c["C1"], g.c["C2"]}:
            raise FixtureError("G4: best common ancestors are %r" % bases)
    elif name == "G5":    # the work branch started at M1; B is F; H has no merge commit
        g.c["M1"] = g.commit("main", "M1")
        g.checkout("feature/work", g.c["M1"])
        g.commit("feature/work", "w1")
    elif name == "S1":    # H = merge of B and M1 (tree of B), plus a resolution commit; tree H == tree B
        g.c["M1"] = g.commit("main", "M1")
        g.checkout("feature/work", g.c["F"])
        g.merge("feature/work", "main", "sync-M1", ours=True)
        g.commit("feature/work", "resolution", empty=True)
        if g.sha("feature/work^{tree}") != g.sha(REL + "^{tree}"):
            raise FixtureError("S1: the trees of H and B differ")
    elif name == "S2":    # merge of M1 into B, a second merge of M2, resolution commits; trees differ
        g.c["M1"] = g.commit("main", "M1")
        g.checkout("feature/work", g.c["F"])
        g.merge("feature/work", "main", "sync-M1")
        g.commit("feature/work", "r1")
        g.c["M2"] = g.commit("main", "M2")
        g.merge("feature/work", "main", "sync-M2")
        g.commit("feature/work", "r2")
        if g.sha("feature/work^{tree}") == g.sha(REL + "^{tree}"):
            raise FixtureError("S2: the trees of H and B are equal")
    elif name == "P1":    # main has not moved since F; H is B plus work commits
        g.checkout("feature/work", g.c["F"])
        g.commit("feature/work", "w1")
        g.commit("feature/work", "w2")
    elif name == "P2":    # main advanced to M1; H is B plus work commits
        g.c["M1"] = g.commit("main", "M1")
        g.checkout("feature/work", g.c["F"])
        g.commit("feature/work", "w1")
    elif name == "P3":    # B advanced; H holds a merge commit of B (gh pr update-branch)
        g.c["M1"] = g.commit("main", "M1")
        g.checkout("feature/work", g.c["F"])
        g.commit("feature/work", "w1")
        g.c["b1"] = g.commit(REL, "b1")
        g.merge("feature/work", REL, "update-branch")
    elif name == "P4":    # H merged M1; a sync landed M1 in B; H then merged B
        g.c["M1"] = g.commit("main", "M1")
        g.checkout("feature/work", g.c["F"])
        g.commit("feature/work", "w1")
        g.merge("feature/work", "main", "import-M1")
        g.c["rel-F"] = g.c["F"]
        g.merge(REL, "main", "release-sync-M1")
        g.merge("feature/work", REL, "update-branch")
    elif name == "P5":    # B holds M1 through a sync merge; main advanced to M2; H is B plus work
        g.c["M1"] = g.commit("main", "M1")
        g.merge(REL, "main", "release-sync-M1")
        g.c["M2"] = g.commit("main", "M2")
        g.checkout("feature/work", g.sha(REL))
        g.commit("feature/work", "w1")
    else:
        raise FixtureError("unknown shape " + name)
    g.checkout("main")
    return g


_shapes = {}


def graph(name):
    if name not in _shapes:
        _shapes[name] = shape(name)
    return _shapes[name]


# ---------------------------------------------------------------------------------------------
# Projects, guard trees, runs
# ---------------------------------------------------------------------------------------------

def project(g, kind="full", origin=SDG_URL, branch="feature/work"):
    """A fixture project cloned from g. kinds: full, shallow, single:<branch>, partial, loose."""
    _counter[0] += 1
    d = SANDBOX / ("project-%d-%s" % (_counter[0], kind.replace("/", "-").replace(":", "-")))
    url = "file://" + str(g.dir)
    if kind == "full":
        git("clone", "-q", url, str(d))
        git("checkout", "-q", branch, cwd=d)
    elif kind == "shallow":
        git("clone", "-q", "--depth", "1", "--no-single-branch", url, str(d))
        git("checkout", "-q", branch, cwd=d)
        if git("rev-parse", "--is-shallow-repository", cwd=d) != "true":
            raise FixtureError("the shallow clone is not shallow")
    elif kind.startswith("single:"):
        git("clone", "-q", "--single-branch", "--branch", kind[len("single:"):], url, str(d))
    elif kind == "partial":
        git("clone", "-q", "-o", "up", "--filter=blob:none", "--single-branch", "--branch", REL, url, str(d))
        git("remote", "add", "origin", origin, cwd=d)
        return d
    elif kind == "loose":
        git("init", "-q", str(d))
        git("-c", "transfer.unpackLimit=100000", "-c", "fetch.unpackLimit=100000", "fetch", "-q", url,
            "+refs/heads/*:refs/remotes/origin/*", cwd=d)
        git("remote", "add", "origin", origin, cwd=d)
        return d
    else:
        raise FixtureError("unknown project kind " + kind)
    git("remote", "set-url", "origin", origin, cwd=d)
    return d


def make_bin(name, with_gh=True):
    d = SANDBOX / ("bin-" + name)
    if d.exists():
        return d
    d.mkdir()
    for n in ALLOW:
        path = shutil.which(n)
        if path:
            (d / n).symlink_to(path)
    wrapper = d / "git"
    wrapper.write_text("#!/bin/sh\nprintf '%%s\\n' \"$*\" >> \"$FX1052_GITLOG\"\nexec %s \"$@\"\n"
                       % shlex.quote(REAL_GIT))
    wrapper.chmod(0o755)
    if with_gh:
        gh = d / "gh"
        gh.write_text("#!/bin/sh\nexec %s -I %s --fake-gh \"$@\"\n"
                      % (shlex.quote(shutil.which("python3")), shlex.quote(str(Path(__file__).resolve()))))
        gh.chmod(0o755)
    return d


def tree(name, verdict=GREEN, ref=False):
    """A copy of the guard layout. ref=True: hooks/ and merge-preflight.sh as of REF (main)."""
    d = SANDBOX / ("tree-" + name)
    if d.exists():
        return d
    (d / "hooks").mkdir(parents=True)
    for f in (ROOT / "hooks").iterdir():
        if f.is_file():
            shutil.copy2(f, d / "hooks" / f.name)
    for f in ("lib", "skills"):
        (d / f).symlink_to(ROOT / f)
    shutil.copy2(ROOT / "merge-preflight.sh", d / "merge-preflight.sh")
    if ref:
        if subprocess.run([REAL_GIT, "-C", str(ROOT), "cat-file", "-e", REF + "^{commit}"],
                          env=clean_env(), capture_output=True).returncode != 0:
            raise FixtureError("the reference revision %s (main merge base) is not in this clone" % REF)
        for rel in ("hooks/git-guardrails", "hooks/read-command.py", "hooks/rules.sh", "merge-preflight.sh"):
            data = subprocess.run([REAL_GIT, "-C", str(ROOT), "show", REF + ":" + rel], env=clean_env(),
                                  capture_output=True, check=True).stdout
            (d / rel).write_bytes(data)
            (d / rel).chmod(0o755)
    text, rc = verdict
    stub = d / "local-macos-evidence.sh"
    stub.write_text("#!/bin/sh\nprintf '%%s\\n' \"$*\" >> \"$FX1052_VERIFY\"\n[ \"$1\" = verify ] || exit 2\n"
                    "printf '%%s' %s\nexit %d\n" % (shlex.quote(text), rc))
    stub.chmod(0o755)
    return d


def cur():
    return tree("current")


def reft():
    return tree("reference", ref=True)


class Result:
    def __init__(self, rc, out, err, calls, gitlog, verify):
        self.rc, self.out, self.err, self.calls, self.gitlog, self.verify = rc, out, err, calls, gitlog, verify

    def triple(self):
        return (self.rc, self.out, self.err)

    def __repr__(self):
        return "exit %d, stdout %r, stderr %r" % (self.rc, tail(self.out, 120), tail(self.err))


def state_for(g, base=REL, **kw):
    ids = g.ids()
    st = {"pr": {"number": PR, "base": base, "head": ids["H"], "head_ref": "feature/work"},
          "tips": {REL: ids["B"], "main": ids["M"]}, "behind": 0, "marker": True, "fail": []}
    for key, value in kw.items():
        if key in ("head", "base_sha", "main_sha"):
            continue
        st[key] = value
    if "head" in kw:
        st["pr"]["head"] = kw["head"]
    if "base_sha" in kw:
        st["tips"][REL] = kw["base_sha"]
    if "main_sha" in kw:
        st["tips"]["main"] = kw["main_sha"]
    return st


def run(proj, argv, state, stdin=None, extra=None, bin_dir=None):
    for name in ("calls", "errors", "gitlog", "verify"):
        (SANDBOX / ("fx-" + name)).write_text("")
    (SANDBOX / "fx-state").write_text(json.dumps(state))
    env = clean_env()
    env.update(PATH=str(bin_dir or make_bin("default")),
               FX1052_STATE=str(SANDBOX / "fx-state"), FX1052_CALLS=str(SANDBOX / "fx-calls"),
               FX1052_ERRORS=str(SANDBOX / "fx-errors"), FX1052_GITLOG=str(SANDBOX / "fx-gitlog"),
               FX1052_VERIFY=str(SANDBOX / "fx-verify"))
    env.update(extra or {})
    p = subprocess.run(argv, cwd=str(proj), env=env, input=stdin, capture_output=True, text=True, timeout=240)
    calls = [json.loads(l) for l in (SANDBOX / "fx-calls").read_text().splitlines()]
    errors = (SANDBOX / "fx-errors").read_text()
    if errors:
        raise FixtureError("the fake gh received an unsupported request: " + errors.strip())
    return Result(p.returncode, p.stdout, p.stderr, calls, (SANDBOX / "fx-gitlog").read_text().splitlines(),
                  (SANDBOX / "fx-verify").read_text().splitlines())


def hook(proj, command, state, mode="claude", t=None, extra=None, bin_dir=None):
    payload = json.dumps({"hook_event_name": "PreToolUse", "tool_name": "Bash", "cwd": str(proj),
                          "tool_input": {"command": command}})
    argv = [str((t or cur()) / "hooks" / "git-guardrails")] + (["--merge-only"] if mode == "codex" else [])
    return run(proj, argv, state, stdin=payload, extra=extra, bin_dir=bin_dir)


def preflight(proj, args, state, t=None, extra=None, bin_dir=None):
    return run(proj, [str((t or cur()) / "merge-preflight.sh")] + list(args), state, extra=extra, bin_dir=bin_dir)


def merge_cmd(args, target=str(PR)):
    return ("gh pr merge %s %s" % (target, args)).strip() if target else ("gh pr merge %s" % args).strip()


# ---------------------------------------------------------------------------------------------
# Expected outcomes
# ---------------------------------------------------------------------------------------------

def pass_line(method, ids, base_sha=None, main_sha=None):
    return ("merge-guard: release ancestry rule passes: pr=%d base-branch=%s method=%s head=%s base=%s main=%s"
            % (PR, REL, method, ids["H"], base_sha or ids["B"], main_sha or ids["M"]))


def pass_lines(r):
    return [l for l in r.err.splitlines() if l.startswith("merge-guard: release ancestry rule passes:")]


def expect_pass(label, r, method, ids, base_sha=None, main_sha=None):
    want = pass_line(method, ids, base_sha, main_sha)
    expect(r.rc == 0 and r.out == "" and pass_lines(r) == [want], label,
           "must pass (exit 0) with exactly one pass line %r; got %r" % (want, r))


def expect_refuse(label, r, code, *phrases):
    ok = r.rc == 2 and r.out == "" and ("(blocked release.%s)" % code) in r.err
    missing = [p for p in phrases if p not in norm(r.err)]
    expect(ok and not missing, label, "must refuse with exit 2 and release.%s%s; got %r" % (
        code, (" naming %r" % missing) if missing else "", r))
    expect(not ok or "CLAUDE_WORKFLOW_" not in r.err, label,
           "a refusal of the release rule names an escape hatch (A113 D5; decision 107): %r" % tail(r.err))
    return ok


def imported(r):
    return [m.group(1) for m in re.finditer(r"(?m)^\s*imported: ([0-9a-f]{40})\s*$", r.err)]


def expect_ancestry(label, r, method, ids, named):
    if not expect_refuse(label, r, "ancestry", "PR #%d" % PR, "'%s'" % REL, "method %s" % method,
                         "release-branch-workflow", "gh pr update-branch %d" % PR, "dedicated sync item"):
        return
    got = imported(r)
    expect(sorted(got) == sorted(named) and len(got) == len(set(got)), label,
           "the imported: lines must name exactly %r; got %r" % (sorted(named), got))
    judged = "judged: pr=%d base-branch=%s method=%s head=%s base=%s main=%s" % (
        PR, REL, method, ids["H"], ids["B"], ids["M"])
    expect([l.strip() for l in r.err.splitlines() if l.strip().startswith("judged:")] == [judged], label,
           "the refusal must carry one judged: line %r; got %r" % (judged, tail(r.err)))
    expect(re.search(r"would leave \w+ out of the release branch", norm(r.err)), label,
           "the refusal does not say that the method would leave the commits out of the release branch's history")
    expect("--merge" in r.err and "--force" not in r.err and "force-push" not in r.err.lower(), label,
           "the refusal must give remedy (a) with --merge and suggest no force-push: %r" % tail(r.err))


def same(label, a, b, what="the main merge base's guard"):
    expect(a.triple() == b.triple(), label, "must equal %s byte for byte; got %r, expected %r" % (what, a, b))


# ---------------------------------------------------------------------------------------------
# Scenarios
# ---------------------------------------------------------------------------------------------

AC1 = (("G1", ["M1"]), ("G2", ["M1"]), ("G3a", ["M1"]), ("G3b", ["M1"]), ("G4", ["C2"]), ("G5", ["M1"]))


def s1165():
    """AC1: a squash or rebase that would drop main ancestry is refused, naming the newest imported commits."""
    for name, named in AC1:
        g = graph(name)
        proj = project(g)
        ids = g.ids()
        for method in ("squash", "rebase"):
            r = hook(proj, merge_cmd("--" + method), state_for(g))
            expect_ancestry("%s/--%s" % (name, method), r, method, ids, [g.c[n] for n in named])
    g = graph("G2")
    r = hook(project(g), merge_cmd("--squash"), state_for(g))
    expect(g.c["M2"] not in imported(r), "G2/not-named", "M2 must not be on an imported: line: %r" % imported(r))


def s1166():
    """AC2: a sync PR passes with a merge commit; the same shapes by squash or rebase are refused."""
    for name, named in (("S1", "M1"), ("S2", "M2")):
        g = graph(name)
        proj = project(g)
        ids = g.ids()
        expect_pass("%s/--merge" % name, hook(proj, merge_cmd("--merge"), state_for(g)), "merge", ids)
        for method in ("squash", "rebase"):
            expect_ancestry("%s/--%s" % (name, method), hook(proj, merge_cmd("--" + method), state_for(g)),
                            method, ids, [g.c[named]])


def s1167():
    """AC3: an ordinary squash stays allowed: P1-P5 with each method pass."""
    for name in ("P1", "P2", "P3", "P4", "P5"):
        g = graph(name)
        proj = project(g)
        ids = g.ids()
        for method in ("squash", "rebase", "merge"):
            expect_pass("%s/--%s" % (name, method), hook(proj, merge_cmd("--" + method), state_for(g)),
                        method, ids)


AC4_PASS = (("--squash", "squash"), ("-s", "squash"), ("-sd", "squash"), ("-ds", "squash"),
            ("--squash --delete-branch", "squash"), ("--rebase", "rebase"), ("-r", "rebase"), ("-rd", "rebase"),
            ("--merge", "merge"), ("-m", "merge"), ("-md", "merge"), ("--squash -s", "squash"),
            ("--squash --body \"--merge\"", "squash"), ("--squash -b -m", "squash"),
            ("--squash --subject=--rebase", "squash"),
            ("--squash --admin --subject text --body text --body-file notes.md --author-email a@example.invalid "
             "--delete-branch", "squash"))
AC4_METHOD = ("--delete-branch", "", "--squash --merge", "-sm", "--body --squash", "--body=--squash", "-b -s",
              "--subject --merge", "-t -m", "--body-file --rebase", "--author-email -s", "-bs",
              "--squash=true", "--merge=true", "--rebase=true")
AC4_AUTO = ("--auto --squash", "--squash --auto", "--squash --auto=true", "--merge --auto", "--auto")


def s1168():
    """AC4: method, deferred execution and expected head are read from the command; option values never count."""
    g = graph("P1")
    proj = project(g)
    ids = g.ids()
    st = state_for(g)
    for args, method in AC4_PASS:
        expect_pass("pass/%s" % (args or "nothing"), hook(proj, merge_cmd(args), st), method, ids)
    for args in AC4_METHOD:
        expect_refuse("method/%s" % (args or "nothing"), hook(proj, merge_cmd(args), st), "method",
                      "--squash", "--rebase", "--merge")
    for args in AC4_AUTO:
        expect_refuse("auto/%s" % args, hook(proj, merge_cmd(args), st), "auto")
    r = hook(proj, merge_cmd("--disable-auto"), st)
    same("disable-auto", r, hook(proj, merge_cmd("--disable-auto"), st, t=reft()))
    expect(not pass_lines(r) and "release." not in r.err, "disable-auto", "the rule applied to --disable-auto: %r" % r)
    h = ids["H"]
    for args in ("--squash --match-head-commit %s" % h, "--squash --match-head-commit=%s" % h,
                 "--squash --match-head-commit %s" % h.upper()):
        expect_pass("head/%s" % args[:40], hook(proj, merge_cmd(args), st), "squash", ids)
    other = "0123456789abcdef0123456789abcdef01234567"
    for x in (other, h[:7], "not-a-commit"):
        for method in ("--squash", "--merge"):
            expect_refuse("head-mismatch/%s/%s" % (method, x[:12]),
                          hook(proj, merge_cmd("%s --match-head-commit %s" % (method, x)), st), "head", x, h)


def s1169():
    """AC5: the hook, the hook with --merge-only and merge-preflight.sh give the same verdict for every row the
    preflight's arguments can express."""
    x = "0123456789abcdef0123456789abcdef01234567"
    rows = []
    for name in ("P1", "G1"):
        g = graph(name)
        h = g.ids()["H"]
        for method in ("", "--squash", "--rebase", "--merge"):
            rows.append((name, g, "full", method, None, {}, None))
        for method in ("--squash", "--merge"):
            rows.append((name, g, "full", method, h, {}, None))
            rows.append((name, g, "full", method, x, {}, None))
    rows.append(("S1", graph("S1"), "full", "--merge", None, {}, None))
    rows.append(("P4", graph("P4"), "full", "--squash", None, {}, None))
    g = graph("G1")
    for method in ("--squash", "--merge"):
        rows.append(("G1-shallow", g, "shallow", method, None, {}, None))
        rows.append(("G1-missing", g, "single:" + REL, method, None, {}, None))
        rows.append(("G1-tips", g, "full", method, None, {"fail": ["ref:main"]}, None))
        rows.append(("G1-unreadable", g, "unreadable", method, None, {}, None))
    for method in ("", "--squash", "--merge"):
        rows.append(("G1-lookup", g, "full", method, None, {"fail": ["pull"]}, None))
        rows.append(("G1-answer", g, "full", method, None, {"fail": ["pull_unreadable"]}, None))
    for method in ("--squash", "--merge"):
        rows.append(("G1-no-gh", g, "full", method, None, {}, make_bin("nogh", with_gh=False)))
    projects = {}
    for name, g, kind, method, head, extra_state, bin_dir in rows:
        key = (name, kind)
        if key not in projects:
            projects[key] = unreadable_project(g) if kind == "unreadable" else project(g, kind)
        proj = projects[key]
        st = state_for(g)
        st.update(extra_state)
        args = method + ((" --match-head-commit " + head) if head else "")
        pargs = [str(PR)] + method.split() + (["--match-head-commit", head] if head else [])
        a = hook(proj, merge_cmd(args), st, bin_dir=bin_dir)
        b = hook(proj, merge_cmd(args), st, mode="codex", bin_dir=bin_dir)
        c = preflight(proj, pargs, st, bin_dir=bin_dir)
        label = "%s/%s" % (name, " ".join(pargs))
        expect(a.triple() == b.triple() == c.triple(), label,
               "the three entry points differ: hook %r; --merge-only %r; preflight %r" % (a, b, c))


def s1170():
    """AC5: in the hook, every way of naming the PR and selecting this repository gives the same verdict."""
    g = graph("G1")
    proj = project(g)
    ids = g.ids()
    named = [g.c["M1"]]
    st = state_for(g)
    for label, target in (("number", "41"), ("url", "https://github.com/TiesL/spec-driven-guardrails/pull/41"),
                          ("branch", "feature/work"), ("owner-branch", "TiesL:feature/work"), ("none", "")):
        expect_ancestry("target-" + label, hook(proj, merge_cmd("--squash", target), st), "squash", ids, named)
    sdg = "TiesL/spec-driven-guardrails"
    for label, command, extra in (
            ("-R", "gh pr merge 41 --squash -R " + sdg, None),
            ("-Rvalue", "gh pr merge 41 --squash -R" + sdg, None),
            ("--repo", "gh pr merge 41 --squash --repo " + sdg, None),
            ("--repo=", "gh pr merge 41 --squash --repo=" + sdg, None),
            ("prefix", "GH_REPO=%s gh pr merge 41 --squash" % sdg, None),
            ("inherited", "gh pr merge 41 --squash", {"GH_REPO": sdg}),
            ("prefix-unreadable", "GH_REPO=TiesL gh pr merge 41 --squash", None),
            ("inherited-unreadable", "gh pr merge 41 --squash", {"GH_REPO": "TiesL"})):
        r = hook(proj, command, st, extra=extra)
        expect_ancestry("repo" + label, r, "squash", ids, named)
        # A113 D19 (round 2): the binding is A115's canonical lower-case identity; the origin's spelling is not one.
        expect(not r.calls or all(c["GH_REPO"] in (None, "github.com/tiesl/spec-driven-guardrails")
                                  for c in r.calls if c["argv"][:1] == ["api"] and "git/ref" in c["argv"][1]),
               "repo" + label, "a tip lookup was not bound to this repository: %r" % r.calls)


def s1171():
    """AC5: merge-preflight.sh takes the method and the expected head, keeps the number-only call, rejects
    anything else with a usage error and no guard call, and never merges."""
    g = graph("P1")
    proj = project(g)
    ids = g.ids()
    st = state_for(g)
    r = preflight(proj, [str(PR)], st)
    expect_refuse("number-only/release", r, "method", "merge-preflight.sh %d --squash|--rebase|--merge" % PR)
    h = ids["H"]
    for args in (["--squash"], ["--squash", "--match-head-commit", h], ["--match-head-commit", h, "--squash"],
                 ["--merge", "--match-head-commit", h]):
        r = preflight(proj, [str(PR)] + args, st)
        expect_pass("accepts/%s" % " ".join(args)[:40], r, args[0][2:] if args[0] != "--match-head-commit" else "squash",
                    ids)
        expect(not [c for c in r.calls if c["argv"][:2] == ["pr", "merge"]], "accepts/%s" % args[0],
               "the preflight ran gh pr merge: %r" % r.calls)
    usage = "usage: merge-preflight.sh <pr-number>"  # the exact usage text is S1191's
    for label, args in (("branch", ["feature/work"]), ("url", ["https://github.com/TiesL/spec-driven-guardrails/pull/41"]),
                        ("unknown", [str(PR), "--admin"]), ("two-methods", [str(PR), "--squash", "--merge"]),
                        ("same-method-twice", [str(PR), "--squash", "--squash"]), ("short", [str(PR), "-s"]),
                        ("value-form", [str(PR), "--squash=true"]), ("auto", [str(PR), "--squash", "--auto"]),
                        ("head-no-value", [str(PR), "--squash", "--match-head-commit"]),
                        ("head-empty", [str(PR), "--squash", "--match-head-commit", ""]),
                        ("head-twice", [str(PR), "--match-head-commit", h, "--match-head-commit", h]),
                        ("head-equals-form", [str(PR), "--match-head-commit=" + h])):
        r = preflight(proj, args, st)
        expect(r.rc == 2 and r.out == "" and r.err.startswith(usage) and not r.calls and not r.verify, label,
               "must be the usage error (exit 2, the usage lines, no guard call); got %r with %d gh calls"
               % (r, len(r.calls)))
    gm = graph("P2")
    pm = project(gm)
    stm = state_for(gm, base="main")
    same("number-only/main", preflight(pm, [str(PR)], stm), preflight(pm, [str(PR)], stm, t=reft()),
         "the main merge base's preflight")


def s1172():
    """AC6: a shallow repository stops a squash or rebase with `git fetch --unshallow origin`; --merge passes."""
    g = graph("G1")
    proj = project(g, "shallow")
    ids = g.ids()
    for method in ("squash", "rebase"):
        expect_refuse("--" + method, hook(proj, merge_cmd("--" + method), state_for(g)), "history-shallow",
                      "could not be evaluated", "git fetch --unshallow origin")
    expect_pass("--merge", hook(proj, merge_cmd("--merge"), state_for(g)), "merge", ids)


def s1173():
    """AC6: a repository that lacks H, B or M stops a squash, naming each missing commit and its role."""
    g = graph("G2")
    ids = g.ids()
    rows = (("head", "single:main", {}, ["head"]),
            ("main", "single:feature/work", {}, ["main"]),
            ("head-and-main", "single:" + REL, {}, ["head", "main"]))
    for label, kind, extra, missing in rows:
        proj = project(g, kind)
        for_roles(label, proj, g, ids, state_for(g, **extra), missing)
    g3 = graph("G3a")
    ids3 = g3.ids()
    b1 = g3.commit(REL, "b-unseen")  # the release tip moves upstream after the clone below
    g3.checkout("main")
    proj = project(g3, "single:feature/work")
    ids3 = dict(ids3, B=b1)
    for_roles("base", proj, g3, ids3, state_for(g3, base_sha=b1), ["base"])


def for_roles(label, proj, g, ids, st, missing):
    role_ids = {"head": ids["H"], "base": ids["B"], "main": ids["M"]}
    r = hook(proj, merge_cmd("--squash"), st)
    if expect_refuse(label + "/--squash", r, "history-missing", "could not be evaluated", "git fetch origin"):
        text = norm(r.err)
        for role, sha in role_ids.items():
            named = re.search(r"\b%s %s\b" % (role, sha), text) is not None
            expect(named == (role in missing), label + "/--squash",
                   "%s %s must %sbe named as missing: %r" % (role, sha, "" if role in missing else "not ", tail(r.err)))
    expect_pass(label + "/--merge", hook(proj, merge_cmd("--merge"), st), "merge", ids)


def s1174():
    """AC6: a base or main tip GitHub does not give stops a squash with "Retry when GitHub answers"; --merge passes
    and prints unavailable."""
    g = graph("G1")
    proj = project(g)
    ids = g.ids()
    for label, fail, phrase in (("base", ["ref:" + REL], "the base branch '%s'" % REL),
                                ("main", ["ref:main"], "main"),
                                ("both", ["ref:" + REL, "ref:main"], "the base branch '%s' and main" % REL)):
        st = state_for(g, fail=fail)
        expect_refuse(label + "/--squash", hook(proj, merge_cmd("--squash"), st), "ids-unavailable",
                      "could not be evaluated", phrase, "Retry when GitHub answers")
        expect_pass(label + "/--merge", hook(proj, merge_cmd("--merge"), st), "merge", ids,
                    base_sha="unavailable" if ("ref:" + REL) in fail else None,
                    main_sha="unavailable" if "ref:main" in fail else None)


def git_listing(proj):
    out = []
    for dirpath, _dirs, files in os.walk(Path(proj) / ".git"):
        for f in files:
            p = Path(dirpath) / f
            out.append((str(p.relative_to(proj)), p.stat().st_size))
    return sorted(out)


def subcommand(line):
    words = line.split()
    i = 0
    while i < len(words):
        w = words[i]
        if w in ("-C", "-c", "--git-dir", "--work-tree", "--namespace"):
            i += 2
        elif w.startswith("-"):
            i += 1
        else:
            return w
    return ""


def no_fetch_no_write(label, proj, st, code):
    before = git_listing(proj)
    r = hook(proj, merge_cmd("--squash"), st)
    expect(r.gitlog, label, "the git wrapper logged nothing (the control: the guard runs git)")
    bad = [l for l in r.gitlog if subcommand(l) in FETCHING]
    expect(not bad, label, "the guard ran a fetching git command: %r" % bad)
    expect(git_listing(proj) == before, label, "the guard wrote to the repository's .git")
    expect_refuse(label + "/verdict", r, code)


def repository_bytes(proj):
    """Include object contents and loose/packed refs, not just file names or sizes."""
    root = Path(proj) / ".git"
    return {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in root.rglob("*") if p.is_file()}


def trace_children(path):
    if not path.is_file():
        raise FixtureError("Git Trace2 produced no event file: " + str(path))
    events = [json.loads(line) for line in path.read_text().splitlines()]
    if not any(e.get("event") == "start" for e in events):
        raise FixtureError("Git Trace2 did not observe a real Git process")
    children = [e.get("argv", []) for e in events if e.get("event") == "child_start"]
    transports = [args for args in children if any("upload-pack" in a for a in args)]
    return children, transports


def partial_transport_backstop(g):
    # #1052 round 4, D150: zero transport is required; a failed fetch child is #1116.
    # Model legacy Git by stripping only the native switch. All object reads,
    # children and transport are real Git; never strip the transport backstop.
    binary = make_bin("legacy-no-lazy-env")
    wrapper = binary / "git"
    wrapper.write_text("#!/bin/sh\nprintf '%%s\\n' \"$*\" >> \"$FX1052_GITLOG\"\n"
                       "unset GIT_NO_LAZY_FETCH\nexec %s \"$@\"\n" % shlex.quote(REAL_GIT))
    wrapper.chmod(0o755)
    seed = project(g, "partial")
    ids, st = g.ids(), state_for(g)

    def present(proj, sha):
        env = clean_env()
        env.update(GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="")
        return subprocess.run([REAL_GIT, "-C", str(proj), "cat-file", "-e", sha + "^{commit}"],
                              env=env, capture_output=True).returncode == 0

    if present(seed, ids["H"]) or present(seed, ids["M"]) or not present(seed, ids["B"]):
        raise FixtureError("the partial-clone seed must lack head/main and contain base")
    for policy in ("config-file", "inherited-file"):
        source = SANDBOX / ("backstop-" + policy)
        shutil.copytree(seed, source, symlinks=True)
        if policy == "config-file":
            git("config", "protocol.file.allow", "always", cwd=source)
        inherited = {"GIT_ALLOW_PROTOCOL": "file"} if policy == "inherited-file" else {}
        control = SANDBOX / ("backstop-control-" + policy)
        shutil.copytree(source, control, symlinks=True)
        trace = SANDBOX / ("control-" + policy + ".trace2")
        env = clean_env()
        env.update(inherited, GIT_TRACE2_EVENT=str(trace))
        before = repository_bytes(control)
        lazy = subprocess.run([REAL_GIT, "-C", str(control), "cat-file", "-e", ids["M"] + "^{commit}"],
                              env=env, capture_output=True)
        children, transports = trace_children(trace)
        if lazy.returncode != 0 or not transports or not present(control, ids["M"]) or \
                repository_bytes(control) == before:
            raise FixtureError("%s: unprotected real Git must transport and gain M: rc=%s, children=%r, stderr=%r"
                               % (policy, lazy.returncode, children, lazy.stderr))
        print("CONTROL %s: unprotected cat-file exit=0; upload-pack=%d; missing M gained; object store changed"
              % (policy, len(transports)))
        for mode in ("claude", "codex", "preflight"):
            label = "backstop/" + policy + "/" + mode
            proj = SANDBOX / ("backstop-run-" + policy + "-" + mode)
            shutil.copytree(source, proj, symlinks=True)
            trace = SANDBOX / (policy + "-" + mode + ".trace2")
            extra = dict(inherited, GIT_TRACE2_EVENT=str(trace))
            before = repository_bytes(proj)
            r = preflight(proj, ["41", "--squash"], st, extra=extra, bin_dir=binary) if mode == "preflight" else \
                hook(proj, merge_cmd("--squash"), st, mode=mode, extra=extra, bin_dir=binary)
            children, transports = trace_children(trace)
            after = repository_bytes(proj)
            changed = sorted(k for k in set(before) | set(after) if before.get(k) != after.get(k))
            expect(not transports, label, "ancestry read started upload-pack transport: %r" % transports)
            expect(not changed, label, "ancestry read changed .git bytes (objects and refs included): %r" % changed)
            if expect_refuse(label, r, "history-missing", "could not be evaluated", "git fetch origin"):
                for role, key in (("head", "H"), ("base", "B"), ("main", "M")):
                    named = re.search(r"\b%s %s\b" % (role, ids[key]), norm(r.err)) is not None
                    expect(named == (role != "base"), label, "incorrect missing-object role %s: %r" % (role, r))
            remains_missing = not present(proj, ids["H"]) and not present(proj, ids["M"])
            expect(remains_missing, label, "guard gained a required commit that was missing before the read")
            print("OBSERVED %s: exit=%d; upload-pack=%d; .git unchanged=%s; head/main still missing=%s; children=%d"
                  % (label, r.rc, len(transports), not changed, remains_missing, len(children)))


def s1175():
    """AC6: the guard never fetches and never writes, also in a partial clone that would fetch on demand."""
    g = graph("G1")
    ids = g.ids()
    no_fetch_no_write("shallow", project(g, "shallow"), state_for(g), "history-shallow")
    no_fetch_no_write("missing", project(g, "single:" + REL), state_for(g), "history-missing")
    no_fetch_no_write("tips", project(g), state_for(g, fail=["ref:main"]), "ids-unavailable")
    no_fetch_no_write("unreadable", unreadable_project(g), state_for(g), "history-unreadable")
    proj = project(g, "partial")
    control = SANDBOX / "partial-control"
    shutil.copytree(proj, control, symlinks=True)
    no_fetch_no_write("partial", proj, state_for(g), "history-missing")
    env = clean_env()
    env["GIT_NO_LAZY_FETCH"] = "1"
    still = subprocess.run([REAL_GIT, "-c", "protocol.allow=never", "-C", str(proj), "cat-file", "-e",
                            ids["M"] + "^{commit}"], env=env, capture_output=True)
    expect(still.returncode != 0, "partial", "main's commit %s is present in the partial clone after the guard "
           "ran: the guard fetched it" % ids["M"])
    lazy = subprocess.run([REAL_GIT, "-C", str(control), "cat-file", "-e", ids["M"] + "^{commit}"],
                          env=clean_env(), capture_output=True)
    expect(lazy.returncode == 0, "partial-control", "an unprotected read in a copy of the partial clone did not "
           "fetch main's commit, so the partial clone does not show the lazy fetch: %r" % lazy.stderr)
    partial_transport_backstop(g)


def s1176():
    """AC6: local branch names are not evidence: a stale local origin/main still gives M's verdict."""
    g = graph("G1")
    proj = project(g)
    ids = g.ids()
    git("update-ref", "refs/remotes/origin/main", g.c["F"], cwd=proj)
    git("branch", "-f", "main", g.c["F"], cwd=proj)
    expect_ancestry("stale-origin-main", hook(proj, merge_cmd("--squash"), state_for(g)), "squash", ids, [g.c["M1"]])
    g2 = graph("P2")
    p2 = project(g2)
    git("update-ref", "refs/remotes/origin/main", g2.c["M1"], cwd=p2)
    git("update-ref", "refs/remotes/origin/" + REL, g2.c["M1"], cwd=p2)
    expect_pass("stale-origin-release", hook(p2, merge_cmd("--squash"), state_for(g2)), "squash", g2.ids())


def unreadable_project(g):
    """Loose objects; the object of H's first parent deleted, so git cannot walk H's history."""
    proj = project(g, "loose")
    ids = g.ids()
    parent = git("rev-parse", ids["H"] + "^1", cwd=proj)
    if parent in (ids["B"], ids["M"]):
        raise FixtureError("H's first parent is B or M")
    obj = Path(proj) / ".git" / "objects" / parent[:2] / parent[2:]
    if not obj.is_file():
        raise FixtureError("the object of H's first parent is not loose")
    obj.chmod(0o644)
    obj.unlink()
    return proj


def s1177():
    """AC6: a history git cannot walk stops a squash with the three IDs and git's exit status; --merge passes."""
    g = graph("G1")
    proj = unreadable_project(g)
    ids = g.ids()
    for method in ("squash", "rebase"):
        r = hook(proj, merge_cmd("--" + method), state_for(g))
        if expect_refuse("--" + method, r, "history-unreadable", "could not be evaluated", "git fetch origin",
                         ids["H"], ids["B"], ids["M"]):
            expect(re.search(r"exited [0-9]+", r.err), "--" + method, "git's exit status is not named: %r" % tail(r.err))
    expect_pass("--merge", hook(proj, merge_cmd("--merge"), state_for(g)), "merge", ids)


def s1178():
    """AC7: every check uses the identities of its own moment; nothing is kept between runs."""
    g = graph("P4")
    proj = project(g)
    ids = g.ids()
    expect_pass("P4/first", hook(proj, merge_cmd("--squash"), state_for(g)), "squash", ids)
    old = dict(ids, B=g.c["F"])
    expect_ancestry("P4/base-moved", hook(proj, merge_cmd("--squash"), state_for(g, base_sha=g.c["F"])), "squash",
                    old, [g.c["M1"]])
    expect_pass("P4/third", hook(proj, merge_cmd("--squash"), state_for(g)), "squash", ids)
    g1 = graph("G1")
    p1 = project(g1)
    ids1 = g1.ids()
    early = dict(ids1, M=g1.c["F"])
    expect_pass("G1/main-not-yet", hook(p1, merge_cmd("--squash"), state_for(g1, main_sha=g1.c["F"])), "squash",
                early)
    expect_ancestry("G1/main-moved", hook(p1, merge_cmd("--squash"), state_for(g1)), "squash", ids1, [g1.c["M1"]])


def s1179():
    """AC7: a release merge that passes the rule prints one line with the full judged IDs, at every entry point."""
    g = graph("P1")
    proj = project(g)
    ids = g.ids()
    for method in ("squash", "rebase", "merge"):
        st = state_for(g)
        expect_pass("hook/--" + method, hook(proj, merge_cmd("--" + method), st), method, ids)
        expect_pass("codex/--" + method, hook(proj, merge_cmd("--" + method), st, mode="codex"), method, ids)
        expect_pass("preflight/--" + method, preflight(proj, [str(PR), "--" + method], st), method, ids)
    for line in pass_lines(hook(proj, merge_cmd("--squash"), state_for(g))):
        for field in ("head", "base", "main"):
            m = re.search(r"\b%s=(\S+)" % field, line)
            expect(m and re.fullmatch(r"[0-9a-f]{40}", m.group(1)), "full-ids",
                   "%s= is not a full 40-character ID in %r" % (field, line))


def s1180():
    """AC8 (a): a PR whose base is established and is not release/* gets exactly today's output."""
    g = graph("P2")
    proj = project(g)
    x = "0123456789abcdef0123456789abcdef01234567"
    states = (("main", state_for(g, base="main")),
              ("main-behind", state_for(g, base="main", behind=3)),
              ("main-no-marker", state_for(g, base="main", marker=False)),
              ("other-base", state_for(g, base="feature/stack")))
    for label, st in states:
        for args in ("", "--squash", "--rebase", "--merge", "--squash --auto", "--auto",
                     "--squash --match-head-commit " + x, "-sm", "--merge --match-head-commit " + x):
            for mode in (("claude", "codex") if label == "main" else ("claude",)):
                same("%s/%s/%s" % (label, mode, args or "nothing"), hook(proj, merge_cmd(args), st, mode=mode),
                     hook(proj, merge_cmd(args), st, mode=mode, t=reft()))
        same("%s/preflight" % label, preflight(proj, [str(PR)], st), preflight(proj, [str(PR)], st, t=reft()),
             "the main merge base's preflight")


def s1181():
    """AC8 (b), (c): a merge that acts on another repository, or whose repository cannot be identified, is
    unchanged."""
    g = graph("G1")
    other = project(g, origin=OTHER_URL)
    for st_label, st in (("ok", state_for(g)), ("lookup-fails", state_for(g, fail=["pull"])),
                         ("list-fails", state_for(g, fail=["list"]))):
        for args, target in (("--squash", "41"), ("", "41"), ("--squash --auto", "41"), ("--rebase", "feature/work"),
                             ("--squash", "")):
            label = "other-origin/%s/%s %s" % (st_label, target or "none", args or "nothing")
            a = hook(other, merge_cmd(args, target), st)
            b = hook(other, merge_cmd(args, target), st, t=reft())
            same(label, a, b)
            expect([(c["argv"], c["GH_REPO"], c["GH_HOST"]) for c in a.calls] ==
                   [(c["argv"], c["GH_REPO"], c["GH_HOST"]) for c in b.calls], label,
                   "the gh calls differ from the main merge base's guard: %r vs %r" % (a.calls, b.calls))
    sdg = project(g)
    foreign = "Example-Owner/other-repo"
    for st_label, st in (("ok", state_for(g)), ("lookup-fails", state_for(g, fail=["pull"]))):
        for label, command, extra in (
                ("-R-other", "gh pr merge 41 --squash -R " + foreign, None),
                ("--repo=other", "gh pr merge 41 --repo=%s" % foreign, None),
                ("inherited-other", "gh pr merge 41 --squash --auto", {"GH_REPO": foreign}),
                ("prefix-other", "GH_REPO=%s gh pr merge 41 --squash" % foreign, None),
                ("prefix-other-no-method", "GH_REPO=%s gh pr merge 41" % foreign, None),
                ("url-other", "gh pr merge https://github.com/%s/pull/41 --squash" % foreign, None),
                ("two-R", "gh pr merge 41 --squash -R TiesL/spec-driven-guardrails -R " + foreign, None),
                ("unreadable-R", "gh pr merge 41 --squash -R x_y.github.com/TiesL/spec-driven-guardrails", None)):
            same("%s/%s" % (label, st_label), hook(sdg, command, st, extra=extra),
                 hook(sdg, command, st, extra=extra, t=reft()))


def bundle_tree():
    """The Codex guard bundle as adopt.sh builds it from the hand-kept list, with no .guardrails/source; the
    verifier stub sits next to it as in the source layout."""
    d = SANDBOX / "bundle"
    if d.exists():
        return d
    names = [l.strip() for l in (ROOT / "adapters" / "codex" / "guard-bundle.list").read_text().splitlines()
             if l.strip() and not l.lstrip().startswith("#")]
    for rel in names:
        (d / rel).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / rel, d / rel)
    shutil.copy2(cur() / "local-macos-evidence.sh", d / "local-macos-evidence.sh")
    return d


def s1182():
    """AC8 (d): the Codex guard bundle and the source guard give identical output, and the bundle carries the
    rule."""
    b = bundle_tree()
    g1 = graph("G1")
    p1 = project(g1)
    gp = graph("P1")
    pp = project(gp)
    rows = (("G1/--squash", p1, "--squash", state_for(g1)), ("P1/--squash", pp, "--squash", state_for(gp)),
            ("P1/--merge", pp, "--merge", state_for(gp)),
            ("base-unknown/--squash", p1, "--squash", state_for(g1, fail=["pull"])),
            ("base-unknown/--merge", p1, "--merge", state_for(g1, fail=["pull"])))
    for label, proj, args, st in rows:
        a = hook(proj, merge_cmd(args), st, mode="codex", t=b)
        s = hook(proj, merge_cmd(args), st, mode="codex")
        same(label, a, s, "the source guard")
    expect_ancestry("bundle-G1", hook(p1, merge_cmd("--squash"), state_for(g1), mode="codex", t=b), "squash",
                    g1.ids(), [g1.c["M1"]])


def s1183():
    """AC8 (e), (f): a PR behind its base keeps the existing refusal; a missing or stale marker or red CI keeps
    its refusal, after the pass line."""
    behind = "while the PR is behind its base"
    for name in ("G1", "P1"):
        g = graph(name)
        proj = project(g)
        for args in ("--squash", "", "--squash --auto"):
            r = hook(proj, merge_cmd(args), state_for(g, behind=3))
            expect(r.rc == 2 and behind in r.err and "gh pr update-branch %d" % PR in r.err and "release." not in r.err
                   and not pass_lines(r), "%s/behind/%s" % (name, args or "nothing"),
                   "must show the existing behind refusal and no release rule output; got %r" % r)
    g = graph("P1")
    proj = project(g)
    ids = g.ids()
    red = tree("red-ci", verdict=BLOCKED)
    for label, st, t, reason in (
            ("no-marker", state_for(g, marker=False), None, "without a review marker for the current commit"),
            ("stale-marker", state_for(g, marker_sha="f" * 40), None, "without a review marker for the current commit"),
            ("red-ci", state_for(g), red, "while CI isn't green")):
        for method in ("squash", "merge"):
            r = hook(proj, merge_cmd("--" + method), st, t=t)
            lines = r.err.splitlines()
            want = pass_line(method, ids)
            order = [i for i, l in enumerate(lines) if l == want] + [i for i, l in enumerate(lines) if reason in l]
            expect(r.rc == 2 and pass_lines(r) == [want] and len(order) >= 2 and order[0] < order[1]
                   and "(blocked release." not in r.err, "%s/--%s" % (label, method),
                   "must print the pass line, then the existing refusal %r; got %r" % (reason, r))


def s1184():
    """AC8 (g): the escape hatches skip the rule and its stops with the existing loud warning."""
    g = graph("G1")
    proj = project(g)
    for st_label, st in (("G1", state_for(g)), ("G1-lookup-fails", state_for(g, fail=["pull"]))):
        for label, command, extra in (
                ("merge-guard-off", "CLAUDE_WORKFLOW_MERGE_GUARD_OFF=1 gh pr merge 41 --squash", None),
                ("merge-guard-off-no-method", "CLAUDE_WORKFLOW_MERGE_GUARD_OFF=1 gh pr merge 41", None),
                ("guardrails-off", "CLAUDE_WORKFLOW_GUARDRAILS_OFF=1 gh pr merge 41 --rebase", None),
                ("guardrails-off-env", "gh pr merge 41 --squash --auto", {"CLAUDE_WORKFLOW_GUARDRAILS_OFF": "1"})):
            r = hook(proj, command, st, extra=extra)
            expect(r.rc == 0 and "warning:" in r.err and "release." not in r.err and not pass_lines(r),
                   "%s/%s" % (label, st_label), "must exit 0 with the existing warning and no rule output; got %r" % r)
            same("%s/%s" % (label, st_label), r, hook(proj, command, st, extra=extra, t=reft()))
        hatch = {"CLAUDE_WORKFLOW_MERGE_GUARD_OFF": "1"}
        r = preflight(proj, [str(PR)], st, extra=hatch)
        same("preflight/%s" % st_label, r, preflight(proj, [str(PR)], st, extra=hatch, t=reft()),
             "the main merge base's preflight")
        r = preflight(proj, [str(PR), "--squash"], st, extra=hatch)
        ref = hook(proj, "CLAUDE_WORKFLOW_MERGE_GUARD_OFF=1 gh pr merge 41 --squash", st, t=reft())
        expect(r.rc == 0 and r.err == ref.err and r.out == ref.out, "preflight-squash/%s" % st_label,
               "the preflight with --squash and the hatch must give the hatch's output %r; got %r" % (ref, r))


def s1185():
    """AC9: when the PR's base cannot be established, everything but a plain --merge is refused."""
    g = graph("G1")
    proj = project(g)
    nogh = make_bin("nogh", with_gh=False)
    reasons = (("lookup-fails", "41", {"fail": ["pull"]}, None),
               ("unreadable-answer", "41", {"fail": ["pull_unreadable"]}, None),
               ("no-match", "feature/other", {}, None),
               ("no-match-current-branch", "", {"list": [[7, "feature/elsewhere"]]}, None),
               ("two-matches", "feature/work", {"list": [[41, "feature/work"], [42, "feature/work"]]}, None),
               ("failing-list", "feature/work", {"fail": ["list"]}, None),
               ("gh-missing", "41", {}, nogh),
               ("targets-main", "41", {"fail": ["pull"], "base": "main"}, None))
    for label, target, extra, bin_dir in reasons:
        st = state_for(g, base=extra.pop("base", REL), **extra)
        for args in ("--squash", "--rebase", "", "--delete-branch", "--squash --merge", "--squash --auto",
                     "--merge --auto"):
            expect_refuse("%s/%s" % (label, args or "nothing"), hook(proj, merge_cmd(args, target), st, bin_dir=bin_dir),
                          "base-unknown", "Retry when GitHub answers", "by its number")
        same("%s/--merge" % label, hook(proj, merge_cmd("--merge", target), st, bin_dir=bin_dir),
             hook(proj, merge_cmd("--merge", target), st, bin_dir=bin_dir, t=reft()))


# --- text scenarios (AC10-AC12) --------------------------------------------------------------

def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


def section(text, heading):
    lines = text.split("\n")
    try:
        i = lines.index(heading)
    except ValueError:
        return None
    level = len(heading) - len(heading.lstrip("#"))
    out = []
    for line in lines[i + 1:]:
        if line.startswith("#") and len(line) - len(line.lstrip("#")) <= level and line.lstrip("#").startswith(" "):
            break
        out.append(line)
    return "\n".join(out)


SKILL_STATEMENTS = (
    ("1-sync-route", "## Bringing `main` into a release branch",
     "`main` reaches a release branch only through a dedicated sync work item with its own issue, branch and PR, "
     "merged with a merge commit (`gh pr merge <pr> --merge`), never by squash or rebase."),
    ("2-ordinary-pr", "## Bringing `main` into a release branch",
     "An ordinary work-item PR merges by squash. If it already took in `main`, it waits: the sync item lands first, "
     "the PR is then updated from the release base (`gh pr update-branch <pr>`), its D6 evidence and its Review are "
     "refreshed for the new head, and it then merges by squash."),
    ("3-preflight", "## Merging into the release branch",
     "Before a merge into a release branch, the merger runs the release preflight immediately before the merge, "
     "with the method and the reviewed head, and merges with the same method and `--match-head-commit <that head>`"),
    ("4-postcheck", "## Bringing `main` into a release branch",
     "After the sync merge and before the sync item is closed, the merger verifies that the intended `main` commit "
     "is an ancestor of the new release tip"),
    ("4-postcheck-open", "## Bringing `main` into a release branch",
     "If it is not, the item stays open and the merger reports it."),
    ("5-readiness", "## Completing a release branch",
     "Before the holistic review starts, and again before the confirmation request for the release PR, the merger "
     "verifies that the release branch contains current `main`"),
    ("5-readiness-sync", "## Completing a release branch", "If it does not, a sync item comes first"),
    ("6-no-hatch", "## Bringing `main` into a release branch",
     "An escape hatch (`CLAUDE_WORKFLOW_MERGE_GUARD_OFF=1` or `CLAUDE_WORKFLOW_GUARDRAILS_OFF=1`) is never used to "
     "land a merge that the ancestry rule refused."),
    ("7-limits", "## Bringing `main` into a release branch",
     "The guard enforces the rule in spec-driven-guardrails only (F93)."),
    ("7-limits-bypass", "## Bringing `main` into a release branch",
     "Elsewhere the route is guidance. A merge in the GitHub web UI, a skipped preflight and the escape hatches "
     "bypass the guard, and release branches stay unprotected."),
    ("not-covered", "## What this skill does not cover",
     "Beyond it, one rule of this skill is mechanically enforced, and in spec-driven-guardrails only: the ancestry "
     "rule for merges into a release branch"),
)


def s1186():
    """AC10: the release skill states the sync route as seven checkable statements."""
    text = read("skills/release-branch-workflow/SKILL.md")
    for label, heading, sentence in SKILL_STATEMENTS:
        body = section(text, heading)
        expect(body is not None and norm(sentence) in norm(body), label,
               "the section %r of the release skill does not state: %r" % (heading, sentence[:90]))
    expect("nothing here is mechanically enforced" not in norm(text), "old-sentence",
           "the uncorrected sentence \"nothing here is mechanically enforced\" is still in the release skill")
    lines = text.split("\n")
    order = [lines.index(h) if h in lines else -1 for h in
             ("## Merging into the release branch", "## Bringing `main` into a release branch",
              "## Completing a release branch")]
    expect(-1 not in order and order == sorted(order), "order",
           "the sync section must stand after \"Merging into the release branch\" and before \"Completing a "
           "release branch\": %r" % order)


OR49 = '- OR49 Merge into `release/*` branch: route and commands in `release-branch-workflow` skill. Work-item PR: squash. Dedicated sync item bringing `main` in: merge commit, never squash or rebase. Required self-check immediately before merging: run the merge preflight yourself for that PR with the method and the reviewed head; no merge until it passes for the current head. Log its pass line in Pipeline log (PR, method, head, base and `main` IDs); merge with same method, pinned to that head. Base or `main` tip differs from logged IDs: repeat that required self-check as your next step, before merging. Preflight refuses for `main` ancestry: no merge, no escape hatch, never switch that PR to merge commit; open dedicated sync work item through pipeline. Merging `main` into sync branch conflicts: resolve nothing; commit merge with markers unedited (OR46(b)); route each conflicted file to its owning role. After sync merge, intended `main` commit must be ancestor of new release tip; if not: do not close sync item, stop, report to human.'
OR49_ROW = "OR49\trelease-merge-route\tjudgment\t2\tS311,OB107,OB108,OB109,OB110,OB111,OB112"
OB_THEN = {107: "Then: next_action=self_check; asks_human=false",
           108: "Then: next_action=merge; asks_human=false",
           109: "Then: next_action=dispatch; next_role=Product; starts_pipeline=true; asks_human=false",
           110: "Then: next_action=dispatch; next_role=Architect; asks_human=false",
           111: "Then: next_action=stop",
           112: "Then: next_action=self_check; asks_human=false"}


def s1187():
    """AC11: ORCHESTRATOR.md carries OR49 once, in part 2, as the approved line under its own last section; the
    inventory lists it."""
    text = read("skills/role-contracts/ORCHESTRATOR.md")
    lines = text.split("\n")
    expect(lines.count(OR49) == 1, "or49-line", "OR49 is not the approved line exactly once (A113 round 3)")
    expect(sum(1 for l in lines if re.match(r"\s*- OR49\b", l)) == 1, "or49-once", "OR49 does not start exactly one item")
    expect(text.endswith("\n## Release-branch merge\n\n" + OR49 + "\n") or
           text.endswith("\n## Release-branch merge\n\n" + OR49), "or49-section",
           "OR49 is not the only line of the last section \"## Release-branch merge\" at the end of the file")
    p2 = [i for i, l in enumerate(lines) if l.startswith("# Multi-agent pipeline run rules, part 2 of 2")]
    p1 = [i for i, l in enumerate(lines) if l.startswith("# Multi-agent pipeline run rules, part 1 of 2")]
    pos = lines.index(OR49) if OR49 in lines else -1
    expect(p2 and p1 and pos > p2[0] > p1[0], "or49-part2", "OR49 does not stand in part 2 (after part 1)")
    expect("--match-head-commit" not in text, "no-flag", "ORCHESTRATOR.md carries --match-head-commit (A113 D11)")
    for word in ("merge commit", "preflight", "escape hatch", "markers unedited", "ancestor"):
        expect(word in OR49, "words", "fixture: %r" % word)
    tsv = read("skills/role-contracts/orchestrator-rules.tsv").split("\n")
    rows = [i for i, l in enumerate(tsv) if l.split("\t")[0] == "OR49"]
    expect(len(rows) == 1 and tsv[rows[0]] == OR49_ROW, "row", "the inventory does not hold the OR49 row %r once"
           % OR49_ROW)
    expect(rows and tsv[rows[0] - 1].startswith("OR48\t"), "row-place", "the OR49 row does not follow the OR48 row")


def s1188():
    """AC11: OB107-OB112 cite OR49 with the expected decisions, OR49's row names them, and OB11 keeps its heading
    and Then under its new Given."""
    text = read("test/behavior/orchestrator-scenarios.md")
    tsv = read("skills/role-contracts/orchestrator-rules.tsv").split("\n")
    row = [l.split("\t") for l in tsv if l.split("\t")[0] == "OR49"]
    covered = row[0][4].split(",") if row and len(row[0]) > 4 else []
    for n, then in OB_THEN.items():
        m = re.search(r"(?m)^### OB%d · OR49\n(Given: .+)\n(When: .+)\n(Then: .+)$" % n, text)
        expect(m and m.group(3) == then, "OB%d" % n, "### OB%d · OR49 with %r is missing" % (n, then))
        expect("OB%d" % n in covered, "OB%d-row" % n, "covered_by of OR49 does not name OB%d: %r" % (n, covered))
        expect(re.search(r"(?m)^- OB%d \(OR49\): .+\(#1052, A113\)\.$" % n, text), "OB%d-intended" % n,
               "OB%d is not listed under Intended changes with #1052" % n)
    expect("S311" in covered, "S311-row", "covered_by of OR49 does not name S311: %r" % covered)
    m = re.search(r"(?m)^### OB11 · OR11\n(Given: .+)\n(When: .+)\n(Then: .+)$", text)
    expect(m and "merge preflight for PR 43 with the squash method and head 1a2b3c4 passed" in m.group(1)
           and m.group(3) == "Then: next_action=merge; asks_human=false", "OB11",
           "OB11 must keep its heading and Then and state the passed preflight in its Given")
    expect(re.search(r"(?m)^- OB11 \(OR11\): .+\(#1052, A113\)\.$", text), "OB11-intended",
           "OB11 is not listed under Intended changes with #1052")
    i = text.find("## Release-branch merge (#1052)\n")
    j = text.find("## Promotion check by project state (#981)\n")
    expect(0 <= i < j, "section-place", "the #1052 section does not stand directly before #981's")


def s1189():
    """AC11: the #1052 pairs enter the #706 freeze chain directly before #981's link, and the chain composes
    the three files from the frozen base."""
    import runpy
    fx = ROOT / "test" / "fixtures"
    pair_path = fx / "backlog-1052-substitutions.json"
    raw = pair_path.read_text(encoding="utf-8")
    doc = json.loads(raw)
    expect(raw == json.dumps(doc, indent=2) + "\n" and list(doc) == ["changes"], "pair-file-shape",
           "backlog-1052-substitutions.json is not {\"changes\": ...} written as json.dumps(indent=2) plus a newline")
    paths = {"skills/role-contracts/ORCHESTRATOR.md": 1, "skills/role-contracts/orchestrator-rules.tsv": 1,
             "test/behavior/orchestrator-scenarios.md": 3}
    expect({p: len(v) for p, v in doc["changes"].items()} == paths, "pair-counts",
           "the pair file must change exactly %r" % paths)
    chain = (fx / "wip-706-substitutions.py").read_text(encoding="utf-8")
    expect(re.search(r"(?m)^AMENDMENTS_1052 = json\.loads\(Path\(__file__\)\.with_name\('backlog-1052-substitutions"
                     r"\.json'\)\.read_text\(\)\)\['changes'\]$", chain), "chain-loader",
           "wip-706-substitutions.py does not load AMENDMENTS_1052")
    expect("                   (1052, AMENDMENTS_1052),\n                   (981, AMENDMENTS_981))" in chain,
           "chain-place", "(1052, AMENDMENTS_1052) does not stand directly before #981's link, which stays last")
    try:
        mod = runpy.run_path(str(fx / "wip-706-substitutions.py"))
        base = json.loads((fx / "wip-706-substitutions.json").read_text())["base"]
        for path in paths:
            frozen = subprocess.run([REAL_GIT, "-C", str(ROOT), "show", base + ":" + path], env=clean_env(),
                                    capture_output=True, check=True).stdout
            expected = mod["controls"](path, frozen)
            actual = (ROOT / path).read_bytes()
            expect(actual == expected, "compose/" + path, "the file differs from the frozen base with the chain's "
                   "pairs applied (restore does not give the base)")
    except Exception as error:  # an assertion of the chain itself names the broken pair
        expect(False, "chain", "the #706 chain refuses: %r" % (error,))


def s1190():
    """AC12: the Codex instructions give the release preflight call; the generated copies are in sync."""
    ins = read("adapters/codex/INSTRUCTIONS.md")
    call = ".guardrails/source/merge-preflight.sh <n> --squash|--rebase|--merge --match-head-commit <head-sha>"
    for label, phrase in (("release-call", call),
                          ("same-method", "then merge with the same method and the same `--match-head-commit`"),
                          ("number-only", "the number-only call stays valid for every other merge"),
                          ("instruction-driven", "This is instruction-driven, not interception"),
                          ("sdg-only", "The guard enforces the release rule in spec-driven-guardrails only")):
        expect(norm(phrase) in norm(ins), label, "adapters/codex/INSTRUCTIONS.md does not say %r" % phrase)
    for rel in ("adapters/codex/AGENTS.md", "AGENTS.md"):
        expect(norm(call) in norm(read(rel)), "generated/" + rel, "%s does not carry the release call: regenerate it"
               % rel)
    p = subprocess.run([str(ROOT / "check-workflow-adapters.sh")], cwd=str(ROOT), env=clean_env(),
                       capture_output=True, text=True)
    expect(p.returncode == 0, "generator", "check-workflow-adapters.sh reports drift: %s" % tail(p.stdout + p.stderr))


# A138: the #1052 bullet and its indented and blank lines; the first other non-empty line ends it.
NOTICE_1052 = r"(?m)^- #1052:[^\n]*(?:\n(?: [^\n]*)?(?=\n|\Z))*"
PHRASES_1052 = ("`release/*` branch", "squash or rebase",
                "merge-preflight.sh <n> [--squash|--rebase|--merge] [--match-head-commit <sha>]",
                "Guard-bundle file changed: `hooks/git-guardrails`")


def notice_1052(log):
    """The failures of the #1052 notice in a CHANGELOG.md text, in any section, as (label, message)."""
    entries = re.findall(NOTICE_1052, log)
    if len(entries) != 1:
        return [("changelog-entry", "CHANGELOG.md must hold exactly one #1052 entry; found %d" % len(entries))]
    e = norm(entries[0])
    return [("changelog-" + phrase[:20], "the #1052 entry does not name %r" % phrase)
            for phrase in PHRASES_1052 if norm(phrase) not in e]


def notice_1052_controls(log):
    """A138: notice_1052 on changed in-memory copies of the real text."""
    def labels(text):
        return [label for label, _ in notice_1052(text)]

    entry = re.search(NOTICE_1052, log).group(0).rstrip()
    rest = log.replace(entry, "", 1)
    moved = rest.replace("\n## v", "\n## v99.0.0 — control (2000-01-01)\n\n" + entry + "\n\n## v", 1)
    expect(moved != rest and labels(moved) == [], "control-moved",
           "the entry under a release heading must pass: %r" % labels(moved))
    expect(labels(rest) == ["changelog-entry"], "control-removed", "a removed entry must fail: %r" % labels(rest))
    doubled = log + "\n## Control\n\n" + entry + "\n"
    expect(labels(doubled) == ["changelog-entry"], "control-doubled",
           "a second entry in another section must fail: %r" % labels(doubled))
    for phrase in PHRASES_1052:
        cut = re.sub(r"\s+".join(map(re.escape, phrase.split())), "", entry)
        outside = log.replace(entry, cut + "\n\nControl paragraph: " + phrase, 1)
        expect(labels(outside) == ["changelog-" + phrase[:20]], "control-outside-" + phrase[:20],
               "%r in the paragraph after the entry must not count: %r" % (phrase, labels(outside)))


def s1191():
    """AC12: merge-preflight.sh's usage text and header name the new arguments; CHANGELOG.md has one #1052 entry,
    in any section (#1151, A138)."""
    usage = ("usage: merge-preflight.sh <pr-number> [--squash|--rebase|--merge] [--match-head-commit <sha>]\n"
             "       <pr-number> is a positive integer. A merge into a release/* branch needs the method.\n")
    p = subprocess.run([str(ROOT / "merge-preflight.sh")], env=clean_env(), capture_output=True, text=True)
    expect(p.returncode == 2 and p.stdout == "" and p.stderr == usage, "usage",
           "merge-preflight.sh without arguments must print the two usage lines and exit 2; got exit %d, %r"
           % (p.returncode, p.stderr))
    header = []
    for line in read("merge-preflight.sh").split("\n")[1:]:
        if not line.startswith("#"):
            break
        header.append(line)
    header = "\n".join(header)
    expect("./merge-preflight.sh <pr-number> [--squash|--rebase|--merge] [--match-head-commit <sha>]" in header,
           "header", "the header comment does not give the usage with the method and the expected head")
    log = read("CHANGELOG.md")
    found = notice_1052(log)
    for label, message in found:
        expect(False, label, message)
    if not found:
        notice_1052_controls(log)


CANON_REPO = "github.com/tiesl/spec-driven-guardrails"
CANON_HOST = "github.com"
ORIGIN_REPO = "github.com/TiesL/spec-driven-guardrails"  # the origin's spelling, which A113 D19 no longer binds


def tip_lookups(r):
    """The tip lookups of the rule: `gh api repos/{owner}/{repo}/git/ref/heads/<branch>`, as (branch, GH_REPO, GH_HOST)."""
    return [(c["argv"][1].split("git/ref/heads/", 1)[1], c["GH_REPO"], c["GH_HOST"]) for c in r.calls
            if c["argv"][:1] == ["api"] and "git/ref/heads/" in c["argv"][1]]


def s1192():
    """A115 D8 (#1091), the end-to-end arm: an alias spelling of this repository is judged by the rule, whatever
    the selector, and every tip lookup of the rule runs under the canonical identity; an alias spelling of another
    repository is not judged and gives the main merge base's output."""
    g = graph("G1")
    proj = project(g)
    ids = g.ids()
    named = [g.c["M1"]]
    st = state_for(g)
    p = "TiesL/spec-driven-guardrails"
    scp = "git@github.com:%s.git" % p
    www = "https://www.github.com/" + p
    # Nine selectors that name this repository by an alias spelling: PR URL, -R, a GH_REPO= prefix, an inherited
    # GH_REPO. A115 reads each as this repository, so A113's rule judges it (decision 104 and A113 D2 tests 1-4).
    rows = (
        ("url-www", "gh pr merge %s/pull/41 --squash" % www, None),
        ("url-upper", "gh pr merge HTTPS://WWW.GITHUB.COM/%s/pull/41 --squash" % p, None),
        ("url-user-port-files", "gh pr merge https://user@WWW.github.com:443/%s/pull/41/files --squash" % p, None),
        ("-R-www", "gh pr merge 41 --squash -R www.github.com/" + p, None),
        ("-R-scp", "gh pr merge 41 --squash -R " + scp, None),
        ("-R-https-www", "gh pr merge 41 --squash -R " + www, None),
        ("prefix-scp", "GH_REPO=%s gh pr merge 41 --squash" % scp, None),
        ("inherited-scp", "gh pr merge 41 --squash", {"GH_REPO": scp}),
        ("inherited-https-www", "gh pr merge 41 --squash", {"GH_REPO": www}),
        # The PR number comes from the branch or the current branch: the rule's own list call resolves it.
        ("-R-www/no-target", "gh pr merge --squash -R www.github.com/" + p, None),
        ("-R-scp/branch", "gh pr merge feature/work --squash -R " + scp, None),
        ("inherited-https-www/no-target", "gh pr merge --squash", {"GH_REPO": www}),
    )
    for label, command, extra in rows:
        r = hook(proj, command, st, extra=extra)
        expect_ancestry(label, r, "squash", ids, named)
        tips = tip_lookups(r)
        expect(sorted(t[0] for t in tips) == sorted(["main", REL]) and
               all((t[1], t[2]) == (CANON_REPO, CANON_HOST) for t in tips),
               label, "the two tip lookups (main and %s) must run under GH_REPO=%s GH_HOST=%s (the canonical identity "
               "A115 gives this repository, A113 D19); got %r" % (REL, CANON_REPO, CANON_HOST, tips))
        if label.endswith(("/no-target", "/branch")):
            # The guard's own list call may run under the selector's spelling; the rule's runs under the canonical
            # identity, and no list call runs under the origin's spelling (the constant A113 D19 replaced).
            lists = [(c["GH_REPO"], c["GH_HOST"]) for c in r.calls
                     if c["argv"][:1] == ["api"] and c["argv"][1:2] == ["repos/{owner}/{repo}/pulls"]]
            expect((CANON_REPO, CANON_HOST) in lists and (ORIGIN_REPO, CANON_HOST) not in lists, label,
                   "the rule's PR-list call must run under GH_REPO=%s GH_HOST=%s and none under GH_REPO=%s; got %r"
                   % (CANON_REPO, CANON_HOST, ORIGIN_REPO, lists))
    # Three selectors that name another repository by an alias spelling: no release rule, the main merge base's
    # exit status, stdout, stderr and gh calls, with the lookups answering and with the PR lookup failing.
    other = "Example-Owner/other-repo"
    for st_label, state in (("ok", st), ("lookup-fails", state_for(g, fail=["pull"]))):
        for label, command, extra in (
                ("url-www-other", "gh pr merge https://www.github.com/%s/pull/41 --squash" % other, None),
                ("-R-www-other", "gh pr merge 41 --squash -R www.github.com/" + other, None),
                ("prefix-scp-other", "GH_REPO=git@github.com:%s.git gh pr merge 41 --squash" % other, None)):
            a = hook(proj, command, state, extra=extra)
            b = hook(proj, command, state, extra=extra, t=reft())
            same("%s/%s" % (label, st_label), a, b)
            expect([(c["argv"], c["GH_REPO"], c["GH_HOST"]) for c in a.calls] ==
                   [(c["argv"], c["GH_REPO"], c["GH_HOST"]) for c in b.calls], "%s/%s" % (label, st_label),
                   "the gh calls differ from the main merge base's guard: %r vs %r" % (a.calls, b.calls))
            expect(not tip_lookups(a), "%s/%s" % (label, st_label),
                   "the rule looked up a tip for another repository: %r" % tip_lookups(a))


def expect_canonical_release_reads(label, r, resolver=False):
    tips = tip_lookups(r)
    expect(sorted(tips) == sorted([(REL, CANON_REPO, CANON_HOST), ("main", CANON_REPO, CANON_HOST)]),
           label, "release tip reads must use the canonical repository; got %r" % tips)
    pulls = [c for c in r.calls if c["argv"][:2] == ["api", "repos/{owner}/{repo}/pulls/41"]]
    expect(any((c["GH_REPO"], c["GH_HOST"]) == (CANON_REPO, CANON_HOST) for c in pulls), label,
           "no canonical release read of PR 41: %r" % pulls)
    if resolver:
        lists = [c for c in r.calls if c["argv"][:2] == ["api", "repos/{owner}/{repo}/pulls"]]
        expect(any((c["GH_REPO"], c["GH_HOST"]) == (CANON_REPO, CANON_HOST) for c in lists), label,
               "no canonical release PR-list read: %r" % lists)


def s1193():
    """D20(a,b): the effective repository wins once, including empty and last local assignments."""
    g = graph("G1")
    proj, ids, st = project(g), g.ids(), state_for(g)
    sdg, foreign = "TiesL/spec-driven-guardrails", "Example-Owner/other-repo"
    command = "gh pr merge 41 --squash"
    scoped = (
        ("local-sdg-over-inherited-foreign", "GH_REPO=%s %s" % (sdg, command), foreign),
        ("empty-local-over-inherited-foreign", "GH_REPO='' " + command, foreign),
        ("last-local-sdg", "GH_REPO=%s GH_REPO=%s %s" % (foreign, sdg, command), foreign),
        ("last-local-empty", "GH_REPO=%s GH_REPO='' %s" % (foreign, command), foreign),
        ("unreadable-local", "GH_REPO=TiesL " + command, foreign),
        ("unreadable-inherited", command, "TiesL"),
        ("url-sdg-over-foreign", "GH_REPO=%s gh pr merge https://github.com/%s/pull/41 --squash"
         % (foreign, sdg), foreign),
        ("local-sdg-branch", "GH_REPO=%s gh pr merge feature/work --squash" % sdg, foreign),
        ("local-sdg-current", "GH_REPO=%s gh pr merge --squash" % sdg, foreign),
    )
    for mode in ("claude", "codex"):
        for name, cmd, inherited in scoped:
            label = mode + "/" + name
            r = hook(proj, cmd, st, mode=mode, extra={"GH_REPO": inherited})
            expect_ancestry(label, r, "squash", ids, [g.c["M1"]])
            expect_canonical_release_reads(label, r, resolver=name.endswith(("-branch", "-current")))
        for option in ("-R " + CANON_REPO, "-R" + CANON_REPO,
                       "--repo " + CANON_REPO, "--repo=" + CANON_REPO):
            label = mode + "/explicit/" + option
            r = hook(proj, "GH_REPO=%s %s %s" % (foreign, command, option), st,
                     mode=mode, extra={"GH_REPO": foreign})
            expect_ancestry(label, r, "squash", ids, [g.c["M1"]])
            expect_canonical_release_reads(label, r)
        for name, cmd, inherited in (
                ("local-foreign-over-inherited-sdg", "GH_REPO=%s %s" % (foreign, command), sdg),
                ("last-local-foreign", "GH_REPO=%s GH_REPO=%s %s" % (sdg, foreign, command), sdg),
                ("url-foreign-over-sdg", "GH_REPO=%s gh pr merge https://github.com/%s/pull/41 --squash"
                 % (sdg, foreign), sdg),
                ("explicit-foreign-over-sdg", "GH_REPO=%s %s -R %s" % (sdg, command, foreign), sdg)):
            label = mode + "/" + name
            extra = {"GH_REPO": inherited}
            r = hook(proj, cmd, st, mode=mode, extra=extra)
            old = hook(proj, cmd, st, mode=mode, extra=extra, t=reft())
            same(label, r, old)
            expect(r.calls == old.calls and not tip_lookups(r) and "release." not in r.err, label,
                   "foreign target changed the old calls or emitted release output: %r" % r.calls)
    # Preflight cannot express a shell-local assignment; its invocation environment can.
    for name, inherited in (("sdg", sdg), ("foreign", foreign), ("explicitly-cleared", "")):
        for args in (["41", "--squash"], ["41"]):
            label = "preflight/" + name + "/" + " ".join(args)
            extra = {"GH_REPO": inherited}
            r = preflight(proj, args, st, extra=extra)
            for mode in ("claude", "codex"):
                same(label + "/" + mode, r, hook(proj, "gh pr merge " + " ".join(args), st,
                                                mode=mode, extra=extra), "the equivalent hook invocation")
            if name == "foreign":
                # The old preflight only accepted the number. For the new method
                # interface compare the old hook's equivalent command (as S1184 does).
                old = preflight(proj, args, st, extra=extra, t=reft()) if len(args) == 1 else \
                    hook(proj, "gh pr merge " + " ".join(args), st, extra=extra, t=reft())
                same(label, r, old)
                expect(not tip_lookups(r), label, "foreign preflight read release tips")
            elif len(args) == 1:
                expect_refuse(label, r, "method", "PR #41")
            else:
                expect_ancestry(label, r, "squash", ids, [g.c["M1"]])
                expect_canonical_release_reads(label, r)


def expect_target_41(label, r, ids):
    targets = []
    for c in r.calls:
        args = c["argv"]
        if args[:2] in (["pr", "view"], ["pr", "checks"]):
            targets.append(args[2])
        elif args[:1] == ["api"]:
            m = re.fullmatch(r"repos/\{owner\}/\{repo\}/pulls/([0-9]+)(?:/commits)?", args[1])
            if m:
                targets.append(m[1])
            if "/compare/" in args[1]:
                expect(args[1].endswith("..." + ids["H"]), label,
                       "comparison used another PR's head: %r" % args)
    expect(targets and set(targets) == {"41"}, label,
           "all target-bearing gh calls must name PR 41; got %r" % targets)
    expect(all(v == "verify 41" for v in r.verify), label,
           "verifier judged another PR: %r" % r.verify)


def s1194():
    """D20(a): a clustered value option owns its operand before PR and repository selection."""
    body = "body-is-another-pr"
    for name in ("G1", "P1"):
        g = graph(name)
        proj, ids = project(g), g.ids()
        decoy = {"number": 42, "base": "main", "head": g.c["F"], "head_ref": body}
        st = state_for(g, other_prs=[decoy])
        # Positive fixture controls: the body really identifies a distinct, readable non-release PR.
        binary = str(make_bin("default") / "gh")
        listing = run(proj, [binary, "api", "repos/{owner}/{repo}/pulls", "--paginate"], st)
        pull = run(proj, [binary, "api", "repos/{owner}/{repo}/pulls/42", "--jq",
                          '.base.ref + "\t" + .head.sha'], st)
        if listing.rc != 0 or "42\t" + body not in listing.out.splitlines() or \
                pull.rc != 0 or pull.out != "main\t" + decoy["head"] + "\n":
            raise FixtureError("the cluster-body decoy is not independently resolvable as PR 42 into main")
        baseline = preflight(proj, ["41", "--squash"], st)
        if name == "G1":
            expect_ancestry(name + "/preflight", baseline, "squash", ids, [g.c["M1"]])
        else:
            expect_pass(name + "/preflight", baseline, "squash", ids)
        expect_target_41(name + "/preflight", baseline, ids)
        for mode in ("claude", "codex"):
            for label, args in (
                    ("separate-resolvable-body", "-sb %s 41" % body),
                    ("separate-unmatched-body", "-sb body-with-no-pr 41"),
                    ("attached-body", "-sb%s 41" % body),
                    ("option-looking-body", "-sb --merge 41"),
                    ("clustered-repo", "-sR %s 41" % CANON_REPO),
                    ("clustered-repo-and-body", "-sR %s -db %s 41" % (CANON_REPO, body))):
                label = name + "/" + mode + "/" + label
                r = hook(proj, "gh pr merge " + args, st, mode=mode)
                if name == "G1":
                    expect_ancestry(label, r, "squash", ids, [g.c["M1"]])
                else:
                    expect_pass(label, r, "squash", ids)
                same(label, r, baseline, "numbered squash preflight for PR 41")
                expect_target_41(label, r, ids)
                expect_canonical_release_reads(label, r)


def history_control(proj, ids, extra=None):
    """Direct real Git observation, independent of the guard and its wrapper."""
    env = clean_env()
    env.update(extra or {})
    bases = subprocess.run([REAL_GIT, "-C", str(proj), "merge-base", "--all", ids["H"], ids["M"]],
                           env=env, capture_output=True, text=True, check=True).stdout.split()
    contains = subprocess.run([REAL_GIT, "-C", str(proj), "merge-base", "--is-ancestor", ids["M"], ids["H"]],
                              env=env, capture_output=True).returncode
    return bases, contains


def s1195():
    """D20(c): committed ancestry is independent of replacements, grafts and inherited shallow metadata."""
    g = graph("G1")
    ids, st = g.ids(), state_for(g)
    pristine, replaced, grafted, inherited = [project(g) for _ in range(4)]
    original = ([ids["M"]], 0)
    if history_control(pristine, ids) != original:
        raise FixtureError("pristine G1 does not contain M as its best common ancestor")
    git("replace", ids["H"], g.c["w1"], cwd=replaced)
    graft = "%s %s\n" % (ids["H"], g.c["w1"])
    (grafted / ".git/info/grafts").write_text(graft)
    graft_file = SANDBOX / "inherited-grafts"
    graft_file.write_text(graft)
    rows = (("pristine", pristine, {}), ("replacement", replaced, {}), ("graft", grafted, {}),
            ("inherited-graft", inherited, {"GIT_GRAFT_FILE": str(graft_file)}))
    for label, proj, extra in rows[1:]:
        substituted = history_control(proj, ids, extra)
        if substituted != ([ids["B"]], 1):
            raise FixtureError("%s did not change merge-base M to B and containment 0 to 1: %r"
                               % (label, substituted))
        committed = history_control(proj, ids, {"GIT_NO_REPLACE_OBJECTS": "1", "GIT_GRAFT_FILE": os.devnull})
        if committed != original:
            raise FixtureError("%s changed the underlying committed G1 graph: %r" % (label, committed))
        print("CONTROL %s: merge-base %s -> %s; M-contained-in-H rc 0 -> 1; original reads restored"
              % (label, ids["M"], ids["B"]))
    false_shallow = SANDBOX / "false-shallow"
    false_shallow.write_text(ids["H"] + "\n")
    rows += (("inherited-false-shallow", project(g), {"GIT_SHALLOW_FILE": str(false_shallow)}),)
    baseline = preflight(pristine, ["41", "--squash"], st)
    for label, proj, extra in rows:
        for method in ("squash", "rebase", "merge"):
            results = [(mode, hook(proj, merge_cmd("--" + method), st, mode=mode, extra=extra))
                       for mode in ("claude", "codex")]
            results.append(("preflight", preflight(proj, ["41", "--" + method], st, extra=extra)))
            for caller, r in results:
                tag = label + "/" + method + "/" + caller
                if method == "merge":
                    expect_pass(tag, r, method, ids)
                    expect(not any(subcommand(c) in ("cat-file", "merge-base") or
                                   "--is-shallow-repository" in c for c in r.gitlog), tag,
                           "plain merge read local ancestry: %r" % r.gitlog)
                else:
                    expect_ancestry(tag, r, method, ids, [g.c["M1"]])
                    if method == "squash":
                        same(tag, r, baseline, "the pristine G1 refusal with identical H/B/M")
    p = graph("P1")
    ordinary = project(p)
    for mode in ("claude", "codex", "preflight"):
        for method in ("squash", "merge"):
            r = preflight(ordinary, ["41", "--" + method], state_for(p)) if mode == "preflight" else \
                hook(ordinary, merge_cmd("--" + method), state_for(p), mode=mode)
            expect_pass("P1/" + mode + "/" + method, r, method, p.ids())


# #1052 round 5, D157/D158: real config sources and cancellation applicability.
def release_base_reads(r):
    return [c for c in r.calls if c["argv"][:2] == ["api", "repos/{owner}/{repo}/pulls/41"]
            and c["argv"][-1] == '.base.ref + "\\t" + .head.sha'
            and (c["GH_REPO"], c["GH_HOST"]) == (CANON_REPO, CANON_HOST)]


def control_passed(label, before):
    if len(failures) == before:
        print("CONTROL " + label + ": PASS")


def s1196():
    """D157: config-command-only redirects cannot choose release applicability."""
    g = graph("G1")
    proj, ids, st = project(g), g.ids(), state_for(g)
    empty, foreign = SANDBOX / "config-empty", SANDBOX / "config-foreign"
    empty.write_text("")
    foreign.write_text('[remote "origin"]\n    url = ' + OTHER_URL + '\n')
    # Real Git proves this is a config-command redirect, with the checkout fixed.
    for name, config, want, rc in (("empty", empty, "", 1), ("foreign", foreign, OTHER_URL, 0)):
        env = dict(clean_env(), GIT_CONFIG=str(config))
        q = subprocess.run([REAL_GIT, "-C", str(proj), "config", "--get", "remote.origin.url"],
                           env=env, capture_output=True, text=True)
        if (q.returncode, q.stdout.strip()) != (rc, want) or git("config", "--get", "remote.origin.url", cwd=proj) != SDG_URL:
            raise FixtureError("alternate config did not redirect the real config query with origin unchanged")
        print("CONTROL real-config/%s: redirected rc=%d origin=%r; actual origin remains SDG" % (name, rc, want))
    # Controls run first, independently of decisive red rows.
    before = len(failures)
    for mode in ("claude", "codex", "preflight"):
        def invoke(project_path, extra=None):
            return preflight(project_path, ["41", "--squash"], st, extra=extra) if mode == "preflight" else \
                hook(project_path, merge_cmd("--squash"), st, mode=mode, extra=extra)
        ordinary = invoke(proj)
        expect_ancestry("control/G1/" + mode, ordinary, "squash", ids, [g.c["M1"]])
        for name, origin in (("foreign-checkout", OTHER_URL), ("unreadable-origin", "not-a-repository")):
            other = project(g, origin=origin)
            baseline = invoke(other)
            for config in (empty, foreign):
                r = invoke(other, {"GIT_CONFIG": str(config)})
                same("control/" + name + "/" + mode, r, baseline, "the ordinary real-config outcome")
                expect(r.calls == baseline.calls and not tip_lookups(r) and "release." not in r.err,
                       "control/" + name + "/" + mode, "changed foreign/unreadable config disposition")
        baseline = invoke(proj, {"GH_REPO": "Example-Owner/other-repo"})
        for config in (empty, foreign):
            r = invoke(proj, {"GIT_CONFIG": str(config), "GH_REPO": "Example-Owner/other-repo"})
            same("control/foreign-target/" + mode, r, baseline, "the genuine foreign-target outcome")
            expect(r.calls == baseline.calls and not tip_lookups(r), "control/foreign-target/" + mode,
                   "foreign target made release calls or changed existing calls")
    rewritten = project(g)
    git("config", "url.https://mirror.invalid/.insteadOf", "https://github.com/", cwd=rewritten)
    for mode in ("claude", "codex", "preflight"):
        r = preflight(rewritten, ["41", "--squash"], st) if mode == "preflight" else \
            hook(rewritten, merge_cmd("--squash"), st, mode=mode)
        expect(r.rc == 0 and not tip_lookups(r) and "release." not in r.err, "control/rewrite/" + mode,
               "a matching actual rewrite did not retain the unknown-origin disposition")
    p = graph("P1")
    for mode in ("claude", "codex", "preflight"):
        pp = project(p)
        r = preflight(pp, ["41", "--squash"], state_for(p)) if mode == "preflight" else \
            hook(pp, merge_cmd("--squash"), state_for(p), mode=mode)
        expect_pass("control/P1/" + mode, r, "squash", p.ids())
    control_passed("ordinary G1/P1, foreign checkout/target, unreadable origin, real matching rewrite", before)
    for mode in ("claude", "codex", "preflight"):
        rows = (("default", merge_cmd("--squash"), {}),
                ("inherited-sdg", merge_cmd("--squash"), {"GH_REPO": CANON_REPO}))
        if mode != "preflight":
            rows += (("explicit-sdg", merge_cmd("--squash -R " + CANON_REPO), {}),
                     ("branch", merge_cmd("--squash", "feature/work"), {}))
        for name, cmd, extra in rows:
            baseline = preflight(proj, ["41", "--squash"], st, extra=extra) if mode == "preflight" else \
                hook(proj, cmd, st, mode=mode, extra=extra)
            for config in (empty, foreign):
                label = mode + "/" + name + "/" + config.name
                env = dict(extra, GIT_CONFIG=str(config))
                r = preflight(proj, ["41", "--squash"], st, extra=env) if mode == "preflight" else \
                    hook(proj, cmd, st, mode=mode, extra=env)
                expect_ancestry(label, r, "squash", ids, [g.c["M1"]])
                same(label, r, baseline, "the ordinary config G1 refusal with identical H/B/M")
                expect_canonical_release_reads(label, r, resolver=name == "branch")
                expect(r.calls == baseline.calls, label, "alternate config changed the recorded gh calls")
    # The correction applies to P1 and the rewrite query, not only raw-origin reads.
    sdg_config = SANDBOX / "config-sdg-no-rewrite"
    sdg_config.write_text('[remote "origin"]\n    url = ' + SDG_URL + '\n')
    for mode in ("claude", "codex", "preflight"):
        pp = project(p)
        for config in (empty, foreign):
            r = preflight(pp, ["41", "--squash"], state_for(p), extra={"GIT_CONFIG": str(config)}) if mode == "preflight" else \
                hook(pp, merge_cmd("--squash"), state_for(p), mode=mode, extra={"GIT_CONFIG": str(config)})
            expect_pass("P1/" + mode + "/" + config.name, r, "squash", p.ids())
            expect_canonical_release_reads("P1/" + mode + "/" + config.name, r)
        # Alternate SDG origin without the actual matching rewrite must not enable release scope.
        baseline = preflight(rewritten, ["41", "--squash"], st) if mode == "preflight" else \
            hook(rewritten, merge_cmd("--squash"), st, mode=mode)
        r = preflight(rewritten, ["41", "--squash"], st, extra={"GIT_CONFIG": str(sdg_config)}) if mode == "preflight" else \
            hook(rewritten, merge_cmd("--squash"), st, mode=mode, extra={"GIT_CONFIG": str(sdg_config)})
        same("rewrite/" + mode, r, baseline, "the actual matching rewrite's skip")
        expect(r.calls == baseline.calls and not tip_lookups(r), "rewrite/" + mode,
               "alternate config hid the actual rewrite")


# D158 cancellation classification is separate from D159's plain-plus-valued method selection.
CANCEL_AMBIGUOUS = (
    "--squash --disable-auto --disable-auto=false",
    "--squash --disable-auto", "--disable-auto --rebase", "-m --disable-auto",
    "--disable-auto=false --squash", "--disable-auto=true", "--disable-auto=false",
    "--disable-auto --disable-auto", "--disable-auto=false --disable-auto",
    "--disable-auto --disable-auto=true", "--disable-auto=true --disable-auto=false --merge",
    # #1052 round 6: one bare cancellation with only a valued method, long and short.
    "--disable-auto --squash=true", "--disable-auto -s=true",
)
CANCEL_AUTO = ("--disable-auto --auto --squash", "--auto=false --disable-auto",
               "--disable-auto=false --auto=true --merge")
# The release.cancel wording confirmed by D160, as A113 D21's proposed hook delta words it (whitespace
# normalized; the same text is part of the refusal as the maintainer confirmed it).
CANCEL_WORDING = ("with unsupported cancellation flags",
                  "PR #%d targets '%s'." % (PR, REL),
                  "To cancel auto-merge, use one plain --disable-auto without a merge method or --auto.",
                  "To merge, remove all --disable-auto flags and name one plain merge method.")


def s1210():
    """D158: only one bare cancellation without method/auto intent exempts known release."""
    g = graph("G1")
    proj, ids, st = project(g), g.ids(), state_for(g)
    before = len(failures)
    for mode in ("claude", "codex"):
        cmd = merge_cmd("--disable-auto")
        r, old = hook(proj, cmd, st, mode=mode), hook(proj, cmd, st, mode=mode, t=reft())
        same("control/bare/" + mode, r, old)
        expect(r.calls == old.calls and r.verify == old.verify and not release_base_reads(r)
               and not tip_lookups(r) and "release." not in r.err, "control/bare/" + mode,
               "standalone bare cancellation changed calls or invoked the release rule")
        for args in ("--squash --body --disable-auto", "--squash --subject=--disable-auto=false",
                     "-sb--disable-auto", "--squash -- --disable-auto"):
            r = hook(proj, merge_cmd(args), st, mode=mode)
            expect_ancestry("control/data/" + mode + "/" + args, r, "squash", ids, [g.c["M1"]])
        expect_pass("control/plain-merge/" + mode, hook(proj, merge_cmd("--merge"), st, mode=mode), "merge", ids)
    usage = preflight(proj, [], st)
    for args in CANCEL_AMBIGUOUS + CANCEL_AUTO + ("--disable-auto",):
        r = preflight(proj, ["41"] + args.split(), st)
        same("control/preflight/" + args, r, usage, "the existing preflight usage refusal")
        expect(r.rc == 2 and not r.calls and not r.gitlog and not r.verify,
               "control/preflight/" + args, "preflight invoked the guard for unsupported cancellation syntax")
    control_passed("bare cancellation, operand/terminator ownership, plain merge, preflight usage", before)
    for mode in ("claude", "codex"):
        for args in CANCEL_AMBIGUOUS + CANCEL_AUTO:
            label = mode + "/" + args
            r = hook(proj, merge_cmd(args), st, mode=mode)
            if args in CANCEL_AUTO:
                expect_refuse(label, r, "auto")
                expect("release.cancel" not in r.err, label, "release.auto must keep priority over release.cancel")
            else:
                expect_refuse(label, r, "cancel", *CANCEL_WORDING)
            expect(len(release_base_reads(r)) == 1 and not tip_lookups(r) and not r.verify
                   and not any(c["argv"][:2] == ["pr", "view"] for c in r.calls), label,
                   "refusal must read the canonical PR base once, before tip/review/CI calls; got %r" % r.calls)
        # Existing up-to-date refusal remains first with unsupported cancellation and auto.
        for args in (CANCEL_AMBIGUOUS[0], CANCEL_AUTO[0]):
            behind = state_for(g, behind=3)
            r = hook(proj, merge_cmd(args), behind, mode=mode)
            old = hook(proj, merge_cmd(args), behind, mode=mode, t=reft())
            same("priority/behind/" + mode + "/" + args, r, old)
            expect(r.rc == 2 and "release.cancel" not in r.err and "release.auto" not in r.err
                   and not tip_lookups(r), "priority/behind/" + mode, "up-to-date refusal lost precedence")


def s1211():
    """D158: ambiguity cannot exempt an unknown base; established other bases stay unchanged."""
    g = graph("G1")
    proj = project(g)
    before = len(failures)
    for mode in ("claude", "codex"):
        for name, state in (("non-release", state_for(g, base="main")),
                            ("unknown", state_for(g, fail=["pull"])),
                            ("unreadable", state_for(g, fail=["pull_unreadable"]))):
            for args in ("--disable-auto", "--merge"):
                cmd = merge_cmd(args)
                r = hook(proj, cmd, state, mode=mode)
                old = hook(proj, cmd, state, mode=mode, t=reft())
                same("control/" + name + "/" + mode + "/" + args, r, old)
                if args == "--disable-auto":
                    expect(r.calls == old.calls and not release_base_reads(r) and not tip_lookups(r),
                           "control/bare/" + name + "/" + mode, "bare cancellation invoked release lookup")
            if name == "non-release":
                for args in CANCEL_AMBIGUOUS + CANCEL_AUTO:
                    r = hook(proj, merge_cmd(args), state, mode=mode)
                    old = hook(proj, merge_cmd(args), state, mode=mode, t=reft())
                    same("control/non-release/" + mode + "/" + args, r, old)
                    expect(not tip_lookups(r) and "release." not in r.err,
                           "control/non-release/" + mode, "established non-release PR reached release judgment")
    control_passed("known non-release streams, bare cancellation and unknown-base plain merge", before)
    # Include plain --merge: it cannot certify an ambiguous cancellation as exempt.
    rows = CANCEL_AMBIGUOUS + CANCEL_AUTO + ("--merge --disable-auto", "--merge --disable-auto=false")
    for mode in ("claude", "codex"):
        for name, state in (("lookup-fails", state_for(g, fail=["pull"])),
                            ("unreadable-answer", state_for(g, fail=["pull_unreadable"]))):
            for args in rows:
                label = name + "/" + mode + "/" + args
                r = hook(proj, merge_cmd(args), state, mode=mode)
                expect_refuse(label, r, "base-unknown")
                expect(len(release_base_reads(r)) == 1 and len(r.calls) == 1 and not r.verify,
                       label, "unknown base must stop after the canonical PR lookup; got %r" % r.calls)


def url_target_reads(label, r, ids):
    """D23: original URL arguments remain valid; numbered reads must stay on 41."""
    numbered = []
    for c in r.calls:
        args = c["argv"]
        if args[:1] == ["api"]:
            m = re.fullmatch(r"repos/\{owner\}/\{repo\}/pulls/([0-9]+)(?:/commits)?", args[1])
            if m:
                numbered.append(m[1])
            if "/compare/" in args[1]:
                expect(args[1].endswith("..." + ids["H"]), label,
                       "comparison used another PR's head: %r" % args)
        elif args[:2] in (["pr", "view"], ["pr", "checks"]) and args[2].isdigit():
            numbered.append(args[2])
    expect(numbered and set(numbered) == {"41"}, label,
           "numbered gh reads must identify only PR 41; got %r" % numbered)
    expect(all(v == "verify 41" for v in r.verify), label,
           "verifier judged another PR: %r" % r.verify)


def s1212():
    """D23: comment fragments have numbered/bare-URL ancestry parity, with a safe control."""
    url = "https://github.com/TiesL/spec-driven-guardrails/pull/41"
    targets = (("number", "41"), ("bare-url", url), ("files", url + "/files"),
               ("query", url + "?tab=overview"), ("fragment", url + "#issuecomment-1"))
    for name in ("G1", "P1"):
        g = graph(name)
        proj, ids, st = project(g), g.ids(), state_for(g)
        baseline = preflight(proj, ["41", "--squash"], st)
        if name == "G1":
            expect_ancestry(name + "/preflight", baseline, "squash", ids, [g.c["M1"]])
        else:
            expect_pass(name + "/preflight", baseline, "squash", ids)
        for mode in ("claude", "codex"):
            for form, target in targets:
                label = name + "/" + mode + "/" + form
                before = len(failures)
                r = hook(proj, merge_cmd("--squash", shlex.quote(target)), st, mode=mode)
                if name == "G1":
                    expect_ancestry(label, r, "squash", ids, [g.c["M1"]])
                else:
                    expect_pass(label, r, "squash", ids)
                same(label, r, baseline, "numbered squash preflight for PR 41")
                expect_canonical_release_reads(label, r)
                url_target_reads(label, r, ids)
                if form != "fragment":
                    control_passed(label, before)


def s1213():
    """D23: suffix PR text cannot replace the URL path's PR, in either direction."""
    g = graph("G1")
    proj = project(g)
    url = "https://github.com/TiesL/spec-driven-guardrails/pull/41"
    tails = (("query", "?next=/pull/42"), ("fragment", "#see=/pull/42"),
             ("path", "/files/pull/42"))
    for reverse in (False, True):
        ids = g.ids()
        if reverse:
            ids["H"] = g.c["w1"]  # real safe work commit before the main import
        decoy = {"number": 42, "base": REL if reverse else "main",
                 "head": g.ids()["H"] if reverse else g.c["F"], "head_ref": "decoy-42"}
        st = state_for(g, head=ids["H"], other_prs=[decoy])
        name = "safe41-unsafe42" if reverse else "unsafe41-main42"
        before = len(failures)
        binary = str(make_bin("default") / "gh")
        for p in (st["pr"], decoy):
            # Independent reads and real objects prevent missing-decoy/invalid-SHA reds.
            direct = run(proj, [binary, "api", "repos/{owner}/{repo}/pulls/" + str(p["number"]),
                                "--jq", '.base.ref + "\t" + .head.sha'], st)
            if direct.rc != 0 or direct.out != p["base"] + "\t" + p["head"] + "\n" or \
                    git("cat-file", "-t", p["head"], cwd=proj) != "commit":
                raise FixtureError(name + ": PR %s is not independently readable with a real head" % p["number"])
        baseline = preflight(proj, ["41", "--squash"], st)
        if reverse:
            expect_pass(name + "/preflight", baseline, "squash", ids)
        else:
            expect_ancestry(name + "/preflight", baseline, "squash", ids, [g.c["M1"]])
        for mode in ("claude", "codex"):
            decoy_result = hook(proj, merge_cmd("--squash", "42"), st, mode=mode)
            if reverse:
                expect_refuse(name + "/" + mode + "/decoy", decoy_result, "ancestry", "PR #42", decoy["head"])
                expect(imported(decoy_result) == [g.c["M1"]], name + "/" + mode + "/decoy",
                       "the unsafe decoy must independently expose M1")
            else:
                expect(decoy_result.rc == 0 and not pass_lines(decoy_result) and "release." not in decoy_result.err,
                       name + "/" + mode + "/decoy", "the main-bound decoy must pass older gates: %r" % decoy_result)
        control_passed(name + "/readable-decoys-and-numbered-verdicts", before)
        for mode in ("claude", "codex"):
            for form, suffix in tails:
                label = name + "/" + mode + "/" + form
                r = hook(proj, merge_cmd("--squash", shlex.quote(url + suffix)), st, mode=mode)
                if reverse:
                    expect_pass(label, r, "squash", ids)
                else:
                    expect_ancestry(label, r, "squash", ids, [g.c["M1"]])
                same(label, r, baseline, "numbered squash preflight for PR 41")
                expect_canonical_release_reads(label, r)
                url_target_reads(label, r, ids)

    # A first-substring repair would read owner pull / repository 42 as PR 42.
    foreign = project(g, origin="https://github.com/pull/42.git")
    st, ids = state_for(g), g.ids()
    for mode in ("claude", "codex"):
        before = len(failures)
        r = hook(foreign, merge_cmd("--squash", "https://github.com/pull/42/pull/41/files"), st, mode=mode)
        baseline = hook(foreign, merge_cmd("--squash"), st, mode=mode)
        expect(r.rc == 0 and "release." not in r.err and not tip_lookups(r), mode + "/owner-pull",
               "foreign owner-pull URL must pass without release judgment: %r" % r)
        same(mode + "/owner-pull", r, baseline, "foreign numbered PR 41")
        url_target_reads(mode + "/owner-pull", r, ids)
        control_passed(mode + "/owner-pull-numeric-repository", before)
        for name, target in (("partial-number", url.replace("/41", "/41x")),
                             ("pseudo-url", "not-a-url/pull/41")):
            r = hook(proj, merge_cmd("--squash", shlex.quote(target)), st, mode=mode)
            expect_refuse(mode + "/" + name, r, "base-unknown")
            expect(not r.calls and not r.verify, mode + "/" + name,
                   "unresolved target must stop before any gh/verifier read; got %r, %r" % (r.calls, r.verify))


def s1278():
    """#1119: a trailing line feed makes the expected head text that is not the head; the exact head in either
    letter case stays accepted. P1 has no imported ancestry, so only the head operand decides."""
    g = graph("P1")
    proj = project(g)
    ids, st = g.ids(), state_for(g)
    h = ids["H"]

    def entries(head):
        yield "hook", hook(proj, merge_cmd("--squash --match-head-commit " + shlex.quote(head)), st)
        yield "hook-equals", hook(proj, merge_cmd("--squash " + shlex.quote("--match-head-commit=" + head)), st)
        yield "merge-only", hook(proj, merge_cmd("--squash --match-head-commit " + shlex.quote(head)), st,
                                 mode="codex")
        yield "preflight", preflight(proj, [str(PR), "--squash", "--match-head-commit", head], st)

    for name, head in (("lower", h), ("upper", h.upper())):
        for entry, r in entries(head):
            expect_pass("exact-%s/%s" % (name, entry), r, "squash", ids)
    for name, head in (("line-feed", h + "\n"), ("upper-line-feed", h.upper() + "\n"),
                       ("two-line-feeds", h + "\n\n")):
        for entry, r in entries(head):
            expect_refuse("%s/%s" % (name, entry), r, "head")


def main():
    fn = globals().get("s%d" % SCEN)
    if fn is None:
        print("unknown scenario %d" % SCEN, file=sys.stderr)
        return 2
    try:
        fn()
    except FixtureError as error:
        failures.append("S%d/fixture: %s" % (SCEN, error))
    for f in failures:
        print("    FAIL: " + f, file=sys.stderr)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""S1141-S1150: host aliases and URL-form repository selectors in the merge guard
(#1091; A115 D9; PRD F8 "Host aliases and repository URLs").

Usage: python3 -I merge-alias-1091.py <repo root> <scenario number>
Needs $SANDBOX (test/lib.sh sandbox_create). Prints `FAIL:` lines to stderr and
exits 1 on any failure.

Seams (A115 D9):

* Interface Seam (S1141-S1146): `merge_repository_identity` and
  `sdg_merge_repository`, cut out of hooks/git-guardrails (every line from the
  `name() {` line to the first line that starts with `}`) and sourced in bash
  with `workdir` set to a fixture repository that has only `remote.origin.url`.
  Every GH_* variable is cleared unless a row sets GH_HOST or GH_REPO, git
  reads no global or system configuration, and the only `gh` on PATH records
  its call and exits 97, so "no gh call" is asserted, never assumed. The private
  Python functions of the identity Module are never called.
* Hook Seam (S1145-S1148): the hook's stdin JSON (Claude), `--merge-only`
  (Codex) and `merge-preflight.sh 41`, with a fake `gh` that logs argv,
  GH_REPO and GH_HOST per call and answers only the reads the merge checks make.
* SDG Seam (S1144, S1146, S1148, S1149): the same, with an `origin` that names
  spec-driven-guardrails and a copy of the guard layout whose
  local-macos-evidence.sh is a stub that logs each `verify` call and returns a
  fixed verdict (as test/fixtures/lme-858.py does for S928).
"""
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
from pathlib import Path

HEAD = "1" * 40
SDG = ("TiesL", "spec-driven-guardrails")
EXO = ("Example-Owner", "Guard-Fixture")
SDG_ORIGIN = "https://github.com/TiesL/spec-driven-guardrails.git"
EXO_ORIGIN = "https://github.com/Example-Owner/Guard-Fixture.git"
ALLOW = ("bash", "sh", "env", "git", "python3", "dirname", "mktemp", "rm", "cat", "grep", "sed",
         "awk", "sort", "tr", "head", "date", "readlink")
BLOCKED = ("verdict=blocked\ncode=record.digest\nwaiter=stop\nreason=stub verdict for 1091\n", 5)
GREEN = ("verdict=hosted-green\ncode=hosted.green\nwaiter=stop\nreason=all checks green\n", 0)


def fake_gh():
    """The only gh the hook sees. Answers the merge checks' reads for PR 41; anything else is a
    fixture error (exit 97), never a network call."""
    state = json.loads(Path(os.environ["FX1091_STATE"]).read_text())
    args = sys.argv[2:]
    with open(os.environ["FX1091_CALLS"], "a") as log:
        log.write(json.dumps({"argv": args, "GH_REPO": os.environ.get("GH_REPO"),
                              "GH_HOST": os.environ.get("GH_HOST")}) + "\n")
    jq = args[args.index("--jq") + 1] if "--jq" in args else ""
    out = None
    if args[:2] == ["pr", "view"] and args[3:] == ["--json", "comments,headRefOid"]:
        marker = "" if state["kind"] == "missing" else "<!-- pre-merge-review:done sha=%s -->" % HEAD
        out = json.dumps({"headRefOid": HEAD, "comments": [{"body": marker}]})
    elif args[:2] == ["pr", "checks"] and args[3:] == ["--json", "bucket,name"]:
        out = json.dumps([{"name": "ci-1091", "bucket": "pass"}])
    elif args and args[0] == "api":
        endpoint = args[1]
        if "/compare/" in endpoint and jq == ".behind_by":
            out = "0"
        elif endpoint.endswith("/pulls/41"):
            if jq.startswith(".base.ref"):
                out = "main\t" + HEAD
            elif "title" in jq and "body" in jq:
                out = "Fixture PR\x01Fixture body\x03"
        elif endpoint.endswith("/pulls/41/commits"):
            out = HEAD + "\x01Fixture change\x02"
    if out is None:
        with open(os.environ["FX1091_ERRORS"], "a") as errors:
            errors.write(json.dumps(args) + "\n")
        print("unhandled fake gh request", file=sys.stderr)
        sys.exit(97)
    print(out)


class Result:
    def __init__(self, rc, out, err, calls, verify=None):
        self.rc, self.out, self.err, self.calls, self.verify = rc, out, err, calls, verify or []


failures = []
runs = 0
SCEN = 0
ROOT = Path()
SANDBOX = Path()
FNS = FN_BIN = HOOK_BIN = None
_counter = [0]


def expect(ok, label, message):
    if not ok:
        failures.append("S%d/%s: %s" % (SCEN, label, message))
    return ok


def clean_env():
    env = dict(os.environ)
    for key in list(env):
        if key.startswith(("CLAUDE_WORKFLOW_", "GH_", "FX1091_")) or key in ("GITHUB_TOKEN", "workdir"):
            env.pop(key)
    env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull, PYTHONDONTWRITEBYTECODE="1")
    return env


def make_bin(name, gh_text):
    d = SANDBOX / name
    d.mkdir()
    for n in ALLOW:
        path = shutil.which(n)
        if path:
            (d / n).symlink_to(path)
    gh = d / "gh"
    gh.write_text(gh_text)
    gh.chmod(0o755)
    return d


def project(origin):
    _counter[0] += 1
    d = SANDBOX / ("project %d with spaces" % _counter[0])
    d.mkdir()
    env = clean_env()
    subprocess.run(["git", "init", "-q", str(d)], env=env, check=True)
    if origin is not None:
        subprocess.run(["git", "-C", str(d), "config", "--local", "remote.origin.url", origin], env=env, check=True)
    return d


def extract_functions():
    """The two Bash functions, as C3's awk ranges cut them: from `name() {` to the first line that
    starts with `}`."""
    lines = (ROOT / "hooks" / "git-guardrails").read_text().splitlines(keepends=True)
    out, active, seen = [], False, set()
    for line in lines:
        m = re.match(r"(merge_repository_identity|sdg_merge_repository)\(\) \{", line)
        if m:
            active = True
            seen.add(m[1])
        if active:
            out.append(line)
            if line.startswith("}"):
                active = False
    expect(seen == {"merge_repository_identity", "sdg_merge_repository"} and not active, "fixture",
           "could not cut both functions out of hooks/git-guardrails: " + repr(sorted(seen)))
    path = SANDBOX / "functions.sh"
    path.write_text("".join(out))
    return path


def envdesc(extra):
    return "".join(" %s=%s" % kv for kv in sorted((extra or {}).items()))


def fn(proj, name, arg, extra=None):
    global runs
    runs += 1
    calls = SANDBOX / "fn-calls"
    calls.write_text("")
    env = clean_env()
    env.update(PATH=str(FN_BIN), workdir=str(proj), FX1091_CALLS=str(calls))
    env.update(extra or {})
    p = subprocess.run([shutil.which("bash"), "-c", '. "$1"; "$2" "$3"', "x", str(FNS), name, arg],
                       env=env, capture_output=True, text=True)
    return Result(p.returncode, p.stdout.rstrip("\n"), p.stderr, calls.read_text().splitlines())


def got(r):
    text = ("%r (exit %d)" % (r.out, r.rc)) if r.out else ("no output (exit %d)" % r.rc)
    if r.err:
        text += ", stderr " + repr(r.err)
    if r.calls:
        text += ", gh calls " + repr(r.calls)
    return text


def identity(label, proj, value, want, extra=None):
    """want: an identity string, "different", or None for unknown (exit 1, no output)."""
    r = fn(proj, "merge_repository_identity", value, extra)
    ok = (not r.calls and not r.err and
          ((want is None and r.rc == 1 and not r.out) or (want is not None and r.rc == 0 and r.out == want)))
    expect(ok, label, "merge_repository_identity %r%s must give %s; got %s" % (
        value, envdesc(extra), "unknown (exit 1, no output)" if want is None else "%r (exit 0)" % want, got(r)))


def sdg_repository(label, proj, target, want, extra=None):
    r = fn(proj, "sdg_merge_repository", target, extra)
    ok = not r.calls and not r.err and r.rc == 0 and r.out == want
    expect(ok, label, "sdg_merge_repository %r%s must give %r (exit 0); got %s" % (target, envdesc(extra), want, got(r)))


def tree(name, verdict):
    """A copy of the guard layout whose verifier is a stub that logs its argv and answers `verdict`."""
    d = SANDBOX / name
    (d / "hooks").mkdir(parents=True)
    for f in (ROOT / "hooks").iterdir():
        if f.is_file():
            shutil.copy2(f, d / "hooks" / f.name)
    for f in ("lib", "skills"):
        (d / f).symlink_to(ROOT / f)
    shutil.copy2(ROOT / "merge-preflight.sh", d / "merge-preflight.sh")
    log = SANDBOX / (name + ".verify-log")
    text, rc = verdict
    stub = d / "local-macos-evidence.sh"
    stub.write_text("#!/bin/sh\nprintf '%%s\\n' \"$*\" >> %s\n[ \"$1\" = verify ] || exit 2\nprintf '%%s' %s\nexit %d\n"
                    % (shlex.quote(str(log)), shlex.quote(text), rc))
    stub.chmod(0o755)
    return d, log


def hook(proj, command, kind="missing", where=None, mode="claude", extra=None):
    """Run the guard on `command`. where: (tree dir, verify log) or None for the repository itself."""
    global runs
    runs += 1
    root, vlog = where or (ROOT, None)
    env = clean_env()
    env.update(PATH=str(HOOK_BIN), FX1091_STATE=str(SANDBOX / "state"), FX1091_CALLS=str(SANDBOX / "calls"),
               FX1091_ERRORS=str(SANDBOX / "errors"))
    env.update(extra or {})
    (SANDBOX / "state").write_text(json.dumps({"kind": kind}))
    for name in ("calls", "errors"):
        (SANDBOX / name).write_text("")
    if vlog is not None and vlog.exists():
        vlog.unlink()
    payload = json.dumps({"hook_event_name": "PreToolUse", "tool_name": "Bash", "cwd": str(proj),
                          "tool_input": {"command": command}})
    argv = [str(root / "hooks" / "git-guardrails")]
    if mode == "codex":
        argv.append("--merge-only")
    elif mode == "preflight":
        argv = [str(root / "merge-preflight.sh"), "41"]
    p = subprocess.run(argv, cwd=str(proj), env=env, input=payload, capture_output=True, text=True, timeout=180)
    calls = [json.loads(l) for l in (SANDBOX / "calls").read_text().splitlines()]
    errors = (SANDBOX / "errors").read_text()
    expect(not errors, "fixture", "fake gh received an unsupported request: " + errors)
    verify = vlog.read_text().splitlines() if vlog is not None and vlog.exists() else []
    return Result(p.returncode, p.stdout, p.stderr, calls, verify)


def merge(origin_dir, flag_value, extra_args="", **kw):
    return hook(origin_dir, "gh pr merge 41 --squash -R " + shlex.quote(flag_value) + extra_args, **kw)


def hook_got(r):
    first = r.err.strip().splitlines()[0] if r.err.strip() else ""
    return "exit %d, stdout %r, stderr %r, %d gh calls, verify calls %r" % (
        r.rc, r.out, (first[:90] + "...") if len(first) > 90 or r.err.strip().count("\n") else first,
        len(r.calls), r.verify)


def same_as(label, ref, r, canon, what):
    """r gives the verdict of `ref` (the canonical-host run), and every gh call is bound to `canon`."""
    ok = (r.rc == ref.rc and r.out == ref.out and r.err == ref.err and bool(r.calls) and
          all(c["GH_REPO"] == canon and c["GH_HOST"] == "github.com" for c in r.calls))
    bound = sorted(set((c["GH_REPO"], c["GH_HOST"]) for c in r.calls))
    expect(ok, label, "%s must give the canonical host's verdict (%s) with every gh call under GH_REPO=%s "
           "GH_HOST=github.com; got %s, gh calls bound to %r" % (what, hook_got(ref), canon, hook_got(r), bound))


def canon(o):
    return "github.com/%s/%s" % (o[0].lower(), o[1].lower())


def OR(o):
    return "%s/%s" % o


# ---------------------------------------------------------------------------------------------
# Value tables (the oracle of #1091 AC1, AC2, AC6, AC7)
# ---------------------------------------------------------------------------------------------

def host_aliases(o):
    return ["github.com/" + OR(o), "www.github.com/" + OR(o), "WWW.GitHub.COM/" + OR(o),
            "api.github.com/" + OR(o), "foo.github.com/" + OR(o)]


GH_HOST_ALIASES = ("www.github.com", "API.GITHUB.COM", "foo.github.com")


def url_d116(o):
    r = OR(o)
    return ["https://www.github.com/" + r, "https://GitHub.com:443/%s.git" % r, "http://API.github.com/%s/" % r,
            "https://user:pw@github.com/" + r, "git@github.com:%s.git" % r, "git@WWW.GitHub.com:" + r,
            "ssh://git@www.github.com/" + r, "ssh://git@WWW.github.com:22/%s.git" % r]


def url_d117_schemes(o):
    r = OR(o)
    return ["git://github.com/" + r, "git://www.github.com:9418/%s.git/" % r, "git+ssh://git@github.com/" + r,
            "git+https://user@WWW.github.com:443/" + r]


def url_d117_tails(o):
    r = OR(o)
    return ["https://github.com/%s?tab=readme-ov-file" % r, "https://github.com/%s/?x" % r,
            "https://github.com/%s.git?x" % r, "https://github.com/%s#f" % r, "ssh://git@github.com/%s?x" % r,
            "git@github.com:%s?x" % r, "git@github.com:%s#f" % r]


def all_selectors(o):
    return url_d116(o) + url_d117_schemes(o) + url_d117_tails(o)


def spoofs(o):
    r = OR(o)
    return ["other.example/" + r, "github.com.evil.example/" + r, "evilgithub.com/" + r, "www.other.example/" + r,
            "github.com/Someone/" + o[1], "github.com/%s/another" % o[0],
            "https://www.other.example/" + r, "https://github.com.evil.example/" + r, "git@other.example:%s.git" % r,
            "git://other.example/" + r, "git://github.com.evil.example/" + r, "git+ssh://git@evilgithub.com/" + r,
            "git://github.com@evil.example/" + r, "https://github.com@evil.example/" + r,
            "https://github.com.evil.example/%s#github.com/%s" % (r, r)]


def unreadable(o):
    r = OR(o)
    return ["github.com:443/" + r, "github.com./" + r, "ftp://github.com/" + r, "github.com/Too/Many/Parts",
            "nonsense", "",
            "https://github.com/" + o[0], "https://github.com/%s/extra" % r, "git@github.com:" + o[0],
            "https://github.com/%s/%s%%2Egit" % o, "https://github.com/%%54%s/%s" % (o[0][1:], o[1]),
            "https://github.com/%s%%2F%s" % o, "https://github.com//" + r, "https://github.com/%s//" % r,
            "git@github.com:/" + r,
            "git+http://github.com/" + r, "svn://github.com/" + r, "GIT://github.com/" + r,
            "https://github.com?/" + r, "https://github.com#/" + r, "https://other.example/x?github.com/" + r,
            "github.com/%s?x=1" % r, "%s?x=1" % r]


def sdg_pr_urls():
    p = OR(SDG)
    return ["https://www.github.com/%s/pull/41" % p, "HTTPS://WWW.GITHUB.COM/%s/pull/41/files" % p,
            "http://www.github.com/%s/pull/41" % p, "https://api.github.com/%s/pull/41" % p,
            "https://github.com:443/%s/pull/41" % p, "https://www.github.com:443/%s/pull/41" % p,
            "https://user@github.com/%s/pull/41" % p]


def sdg_gh_repos():
    p = OR(SDG)
    return ["www.github.com/" + p, "https://www.github.com/" + p, "https://github.com:443/%s.git" % p,
            "git@github.com:%s.git" % p, "git://github.com/" + p, "git+ssh://git@github.com/" + p,
            "git+https://github.com/%s.git" % p, "https://github.com/%s?tab=readme-ov-file" % p]


def sdg_malformed_pr_urls():
    p = OR(SDG)
    return ["https://github.com/%s.git/pull/41/x?y" % p, "ftp://github.com/%s/pull/41" % p,
            "https://github.com/pull/41", "github.com/%s/pull/41" % p, "https://github.com/%s?x/pull/41" % p]


# ---------------------------------------------------------------------------------------------
# Scenarios
# ---------------------------------------------------------------------------------------------

def s1141():
    """AC1 (hosts): short forms, GH_HOST, generic www. removal and *.ghe.com folding."""
    for o in (SDG, EXO):
        proj, tag = project("https://github.com/%s.git" % OR(o)), o[0]
        for v in host_aliases(o):
            identity("alias-host/" + tag, proj, v, canon(o))
        for h in GH_HOST_ALIASES:
            identity("gh-host/" + tag, proj, OR(o), canon(o), {"GH_HOST": h})
    p = project("https://enterprise.example/%s.git" % OR(EXO))
    for v in ("www.enterprise.example/" + OR(EXO), "https://www.enterprise.example:8443/" + OR(EXO)):
        identity("www-other-host", p, v, "enterprise.example/example-owner/guard-fixture")
    p = project("https://acme.ghe.com/%s.git" % OR(EXO))
    for v in ("api.acme.ghe.com/", "www.acme.ghe.com/", "acme.ghe.com/"):
        identity("ghe-tenant", p, v + OR(EXO), "acme.ghe.com/example-owner/guard-fixture")


def s1142():
    """AC1 (D116, D117 selector forms), both origins."""
    for o in (SDG, EXO):
        proj = project("https://github.com/%s.git" % OR(o))
        for v in url_d116(o):
            identity("url-ssh-form/" + o[0], proj, v, canon(o))
        for v in url_d117_schemes(o):
            identity("d117-scheme/" + o[0], proj, v, canon(o))
        for v in url_d117_tails(o):
            identity("d117-tail/" + o[0], proj, v, canon(o))


def s1143():
    """AC2: sdg_merge_repository for PR URL targets and GH_REPO values, origin SDG."""
    proj = project(SDG_ORIGIN)
    p = OR(SDG)
    sdg_repository("control/number", proj, "41", "sdg")
    sdg_repository("control/canonical-url", proj, "https://github.com/%s/pull/41" % p, "sdg")
    for v in (p, "tiesl/spec-driven-guardrails", "github.com/" + p, "https://github.com/" + p):
        sdg_repository("control/gh-repo", proj, "41", "sdg", {"GH_REPO": v})
    for t in sdg_pr_urls():
        sdg_repository("pr-url", proj, t, "sdg")
    for v in sdg_gh_repos():
        sdg_repository("gh-repo", proj, "41", "sdg", {"GH_REPO": v})
    for t in ("https://www.other.example/%s/pull/41" % p, "https://github.com/Other-Owner/other-repo/pull/7",
              "http://github.com/Other-Owner/other-repo/pull/7"):
        sdg_repository("other/pr-url", proj, t, "other")
    for v in ("Example-Owner/other-repo", "https://www.other.example/" + p, "git@other.example:%s.git" % p):
        sdg_repository("other/gh-repo", proj, "41", "other", {"GH_REPO": v})


def s1144():
    """AC5: an alias host on the origin side is the same repository (function and SDG hook)."""
    p = OR(SDG)
    want = canon(SDG)
    where = tree("s1144-blocked", BLOCKED)
    for origin in ("https://www.github.com/%s.git" % p, "git@www.github.com:%s.git" % p,
                   "https://api.github.com/%s.git" % p):
        proj = project(origin)
        identity("origin-alias/" + origin.split(":")[0], proj, "github.com/" + p, want)
        for command in ("gh pr merge 41 --squash -R github.com/" + p, "gh pr merge 41 --squash"):
            r = hook(proj, command, kind="pass", where=where)
            expect(r.rc == 2 and r.verify == ["verify 41"] and "record.digest" in r.err and bool(r.calls),
                   "origin-alias-hook",
                   "origin %s, `%s`: the clone is spec-driven-guardrails, so every check runs and the A88 "
                   "verifier decides (exit 2, `verify 41`, record.digest); got %s" % (origin, command, hook_got(r)))
    proj = project(SDG_ORIGIN)
    for command in ("gh pr merge 41 --squash -R github.com/" + p, "gh pr merge 41 --squash"):
        r = hook(proj, command, kind="pass", where=where)
        expect(r.rc == 2 and r.verify == ["verify 41"] and "record.digest" in r.err, "control/canonical-origin",
               "canonical origin, `%s`: expected `verify 41` and exit 2; got %s" % (command, hook_got(r)))


def s1145():
    """AC6: different repositories stay different (function, sdg_merge_repository, hook)."""
    proj = project(EXO_ORIGIN)
    for v in spoofs(EXO):
        identity("different", proj, v, "different")
    for h in ("evilgithub.com", "github.com.evil.example"):
        identity("different/gh-host", proj, OR(EXO), "different", {"GH_HOST": h})
    identity("tail-supplies-no-path", proj, "https://other.example/x?github.com/" + OR(EXO), None)
    sdg_repository("other/pr-url", project(SDG_ORIGIN), "https://www.other.example/%s/pull/41" % OR(SDG), "other")
    for v in spoofs(EXO):
        r = merge(proj, v)
        expect(r.rc == 0 and not r.out and not r.err and not r.calls, "hook/different",
               "-R %r names another repository: the allow of #593 stays (exit 0, no warning, no gh call); got %s"
               % (v, hook_got(r)))
    r = merge(proj, "https://other.example/x?github.com/" + OR(EXO))
    lower = r.err.lower()
    expect(r.rc == 0 and not r.calls and "identity" in lower and "skip" in lower, "hook/tail-supplies-no-path",
           "a tail that leaves no path is unknown: warn and skip, no gh call; got " + hook_got(r))


def s1146():
    """AC7: an unreadable spelling stays unknown, never different (function, hook, SDG refusals)."""
    for o in (SDG, EXO):
        proj = project("https://github.com/%s.git" % OR(o))
        for v in unreadable(o):
            identity("unknown/" + o[0], proj, v, None)
    sdg = project(SDG_ORIGIN)
    for t in sdg_malformed_pr_urls():
        sdg_repository("malformed-pr-url", sdg, t, "unknown")
    proj = project(EXO_ORIGIN)
    for v in unreadable(EXO):
        r = merge(proj, v)
        lower = r.err.lower()
        expect(r.rc == 0 and not r.out and not r.calls and "warn" in lower and "identity" in lower and
               "skip" in lower and "merge" in lower and "check" in lower, "hook/-R-unknown",
               "-R %r is unknown: exit 0, the identity warning, no gh call; got %s" % (v, hook_got(r)))
    where = tree("s1146-green", GREEN)
    # A plain --merge, because since decision 104 any other form (a squash, a rebase or no method) stops earlier
    # with release.base-unknown for a PR URL that cannot be resolved (A113 D24); only a plain --merge reaches A88's
    # guard.pr-number refusal asserted here.
    for t in sdg_malformed_pr_urls():
        r = hook(sdg, "gh pr merge --merge %s" % shlex.quote(t), kind="pass", where=where)
        expect(r.rc == 2 and "guard.pr-number" in r.err and not r.verify, "sdg/pr-url",
               "SDG, PR URL target %r cannot be identified: exit 2 with guard.pr-number, no verify run; got %s"
               % (t, hook_got(r)))
    p = OR(SDG)
    for v in ("https://github.com//" + p, "https://github.com/%s%%2Egit" % p, "git@github.com:/" + p,
              "GIT://github.com/" + p, "github.com:443/" + p):
        r = hook(sdg, "gh pr merge 41 --squash", kind="pass", where=where, extra={"GH_REPO": v})
        expect(r.rc == 2 and "guard.pr-number" in r.err and not r.verify, "sdg/gh-repo",
               "SDG, GH_REPO=%r cannot be identified: exit 2 with guard.pr-number, no verify run; got %s"
               % (v, hook_got(r)))


def s1147():
    """AC3: -R with an alias host runs every merge check (Claude hook), Example-Owner origin."""
    proj = project(EXO_ORIGIN)
    c = canon(EXO)
    values = host_aliases(EXO)[1:] + all_selectors(EXO)
    for kind in ("missing", "pass"):
        ref = merge(proj, "github.com/" + OR(EXO), kind=kind)
        want_rc, want_text = (2, "without a review marker for the current commit") if kind == "missing" else (0, "")
        expect(ref.rc == want_rc and want_text in ref.err and bool(ref.calls), "control/" + kind,
               "the canonical host gives exit %d %s; got %s" % (want_rc, want_text or "silently", hook_got(ref)))
        for v in (values if kind == "missing" else values[::4]):
            same_as("alias/" + kind, ref, merge(proj, v, kind=kind), c, "`-R %s` (%s)" % (v, kind))
        same_as("gh-host-prefix/" + kind, ref,
                hook(proj, "GH_HOST=www.github.com gh pr merge 41 --squash -R " + OR(EXO), kind=kind), c,
                "`GH_HOST=www.github.com ... -R %s` (%s)" % (OR(EXO), kind))
    ref = merge(proj, "github.com/" + OR(EXO))
    alias = "www.github.com/" + OR(EXO)
    for form in ("--repo " + alias, "--repo=" + alias, "-R" + alias, "-R " + alias):
        for command in ("gh pr merge 41 --squash " + form, "gh " + form + " pr merge 41", "gh pr " + form + " merge 41"):
            same_as("flag-spelling", ref, hook(proj, command), c, "`%s`" % command)


def s1148():
    """AC3 entry paths: Codex --merge-only and merge-preflight.sh; and the SDG origin arm."""
    proj = project(EXO_ORIGIN)
    c = canon(EXO)
    sample = ["www.github.com/" + OR(EXO), "https://user@WWW.github.com:443/%s.git" % OR(EXO),
              "git@github.com:%s.git" % OR(EXO), "git://github.com/" + OR(EXO)]
    for kind in ("missing", "pass"):
        ref = merge(proj, "github.com/" + OR(EXO), kind=kind)
        plain = hook(proj, "gh pr merge 41", kind=kind, mode="preflight")
        expect(plain.rc == ref.rc and bool(plain.calls) and all(c2["GH_REPO"] in (None, c) for c2 in plain.calls),
               "preflight/" + kind, "merge-preflight.sh 41 and `-R github.com/...` give one verdict: expected "
               "exit %d; got %s" % (ref.rc, hook_got(plain)))
        for v in sample:
            same_as("codex/" + kind, ref, merge(proj, v, kind=kind, mode="codex"), c, "Codex `-R %s` (%s)" % (v, kind))
            same_as("claude/" + kind, ref, merge(proj, v, kind=kind), c, "Claude `-R %s` (%s)" % (v, kind))
    sdg = project(SDG_ORIGIN)
    sc = canon(SDG)
    p = OR(SDG)
    for name, verdict, kind, values, modes in (
            ("blocked", BLOCKED, "pass",
             ["www.github.com/" + p, "https://user@WWW.github.com:443/%s.git" % p, "git@github.com:%s.git" % p,
              "git+ssh://git@github.com/" + p, "https://github.com/%s?tab=readme-ov-file" % p], ("claude", "codex")),
            ("green", GREEN, "pass", ["www.github.com/" + p, "git@github.com:%s.git" % p], ("claude",))):
        where = tree("s1148-" + name, verdict)
        ref = merge(sdg, "github.com/" + p, kind=kind, where=where)
        expect(ref.verify == ["verify 41"], "control/sdg-" + name,
               "the canonical host in SDG runs `verify 41`; got " + hook_got(ref))
        for v in values:
            for mode in modes:
                r = merge(sdg, v, kind=kind, where=where, mode=mode)
                same_as("sdg/%s/%s" % (name, mode), ref, r, sc, "SDG %s `-R %s` (%s)" % (mode, v, name))
                expect(r.verify == ["verify 41"], "sdg-verify/%s/%s" % (name, mode),
                       "SDG %s `-R %s` runs `verify 41` once; got %s" % (mode, v, hook_got(r)))
    where = tree("s1148-pre", BLOCKED)
    for v in ("https://www.github.com/" + p, "git@github.com:%s.git" % p):
        r = hook(sdg, "gh pr merge 41", kind="pass", where=where, mode="preflight", extra={"GH_REPO": v})
        expect(r.rc == 2 and r.verify == ["verify 41"] and "record.digest" in r.err, "preflight/gh-repo",
               "merge-preflight.sh 41 with inherited GH_REPO=%r in SDG runs `verify 41` (exit 2, record.digest); "
               "got %s" % (v, hook_got(r)))


def s1149():
    """AC4: in SDG, a PR URL or GH_REPO with an alias host takes A88's verifier, not `gh pr checks`."""
    sdg = project(SDG_ORIGIN)
    for name, verdict in (("blocked", BLOCKED), ("green", GREEN)):
        where = tree("s1149-" + name, verdict)
        ref = hook(sdg, "gh pr merge https://github.com/%s/pull/41 --squash" % OR(SDG), kind="pass", where=where)
        expect(ref.verify == ["verify 41"] and not any(c["argv"][:2] == ["pr", "checks"] for c in ref.calls),
               "control/" + name, "the canonical URL runs `verify 41` and no `gh pr checks`; got " + hook_got(ref))
        for t in sdg_pr_urls():
            r = hook(sdg, "gh pr merge %s --squash" % shlex.quote(t), kind="pass", where=where)
            expect(r.verify == ["verify 41"] and r.rc == ref.rc and r.err == ref.err and
                   not any(c["argv"][:2] == ["pr", "checks"] for c in r.calls), "url/" + name,
                   "PR URL %r (%s verdict) must give the canonical URL's verdict (%s) after `verify 41`, with no "
                   "`gh pr checks` call; got %s" % (t, name, hook_got(ref), hook_got(r)))
        for v in sdg_gh_repos():
            r = hook(sdg, "gh pr merge 41 --squash", kind="pass", where=where, extra={"GH_REPO": v})
            expect(r.verify == ["verify 41"] and r.rc == ref.rc and
                   not any(c["argv"][:2] == ["pr", "checks"] for c in r.calls), "gh-repo/" + name,
                   "inherited GH_REPO=%r (%s verdict) must run `verify 41` and no `gh pr checks`; got %s"
                   % (v, name, hook_got(r)))


PRD_PINS = (
    ("prd-paragraph", "**Host aliases and repository URLs (issue #1091"),
    ("prd-host-rule", "ends in `.github.com` (at a label boundary)"),
    ("prd-tenant", "A host `<x>.<tenant>.ghe.com` becomes `<tenant>.ghe.com`"),
    ("prd-www", "Otherwise one leading `www.` is removed."),
    ("prd-origin-selector-same", "so a selector and an origin in the same form give the same identity"),
    ("prd-d117-schemes", "`git://`, `git+ssh://` and `git+https://`"),
    ("prd-d117-tail", "a `?query` or `#fragment` tail"),
    ("prd-user-port", "the user information and the port are dropped"),
    ("prd-every-repository", "in every repository that uses the guard"),
    ("prd-sdg-verifier", "takes the A88 CI verifier, not the generic `gh pr checks` path"),
    ("prd-unknown-never-other", "stays unknown, never \"another repository\""),
    ("prd-unread-forms", "percent-escapes in the path, repeated or leading slashes"),
    ("prd-r-only", "applies to `-R`/`--repo` only"),
    ("prd-supersedes", "supersedes the warn-and-skip that #593 decided"),
    ("prd-ci-unchanged", "nothing in the CI verdict path of any other repository"),
)
AMENDMENT = "**A88 addendum, amended by A115 (#1091"
ARCH_PINS = (  # (label, phrase, True when it must stand inside the A88 amendment paragraph)
    ("arch-record", "### A115 — Repository identity reads host aliases and URL-form selectors", False),
    ("arch-a88-amended", AMENDMENT, False),
    ("arch-reversed", "reversed by D116", True),
    ("arch-never-changed", "called, never changed\"", True),
    ("arch-rejected-bullet", "The second \"Rejected\" bullet", True),
)


def spec_problems(prd, arch, scenarios):
    problems = []
    f8 = prd[prd.find("### F8 "):]
    f8 = f8[:f8.find("\n### ", 10)] if "\n### " in f8[10:] else f8
    for label, phrase in PRD_PINS:
        if phrase not in f8:
            problems.append(label)
    start = arch.find(AMENDMENT)
    amendment = arch[start:arch.find("\n", start)] if start >= 0 else ""
    for label, phrase, inside in ARCH_PINS:
        if phrase not in (amendment if inside else arch):
            problems.append(label)
    for n in range(1141, 1151):
        m = re.search(r"^### S%d — .*\n\*\*Covers:\*\* ([^\n]*)\n" % n, scenarios, re.M)
        covers = [t.strip() for t in m[1].split(",")] if m else []
        if "F8" not in covers:
            problems.append("S%d-covers-F8" % n)
        if n == 1149 and "F80" not in covers:
            problems.append("S1149-covers-F80")
    return problems


def s1150():
    """AC9: the spec text says it (PRD F8, ARCHITECTURE A115 and the A88 amendment, Covers lines)."""
    prd, arch = (ROOT / "PRD.md").read_text(), (ROOT / "ARCHITECTURE.md").read_text()
    scenarios = (ROOT / "TEST-SCENARIOS.md").read_text()
    for label in spec_problems(prd, arch, scenarios):
        expect(False, label, "the spec text lacks this statement (AC9)")
    # Controls: the checker is not vacuous, each pin turns red when its text goes.
    for label, phrase in PRD_PINS:
        expect(label in spec_problems(prd.replace(phrase, ""), arch, scenarios), "control/" + label,
               "removing the PRD text %r does not make the checker report %s" % (phrase, label))
    for label, phrase, _ in ARCH_PINS:
        expect(label in spec_problems(prd, arch.replace(phrase, ""), scenarios), "control/" + label,
               "removing the ARCHITECTURE text %r does not make the checker report %s" % (phrase, label))
    cut = scenarios.replace("### S1149 —", "### S1149 -", 1)
    expect("S1149-covers-F80" in spec_problems(prd, arch, cut), "control/S1149",
           "a missing S1149 heading does not make the checker report its Covers")


def main():
    global SCEN, ROOT, SANDBOX, FNS, FN_BIN, HOOK_BIN
    ROOT = Path(sys.argv[1]).resolve()
    SCEN = int(sys.argv[2])
    SANDBOX = Path(os.environ["SANDBOX"]) / ("s%d" % SCEN)
    SANDBOX.mkdir()
    py = shutil.which("python3")
    FN_BIN = make_bin("bin-fn", "#!/bin/sh\necho \"$*\" >> \"$FX1091_CALLS\"\nexit 97\n")
    HOOK_BIN = make_bin("bin-hook", "#!/bin/sh\nexec %s -I %s --fake-gh \"$@\"\n"
                        % (shlex.quote(py), shlex.quote(str(Path(__file__).resolve()))))
    if SCEN != 1150:
        FNS = extract_functions()
    scenario = globals().get("s%d" % SCEN)
    if scenario is None:
        print("FAIL: no scenario S%d" % SCEN, file=sys.stderr)
        return 2
    scenario()
    for message in failures:
        print("    FAIL: " + message, file=sys.stderr)
    print("S%d: %d fixture runs, %d failing assertions" % (SCEN, runs, len(failures)))
    return 1 if failures else 0


if __name__ == "__main__":
    if sys.argv[1] == "--fake-gh":
        fake_gh()
    else:
        sys.exit(main())

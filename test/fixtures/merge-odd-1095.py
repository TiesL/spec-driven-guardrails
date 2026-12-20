#!/usr/bin/env python3
"""S1153-S1154: the accepted odd-host-spelling family (D119) and the PR-URL scheme rule of the merge
guard (#1095; A115 D3 step 2, D4, D5, D9; PRD F8 "Accepted residual: odd host spellings").

Usage: python3 -I merge-odd-1095.py <repo root> <scenario number>
Needs $SANDBOX (test/lib.sh sandbox_create). Prints `FAIL:` lines to stderr and exits 1 on any
failure.

This file adds rows and reuses the harness of test/fixtures/merge-alias-1091.py unchanged (the
fixture of S1141-S1150): the same two Bash functions cut out of hooks/git-guardrails, the same fake
`gh` that logs every call, the same verifier stub. Seams as A115 D9: Interface Seam (the functions),
Hook Seam (the hook's stdin JSON, origin Example-Owner/Guard-Fixture), SDG Seam (origin
spec-driven-guardrails, a guard layout with a verifier stub that logs each `verify` call).
"""
import importlib.util
import os
import shlex
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("merge_alias_1091", HERE / "merge-alias-1091.py")
H = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(H)

WARNING = "couldn't establish repository identity and skips the merge checks"
ORIGIN_EXO, ORIGIN_SDG, ORIGIN_GHE = H.EXO_ORIGIN, H.SDG_ORIGIN, "https://acme.ghe.com/Example-Owner/Guard-Fixture.git"


def oracle(r):
    """The fifteen oracle rows of #1095 AC1 / A115 D3 step 2, O/R given as `r`."""
    return [".github.com/" + r, "a..github.com/" + r, "x_y.github.com/" + r, "-x.github.com/" + r,
            "a$b.github.com/" + r, "X_Y.GitHub.com/" + r, "https://x_y.github.com/" + r,
            "https://.github.com/" + r, "git@x_y.github.com:%s.git" % r, "ssh://git@x_y.github.com/" + r,
            "https://github.com:/" + r, "ssh://git@github.com:/" + r, "git://github.com:/" + r,
            "x_y.acme.ghe.com/" + r, "https://acme.ghe.com:/" + r]


def more_rows(r):
    """One or more rows for each part of the rule that the oracle does not already hold."""
    return [
        # part 1, an empty label, a label that starts with `.`, `-` or `_`, or a character outside [a-z0-9-]
        "a..b.github.com/" + r, "_x.github.com/" + r, "a~b.github.com/" + r, "A_B.GITHUB.COM/" + r,
        "https://-x.github.com/" + r, "git@.github.com:%s.git" % r, "git@a$b.github.com:%s.git" % r,
        "ssh://git@a..github.com/" + r, "git://x_y.github.com/" + r, "https://X_Y.GitHub.com/" + r,
        "x_y.acme.ghe.com/%s" % r, "a..acme.ghe.com/" + r, "https://-x.acme.ghe.com/" + r,
        "git@x_y.acme.ghe.com:%s.git" % r,
        # part 2, an empty URL port in every scheme the rule reads, on github.com, www, a tenant, any host
        "http://github.com:/" + r, "git+ssh://git@github.com:/" + r, "git+https://github.com:/" + r,
        "https://www.github.com:/" + r, "https://api.github.com:/" + r, "https://user@github.com:/" + r,
        "ssh://git@acme.ghe.com:/" + r, "https://other.example:/" + r,
    ]


def controls(r, canon):
    """Readable neighbours that give an identity: the unread rows are not just 'everything unusual'."""
    return [("1.github.com/" + r, canon), ("www.github.com/" + r, canon), ("a-b.github.com/" + r, canon),
            ("https://github.com:443/" + r, canon), ("git@www.github.com:%s.git" % r, canon)]


def s1153():
    """AC2 (D119): the family stays unknown, never `different`, and each caller keeps its consequence."""
    # (a) Interface Seam, origin Example-Owner/Guard-Fixture and origin spec-driven-guardrails.
    for o in (H.EXO, H.SDG):
        proj = H.project("https://github.com/%s.git" % H.OR(o))
        for v, want in controls(H.OR(o), H.canon(o)):
            H.identity("control/" + o[0], proj, v, want)
        for v in oracle(H.OR(o)):
            H.identity("oracle/" + o[0], proj, v, None)
        for v in more_rows(H.OR(o)):
            H.identity("part/" + o[0], proj, v, None)
    # a spelling written the same way in the origin and in the selector stays unknown: the guard must
    # not read two unreadable strings as equal
    for v in ("https://github.com:/" + H.OR(H.EXO), "x_y.github.com/" + H.OR(H.EXO)):
        for origin in ("https://x_y.github.com/%s.git" % H.OR(H.EXO), "https://github.com:/%s.git" % H.OR(H.EXO)):
            H.identity("same-spelling-origin", H.project(origin), v, None)
    # the tenant rows, origin a ghe.com tenant: the readable neighbour gives its identity
    ghe = H.project(ORIGIN_GHE)
    H.identity("control/ghe", ghe, "api.acme.ghe.com/" + H.OR(H.EXO), "acme.ghe.com/example-owner/guard-fixture")
    for v in (oracle(H.OR(H.EXO))[13:] + ["a..acme.ghe.com/" + H.OR(H.EXO), "https://acme.ghe.com:/" + H.OR(H.EXO)]):
        H.identity("ghe-origin", ghe, v, None)
    # GH_HOST stays unset in every row above; the hook below inherits none either (clean_env).

    # (b) Hook Seam: `-R <value>` warns and skips every check; the control runs them.
    proj = H.project(ORIGIN_EXO)
    ref = H.merge(proj, "github.com/" + H.OR(H.EXO), kind="missing")
    H.expect(ref.rc == 2 and "without a review marker for the current commit" in ref.err and bool(ref.calls),
             "hook/control", "the canonical `-R github.com/O/R` runs the merge checks (exit 2, no review marker, "
             "gh calls made); got " + H.hook_got(ref))
    rows = oracle(H.OR(H.EXO)) + [".github.com/" + H.OR(H.EXO), "_x.github.com/" + H.OR(H.EXO),
                                  "a~b.github.com/" + H.OR(H.EXO), "https://www.github.com:/" + H.OR(H.EXO),
                                  "git+https://github.com:/" + H.OR(H.EXO), "https://other.example:/" + H.OR(H.EXO),
                                  "git@x_y.acme.ghe.com:%s.git" % H.OR(H.EXO)]
    for v in rows:
        r = H.merge(proj, v, kind="missing")
        H.expect(r.rc == 0 and not r.out and WARNING in r.err and not r.calls, "hook/-R-odd-host",
                 "-R %r is in the accepted family: exit 0, the warning `%s`, no gh call (a visible warn-and-skip, "
                 "D119); got %s" % (v, WARNING, H.hook_got(r)))
    for form in ("--repo ", "--repo="):
        for v in ("x_y.github.com/" + H.OR(H.EXO), "https://github.com:/" + H.OR(H.EXO)):
            r = H.hook(proj, "gh pr merge 41 --squash %s%s" % (form, shlex.quote(v)), kind="missing")
            H.expect(r.rc == 0 and WARNING in r.err and not r.calls, "hook/--repo-odd-host",
                     "`%s%s` is in the accepted family: exit 0, the warning, no gh call; got %s"
                     % (form, v, H.hook_got(r)))

    # (c) SDG Seam: a PR URL target or `GH_REPO` in the family is unknown, and A88 refuses it.
    sdg, p = H.project(ORIGIN_SDG), H.OR(H.SDG)
    H.sdg_repository("control/gh-repo", sdg, "41", "sdg", {"GH_REPO": "1.github.com/" + p})
    H.sdg_repository("control/pr-url", sdg, "https://1.github.com/%s/pull/41" % p, "sdg")
    pr_urls = ["https://x_y.github.com/%s/pull/41" % p, "https://.github.com/%s/pull/41" % p,
               "https://a..github.com/%s/pull/41" % p, "https://-x.github.com/%s/pull/41" % p,
               "HTTPS://X_Y.GitHub.com/%s/pull/41/files" % p, "https://github.com:/%s/pull/41" % p,
               "http://github.com:/%s/pull/41" % p, "https://www.github.com:/%s/pull/41" % p,
               "https://acme.ghe.com:/%s/pull/41" % p, "https://x_y.acme.ghe.com/%s/pull/41" % p]
    for t in pr_urls:
        H.sdg_repository("sdg/pr-url", sdg, t, "unknown")
    for v in oracle(p) + more_rows(p):
        H.sdg_repository("sdg/gh-repo", sdg, "41", "unknown", {"GH_REPO": v})
    where = H.tree("s1153-green", H.GREEN)
    for t in pr_urls[:1] + pr_urls[5:6] + pr_urls[8:9]:
        r = H.hook(sdg, "gh pr merge %s --squash" % shlex.quote(t), kind="pass", where=where)
        H.expect(r.rc == 2 and "guard.pr-number" in r.err and not r.verify, "sdg/hook-pr-url",
                 "SDG, PR URL target %r is in the accepted family: exit 2 with guard.pr-number, no verify run; "
                 "got %s" % (t, H.hook_got(r)))
    for v in ("x_y.github.com/" + p, "https://github.com:/" + p, "ssh://git@x_y.github.com/" + p,
              "-x.github.com/" + p, "x_y.acme.ghe.com/" + p):
        r = H.hook(sdg, "gh pr merge 41 --squash", kind="pass", where=where, extra={"GH_REPO": v})
        H.expect(r.rc == 2 and "guard.pr-number" in r.err and not r.verify, "sdg/hook-gh-repo",
                 "SDG, GH_REPO=%r is in the accepted family: exit 2 with guard.pr-number, no verify run; got %s"
                 % (v, H.hook_got(r)))


def s1154():
    """AC4: a /pull/ target whose scheme is not http(s) is `unknown`, never `other` or `sdg`."""
    sdg, p = H.project(ORIGIN_SDG), H.OR(H.SDG)
    foreign, own = "evil.example/X/Y", p
    schemes = ("ssh", "git", "git+ssh", "git+https")
    rows = []
    for s in schemes:
        rows += ["%s://%s/pull/41" % (s, foreign), "%s://github.com/%s/pull/41" % (s, own)]
    # (a) the eight rows of the AC, and the neighbours of the scheme test that stand in the same case
    for t in rows:
        H.sdg_repository("non-http", sdg, t, "unknown")
    for t in ("ssh://git@evil.example/X/Y/pull/41", "SSH://evil.example/X/Y/pull/41",
              "GIT+HTTPS://github.com/%s/pull/41" % own, "ssh://git@github.com/%s/pull/41/files" % own,
              "httpx://evil.example/X/Y/pull/41", "http+ssh://github.com/%s/pull/41" % own,
              "xhttps://github.com/%s/pull/41" % own):
        H.sdg_repository("non-http/other-spelling", sdg, t, "unknown")
    for t in ("HTTPS://github.com/%s/pull/41" % own, "Http://github.com/%s/pull/41" % own,
              "hTtPs://github.com/%s/pull/41/files" % own, "https://github.com/%s/pull/41" % own):
        H.sdg_repository("control/http-any-case", sdg, t, "sdg")
    for t in ("https://evil.example/X/Y/pull/41", "HTTP://evil.example/X/Y/pull/41", "Https://www.other.example/%s/pull/41" % own):
        H.sdg_repository("control/other", sdg, t, "other")
    for t in ("ftp://github.com/O/R/pull/41", "github.com/O/R/pull/41", "https://github.com/pull/41",
              "https://github.com/O/R?x/pull/41", "https://github.com/%s.git/pull/41/x?y" % own):
        H.sdg_repository("control/unknown", sdg, t, "unknown")
    # GH_REPO values keep their schemes (D116, D117): the selector is not a PR URL target
    for v in ("git://github.com/" + own, "git+ssh://git@github.com/" + own, "git+https://github.com/%s.git" % own,
              "ssh://git@github.com/" + own):
        H.sdg_repository("control/gh-repo-scheme", sdg, "41", "sdg", {"GH_REPO": v})
    H.sdg_repository("control/gh-repo-other", sdg, "41", "other", {"GH_REPO": "git://evil.example/X/Y"})
    # (c) end to end in SDG: refused with guard.pr-number, no `gh pr checks`, no `verify`
    where = H.tree("s1154-green", H.GREEN)
    for t in ("git+https://%s/pull/41" % foreign, "ssh://%s/pull/41" % foreign, "git://github.com/%s/pull/41" % own,
              "git+ssh://github.com/%s/pull/41" % own):
        r = H.hook(sdg, "gh pr merge %s --squash" % shlex.quote(t), kind="pass", where=where)
        checks = [c for c in r.calls if c["argv"][:2] == ["pr", "checks"]]
        H.expect(r.rc == 2 and "guard.pr-number" in r.err and not r.verify and not checks, "sdg/hook",
                 "SDG, PR URL target %r is not read as a PR URL by gh: exit 2 with guard.pr-number, no `gh pr "
                 "checks` and no verify run; got %s" % (t, H.hook_got(r)))


def main():
    H.ROOT = Path(sys.argv[1]).resolve()
    H.SCEN = int(sys.argv[2])
    H.SANDBOX = Path(os.environ["SANDBOX"]) / ("s%d" % H.SCEN)
    H.SANDBOX.mkdir()
    py = shutil.which("python3")
    H.FN_BIN = H.make_bin("bin-fn", "#!/bin/sh\necho \"$*\" >> \"$FX1091_CALLS\"\nexit 97\n")
    H.HOOK_BIN = H.make_bin("bin-hook", "#!/bin/sh\nexec %s -I %s --fake-gh \"$@\"\n"
                            % (shlex.quote(py), shlex.quote(str(HERE / "merge-alias-1091.py"))))
    H.FNS = H.extract_functions()
    scenario = globals().get("s%d" % H.SCEN)
    if scenario is None:
        print("FAIL: no scenario S%d" % H.SCEN, file=sys.stderr)
        return 2
    scenario()
    for message in H.failures:
        print("    FAIL: " + message, file=sys.stderr)
    print("S%d: %d fixture runs, %d failing assertions" % (H.SCEN, H.runs, len(H.failures)))
    return 1 if H.failures else 0


if __name__ == "__main__":
    sys.exit(main())

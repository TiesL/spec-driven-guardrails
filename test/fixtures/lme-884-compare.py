"""Fake GitHub compare pages for `run`'s precondition (#884; A84 addendum point 2, A88 addendum).

Loaded by path (the fakes run under `python3 -I`) from lme-857-gh.py and
lme-858-gh.py. It serves `repos/R/compare/<B>...<H>?per_page=N&page=K` the
way GitHub does: one object per page with `ahead_by`, `total_commits` and
`commits[]`, oldest first, where the commits are git's `B..H` read from the
fixture's bare repository. Each commit carries `commit.author` and
`commit.committer` from the git object and the mapped GitHub accounts
`author` and `committer`, both the fixture login by default.

The fixture configures it with one state value `compare`:
  pages     {"<page>": object or raw text}  replaces that page as served
  accounts  {"<sha>": {"author": login|None|"__absent__",
                       "committer": login|None|"__absent__",
                       "commit_author": "__absent__",
                       "author_email": text, "committer_email": text}}
None serves `null` (an unmapped account); "__absent__" drops the key.
Fixture emails are fixture-only (`@example.invalid`, or the
`users.noreply.github.com` form of the fixture login).
"""
import subprocess

ABSENT = "__absent__"


def _git(bare, *args):
    p = subprocess.run(["git", "--git-dir", bare] + list(args), stdout=subprocess.PIPE,
                       stderr=subprocess.DEVNULL)
    if p.returncode != 0:
        return None
    return p.stdout.decode("utf-8", "replace")


def _meta(bare, sha):
    out = _git(bare, "show", "-s", "--format=%an%x00%ae%x00%aI%x00%cn%x00%ce%x00%cI%x00%B", sha)
    if out is None:
        return None
    parts = out.split("\x00")
    return {"author": {"name": parts[0], "email": parts[1], "date": parts[2]},
            "committer": {"name": parts[3], "email": parts[4], "date": parts[5]},
            "message": parts[6].strip()}


def _set(obj, key, value):
    if isinstance(value, str) and value == ABSENT:
        obj.pop(key, None)
    else:
        obj[key] = value


def entry(repo, sha, meta, login, override=None):
    """One compare commit as GitHub returns it, after the fixture's account overrides."""
    o = override or {}
    commit = {"author": dict(meta["author"]), "committer": dict(meta["committer"]),
              "message": meta["message"], "tree": {"sha": None}}
    if "author_email" in o:
        commit["author"]["email"] = o["author_email"]
    if "committer_email" in o:
        commit["committer"]["email"] = o["committer_email"]
    if o.get("commit_author") == ABSENT:
        commit.pop("author")
    e = {"sha": sha, "node_id": "C_" + sha[:12],
         "url": "https://api.github.com/repos/%s/commits/%s" % (repo, sha),
         "html_url": "https://github.com/%s/commit/%s" % (repo, sha), "commit": commit}
    for role in ("author", "committer"):
        who = o.get(role, login)
        # a string is a login; None, ABSENT or any other value (e.g. {"login": 7}) is served as given
        _set(e, role, {"login": who, "type": "User"} if isinstance(who, str) and who != ABSENT else who)
    return e


def page(cfg, bare, repo, base, head, number, per_page, login):
    """(value, missing): the served page, or missing=True for an unknown base or head (HTTP 404)."""
    cfg = cfg or {}
    custom = (cfg.get("pages") or {}).get(str(number))
    if custom is not None:
        return custom, False
    listing = _git(bare, "rev-list", "--reverse", "%s..%s" % (base, head))
    if listing is None:
        return None, True
    shas = listing.split()
    accounts = cfg.get("accounts") or {}
    chunk = shas[(number - 1) * per_page: number * per_page] if number > 0 else []
    commits = [entry(repo, s, _meta(bare, s), login, accounts.get(s)) for s in chunk]
    return {"url": "https://api.github.com/repos/%s/compare/%s...%s" % (repo, base, head),
            "status": "ahead" if shas else "identical", "ahead_by": len(shas), "behind_by": 0,
            "total_commits": len(shas), "commits": commits}, False

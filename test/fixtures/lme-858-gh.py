#!/usr/bin/env python3
"""Fake `gh` for `local-macos-evidence.sh verify <pr>` and its callers (#858, A88 QA Seams).

Invoked as `python3 -I lme-858-gh.py <state.json> <gh arguments...>` by a
`gh` shim that test/fixtures/lme-858.py writes first on the caller PATH.

It serves recorded JSON from the state file for exactly the GitHub reads A88
lists for `verify`, plus the reads today's merge guard and CI waiter make,
and rejects every other invocation with exit 64 (logged as `unlisted`):

  gh repo view [--json F[,F]] [--jq|-q EXPR]
  gh pr checks N --json F[,F] [--jq|-q EXPR]
  gh pr view N --json comments,headRefOid
  gh api [-H H] [--paginate] [--slurp] [--jq|-q EXPR] PATH   (GET only)
     PATH: user
           repos/R/pulls, repos/R/pulls/N, repos/R/pulls/N/commits
           repos/R/compare/BASE...HEAD           (kind guard-compare)
           repos/R/compare/BASE...HEAD?per_page=&page=   (kind commits; #884)
           repos/R/issues/N/comments[?per_page=&page=]
           repos/R/actions/workflows/macos.yml/runs[?head_sha=&event=&per_page=]
           repos/R/actions/runs/RUN/jobs[?filter=&per_page=]
           repos/R/check-runs/JOB/annotations
           repos/R/contents/local-macos-fallback[?ref=REF]
           repos/R/branches/REF, repos/R/rules/branches/REF
           repos/R/git/commits/SHA, repos/R/git/trees/SHA
     `{owner}/{repo}` stands for the state's repository.

Git objects (commits, trees) are read from the fixture's bare repository.
Comment pages follow GitHub: `per_page` (default 30) and `page`; with
`--paginate` every page is returned and merged into one array, as gh does
(`--slurp` gives an array of pages). `--jq` accepts simple paths and the few
fixed expressions today's guard and waiter use.

State keys: repo, default_branch, login, bare, calls, prs{N: pulls object},
checks{N: [check]}, comments{N: [comment]}, runs[run], jobs{RUN: [job]},
jobs_all{RUN: [job]} (older attempts, only with filter=all; pages follow
`per_page`, at most 100), total_shift{"jobs"|"jobs-all"|"runs": n} (added to
that total_count), fault kinds jobs-all and jobs-all:RUN (the filter=all read
alone; #1200),
annotations{JOB: [annotation]}, switch{REF: text}, branches{REF: object},
rules{REF: [rule]}, behind_by, marker (default true), now (unused here),
fail{KIND: {stdout, stderr, exit, sleep}}, phases[{counter, from, set}],
trees_truncated[SHA], compare (the #884 commit-list pages, served by
lme-884-compare.py from the bare repository; fault kind `commits`).
Every invocation is appended to `calls` as one JSON line {argv, kind, unlisted, env}; env holds GH_REPO and GH_HOST as gh saw
them (null when unset). The fake itself ignores both. Counters: `verify` counts generic GETs of
repos/R/pulls/N without --jq (one per verify call), `checks` counts `gh pr
checks` calls. A phase whose counter has reached `from` overrides state keys
with `set` for that call and later ones.
"""
import base64
import fcntl
import importlib.util
import json
import os
import re
import subprocess
import sys
import time
import urllib.parse

_spec = importlib.util.spec_from_file_location(
    "lme884compare", os.path.join(os.path.dirname(os.path.abspath(__file__)), "lme-884-compare.py"))
COMPARE = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(COMPARE)


def die(msg, code=1):
    sys.stderr.write(msg + "\n")
    sys.exit(code)


class Unlisted(Exception):
    pass


def git(state, *args):
    p = subprocess.run(["git", "--git-dir", state["bare"]] + list(args),
                       stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    if p.returncode != 0:
        return None
    return p.stdout.decode("utf-8", "replace")


# --- jq --------------------------------------------------------------------

def walk(v, path):
    cur = [v]
    rest = path[1:] if path != "." else ""
    i = 0
    while i < len(rest):
        if rest[i] == ".":
            i += 1
            continue
        if rest[i] == "[":
            j = rest.index("]", i)
            idx = rest[i + 1:j]
            nxt = []
            for x in cur:
                if idx == "" and isinstance(x, list):
                    nxt.extend(x)
                elif idx.isdigit() and isinstance(x, list):
                    nxt.append(x[int(idx)] if int(idx) < len(x) else None)
                else:
                    return None
            cur = nxt
            i = j + 1
            continue
        j = i
        while j < len(rest) and (rest[j].isalnum() or rest[j] == "_"):
            j += 1
        if j == i:
            return None
        key = rest[i:j]
        cur = [x.get(key) if isinstance(x, dict) else None for x in cur]
        i = j
    return cur


def g(obj, *keys):
    for k in keys:
        obj = obj.get(k) if isinstance(obj, dict) else None
    return obj


FIXED_JQ = {
    '.base.ref + "\\t" + .head.sha':
        lambda v: ["%s\t%s" % (g(v, "base", "ref"), g(v, "head", "sha"))],
    '(.title // "") + "\\u0001" + (.body // "") + "\\u0003"':
        lambda v: ["%s\x01%s\x03" % (v.get("title") or "", v.get("body") or "")],
    '.[] | (.sha // "") + "\\u0001" + (.commit.message // "") + "\\u0002"':
        lambda v: ["%s\x01%s\x02" % (c.get("sha") or "", g(c, "commit", "message") or "") for c in v],
    '.[] | (.number|tostring) + "\\t" + .head.ref':
        lambda v: ["%s\t%s" % (p.get("number"), g(p, "head", "ref")) for p in v],
    '.[] | "\\(.name)\\t\\(.state)"':
        lambda v: ["%s\t%s" % (c.get("name"), c.get("state")) for c in v],
}


def jq(value, expr):
    if expr in FIXED_JQ:
        return FIXED_JQ[expr](value)
    results = [value]
    for stage in [s.strip() for s in expr.split("|")]:
        if not stage.startswith("."):
            raise Unlisted("jq " + expr)
        nxt = []
        for v in results:
            got = walk(v, stage)
            if got is None:
                raise Unlisted("jq " + expr)
            nxt.extend(got)
        results = nxt
    return results


def emit(value, expr):
    if expr is None:
        sys.stdout.write(json.dumps(value) + "\n")
        return
    for v in jq(value, expr):
        if isinstance(v, str):
            sys.stdout.write(v + "\n")
        elif v is None:
            sys.stdout.write("null\n")
        else:
            sys.stdout.write(json.dumps(v) + "\n")


# --- state -----------------------------------------------------------------

def effective(state):
    eff = dict(state)
    for ph in state.get("phases", []):
        if state.get("count_" + ph["counter"], 0) >= ph["from"]:
            eff.update(ph["set"])
    return eff


def fault(state, kind):
    f = state.get("fail", {}).get(kind)
    if not f:
        return
    if f.get("sleep"):
        # The call log is written after dispatch, which a killed call never reaches. Record the request first,
        # in a separate file, so a test can see that a call the deadline killed was made (#884 S942).
        with open(state["calls"] + ".lock", "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            with open(state["calls"] + ".started", "a", encoding="utf-8") as out:
                out.write(json.dumps({"argv": sys.argv[2:], "kind": kind}) + "\n")
        time.sleep(f["sleep"])
    if "stdout" in f:
        sys.stdout.write(f["stdout"])
    if f.get("stderr"):
        sys.stderr.write(f["stderr"] + "\n")
    sys.exit(f.get("exit", 0))


def not_found():
    die("gh: Not Found (HTTP 404)", 1)


# --- handlers --------------------------------------------------------------

def parse_api(args):
    o = {"path": None, "expr": None, "paginate": False, "slurp": False, "headers": [], "method": "GET"}
    i = 0
    while i < len(args):
        a = args[i]
        if a in ("-H", "--header"):
            o["headers"].append(args[i + 1]); i += 2
        elif a in ("--jq", "-q"):
            o["expr"] = args[i + 1]; i += 2
        elif a == "--paginate":
            o["paginate"] = True; i += 1
        elif a == "--slurp":
            o["slurp"] = True; i += 1
        elif a in ("-X", "--method"):
            o["method"] = args[i + 1].upper(); i += 2
        elif a.startswith("-"):
            raise Unlisted("api flag " + a)
        elif o["path"] is None:
            o["path"] = a; i += 1
        else:
            raise Unlisted("api extra argument " + a)
    if o["path"] is None or o["method"] != "GET":
        raise Unlisted("api write or no path")
    return o


def comments_page(items, query, o):
    per = int(query.get("per_page", ["30"])[0])
    pages = [items[i:i + per] for i in range(0, len(items), per)] or [[]]
    if o["paginate"]:
        start = int(query.get("page", ["1"])[0]) - 1
        sel = pages[start:]
        if o["slurp"]:
            return sel
        out = []
        for p in sel:
            out.extend(p)
        return out
    page = int(query.get("page", ["1"])[0])
    return pages[page - 1] if 0 < page <= len(pages) else []


def tree_obj(state, sha):
    out = git(state, "ls-tree", sha)
    if out is None:
        not_found()
    entries = []
    for line in out.splitlines():
        meta, path = line.split("\t", 1)
        mode, typ, osha = meta.split()
        entries.append({"path": path, "mode": mode, "type": typ, "sha": osha})
    return {"sha": sha, "url": "https://api.github.com/repos/%s/git/trees/%s" % (state["repo"], sha),
            "tree": entries, "truncated": sha in state.get("trees_truncated", [])}


def commit_obj(state, sha):
    if not re.match(r"^[0-9a-f]{40}$", sha):
        not_found()
    if (git(state, "cat-file", "-t", sha) or "").strip() != "commit":
        not_found()
    out = git(state, "cat-file", "-p", sha)
    tree, parents = None, []
    for line in out.splitlines():
        if not line:
            break
        k, _, v = line.partition(" ")
        if k == "tree":
            tree = v
        elif k == "parent":
            parents.append(v)
    return {"sha": sha, "tree": {"sha": tree},
            "parents": [{"sha": p, "url": "https://api.github.com/repos/%s/git/commits/%s" % (state["repo"], p)}
                        for p in parents],
            "message": "fixture"}


def do_api(state, args, log):
    o = parse_api(args)
    raw = o["path"]
    for prefix in ("https://api.github.com/", "/"):
        if raw.startswith(prefix):
            raw = raw[len(prefix):]
    raw = raw.replace("{owner}/{repo}", state["repo"])
    path, _, qs = raw.partition("?")
    query = urllib.parse.parse_qs(qs)
    base = "repos/" + state["repo"]
    expr = o["expr"]

    def kind(k):
        log["kind"] = k

    if path == "user":
        kind("user"); fault(state, "user")
        return emit({"login": state["login"]}, expr)
    if not path.startswith(base + "/"):
        if path.startswith("repos/"):
            kind("other-repo"); not_found()
        raise Unlisted(path)
    rest = path[len(base) + 1:]
    m = re.match(r"^pulls/([0-9]+)$", rest)
    if m:
        pr = state["prs"].get(m.group(1))
        if expr is None:
            kind("pr"); fault(state, "pr")
        else:
            kind("guard-pr")
        if pr is None:
            not_found()
        return emit(pr, expr)
    if rest == "pulls":
        kind("guard-pulls")
        return emit([p for p in state["prs"].values() if p.get("state") == "open"], expr)
    m = re.match(r"^pulls/([0-9]+)/commits$", rest)
    if m:
        kind("guard-commits")
        pr = state["prs"].get(m.group(1)) or not_found()
        return emit([{"sha": g(pr, "head", "sha"), "commit": {"message": "fixture change"}}], expr)
    m = re.match(r"^compare/(.+)\.\.\.([0-9a-f]{40})$", rest)
    if m and "page" in query:
        kind("commits"); fault(state, "commits")
        try:
            number = int(query["page"][0])
            per_page = int(query.get("per_page", ["250"])[0])
        except ValueError:
            raise Unlisted("compare page " + qs)
        value, missing = COMPARE.page(state.get("compare"), state["bare"], state["repo"], m.group(1),
                                      m.group(2), number, per_page, state["login"])
        if missing:
            not_found()
        if isinstance(value, str):
            sys.stdout.write(value)
            return
        return emit(value, expr)
    if m:
        kind("guard-compare")
        return emit({"behind_by": state.get("behind_by", 0), "ahead_by": 1}, expr)
    m = re.match(r"^issues/([0-9]+)/comments$", rest)
    if m:
        kind("comments"); fault(state, "comments")
        items = [{k: v for k, v in c.items() if k != "ordinal"}
                 for c in state.get("comments", {}).get(m.group(1), [])]
        return emit(comments_page(items, query, o), expr)
    if rest == "actions/workflows/macos.yml/runs":
        kind("runs"); fault(state, "runs")
        runs = state.get("runs", [])
        if "head_sha" in query:
            runs = [r for r in runs if r.get("head_sha") == query["head_sha"][0]]
        if "event" in query:
            runs = [r for r in runs if r.get("event") == query["event"][0]]
        return emit({"total_count": len(runs) + state.get("total_shift", {}).get("runs", 0),
                     "workflow_runs": runs}, expr)
    m = re.match(r"^actions/runs/([0-9]+)/jobs$", rest)
    if m:
        run_id, flt = m.group(1), query.get("filter", ["latest"])[0]
        kind("jobs"); log["filter"], log["run"] = flt, run_id
        fault(state, "jobs")
        jobs = list(state.get("jobs", {}).get(run_id, []))
        if flt == "all":
            fault(state, "jobs-all"); fault(state, "jobs-all:" + run_id)
            jobs = list(state.get("jobs_all", {}).get(run_id, [])) + jobs
        per = min(int(query.get("per_page", ["30"])[0]), 100)
        page = int(query.get("page", ["1"])[0])
        shift = state.get("total_shift", {}).get("jobs-all" if flt == "all" else "jobs", 0)
        return emit({"total_count": len(jobs) + shift, "jobs": jobs[(page - 1) * per:page * per]}, expr)
    m = re.match(r"^check-runs/([0-9]+)/annotations$", rest)
    if m:
        kind("annotations"); fault(state, "annotations")
        return emit(state.get("annotations", {}).get(m.group(1), []), expr)
    if rest == "contents/local-macos-fallback":
        kind("switch")
        log["ref"] = query.get("ref", [None])[0]
        fault(state, "switch")
        ref = log["ref"] or state["default_branch"]
        text = state.get("switch", {}).get(ref)
        if text is None:
            not_found()
        if any(h.lower().replace(" ", "") == "accept:application/vnd.github.raw+json" for h in o["headers"]):
            sys.stdout.write(text)
            return
        data = text.encode("utf-8")
        return emit({"type": "file", "name": "local-macos-fallback", "path": "local-macos-fallback",
                     "encoding": "base64", "content": base64.b64encode(data).decode("ascii"),
                     "size": len(data)}, expr)
    m = re.match(r"^branches/(.+)$", rest)
    if m:
        kind("branches"); log["ref"] = urllib.parse.unquote(m.group(1)); fault(state, "branches")
        default = {"name": m.group(1), "protected": False,
                   "protection": {"enabled": False, "required_status_checks":
                                  {"enforcement_level": "off", "contexts": [], "checks": []}}}
        return emit(state.get("branches", {}).get(log["ref"], default), expr)
    m = re.match(r"^rules/branches/(.+)$", rest)
    if m:
        kind("rules"); log["ref"] = urllib.parse.unquote(m.group(1)); fault(state, "rules")
        return emit(state.get("rules", {}).get(log["ref"], []), expr)
    m = re.match(r"^git/commits/([0-9A-Za-z]+)$", rest)
    if m:
        kind("commit"); fault(state, "commit")
        return emit(commit_obj(state, m.group(1)), expr)
    m = re.match(r"^git/trees/([0-9A-Za-z]+)$", rest)
    if m:
        kind("tree"); fault(state, "tree")
        if "recursive" in query:
            raise Unlisted("recursive tree read")
        return emit(tree_obj(state, m.group(1)), expr)
    raise Unlisted(path)


def parse_flags(args):
    fields, expr, rest = None, None, []
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--json":
            fields = args[i + 1]; i += 2
        elif a in ("--jq", "-q"):
            expr = args[i + 1]; i += 2
        elif a in ("--repo", "-R"):
            i += 2
        elif a.startswith("-"):
            raise Unlisted("flag " + a)
        else:
            rest.append(a); i += 1
    return fields, expr, rest


def pick(obj, fields):
    return {f: obj.get(f) for f in fields.split(",")}


def dispatch(state, argv, log):
    if not argv:
        raise Unlisted("empty")
    cmd, args = argv[0], argv[1:]
    if cmd == "repo" and args[:1] == ["view"]:
        log["kind"] = "repo"; fault(state, "repo")
        fields, expr, rest = parse_flags(args[1:])
        if rest:
            raise Unlisted("repo view with a repository argument")
        obj = {"nameWithOwner": state["repo"], "name": state["repo"].split("/")[1],
               "owner": {"login": state["repo"].split("/")[0]},
               "defaultBranchRef": {"name": state["default_branch"]},
               "url": "https://github.com/" + state["repo"]}
        return emit(pick(obj, fields) if fields else obj, expr)
    if cmd == "pr" and args[:1] == ["checks"]:
        log["kind"] = "checks"
        fields, expr, rest = parse_flags(args[1:])
        fault(state, "checks")
        if len(rest) != 1 or not fields:
            raise Unlisted("pr checks shape")
        checks = state.get("checks", {}).get(rest[0])
        if checks is None:
            die("could not find pull request", 1)
        if not checks:
            die("no checks reported on the 'feature/work' branch", 1)
        return emit([pick(c, fields) for c in checks], expr)
    if cmd == "pr" and args[:1] == ["view"]:
        log["kind"] = "guard-pr-view"
        fields, expr, rest = parse_flags(args[1:])
        if fields != "comments,headRefOid" or expr is not None or len(rest) > 1:
            raise Unlisted("pr view shape")
        pr = state["prs"].get(rest[0] if rest else state.get("branch_pr", "7"))
        if pr is None:
            die("could not find pull request", 1)
        head = g(pr, "head", "sha")
        body = ("findings\n<!-- pre-merge-review:done sha=%s -->" % head) if state.get("marker", True) else "no marker"
        return emit({"headRefOid": head, "comments": [{"body": body}]}, None)
    if cmd == "api":
        return do_api(state, args, log)
    raise Unlisted(" ".join(argv[:2]))


def is_verify_pr(argv):
    """A generic read of repos/R/pulls/N without --jq: one per verify call."""
    if argv[:1] != ["api"]:
        return False
    try:
        o = parse_api(argv[1:])
    except (Unlisted, IndexError):
        return False
    return o["expr"] is None and re.search(r"(^|/)pulls/[0-9]+(\?|$)", o["path"]) is not None


def main():
    state_path = sys.argv[1]
    argv = sys.argv[2:]
    with open(state_path + ".lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        with open(state_path, encoding="utf-8") as f:
            state = json.load(f)
        if is_verify_pr(argv):
            state["count_verify"] = state.get("count_verify", 0) + 1
        if argv[:2] == ["pr", "checks"]:
            state["count_checks"] = state.get("count_checks", 0) + 1
        with open(state_path, "w", encoding="utf-8") as f:
            json.dump(state, f)
    eff = effective(state)
    log = {"argv": argv, "kind": None, "unlisted": False,
           "env": {k: os.environ.get(k) for k in ("GH_REPO", "GH_HOST")}}
    code = 0
    try:
        dispatch(eff, argv, log)
    except Unlisted as e:
        log["unlisted"] = True
        log["why"] = str(e)
        sys.stderr.write("fake gh (lme-858): unlisted invocation: gh %s\n" % " ".join(argv))
        code = 64
    except SystemExit as e:
        code = e.code if isinstance(e.code, int) else 1
    finally:
        with open(state_path + ".lock", "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            with open(state["calls"], "a", encoding="utf-8") as f:
                f.write(json.dumps(log) + "\n")
    sys.stdout.flush()
    sys.exit(code)


if __name__ == "__main__":
    main()

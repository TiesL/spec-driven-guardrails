#!/usr/bin/env python3
"""Fake `gh` for the local macOS evidence Module (#857, A84 private gh/git adapter Seam).

Invoked as `python3 -I lme-857-gh.py <state.json> <gh arguments...>` by a
`gh` shim that test/fixtures/lme-857.py writes first on the caller PATH.
It emulates the GitHub surface `local-macos-evidence.sh run <pr>` needs and
nothing else, against one fixture repository and one open PR:

  gh auth status | gh auth token
  gh repo view [OWNER/NAME] [--json F[,F]] [--jq|-q EXPR]
  gh repo clone OWNER/NAME DIR [-- git clone args]
  gh pr view N [--repo R] --json F[,F] [--jq|-q EXPR]
  gh pr comment N [--repo R] (--body B | --body-file F)
  gh api [--method M|-X M] PATH [-f k=v] [-F k=v|k=@file] [--input F]
         [--jq|-q EXPR] [--paginate] [-H H] [--silent]
     PATH: user, repos/O/N, repos/O/N/pulls/N, repos/O/N/issues/N/comments
           (GET, POST), repos/O/N/issues/comments/ID (GET),
           repos/O/N/compare/B...H?per_page=N&page=K (GET; #884, served by
           lme-884-compare.py from the bare repository's B..H)

`--jq` accepts a pipe of simple paths only (`.a.b`, `.[0]`, `.[]`,
`.[].a`). Anything else exits 64 naming the invocation, so a Module that
needs more sees why. Every invocation is appended to `calls.jsonl`.

Live PR data comes from the fixture's bare repository, so the head, base and
merge identities follow the refs the case (or the fake suite) moves. Faults
in the state file: `head_after_queries`/`base_after_queries` (report a moved
SHA once that many PR queries were answered), `head_when_file`
(report a moved head once a file exists), `author` (login stamped on new
comments), `fail_record_post` (POST of a body holding the v1 schema fails),
`lost_post`/`swap_post` (1-based post ordinal returned as 404, or returned
with the body of the post before it). #1200 (A193 D6): `stall` ({point,
marker, release, max, after}; see stall()) holds one request at point `pr`,
`chunk_get`, `record_get`, `record_post_before` or `record_post_after`;
`fail_record_after_store` stores the record and then fails the POST.

#884 (A84 addendum "Seams"): the PR object carries `user.login` (the
fixture login) by default. `pr_edit` ([[dotted path, value], ...]; value
"__absent__" drops the key) changes the served PR object, `pr_state` its
`state`, `clone_fail` makes `repo clone` fail, `compare` configures the
compare pages (see lme-884-compare.py) and `compare_fault` ({exit, stdout,
stderr, sleep}) replaces every compare answer.
"""
import fcntl
import importlib.util
import json
import os
import re
import subprocess
import sys
import time
import urllib.parse

SCHEMA_MARK = '"schema":"sdg.local-macos-evidence/1"'
_spec = importlib.util.spec_from_file_location(
    "lme884compare", os.path.join(os.path.dirname(os.path.abspath(__file__)), "lme-884-compare.py"))
COMPARE = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(COMPARE)


def edit_pr(obj, edits):
    """Apply [[dotted path, value]] edits; "__absent__" drops the key."""
    for path, value in edits or []:
        keys = path.split(".")
        cur = obj
        for k in keys[:-1]:
            cur = cur.get(k) if isinstance(cur, dict) else None
        if not isinstance(cur, dict):
            continue
        if value == COMPARE.ABSENT:
            cur.pop(keys[-1], None)
        else:
            cur[keys[-1]] = value
    return obj


def die(msg, code=1):
    sys.stderr.write(msg + "\n")
    sys.exit(code)


def unsupported(argv):
    die("fake gh (lme-857): unsupported invocation: gh " + " ".join(argv), 64)


def git(state, *args):
    return subprocess.run(["git", "--git-dir", state["bare"]] + list(args),
                          check=True, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL).stdout.decode().strip()


def ref(state, name):
    try:
        return git(state, "rev-parse", "-q", "--verify", name + "^{commit}")
    except subprocess.CalledProcessError:
        return None


def pr_identity(state):
    state["pr_queries"] = state.get("pr_queries", 0) + 1
    n = state["pr_queries"]
    head = ref(state, "refs/pull/%d/head" % state["pr"])
    base = ref(state, "refs/heads/" + state["base_ref"])
    if state.get("head_after_queries") and n > state["head_after_queries"]:
        head = state["moved_head"]
    if state.get("base_after_queries") and n > state["base_after_queries"]:
        base = state["moved_base"]
    if state.get("head_when_file") and os.path.exists(state["head_when_file"]):
        head = state["moved_head"]
    merge = ref(state, "refs/pull/%d/merge" % state["pr"])
    return head, base, merge


def repo_obj(state):
    owner, name = state["repo"].split("/")
    return {
        "nameWithOwner": state["repo"], "name": name, "owner": {"login": owner},
        "full_name": state["repo"], "url": "https://github.com/" + state["repo"],
        "html_url": "https://github.com/" + state["repo"],
        "clone_url": "https://github.com/%s.git" % state["repo"],
        "sshUrl": "git@github.com:%s.git" % state["repo"],
        "ssh_url": "git@github.com:%s.git" % state["repo"],
        "defaultBranchRef": {"name": state["base_ref"]},
        "default_branch": state["base_ref"],
    }


def stall(state, point):
    """Hold the first request at `point` (#1200): write the fake's PID to `marker`, then wait for the
    `release` file, at most `max` seconds. The state is saved first, so that a comment stored before the
    stall stays when the fake is killed. A `pr` stall waits only once the file `after` exists."""
    s = state.get("stall")
    if not s or s.get("done") or s["point"] != point or (s.get("after") and not os.path.exists(s["after"])):
        return
    s["done"] = True
    with open(STATE_PATH, "w", encoding="utf-8") as f:
        json.dump(state, f)
    with open(s["marker"] + ".tmp", "w") as f:
        f.write(str(os.getpid()))
    os.rename(s["marker"] + ".tmp", s["marker"])
    end = time.time() + s.get("max", 25)
    while not os.path.exists(s["release"]) and time.time() < end:
        time.sleep(0.1)


def comment_view(state, c):
    """The comment as GitHub returns it, after read faults."""
    if state.get("lost_post") == c["ordinal"]:
        return None
    out = dict(c)
    if state.get("swap_post") == c["ordinal"] and c["ordinal"] > 1:
        out["body"] = state["comments"][c["ordinal"] - 2]["body"]
    out.pop("ordinal", None)
    return out


def new_comment(state, body):
    if state.get("fail_record_post") and SCHEMA_MARK in body:
        die("HTTP 502: Bad Gateway (fake gh: record post refused)")
    state["next_id"] = state.get("next_id", 9000) + 1
    cid = state["next_id"]
    owner_repo = state["repo"]
    c = {
        "id": cid, "node_id": "IC_fixture%d" % cid,
        "url": "https://api.github.com/repos/%s/issues/comments/%d" % (owner_repo, cid),
        "html_url": "https://github.com/%s/pull/%d#issuecomment-%d" % (owner_repo, state["pr"], cid),
        "issue_url": "https://api.github.com/repos/%s/issues/%d" % (owner_repo, state["pr"]),
        "body": body, "user": {"login": state.get("author") or state["login"]},
        "created_at": "2026-12-03T10:00:00Z", "updated_at": "2026-12-03T10:00:00Z",
        "ordinal": len(state["comments"]) + 1,
    }
    state["comments"].append(c)
    return comment_view(state, c) or {k: v for k, v in c.items() if k != "ordinal"}


def jq(value, expr):
    results = [value]
    for stage in [s.strip() for s in expr.split("|")]:
        if not stage.startswith("."):
            return None
        nxt = []
        for v in results:
            got = walk(v, stage)
            if got is None:
                return None
            nxt.extend(got)
        results = nxt
    return results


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
                if idx == "":
                    if not isinstance(x, list):
                        return None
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


def emit(argv, value, expr, silent=False):
    if silent:
        return
    if expr is None:
        sys.stdout.write(json.dumps(value) + "\n")
        return
    out = jq(value, expr)
    if out is None:
        unsupported(argv)
    for v in out:
        if isinstance(v, str):
            sys.stdout.write(v + "\n")
        elif v is None:
            sys.stdout.write("null\n")
        else:
            sys.stdout.write(json.dumps(v) + "\n")


def take(args, i):
    if i + 1 >= len(args):
        die("fake gh: flag needs a value: " + args[i], 2)
    return args[i + 1]


def pick(obj, fields):
    return {f: obj.get(f) for f in fields.split(",")}


def strip_repo_path(path):
    for prefix in ("https://api.github.com/", "/"):
        if path.startswith(prefix):
            path = path[len(prefix):]
    return path.split("?")[0]


def do_api(state, argv, args):
    method, path, fields, expr, silent, input_file = None, None, {}, None, False, None
    i = 0
    while i < len(args):
        a = args[i]
        if a in ("-X", "--method"):
            method = take(args, i).upper(); i += 2
        elif a in ("-f", "--raw-field", "-F", "--field"):
            k, _, v = take(args, i).partition("=")
            if a in ("-F", "--field") and v.startswith("@"):
                v = sys.stdin.read() if v == "@-" else open(v[1:], encoding="utf-8").read()
            fields[k] = v; i += 2
        elif a == "--input":
            input_file = take(args, i); i += 2
        elif a in ("--jq", "-q"):
            expr = take(args, i); i += 2
        elif a in ("-H", "--header", "--hostname"):
            i += 2
        elif a in ("--paginate", "--slurp"):
            i += 1
        elif a == "--silent":
            silent = True; i += 1
        elif a.startswith("-"):
            unsupported(argv)
        elif path is None:
            path = a; i += 1
        else:
            unsupported(argv)
    if path is None:
        unsupported(argv)
    if input_file is not None:
        data = sys.stdin.read() if input_file == "-" else open(input_file, encoding="utf-8").read()
        fields.update(json.loads(data))
    method = method or ("POST" if fields else "GET")
    p = strip_repo_path(path)
    base = "repos/" + state["repo"]
    pr = state["pr"]
    if p == "user" and method == "GET":
        return emit(argv, {"login": state["login"]}, expr, silent)
    if p == base and method == "GET":
        return emit(argv, repo_obj(state), expr, silent)
    if p == "%s/pulls/%d" % (base, pr) and method == "GET":
        stall(state, "pr")
        head, basesha, merge = pr_identity(state)
        return emit(argv, edit_pr({
            "number": pr, "state": state.get("pr_state", "open"),
            "html_url": "https://github.com/%s/pull/%d" % (state["repo"], pr),
            "user": {"login": state["login"], "type": "User"},
            "head": {"sha": head, "ref": "feature", "repo": {"full_name": state["repo"]}},
            "base": {"sha": basesha, "ref": state["base_ref"], "repo": {"full_name": state["repo"]}},
            "merge_commit_sha": merge, "mergeable": None if merge is None else True,
        }, state.get("pr_edit")), expr, silent)
    m = re.match(r"^%s/compare/([0-9a-f]{40})\.\.\.([0-9a-f]{40})$" % re.escape(base), p)
    if m and method == "GET":
        f = state.get("compare_fault")
        if f:
            if f.get("sleep"):
                time.sleep(f["sleep"])
            if "stdout" in f:
                sys.stdout.write(f["stdout"])
            if f.get("stderr"):
                sys.stderr.write(f["stderr"] + "\n")
            sys.exit(f.get("exit", 0))
        query = urllib.parse.parse_qs(path.partition("?")[2])
        try:
            number = int(query.get("page", ["1"])[0])
            per_page = int(query.get("per_page", ["250"])[0])
        except ValueError:
            unsupported(argv)
        value, missing = COMPARE.page(state.get("compare"), state["bare"], state["repo"], m.group(1),
                                      m.group(2), number, per_page, state["login"])
        if missing:
            die("gh: Not Found (HTTP 404)", 1)
        if isinstance(value, str):
            sys.stdout.write(value)
            return
        return emit(argv, value, expr, silent)
    if p == "%s/issues/%d/comments" % (base, pr):
        if method == "POST":
            if "body" not in fields:
                die("HTTP 422: body is missing", 1)
            is_record = SCHEMA_MARK in fields["body"]
            if is_record:
                stall(state, "record_post_before")
            posted = new_comment(state, fields["body"])
            if is_record:
                stall(state, "record_post_after")
                if state.get("fail_record_after_store"):
                    die("HTTP 502: Bad Gateway (fake gh: record stored, response lost)")
            return emit(argv, posted, expr, silent)
        if method == "GET":
            views = [comment_view(state, c) for c in state["comments"]]
            return emit(argv, [v for v in views if v is not None], expr, silent)
    if p.startswith(base + "/issues/comments/") and method == "GET":
        cid = p.rsplit("/", 1)[1]
        for c in state["comments"]:
            if str(c["id"]) == cid:
                stall(state, "record_get" if SCHEMA_MARK in c["body"] else "chunk_get")
                v = comment_view(state, c)
                if v is None:
                    break
                return emit(argv, v, expr, silent)
        die("gh: Not Found (HTTP 404)", 1)
    if p.startswith("repos/") and not p.startswith(base):
        die("gh: Not Found (HTTP 404)", 1)
    unsupported(argv)


def parse_json_flags(argv, args):
    fields, expr, repo, rest = None, None, None, []
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--json":
            fields = take(args, i); i += 2
        elif a in ("--jq", "-q"):
            expr = take(args, i); i += 2
        elif a in ("--repo", "-R"):
            repo = take(args, i); i += 2
        elif a.startswith("-"):
            unsupported(argv)
        else:
            rest.append(a); i += 1
    return fields, expr, repo, rest


def check_repo(state, repo):
    if repo is not None and repo not in (state["repo"], "https://github.com/" + state["repo"]):
        die("GraphQL: Could not resolve to a Repository (fake gh)", 1)


STATE_PATH = None


def main():
    global STATE_PATH
    state_path = STATE_PATH = sys.argv[1]
    argv = sys.argv[2:]
    with open(state_path + ".lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        with open(state_path, encoding="utf-8") as f:
            state = json.load(f)
        with open(state["calls"], "a", encoding="utf-8") as f:
            f.write(json.dumps(argv) + "\n")
        try:
            dispatch(state, argv)
        finally:
            with open(state_path, "w", encoding="utf-8") as f:
                json.dump(state, f)


def dispatch(state, argv):
    if not argv:
        unsupported(argv)
    cmd, args = argv[0], argv[1:]
    if cmd == "auth" and args[:1] == ["status"]:
        sys.stderr.write("github.com\n  Logged in to github.com account %s (fixture)\n" % state["login"])
        return
    if cmd == "auth" and args[:1] == ["token"]:
        sys.stdout.write("fixture-token\n")
        return
    if cmd == "api":
        return do_api(state, argv, args)
    if cmd == "repo" and args[:1] == ["view"]:
        fields, expr, repo, rest = parse_json_flags(argv, args[1:])
        check_repo(state, rest[0] if rest else repo)
        obj = repo_obj(state)
        return emit(argv, pick(obj, fields) if fields else obj, expr)
    if cmd == "repo" and args[:1] == ["clone"]:
        rest = args[1:]
        extra = []
        if "--" in rest:
            extra = rest[rest.index("--") + 1:]
            rest = rest[:rest.index("--")]
        if not rest or len(rest) > 2:
            unsupported(argv)
        check_repo(state, rest[0])
        if state.get("clone_fail"):
            die("fatal: could not read from remote repository (fake gh: clone_fail)", 128)
        target = rest[1] if len(rest) == 2 else rest[0].split("/")[-1]
        sys.exit(subprocess.run(["git", "clone", "-q"] + extra + [state["bare"], target]).returncode)
    if cmd == "pr" and args[:1] == ["view"]:
        fields, expr, repo, rest = parse_json_flags(argv, args[1:])
        check_repo(state, repo)
        if rest != [str(state["pr"])] or not fields:
            die("GraphQL: Could not resolve to a PullRequest (fake gh)", 1) if rest else unsupported(argv)
        head, base, merge = pr_identity(state)
        obj = {
            "number": state["pr"], "state": "OPEN",
            "url": "https://github.com/%s/pull/%d" % (state["repo"], state["pr"]),
            "headRefOid": head, "baseRefOid": base, "headRefName": "feature",
            "baseRefName": state["base_ref"], "isCrossRepository": False,
            "headRepository": {"name": state["repo"].split("/")[1]},
            "headRepositoryOwner": {"login": state["repo"].split("/")[0]},
            "potentialMergeCommit": None if merge is None else {"oid": merge},
            "mergeCommit": None,
        }
        return emit(argv, pick(obj, fields), expr)
    if cmd == "pr" and args[:1] == ["comment"]:
        rest, body, repo = [], None, None
        a = args[1:]
        i = 0
        while i < len(a):
            if a[i] in ("--body", "-b"):
                body = take(a, i); i += 2
            elif a[i] in ("--body-file", "-F"):
                fn = take(a, i)
                body = sys.stdin.read() if fn == "-" else open(fn, encoding="utf-8").read(); i += 2
            elif a[i] in ("--repo", "-R"):
                repo = take(a, i); i += 2
            elif a[i].startswith("-"):
                unsupported(argv)
            else:
                rest.append(a[i]); i += 1
        check_repo(state, repo)
        if rest != [str(state["pr"])] or body is None:
            unsupported(argv)
        c = new_comment(state, body)
        sys.stdout.write(c["html_url"] + "\n")
        return
    unsupported(argv)


if __name__ == "__main__":
    main()

#!/usr/bin/env bash
# local-macos-evidence.sh — local macOS evidence Module (A83, A84; F80; #857).
#
# Interface:
#   local-macos-evidence.sh run <pr-number>
#   local-macos-evidence.sh --help
#
# `run` tests GitHub's merge ref of one PR of the current repository on this
# Mac, in a newly created clone, and publishes the complete log plus one
# canonical v1 record as PR comments under the authenticated gh account. See
# usage() for the evidence limit, the exit codes and the duration. `verify`
# (#858) belongs to this same Module.
#
# Private test settings (never `run` flags; A84 addendum):
#   LOCAL_MACOS_EVIDENCE_TEST_LOCK_DIR        lock directory instead of the
#                                             per-user one under /tmp
#   LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS wall deadline instead of 5400
# `gh` and `sw_vers` resolve through the caller PATH and git uses the caller
# global config, so fixtures substitute them at that Seam.
#
# Needs: gh (authenticated), git, python3, sw_vers. Bash 3.2 compatible: no
# declare -A, no mapfile, no ${var,,}, no wait -n.

set -uo pipefail
export PYTHONDONTWRITEBYTECODE=1

SCHEMA="sdg.local-macos-evidence/1"
SUITE_PATH="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
IDENTITY_COMMAND="/bin/bash test/platform-identity.sh"
SUITE_COMMAND="/bin/bash test/run.sh"
DEFAULT_DEADLINE_SECONDS=5400
LIMIT_TEXT="Evidence limit: this record gives auditability and catches accidental edits and stale reuse. It does not prove an honest run, does not prove that another Mac or macOS version would pass, and does not protect against a dishonest maintainer. It is single-maintainer operational evidence, not independent attestation."

usage() {
  cat <<EOF
Usage: local-macos-evidence.sh run <pr-number>
       local-macos-evidence.sh --help

Runs the full test suite of a PR's GitHub merge ref on this Mac and publishes
the evidence as PR comments (A83, A84; F80).

run <pr-number>
  Resolves the repository from the current directory and the PR through the
  authenticated gh account. Clones it anew into a temporary directory,
  fetches the PR head H and GitHub's merge ref refs/pull/<pr>/merge as M,
  requires M's parents to be the live base B then H, and runs, from M's clean
  tree, with a new empty HOME, PATH=$SUITE_PATH,
  LANG=LC_ALL=en_US.UTF-8 and TEST_SHARD unset:
    1. $IDENTITY_COMMAND
    2. $SUITE_COMMAND   (unsharded, all cases)
  Only a complete passing run (both exits 0, every test/cases/*.sh of M
  counted, clean and unchanged tree, H, B and M unmoved) publishes: the
  complete log as a linked chain of PR comments, then one comment holding
  the canonical v1 record ($SCHEMA). On success it prints
  record_comment_url=<url> and log_url=<url>.

Duration: a full run takes about 45 minutes. A 90-minute wall timeout
covers clone through the suite; a timed-out or interrupted run leaves no
record and must be redone. One run at a time per macOS user (8 GB Mac): a
second run exits 75 while the lock exists.

TEST_JOBS: the suite uses test/run.sh's default of at most four workers.
A caller TEST_JOBS of 1 to 4 lowers that and is recorded in the record; any
other non-empty value is refused before anything runs.

$LIMIT_TEXT

Exit codes: 0 record published; 2 usage, prerequisite or malformed lookup;
75 another run holds the lock (or a stale lock needs manual inspection);
124 timeout; 130 interrupted; 1 any other invalid run, failed check or
publication. Only 0 is evidence. A failed publication may leave log chunk
comments without a record; they cannot verify.
EOF
}

die() {
  # die <exit code> <reason>
  echo "local-macos-evidence: $2" >&2
  echo "local-macos-evidence: the run left no valid record." >&2
  exit "$1"
}

is_sha() {
  case "$1" in
    *[!0-9a-f]*) return 1 ;;
  esac
  [ "${#1}" -eq 40 ]
}

# --- arguments --------------------------------------------------------------
case "${1:-}" in
  -h|--help)
    if [ "$#" -ne 1 ]; then usage >&2; exit 2; fi
    usage
    exit 0
    ;;
  run) ;;
  *) usage >&2; exit 2 ;;
esac
if [ "$#" -ne 2 ]; then usage >&2; exit 2; fi
case "$2" in
  ''|0*|*[!0-9]*) usage >&2; exit 2 ;;
esac
PR="$2"

JOBS="${TEST_JOBS:-}"
case "$JOBS" in
  ''|1|2|3|4) ;;
  *) die 2 "TEST_JOBS must be 1, 2, 3 or 4 (or unset for the default of at most four workers), not '$JOBS'" ;;
esac

DEADLINE_SECONDS="${LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS:-$DEFAULT_DEADLINE_SECONDS}"
case "$DEADLINE_SECONDS" in
  ''|0*|*[!0-9]*) die 2 "LOCAL_MACOS_EVIDENCE_TEST_DEADLINE_SECONDS must be a positive integer" ;;
esac

for tool in gh git python3 sw_vers uname mktemp; do
  command -v "$tool" >/dev/null 2>&1 || die 2 "$tool is not on PATH"
done

# The script whose bytes the record binds (runner_blob_sha).
SELF="${BASH_SOURCE[0]}"
case "$SELF" in
  */*) ;;
  *) SELF="$(command -v -- "$SELF")" ;;
esac

# A hook or git alias may export repo-local git variables; they would point
# the clone's git calls at another repository (#377).
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY \
  GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR GIT_PREFIX GIT_NAMESPACE

# --- lock, cleanup, signals -------------------------------------------------
LOCK_DIR="${LOCAL_MACOS_EVIDENCE_TEST_LOCK_DIR:-/tmp/local-macos-evidence.$(id -u).lock}"
LOCK_OWNED=0
WORK=""
CHILD=""

kill_child() {
  [ -n "$CHILD" ] || return 0
  kill -TERM -- "-$CHILD" 2>/dev/null || kill -TERM "$CHILD" 2>/dev/null
  i=0
  while kill -0 -- "-$CHILD" 2>/dev/null && [ "$i" -lt 50 ]; do
    sleep 0.1
    i=$((i + 1))
  done
  kill -KILL -- "-$CHILD" 2>/dev/null
  wait "$CHILD" 2>/dev/null
  CHILD=""
}

cleanup() {
  kill_child
  if [ -n "$WORK" ] && [ -d "$WORK" ]; then
    chmod -R u+w "$WORK" 2>/dev/null
    rm -rf "$WORK"
  fi
  if [ "$LOCK_OWNED" -eq 1 ]; then
    rm -f "$LOCK_DIR/owner"
    rmdir "$LOCK_DIR" 2>/dev/null
  fi
}

on_signal() {
  trap - INT HUP TERM
  echo "local-macos-evidence: interrupted; the run is invalid and must be redone." >&2
  kill_child
  exit 130
}

if ! mkdir "$LOCK_DIR" 2>/dev/null; then
  echo "local-macos-evidence: another local suite run holds the lock $LOCK_DIR." >&2
  if [ -r "$LOCK_DIR/owner" ]; then
    echo "local-macos-evidence: owner: $(cat "$LOCK_DIR/owner")" >&2
  fi
  echo "local-macos-evidence: if no run is active, it is a stale lock from a crashed run: inspect it, then remove it by hand." >&2
  exit 75
fi
LOCK_OWNED=1
trap cleanup EXIT
trap on_signal INT HUP TERM
printf 'pid %s, started %s, PR %s, from %s\n' "$$" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$PR" "$(pwd)" \
  >"$LOCK_DIR/owner"

STARTED_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
DEADLINE=$(( $(date +%s) + DEADLINE_SECONDS ))

WORK="$(mktemp -d "${TMPDIR:-/tmp}/local-macos-evidence.XXXXXX")" || die 1 "cannot create a temporary directory"
WORK="$(cd "$WORK" && pwd -P)"
CLONE="$WORK/clone"
SUITE_HOME="$WORK/home"
LOG="$WORK/run.log"

# Starts a command in its own process group with default signal dispositions
# (a background job of a non-interactive shell inherits SIGINT ignored, and
# nested suites must be able to trap it), stdin from /dev/null.
SPAWN='import os, signal, sys
os.setpgid(0, 0)
for s in (signal.SIGINT, signal.SIGQUIT, signal.SIGTERM, signal.SIGHUP, signal.SIGPIPE):
    signal.signal(s, signal.SIG_DFL)
fd = os.open(os.devnull, os.O_RDONLY)
os.dup2(fd, 0)
os.execvp(sys.argv[1], sys.argv[1:])'

# run_bounded <output file> <directory> <command...>: runs the command under
# the wall deadline, output to the file; sets RC. Waiting with `wait` keeps
# the INT/TERM trap prompt while the command runs.
run_bounded() {
  out="$1"
  dir="$2"
  shift 2
  ( cd "$dir" && exec python3 -I -c "$SPAWN" "$@" ) >"$out" 2>&1 &
  CHILD=$!
  while kill -0 "$CHILD" 2>/dev/null; do
    if [ "$(date +%s)" -ge "$DEADLINE" ]; then
      trap - INT HUP TERM
      echo "local-macos-evidence: the ${DEADLINE_SECONDS}-second wall deadline expired; the run is invalid and must be redone." >&2
      kill_child
      exit 124
    fi
    sleep 0.2 &
    wait $!
  done
  wait "$CHILD"
  RC=$?
  CHILD=""
}

# Git on the clone without system or global config, so a caller excludes
# file or alias cannot hide or alter what status and rev-parse report.
cgit() {
  GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$CLONE" "$@"
}

# Live H, B and state of the PR, from one lookup: sets PR_HEAD PR_BASE.
lookup_pr() {
  gh api "repos/$REPO/pulls/$PR" >"$WORK/pr.json" 2>"$WORK/pr.err" ||
    die 2 "PR $PR lookup in $REPO failed: $(cat "$WORK/pr.err")"
  fields="$(lme_py pr "$WORK/pr.json")" || die 2 "PR $PR lookup returned malformed data"
  # Three alphanumeric words (the helper validated them): split on purpose.
  # shellcheck disable=SC2086
  set -- $fields
  [ "$#" -eq 3 ] && is_sha "$1" && is_sha "$2" || die 2 "PR $PR lookup returned no head and base SHA"
  [ "$3" = "open" ] || die 1 "PR $PR is $3, not open"
  PR_HEAD="$1"
  PR_BASE="$2"
}

remote_merge_sha() {
  git -C "$CLONE" ls-remote origin "refs/pull/$PR/merge" 2>/dev/null | cut -f1
}

ensure_newline() {
  if [ -s "$1" ] && [ "$(tail -c 1 "$1" | od -An -c | tr -d ' ')" != '\n' ]; then
    printf '\n' >>"$1"
  fi
}

# --- python helper: JSON, canonical record, publication ---------------------
lme_py() {
  python3 -I - "$@" <<'PY'
import base64
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile

CHUNK_BYTES = 30 * 1024
LOG_SCHEMA = "sdg.local-macos-evidence-log/1"
HEADER = re.compile(r"^<!-- " + re.escape(LOG_SCHEMA) +
                    r" run=([0-9a-f]{16}) index=([0-9]+) total=([0-9]+) -->$", re.M)
PREVIOUS = re.compile(r"^Previous chunk: (none|https://\S+)$", re.M)
PAYLOAD = re.compile(r"^~~~base64\n((?:[A-Za-z0-9+/=]+\n)+)~~~$", re.M)


def die(msg):
    sys.stderr.write("local-macos-evidence: " + msg + "\n")
    sys.exit(1)


def canonical(obj):
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def gh(args, what):
    p = subprocess.run(["gh"] + args, stdin=subprocess.DEVNULL,
                       stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:
        die("%s failed: %s" % (what, p.stderr.decode("utf-8", "replace").strip()))
    try:
        return json.loads(p.stdout.decode("utf-8"))
    except ValueError:
        die("%s returned no JSON" % what)


def cmd_pr(path):
    with open(path, encoding="utf-8") as f:
        pr = json.load(f)
    head = (pr.get("head") or {}).get("sha")
    base = (pr.get("base") or {}).get("sha")
    state = pr.get("state")
    for v in (head, base, state):
        if not isinstance(v, str) or not re.match(r"^[0-9A-Za-z]+$", v):
            sys.exit(1)
    print(head, base, state)


def cmd_publish():
    env = os.environ
    repo, pr, login, work = env["LME_REPO"], int(env["LME_PR"]), env["LME_LOGIN"], env["LME_WORK"]
    comments = "repos/%s/issues/%d/comments" % (repo, pr)

    def post(body, what):
        fd, tmp = tempfile.mkstemp(dir=work)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump({"body": body}, f)
        c = gh(["api", "--method", "POST", comments, "--input", tmp], what)
        os.unlink(tmp)
        url = c.get("html_url") if isinstance(c, dict) else None
        if not isinstance(url, str) or not url.startswith("https://"):
            die("%s returned no comment URL" % what)
        return url

    def fetch(url, what):
        m = re.search(r"#issuecomment-([0-9]+)$", url)
        if not m:
            die("%s: %s is not a PR comment URL" % (what, url))
        c = gh(["api", "repos/%s/issues/comments/%s" % (repo, m.group(1))], what)
        author = ((c.get("user") or {}).get("login")) if isinstance(c, dict) else None
        if author != login:
            die("%s: comment %s is authored by %r, not the authenticated %r" % (what, url, author, login))
        body = c.get("body")
        if not isinstance(body, str):
            die("%s: comment %s has no body" % (what, url))
        return body.replace("\r\n", "\n")

    with open(env["LME_LOG"], "rb") as f:
        log = f.read()
    log_sha = hashlib.sha256(log).hexdigest()
    with open(env["LME_IDENTITY"], encoding="utf-8") as f:
        identity = f.read().splitlines()
    if len(identity) != 5:
        die("the identity check printed %d lines, expected 5" % len(identity))

    # 1. The complete log as a linked chain of comments, in order.
    parts = [log[i:i + CHUNK_BYTES] for i in range(0, len(log), CHUNK_BYTES)] or [b""]
    total = len(parts)
    run_id = os.urandom(8).hex()
    prev = None
    for index, part in enumerate(parts):
        b64 = base64.b64encode(part).decode("ascii")
        lines = "".join(b64[i:i + 76] + "\n" for i in range(0, len(b64), 76))
        body = ("<!-- %s run=%s index=%d total=%d -->\n"
                "Local macOS evidence log of PR #%d, chunk %d of %d (run %s).\n"
                "Previous chunk: %s\n"
                "Chunk: %d raw bytes, SHA-256 %s. The raw bytes are the base64 lines below.\n"
                "\n~~~base64\n%s~~~\n"
                % (LOG_SCHEMA, run_id, index, total, pr, index + 1, total, run_id,
                   prev or "none", len(part), hashlib.sha256(part).hexdigest(), lines))
        prev = post(body, "posting log chunk %d of %d" % (index + 1, total))
    log_url = prev

    # 2. Walk the chain back from the last chunk and recompute the digest.
    url, recovered = log_url, []
    for index in range(total - 1, -1, -1):
        what = "reading back log chunk %d of %d" % (index + 1, total)
        body = fetch(url, what)
        h, p, d = HEADER.search(body), PREVIOUS.search(body), PAYLOAD.search(body)
        if not (h and p and d):
            die("%s: the chunk is not in the log chunk format" % what)
        if (h.group(1), int(h.group(2)), int(h.group(3))) != (run_id, index, total):
            die("%s: found run %s chunk index %s of %s" % (what, h.group(1), h.group(2), h.group(3)))
        if (p.group(1) == "none") != (index == 0):
            die("%s: wrong previous-chunk link %s" % (what, p.group(1)))
        try:
            recovered.append(base64.b64decode(d.group(1).replace("\n", ""), validate=True))
        except (ValueError, TypeError):
            die("%s: the payload is not valid base64" % what)
        url = p.group(1)
    recovered.reverse()
    if hashlib.sha256(b"".join(recovered)).hexdigest() != log_sha:
        die("the log read back from the comment chain does not match the run log digest")

    # 3. The canonical v1 record, posted only after the log is retained.
    jobs = env.get("LME_TEST_JOBS") or "<unset>"
    record = {
        "schema": env["LME_SCHEMA"],
        "repository": repo,
        "pr": pr,
        "head_sha": env["LME_HEAD"],
        "base_sha": env["LME_BASE"],
        "merge_sha": env["LME_MERGE"],
        "tree_sha": env["LME_TREE"],
        "commands": [env["LME_IDENTITY_COMMAND"], env["LME_SUITE_COMMAND"]],
        "environment": {"HOME": "<temporary>", "PATH": env["LME_SUITE_PATH"],
                        "LANG": "en_US.UTF-8", "LC_ALL": "en_US.UTF-8",
                        "TEST_SHARD": "<unset>", "TEST_JOBS": jobs},
        "platform": {"identity_lines": identity, "macos_version": env["LME_MACOS_VERSION"],
                     "macos_build": env["LME_MACOS_BUILD"], "architecture": env["LME_ARCH"]},
        "started_utc": env["LME_STARTED"],
        "ended_utc": env["LME_ENDED"],
        "case_count": int(env["LME_CASES"]),
        "exit_codes": [0, 0],
        "preflight_clean": True,
        "postflight_clean": True,
        "runner_blob_sha": env["LME_BLOB"],
        "log_sha256": log_sha,
        "log_url": log_url,
        "log_chunk_count": total,
    }
    record["fields_sha256"] = hashlib.sha256(canonical(record).encode("utf-8")).hexdigest()
    line = canonical(record)
    body = ("<!-- %s -->\n"
            "Local macOS evidence record for PR #%d: merge %s (tree %s) of head %s into base %s; "
            "%d cases passed on macOS %s (%s, %s).\n"
            "\n~~~json\n%s\n~~~\n\n"
            "Complete log: %d linked comment(s), SHA-256 %s, last chunk %s\n\n%s\n"
            % (env["LME_SCHEMA"], pr, record["merge_sha"], record["tree_sha"], record["head_sha"],
               record["base_sha"], record["case_count"], env["LME_MACOS_VERSION"],
               env["LME_MACOS_BUILD"], env["LME_ARCH"], line, total,
               log_sha, log_url, env["LME_LIMIT"]))
    record_url = post(body, "posting the record comment")
    if line + "\n" not in fetch(record_url, "reading back the record comment"):
        die("the record comment read back from %s does not hold the posted record" % record_url)
    print("record_comment_url=" + record_url)
    print("log_url=" + log_url)


if sys.argv[1] == "pr":
    cmd_pr(sys.argv[2])
elif sys.argv[1] == "publish":
    cmd_publish()
else:
    die("internal: unknown helper command")
PY
}

# --- 1. repository, identity of the account and PR --------------------------
REPO="$(gh repo view --json nameWithOwner --jq .nameWithOwner 2>"$WORK/repo.err")" ||
  die 2 "cannot resolve the GitHub repository of $(pwd): $(cat "$WORK/repo.err")"
case "$REPO" in
  */*/*|/*|*/|*[!A-Za-z0-9._/-]*|'') die 2 "malformed repository name '$REPO'" ;;
  */*) ;;
  *) die 2 "malformed repository name '$REPO'" ;;
esac
LOGIN="$(gh api user --jq .login 2>"$WORK/user.err")" || die 2 "gh is not authenticated: $(cat "$WORK/user.err")"
[ -n "$LOGIN" ] && [ "$LOGIN" != "null" ] || die 2 "gh returned no authenticated login"
MACOS_VERSION="$(sw_vers -productVersion 2>/dev/null)" || MACOS_VERSION=""
MACOS_BUILD="$(sw_vers -buildVersion 2>/dev/null)" || MACOS_BUILD=""
ARCH="$(uname -m)"
[ -n "$MACOS_VERSION" ] && [ -n "$MACOS_BUILD" ] && [ -n "$ARCH" ] ||
  die 2 "cannot read the macOS version, build and architecture"

lookup_pr
H="$PR_HEAD"
B="$PR_BASE"
echo "local-macos-evidence: $REPO PR $PR, head $H, base $B" >&2

# --- 2. fresh clone, H and M ------------------------------------------------
run_bounded "$WORK/setup.log" "$WORK" gh repo clone "$REPO" "$CLONE" -- --quiet --no-checkout
[ "$RC" -eq 0 ] || die 1 "cloning $REPO failed: $(cat "$WORK/setup.log")"
run_bounded "$WORK/setup.log" "$CLONE" git fetch --quiet --no-tags origin \
  "+refs/pull/$PR/head:refs/local-macos-evidence/head"
[ "$RC" -eq 0 ] || die 1 "fetching refs/pull/$PR/head failed: $(cat "$WORK/setup.log")"
run_bounded "$WORK/setup.log" "$CLONE" git fetch --quiet --no-tags origin \
  "+refs/pull/$PR/merge:refs/local-macos-evidence/merge"
[ "$RC" -eq 0 ] || die 1 "GitHub's merge ref refs/pull/$PR/merge is missing or cannot be fetched; H alone is never tested"

FETCHED_H="$(cgit rev-parse --verify -q 'refs/local-macos-evidence/head^{commit}')"
[ "$FETCHED_H" = "$H" ] || die 1 "the fetched PR head $FETCHED_H is not the live head $H"
M="$(cgit rev-parse --verify -q 'refs/local-macos-evidence/merge^{commit}')"
is_sha "$M" || die 1 "the merge ref does not resolve to a commit"
PARENTS="$(cgit rev-list --parents -n 1 "$M")"
[ "$PARENTS" = "$M $B $H" ] ||
  die 1 "merge ref $M does not have the live base $B then the head $H as its parents (found:${PARENTS#"$M"})"
TREE="$(cgit rev-parse "$M^{tree}")"

lookup_pr
[ "$PR_HEAD" = "$H" ] && [ "$PR_BASE" = "$B" ] ||
  die 1 "the PR moved after the first lookup (head $PR_HEAD, base $PR_BASE)"

# --- 3. the runner in M, checkout, preflight --------------------------------
BLOB="$(git hash-object --no-filters -- "$SELF")"
BLOB_IN_M="$(cgit rev-parse -q --verify "$M:local-macos-evidence.sh" 2>/dev/null)" ||
  die 1 "M has no local-macos-evidence.sh; refusing to certify a runner that is not in the tested tree"
[ "$BLOB" = "$BLOB_IN_M" ] ||
  die 1 "the running local-macos-evidence.sh (blob $BLOB) differs from the one in M ($BLOB_IN_M)"

cgit checkout --quiet --detach "$M" || die 1 "checking out M failed"
[ -z "$(cgit status --porcelain --untracked-files=all)" ] || die 1 "the preflight tree is not clean"
[ "$(cgit rev-parse HEAD)" = "$M" ] && [ "$(cgit rev-parse 'HEAD^{tree}')" = "$TREE" ] ||
  die 1 "the preflight revision or tree is not M"
CASES="$(cgit ls-tree --name-only "$M" test/cases/ | grep -c '^test/cases/[^/]*\.sh$')"
[ "$CASES" -gt 0 ] || die 1 "M has no test/cases/*.sh"

# --- 4. the two commands, in the controlled environment ---------------------
mkdir "$SUITE_HOME" || die 1 "cannot create the temporary HOME"
JOBS_ARG=""
[ -z "$JOBS" ] || JOBS_ARG="TEST_JOBS=$JOBS"
# The command is one of the two fixed strings above: split on purpose.
# shellcheck disable=SC2086
suite_env() {
  run_bounded "$1" "$CLONE" /usr/bin/env -i HOME="$SUITE_HOME" PATH="$SUITE_PATH" \
    LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 ${JOBS_ARG:+"$JOBS_ARG"} $2
}
log_command() {
  # log_command <command> <output file> <exit code>
  ensure_newline "$2"
  {
    printf '== local-macos-evidence: %s\n' "$1"
    cat "$2"
    printf '== exit %s: %s\n' "$3" "$1"
  } >>"$LOG"
}
show_failure() {
  echo "local-macos-evidence: last lines of '$1':" >&2
  tail -n 40 "$2" >&2
}

printf '== local-macos-evidence run: %s PR %s, head %s, base %s, merge %s, tree %s, started %s\n' \
  "$REPO" "$PR" "$H" "$B" "$M" "$TREE" "$STARTED_UTC" >"$LOG"

echo "local-macos-evidence: $IDENTITY_COMMAND" >&2
suite_env "$WORK/identity.out" "$IDENTITY_COMMAND"
IDENTITY_RC="$RC"
log_command "$IDENTITY_COMMAND" "$WORK/identity.out" "$IDENTITY_RC"
if [ "$IDENTITY_RC" -ne 0 ]; then
  show_failure "$IDENTITY_COMMAND" "$WORK/identity.out"
  die 1 "the platform identity check failed (exit $IDENTITY_RC); the suite did not run"
fi
[ "$(grep -c '' "$WORK/identity.out")" -eq 5 ] ||
  die 1 "the platform identity check did not print exactly five identity lines"

echo "local-macos-evidence: $SUITE_COMMAND (about 45 minutes; output in $WORK/suite.out)" >&2
suite_env "$WORK/suite.out" "$SUITE_COMMAND"
SUITE_RC="$RC"
log_command "$SUITE_COMMAND" "$WORK/suite.out" "$SUITE_RC"
if [ "$SUITE_RC" -ne 0 ]; then
  show_failure "$SUITE_COMMAND" "$WORK/suite.out"
  die 1 "the suite failed (exit $SUITE_RC)"
fi

# --- 5. complete count, postflight, live identity ---------------------------
summary_count() {
  # summary_count <regex with one number>: the number of the only matching line
  if [ "$(LC_ALL=C grep -c "$1" "$WORK/suite.out")" -ne 1 ]; then
    return 1
  fi
  LC_ALL=C grep "$1" "$WORK/suite.out" | tr -cd '0-9'
}
RUN_COUNT="$(summary_count '^Cases run: [0-9][0-9]*$')" ||
  die 1 "the suite output has no single 'Cases run: N' summary"
PASS_COUNT="$(summary_count '^Tests: [0-9][0-9]* passed\.$')" ||
  die 1 "the suite output has no single passing 'Tests: N passed.' summary"
[ "$RUN_COUNT" = "$CASES" ] && [ "$PASS_COUNT" = "$CASES" ] ||
  die 1 "the suite ran $RUN_COUNT cases ($PASS_COUNT passed), but M has $CASES test/cases/*.sh files"

[ -z "$(cgit status --porcelain --untracked-files=all)" ] || die 1 "the run changed the tested tree (postflight status is not clean)"
[ "$(cgit rev-parse HEAD)" = "$M" ] && [ "$(cgit rev-parse 'HEAD^{tree}')" = "$TREE" ] ||
  die 1 "the run changed the tested revision or tree"
ENDED_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

lookup_pr
[ "$PR_HEAD" = "$H" ] && [ "$PR_BASE" = "$B" ] ||
  die 1 "the PR moved during the run (head $PR_HEAD, base $PR_BASE)"
[ "$(remote_merge_sha)" = "$M" ] || die 1 "GitHub's merge ref moved during the run"

# --- 6. publication -----------------------------------------------------------
echo "local-macos-evidence: publishing the log and the record on PR $PR" >&2
LME_REPO="$REPO" LME_PR="$PR" LME_LOGIN="$LOGIN" LME_WORK="$WORK" LME_LOG="$LOG" \
  LME_IDENTITY="$WORK/identity.out" LME_SCHEMA="$SCHEMA" LME_HEAD="$H" LME_BASE="$B" \
  LME_MERGE="$M" LME_TREE="$TREE" LME_IDENTITY_COMMAND="$IDENTITY_COMMAND" \
  LME_SUITE_COMMAND="$SUITE_COMMAND" LME_SUITE_PATH="$SUITE_PATH" LME_TEST_JOBS="$JOBS" \
  LME_MACOS_VERSION="$MACOS_VERSION" LME_MACOS_BUILD="$MACOS_BUILD" LME_ARCH="$ARCH" \
  LME_STARTED="$STARTED_UTC" LME_ENDED="$ENDED_UTC" LME_CASES="$CASES" LME_BLOB="$BLOB" \
  LME_LIMIT="$LIMIT_TEXT" lme_py publish || die 1 "publication failed"

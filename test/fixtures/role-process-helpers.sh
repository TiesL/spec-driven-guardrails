#!/usr/bin/env bash
# test/fixtures/role-process-helpers.sh — fixture builders for the S743-S752
# shellcheck disable=SC2034
# cases (#716, A69): stub `claude`, `codex`, `gh` and a recording `git` shim on
# PATH, a copy of this repository as the guardrails clone (so a case can swap
# route-child.sh for a recorder), a fixture project on a work-item branch, and
# a way to run role-process.sh as a process with a built environment. No case
# starts a real model, reaches a network or posts anything: every outward call
# lands in a log under $RP/log.
#
# Source after test/lib.sh and test/fixtures/route-child-helpers.sh and
# agent-dispatch-helpers.sh. Needs a sandbox (sandbox_create) first.
# Bash 3.2-compatible: no declare -A, no mapfile, no ${var,,}.

RP_WORK_ITEM=716
RP_CLAUDE_MODEL="claude-sonnet-5-5"
RP_CODEX_MODEL="gpt-5-codex"

# rp_init: builds $RP (= $RC of route-child-helpers) with
#   bin/        stubs claude, codex, gh and a git shim (all record argv)
#   log/        gh.log, git.log (one tab-joined argv per line)
#   state/      stub-side state (comments posted, counters)
#   prompts/    prompt files, outside the project so they never show in git
#   sdg/        copy of this repository: the guardrails clone
#   rc/proj     fixture project on branch wip/716-fixture, one commit, a bare
#               remote `origin`
rp_init() {
  rc_init
  RP="$RC"
  RP_SDG="$(sandbox_copy_repo rp-sdg)"
  mkdir -p "$RP/log" "$RP/state" "$RP/prompts" "$RP/stub"
  rm -f "$RP/bin/timeout" "$RP/bin/gtimeout" "$RP/bin/nc"
  RP_GIT_REAL="$(command -v git)"
  rp_write_stubs
  # fixture project: one commit on a work-item branch, a bare remote
  rc_project absent
  RP_PROJ="$RC_TOP"
  git -C "$RP_PROJ" config user.name rp-test
  git -C "$RP_PROJ" config user.email rp-test@example.invalid
  printf 'fixture\n' >"$RP_PROJ/README.md"
  git -C "$RP_PROJ" add -A
  git -C "$RP_PROJ" commit -q -m "fixture"
  git -C "$RP_PROJ" checkout -q -b "wip/$RP_WORK_ITEM-fixture"
  git init -q --bare "$RP/remote.git"
  git -C "$RP_PROJ" remote add origin "$RP/remote.git"
  git -C "$RP_PROJ" push -q origin main 2>/dev/null
  RP_REMOTE_REFS_BEFORE="$(git -C "$RP/remote.git" for-each-ref)"
  RP_SCRIPT="$RP_SDG/role-process.sh"
  RP_CWD="$RP_PROJ"
  rp_env_reset
}

# rp_env_reset: default environment of every launcher call.
rp_env_reset() {
  RP_ENV=(
    "PATH=$RP/bin:$(dirname "$RP_GIT_REAL"):$(dirname "$(command -v python3)"):/usr/bin:/bin"
    "HOME=$RC/home"
    "CLAUDE_CONFIG_DIR=$RC/cfg"
    "CODEX_HOME=$RC/codexhome"
    "SPEC_DRIVEN_GUARDRAILS_DIR=$RP_SDG"
    "SDG_ROUTE_PROBE=$RC/probe/probe"
    "SDG_ROUTE_MANAGED_SETTINGS=$RC/managed/managed-settings.json"
    "SDG_RUN_WAIT_SECONDS=30"
    "STUB_DIR=$RP/stub"
    "STATE_DIR=$RP/state"
    "LOG_DIR=$RP/log"
    "GIT_REAL=$RP_GIT_REAL"
    "GIT_AUTHOR_NAME=rp-test" "GIT_AUTHOR_EMAIL=rp-test@example.invalid"
    "GIT_COMMITTER_NAME=rp-test" "GIT_COMMITTER_EMAIL=rp-test@example.invalid"
  )
}
rp_env_set() { rp_env_del "${1%%=*}"; RP_ENV+=("$1"); }
rp_env_del() {
  local kept=() e
  for e in "${RP_ENV[@]}"; do
    case "$e" in "$1="*) ;; *) kept+=("$e") ;; esac
  done
  RP_ENV=("${kept[@]}")
}

# rp_write_stubs: the PATH stubs. Every stub records its calls under
# $STUB_DIR (claude.<n>.argv/.stdin/.cwd/.env, codex.<n>.*) or $LOG_DIR.
rp_write_stubs() {
  cat >"$RP/bin/claude" <<'STUB'
#!/usr/bin/env bash
# stub claude: records, optionally holds, optionally touches the tree, prints a
# stream-json transcript built from STUB_* variables, exits STUB_EXIT.
d="${STUB_DIR:?}"
n=$(( $(cat "$d/claude.count" 2>/dev/null || echo 0) + 1 ))
echo "$n" >"$d/claude.count"
printf '%s\n' "$@" >"$d/claude.$n.argv"
if [ -t 0 ]; then : >"$d/claude.$n.stdin"; else cat >"$d/claude.$n.stdin"; fi
pwd >"$d/claude.$n.cwd"
env >"$d/claude.$n.env"
if [ ! -s "$d/claude.$n.stdin" ]; then
  echo "Warning: no stdin data received in 3s, proceeding without it." >&2
fi
if [ -n "${STUB_HOLD:-}" ]; then
  while [ ! -e "$STUB_HOLD" ]; do sleep 0.1; done
fi
[ -z "${STUB_TOUCH:-}" ] || echo changed >"$PWD/$STUB_TOUCH"
[ -z "${STUB_COMMIT:-}" ] || "$GIT_REAL" commit -q --allow-empty -m "stub commit"
[ -z "${STUB_STDERR:-}" ] || printf '%b' "$STUB_STDERR" >&2
if [ -z "${STUB_NOSTREAM:-}" ]; then
  python3 -I - "$@" <<'PY'
import json, os, sys
argv = sys.argv[1:]
sid = "00000000-0000-4000-8000-000000000000"
for i, a in enumerate(argv):
    if a in ("--session-id", "--resume") and i + 1 < len(argv):
        sid = argv[i + 1]
def emit(o):
    print(json.dumps(o), flush=True)
emit({"type": "system", "subtype": "init", "session_id": sid})
tools = int(os.environ.get("STUB_TOOLS", "0"))
usage = os.environ.get("STUB_USAGE", "10,40000,1000,500")
for k, spec in enumerate(usage.split(";")):
    i, cr, cc, out = [int(x) for x in spec.split(",")]
    content = [{"type": "text", "text": "step"}]
    if k == 0:
        content += [{"type": "tool_use", "id": "t%d" % j, "name": "Read", "input": {}}
                    for j in range(tools)]
    emit({"type": "assistant", "session_id": sid,
          "message": {"role": "assistant", "content": content,
                      "usage": {"input_tokens": i, "cache_read_input_tokens": cr,
                                "cache_creation_input_tokens": cc, "output_tokens": out}}})
rf = os.environ.get("STUB_RESULT", "")
if rf:
    with open(rf, encoding="utf-8") as f:
        text = f.read()
    emit({"type": "result", "subtype": "success", "is_error": False,
          "session_id": sid, "result": text})
PY
fi
exit "${STUB_EXIT:-0}"
STUB
  cat >"$RP/bin/codex" <<'STUB'
#!/usr/bin/env bash
# stub codex: records, writes the -o file from STUB_RESULT, prints JSONL events.
d="${STUB_DIR:?}"
n=$(( $(cat "$d/codex.count" 2>/dev/null || echo 0) + 1 ))
echo "$n" >"$d/codex.count"
printf '%s\n' "$@" >"$d/codex.$n.argv"
if [ -t 0 ]; then : >"$d/codex.$n.stdin"; else cat >"$d/codex.$n.stdin"; fi
pwd >"$d/codex.$n.cwd"
env >"$d/codex.$n.env"
[ -s "$d/codex.$n.stdin" ] || echo "Warning: no stdin data received in 3s, proceeding without it." >&2
if [ -n "${STUB_HOLD:-}" ]; then
  while [ ! -e "$STUB_HOLD" ]; do sleep 0.1; done
fi
out=""
prev=""
for a in "$@"; do
  [ "$prev" = "-o" ] && out="$a"
  prev="$a"
done
if [ -n "$out" ] && [ -n "${STUB_RESULT:-}" ] && [ -z "${STUB_NOREPORT:-}" ]; then
  cp "$STUB_RESULT" "$out"
fi
[ -z "${STUB_STDERR:-}" ] || printf '%b' "$STUB_STDERR" >&2
if [ -z "${STUB_NOSTREAM:-}" ]; then
  printf '%s\n' '{"type":"thread.started","thread_id":"cdx-thread-0001"}'
  i=0
  while [ "$i" -lt "${STUB_TOOLS:-0}" ]; do
    printf '%s\n' '{"type":"item.completed","item":{"type":"command_execution","command":"ls"}}'
    i=$((i + 1))
  done
  printf '%s\n' '{"type":"turn.completed"}'
fi
exit "${STUB_EXIT:-0}"
STUB
  cat >"$RP/bin/gh" <<'STUB'
#!/usr/bin/env bash
# stub gh: logs every call (tab-joined argv), serves canned read-only data,
# records comments, answers a read-back GET. Anything else exits 1.
d="${STATE_DIR:?}"
l="${LOG_DIR:?}"
{ first=1; for a in "$@"; do [ "$first" = 1 ] || printf '\t'; printf '%s' "$a"; first=0; done; printf '\n'; } >>"$l/gh.log"
python3 -I - "$d" "$@" <<'PY'
import json, os, shutil, sys
d, args = sys.argv[1], sys.argv[2:]
fail = os.environ.get("GH_FAIL", "")
def num(a):
    for x in a:
        if x.isdigit():
            return x
    return "0"
def die(msg):
    sys.stderr.write("gh stub: %s\n" % msg)
    sys.exit(1)
if args[:2] == ["issue", "view"]:
    if "issue-view" in fail: die("issue view failed")
    n = num(args[2:])
    print(json.dumps({"number": int(n), "title": "ISSUE-TITLE", "body": "ISSUE-BODY-TOKEN-" + n,
                      "comments": [{"body": "ISSUE-COMMENT-TOKEN-" + n}]}))
elif args[:2] == ["pr", "view"]:
    if "pr-view" in fail: die("pr view failed")
    n = num(args[2:])
    print(json.dumps({"number": int(n), "title": "PR-TITLE", "body": "PR-BODY-TOKEN-" + n,
                      "headRefOid": "0123abc4567def0123abc4567def0123abc4567d",
                      "comments": [{"body": "PR-COMMENT-TOKEN-" + n}], "reviews": []}))
elif args[:2] == ["pr", "diff"]:
    if "pr-diff" in fail: die("pr diff failed")
    sys.stdout.write("diff --git a/x b/x\n+PR-DIFF-TOKEN-%s\n" % num(args[2:]))
elif args[:2] in (["issue", "comment"], ["pr", "comment"]):
    if "comment" in fail: die("comment failed")
    path = None
    for i, a in enumerate(args):
        if a == "--body-file" and i + 1 < len(args):
            path = args[i + 1]
    if path is None: die("no --body-file")
    cnt = os.path.join(d, "comment.count")
    n = int(open(cnt).read()) + 1 if os.path.exists(cnt) else 1
    open(cnt, "w").write(str(n))
    cid = str(4240 + n)
    shutil.copyfile(path, os.path.join(d, "comment-%s.body" % cid))
    target = num(args[2:])
    kind = "pull" if args[0] == "pr" else "issues"
    with open(os.path.join(d, "comments.log"), "a") as f:
        f.write("%s\t%s\t%s\n" % (args[0], target, cid))
    print("https://github.com/o/r/%s/%s#issuecomment-%s" % (kind, target, cid))
elif args[:1] == ["api"]:
    rest = args[1:]
    for i, a in enumerate(rest):
        if a in ("-X", "--method") and i + 1 < len(rest) and rest[i + 1].upper() != "GET":
            die("write method")
        if a in ("-f", "-F", "--field", "--raw-field", "--input"):
            die("write field")
    path = next((a for a in rest if "/" in a and not a.startswith("-")), "")
    if "/comments/" in path:
        cid = path.rsplit("/", 1)[1]
        f = os.path.join(d, "comment-%s.body" % cid)
        if not os.path.exists(f): die("no such comment")
        body = open(f, encoding="utf-8", newline="").read()
        mode = os.environ.get("GH_READBACK", "same")
        if mode == "mutate": body += "X"
        elif mode == "strip-newline": body = body[:-1] if body.endswith("\n") else body
        if any(".body" in a for a in rest):
            sys.stdout.write(body)
        else:
            print(json.dumps({"id": int(cid), "body": body,
                              "html_url": "https://github.com/o/r/issues/0#issuecomment-" + cid}))
    elif path.endswith("/comments"):
        f = os.path.join(d, "pipeline-body")
        if os.path.exists(f):
            sys.stdout.write(open(f, encoding="utf-8").read())
    else:
        die("unexpected api path " + path)
elif args[:2] == ["auth", "status"]:
    pass
else:
    die("unexpected call " + " ".join(args))
PY
STUB
  cat >"$RP/bin/git" <<'STUB'
#!/usr/bin/env bash
# git shim: records argv, runs the real git.
first=1
for a in "$@"; do [ "$first" = 1 ] || printf '\t' >>"$LOG_DIR/git.log"; printf '%s' "$a" >>"$LOG_DIR/git.log"; first=0; done
printf '\n' >>"$LOG_DIR/git.log"
exec "$GIT_REAL" "$@"
STUB
  chmod +x "$RP/bin/claude" "$RP/bin/codex" "$RP/bin/gh" "$RP/bin/git"
  : >"$RP/log/gh.log"
  : >"$RP/log/git.log"
}

# rp_fake_route_child: replaces the guardrails clone's route-child.sh with a
# recorder (argv, one per line, to $RP/log/route-child.N.argv, plus SDG_MODEL_ROUTE
# to .env) that exits $FAKE_RC_EXIT after printing $FAKE_RC_MSG to stderr when
# FAKE_RC_EXIT is set; otherwise it runs the command after `--`.
rp_fake_route_child() {
  cat >"$RP_SDG/route-child.sh" <<'FAKE'
#!/usr/bin/env bash
d="${LOG_DIR:?}"
n=$(( $(cat "$d/route-child.count" 2>/dev/null || echo 0) + 1 ))
echo "$n" >"$d/route-child.count"
printf '%s\n' "$@" >"$d/route-child.$n.argv"
printf 'SDG_MODEL_ROUTE=%s\n' "${SDG_MODEL_ROUTE-<unset>}" >"$d/route-child.$n.env"
if [ -n "${FAKE_RC_EXIT:-}" ]; then
  echo "route-child: fake refusal ${FAKE_RC_MSG:-}" >&2
  exit "$FAKE_RC_EXIT"
fi
shift
[ "$1" = "--" ] && shift
exec "$@"
FAKE
  chmod +x "$RP_SDG/route-child.sh"
}

# rp_run <args...>: runs role-process.sh in $RP_CWD under env -i with a 90 s
# deadline; sets rp_st, rp_out (stdout), rp_err (stderr), rp_all (both).
rp_run() {
  local pid n=0
  (cd "$RP_CWD" && exec env -i "${RP_ENV[@]}" "$RP_SCRIPT" "$@") >"$RP/out" 2>"$RP/err" &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    sleep 0.1
    n=$((n + 1))
    if [ "$n" -gt 900 ]; then kill -9 "$pid" 2>/dev/null; break; fi
  done
  wait "$pid" 2>/dev/null
  rp_st=$?
  [ "$n" -le 900 ] || rp_st=124
  rp_out="$(cat "$RP/out")"
  rp_err="$(cat "$RP/err")"
  rp_all="$rp_out
$rp_err"
  return 0
}

# rp_prompt <role> [stage] [name]: a compliant brief; prints its path.
rp_prompt() {
  local role="$1" stage="${2:-}" f
  f="$RP/prompts/${3:-$role}.md"
  ad_prompt "$role" "$stage" >"$f"
  printf '%s' "$f"
}

# rp_report <role> <model> [body-file|-] : writes a report whose first line is
# the real model-record-emit.sh output; prints the path. The body is the text
# of body-file when given, else two plain lines.
rp_report() {
  local role="$1" model="$2" body="${3:--}" f line
  f="$RP/prompts/report-$role-$RANDOM.md"
  if [ "$role" = Reviewer ]; then
    line="$("$TEST_REPO_ROOT/skills/pre-merge-review/model-record-emit.sh" --role Reviewer --model "$model" --floor-basis 'fixture floor')"
  else
    line="$("$TEST_REPO_ROOT/skills/pre-merge-review/model-record-emit.sh" --role "$role" --model "$model")"
  fi
  {
    printf '%s\n' "$line"
    if [ "$body" = - ]; then printf '## %s report\n\nAll fine; `code` and $HOME and \303\251 stay as written.\n' "$role"; else cat "$body"; fi
  } >"$f"
  printf '%s' "$f"
}

# rp_launch <role> <runtime> <target> [launch args before the prompt...]
# Runs a conforming launch; sets RP_RUN (absolute run dir) and RP_SESSION from
# the printed run= and session= lines, plus rp_st/rp_out/rp_err.
rp_launch() {
  local role="$1" runtime="$2" target="$3" model prompt
  shift 3
  model="$RP_CLAUDE_MODEL"
  [ "$runtime" = codex ] && model="$RP_CODEX_MODEL"
  prompt="$(rp_prompt "$role" "" "$role-$RANDOM")"
  RP_PROMPT="$prompt"
  rp_run launch --runtime "$runtime" --model "$model" --target "$target" "$@" "$prompt"
  RP_RUN="$(printf '%s\n' "$rp_out" | sed -n 's/^run=//p' | head -n 1)"
  RP_SESSION="$(printf '%s\n' "$rp_out" | sed -n 's/^session=//p' | head -n 1)"
  case "$RP_RUN" in
    "" | /*) ;;
    *) RP_RUN="$RP_CWD/$RP_RUN" ;;
  esac
  return 0
}

# rp_wait <run>: runs `wait`; sets rp_l1 (line 1), rp_l2 (line 2), rp_rest.
rp_wait() {
  rp_run wait "$1"
  rp_l1="$(printf '%s\n' "$rp_out" | sed -n 1p)"
  rp_l2="$(printf '%s\n' "$rp_out" | sed -n 2p)"
  rp_rest="$(printf '%s\n' "$rp_out" | sed -n '3,$p')"
}

# rp_field <line> <name>: value of name=value in a space-separated line.
rp_field() {
  printf '%s\n' "$1" | tr ' ' '\n' | sed -n "s/^$2=//p" | head -n 1
}

# rp_claude_calls / rp_codex_calls: how many times the stub child started.
rp_claude_calls() { cat "$RP/stub/claude.count" 2>/dev/null || echo 0; }
rp_codex_calls() { cat "$RP/stub/codex.count" 2>/dev/null || echo 0; }

# rp_run_dirs: the run directories that exist for the work item.
rp_run_dirs() {
  ls -d "$RP_PROJ"/.git/sdg-runs/"$RP_WORK_ITEM"/*/ 2>/dev/null | wc -l | tr -d ' '
}

# rp_gh_witness <allow-post 0|1> [log]: prints one line per gh call outside the
# read-only set (issue view, pr view, pr diff, pr checks; with allow-post 1
# also issue comment, pr comment and a GET-only api call). Prints nothing when
# every call is allowed.
rp_gh_witness() {
  local allow="$1" log="${2:-$RP/log/gh.log}" line v1 v2
  [ -f "$log" ] || return 0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    v1="$(printf '%s' "$line" | cut -f1)"
    v2="$(printf '%s' "$line" | cut -f2)"
    case "$v1 $v2" in
      "issue view" | "pr view" | "pr diff" | "pr checks") continue ;;
      "issue comment" | "pr comment")
        [ "$allow" = 1 ] && continue ;;
    esac
    if [ "$v1" = api ] && [ "$allow" = 1 ]; then
      case "$line" in *"-X"* | *"--method"* | *"-f"* | *"-F"* | *"--input"*) ;; *) continue ;; esac
    fi
    printf '%s\n' "$line"
  done <"$log"
}

# rp_git_witness: prints each recorded git call whose verb writes history or
# pushes (commit, push, add, merge, rebase, reset, tag, cherry-pick, ...).
rp_git_witness() {
  local line v
  [ -f "$RP/log/git.log" ] || return 0
  while IFS= read -r line; do
    v="$(printf '%s' "$line" | cut -f1)"
    case "$v" in
      -C | -c) v="$(printf '%s' "$line" | cut -f3)" ;;
    esac
    case "$v" in
      commit | push | add | merge | rebase | reset | tag | cherry-pick | am | apply | stash | rm | mv | checkout | switch | restore | fetch | pull | clean | update-ref | symbolic-ref | worktree) printf '%s\n' "$line" ;;
    esac
  done <"$RP/log/git.log"
}

# rp_supervisor_pids <run>: pids of the detached supervisor of that run.
rp_supervisor_pids() {
  local b
  b="$(basename "$1")"
  ps -axo pid=,command= | grep -F -- "_supervise" | grep -F -- "/$b" | grep -v grep | awk '{print $1}'
}

# rp_cleanup: end every process the case started (held stubs, supervisors).
rp_cleanup() {
  : >"$RP/hold-release" 2>/dev/null
  pkill -f -- "$SANDBOX" 2>/dev/null
  return 0
}

# rp_src_code: the launcher's source without comment-only lines; fails (prints
# nothing, returns 1) when the file does not exist.
rp_src_code() {
  [ -f "$RP_SCRIPT" ] || [ -f "$TEST_REPO_ROOT/role-process.sh" ] || return 1
  grep -v '^[[:space:]]*#' "$TEST_REPO_ROOT/role-process.sh"
}

# rp_new_sandbox_state: removes the run directories and logs between cases of
# one file (the run counter restarts), without re-copying the clone.
rp_reset_logs() {
  : >"$RP/log/gh.log"
  : >"$RP/log/git.log"
  rm -f "$RP"/stub/* "$RP"/state/* "$RP"/log/route-child.* 2>/dev/null
  return 0
}

# rp_until <seconds> <command...>: polls (every 0.1 s) until the command
# succeeds; returns 1 on timeout.
rp_until() {
  local n=$(( $1 * 10 )) i=0
  shift
  [ -x "$RP_SCRIPT" ] || return 1  # no launcher, nothing will ever happen
  while [ "$i" -lt "$n" ]; do
    "$@" 2>/dev/null && return 0
    sleep 0.1
    i=$((i + 1))
  done
  return 1
}

# rp_have_claude_call <n>: the n-th stub claude call has started.
rp_have_claude_call() { [ -e "$RP/stub/claude.$1.env" ]; }
rp_have_codex_call() { [ -e "$RP/stub/codex.$1.env" ]; }

# rp_sha256 <file>
rp_sha256() { python3 -I -c 'import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$1"; }

# rp_real <path>: the physical path (macOS /var is a link to /private/var).
rp_real() { python3 -I -c 'import os,sys;print(os.path.realpath(sys.argv[1]))' "$1"; }

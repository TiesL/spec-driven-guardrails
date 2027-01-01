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
# N1 (A95, A97 addendum 3): every launch pins the effort. `launch` requires
# `--effort <label>`, one of low|medium|high|xhigh|max; rp_launch passes
# $RP_EFFORT, and the marker block's command ends in `--launch-effort $RP_EFFORT`
# (a resume copies the run's effort, so $RP_EFFORT must not change between a
# launch and its resume). A case that tests the flag itself sets RP_EFFORT or
# calls rp_run launch directly.
RP_EFFORT="high"

# rp_init: builds $RP (= $RC of route-child-helpers) with
#   bin/        stubs claude, codex, gh and a git shim (all record argv)
#   log/        gh.log, git.log (one tab-joined argv per line)
#   state/      stub-side state (comments posted, counters)
#   prompts/    prompt files, outside the project so they never show in git
#   sdg/        copy of this repository: the guardrails clone
#   rc/proj     fixture project on branch wip/716-fixture, one commit, a bare
#               remote `origin`
rp_init() {
  # the process group of the case's launchers (A130); never an inherited value
  RP_GROUP=""
  rc_init
  # Codex launches here run the real codex-role-launch.sh, which refuses a home with an MCP server
  # (#1238; A189 D2).
  rc_codex_config no-mcp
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
# for rp_kill_supervisor (A131), and before the env file rp_have_claude_call waits for
echo "$$" >"$d/claude.$n.pid"
env >"$d/claude.$n.env"
# STUB_REJECT_FLAG (#1069 AC6): a CLI that does not know that option, as the real one
# behaves: a usage error on stderr, nothing on stdout, exit 1, before any session output.
if [ -n "${STUB_REJECT_FLAG:-}" ]; then
  for a in "$@"; do
    case "$a" in
      "$STUB_REJECT_FLAG" | "$STUB_REJECT_FLAG"=*)
        printf "error: unknown option '%s'\n" "$STUB_REJECT_FLAG" >&2
        exit 1 ;;
    esac
  done
fi
if [ ! -s "$d/claude.$n.stdin" ]; then
  echo "Warning: no stdin data received in 3s, proceeding without it." >&2
fi
if [ -n "${STUB_HOLD:-}" ]; then
  while [ ! -e "$STUB_HOLD" ]; do sleep 0.1; done
fi
[ -z "${STUB_TOUCH:-}" ] || echo changed >"$PWD/$STUB_TOUCH"
[ -z "${STUB_COMMIT:-}" ] || "$GIT_REAL" commit -q --allow-empty -m "stub commit"
# #1065: what a role does through the temporary-directory facility: one directory made with mktemp, with a file in
# it, recorded in claude.<n>.mktemp. The template names $TMPDIR explicitly (BSD mktemp -d without a template ignores
# TMPDIR and writes into the system directory), and nothing is made when TMPDIR is unset or not a directory, so the
# stub can never write outside the directory the launcher gave the child.
if [ -n "${STUB_TMPWRITE:-}" ] && [ -n "${TMPDIR:-}" ]; then
  t="$(mktemp -d "${TMPDIR%/}/tmp.XXXXXX")" && echo scratch >"$t/scratch.txt" && printf '%s\n' "$t" >"$d/claude.$n.mktemp"
fi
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
# STUB_EVENTS (#1236): a file of JSONL lines printed as they are, before the closing result event.
ev = os.environ.get("STUB_EVENTS", "")
if ev:
    sys.stdout.flush()
    with open(ev, "rb") as f:
        sys.stdout.buffer.write(f.read())
    sys.stdout.buffer.flush()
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
# the state of the clone this child was started in (A69 addendum 3), read before it changes anything
if [ -d .git ] && [ -n "${GIT_REAL:-}" ]; then
  "$GIT_REAL" rev-parse HEAD >"$d/codex.$n.head" 2>/dev/null
  "$GIT_REAL" rev-parse --abbrev-ref HEAD >"$d/codex.$n.branch" 2>/dev/null
  find .git/objects -type f -links +1 2>/dev/null | wc -l | tr -d ' ' >"$d/codex.$n.hardlinked"
  find .git/objects -type f 2>/dev/null | wc -l | tr -d ' ' >"$d/codex.$n.objects"
  if [ -e .git/objects/info/alternates ]; then echo yes; else echo no; fi >"$d/codex.$n.alternates"
fi
# the marker after which no git may run in this clone: every later git call is in $LOG_DIR/git.cwd.log
printf 'CHILD-START\t%s\n' "$PWD" >>"${LOG_DIR:?}/git.cwd.log"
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
# what the role does in its clone (all through the real git, never the shim)
[ -z "${STUB_TOUCH:-}" ] || echo changed >"$PWD/$STUB_TOUCH"
[ -z "${STUB_NEWFILE:-}" ] || echo new >"$PWD/$STUB_NEWFILE"
[ -z "${STUB_TMPFILE:-}" ] || { mkdir -p "$PWD/.git/codex-role-tmp" && echo scratch >"$PWD/.git/codex-role-tmp/scratch.txt"; }
[ -z "${STUB_COMMIT_FILE:-}" ] || { echo "from child $n" >"$PWD/$STUB_COMMIT_FILE"; "$GIT_REAL" add -A && "$GIT_REAL" commit -q -m "stub codex commit"; }
[ -z "${STUB_COMMIT:-}" ] || "$GIT_REAL" commit -q --allow-empty -m "stub codex commit"
{ [ -z "${STUB_COMMIT_FILE:-}${STUB_COMMIT:-}" ] || "$GIT_REAL" rev-parse HEAD >"$d/codex.$n.commit"; } 2>/dev/null
[ -z "${STUB_CONFIG_PLANT:-}" ] || "$GIT_REAL" config core.fsmonitor "$STUB_CONFIG_PLANT"
[ -z "${STUB_HOOK_PLANT:-}" ] || { printf '#!/bin/sh\nexit 0\n' >".git/hooks/$STUB_HOOK_PLANT"; chmod +x ".git/hooks/$STUB_HOOK_PLANT"; }
[ -z "${STUB_DELETE_BRANCH:-}" ] || "$GIT_REAL" update-ref -d "refs/heads/$(cat "$d/codex.$n.branch")"
if [ -z "${STUB_NOSTREAM:-}" ]; then
  printf '%s\n' '{"type":"thread.started","thread_id":"cdx-thread-0001"}'
  i=0
  while [ "$i" -lt "${STUB_TOOLS:-0}" ]; do
    printf '%s\n' '{"type":"item.completed","item":{"type":"command_execution","command":"ls"}}'
    i=$((i + 1))
  done
  # STUB_EVENTS (#1236): a file of JSONL lines printed as they are, before the closing turn.completed
  [ -z "${STUB_EVENTS:-}" ] || cat "$STUB_EVENTS"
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
# the same call with the working directory first, for the cases that need to know where git ran
{ printf '%s' "$PWD"; for a in "$@"; do printf '\t%s' "$a"; done; printf '\n'; } >>"$LOG_DIR/git.cwd.log"
exec "$GIT_REAL" "$@"
STUB
  chmod +x "$RP/bin/claude" "$RP/bin/codex" "$RP/bin/gh" "$RP/bin/git"
  : >"$RP/log/gh.log"
  : >"$RP/log/git.log"
  : >"$RP/log/git.cwd.log"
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

# rp_group_running <id>: true while <id> is a running job of this shell. The list
# goes through a file: a command substitution has no job table of its own.
rp_group_running() {
  jobs -pr >"$RP/jobs"
  grep -qx -- "$1" "$RP/jobs"
}

# rp_group_ensure (A130): holds one process group for the case's launchers, led
# by a sleep that is a job of this shell (set -m gives it a group of its own, id
# = its pid). While the leader runs, the id cannot go to another process.
rp_group_ensure() {
  [ -z "${RP_GROUP:-}" ] || ! rp_group_running "$RP_GROUP" || return 0
  set -m
  # stdin too (A130): under set -m a background job does not get /dev/null by itself
  # shellcheck disable=SC2217
  sleep 3600 </dev/null >/dev/null 2>&1 &
  RP_GROUP=$!
  set +m
}

# RP_JOIN_GROUP: perl that joins the group $ARGV[0] and execs the rest (A130
# addendum 1). It touches no %SIG entry, so SIGPIPE and SIGXFSZ pass through as
# inherited. Not python, whose startup ignores both and forgets what it found.
# The id is checked first: perl reads a word or nothing as 0, a new group.
RP_JOIN_GROUP='
my ($group, @cmd) = @ARGV;
my $why;
if ($group !~ /\A[1-9][0-9]*\z/) { $why = "not a process group id" }
elsif (!setpgrp(0, $group)) { $why = "$!" }
if (defined $why) {
    print STDERR "rp_run: cannot join process group \x27$group\x27: $why\n";
    exit 125;
}
exec { $cmd[0] } @cmd;
print STDERR "rp_run: cannot exec $cmd[0]: $!\n";
exit 127;
'

# rp_run <args...>: runs role-process.sh in $RP_CWD under env -i with a 90 s
# deadline, in the case's process group (rp_cleanup ends it); sets rp_st, rp_out
# (stdout), rp_err (stderr), rp_all (both).
rp_run() {
  local pid n=0
  rp_group_ensure
  (cd "$RP_CWD" && exec perl -e "$RP_JOIN_GROUP" -- "$RP_GROUP" env -i "${RP_ENV[@]}" "$RP_SCRIPT" "$@") >"$RP/out" 2>"$RP/err" &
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
# Runs a conforming launch (with --effort $RP_EFFORT); sets RP_RUN (absolute run dir) and RP_SESSION from
# the printed run= and session= lines, plus rp_st/rp_out/rp_err.
rp_launch() {
  local role="$1" runtime="$2" target="$3" model prompt
  shift 3
  model="$RP_CLAUDE_MODEL"
  [ "$runtime" = codex ] && model="$RP_CODEX_MODEL"
  prompt="$(rp_prompt "$role" "" "$role-$RANDOM")"
  RP_PROMPT="$prompt"
  rp_run launch --runtime "$runtime" --model "$model" --effort "$RP_EFFORT" --target "$target" "$@" "$prompt"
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

# rp_setting_sources_problem <argv-file> (#1069 F91, A69 addendum 5): prints one line
# when a Claude child's argv (one argument per line) does not carry the setting-sources
# flag as decided: exactly one `--setting-sources`, its value `project` (Decision 86) as
# the next argument, no attached `--setting-sources=...` form, and the pair before every
# profile flag (`--permission-mode`, `--allowedTools`, `--disallowedTools`), so it is
# never read as a value of a variadic list. Prints nothing when the argv is right.
rp_setting_sources_problem() {
  python3 -I - "$1" <<'PY'
import sys
try:
    w = open(sys.argv[1], encoding="utf-8").read().split("\n")
except OSError:
    print("no argv recorded"); sys.exit(0)
if w and w[-1] == "":
    w.pop()
attached = [a for a in w if a.startswith("--setting-sources=")]
n = w.count("--setting-sources")
if attached:
    print("attached form %r" % attached[0][:60])
elif n != 1:
    print("--setting-sources appears %d times, expected once" % n)
else:
    i = w.index("--setting-sources")
    v = w[i + 1] if i + 1 < len(w) else "<none>"
    profile = [j for j, a in enumerate(w) if a in ("--permission-mode", "--allowedTools", "--allowed-tools", "--disallowedTools", "--disallowed-tools")]
    if v != "project":
        print("--setting-sources value is %r, expected 'project'" % v)
    elif profile and i > min(profile):
        print("--setting-sources project comes after a profile flag (%s)" % w[min(profile)])
PY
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
# pushes (commit, push, add, merge, rebase, reset, tag, cherry-pick, ...) or
# fetches, except a Codex run's fetch-out of its role clone into
# refs/remotes/codex-role (A69 addendum 3).
rp_git_witness() {
  local line v
  [ -f "$RP/log/git.log" ] || return 0
  while IFS= read -r line; do
    v="$(printf '%s' "$line" | cut -f1)"
    case "$v" in
      -C | -c) v="$(printf '%s' "$line" | cut -f3)" ;;
    esac
    case "$v" in
      fetch)
        # the one fetch a Codex run's fetch-out makes (A69 addendum 3, A87 F1-A): the role clone into refs/remotes/codex-role
        case "$line" in
          *"file://"*"/clone"*"refs/remotes/codex-role/"*) continue ;;
        esac
        printf '%s\n' "$line" ;;
      commit | push | add | merge | rebase | reset | tag | cherry-pick | am | apply | stash | rm | mv | checkout | switch | restore | pull | clean | update-ref | symbolic-ref | worktree) printf '%s\n' "$line" ;;
    esac
  done <"$RP/log/git.log"
}

# rp_run_name <run>: the run directory's name, which a Codex run's fetched ref ends in.
rp_run_name() { basename "$1"; }

# rp_codex_ref <run>: the ref the fetch-out of A69 addendum 3 writes in the invoking clone.
rp_codex_ref() { printf 'refs/remotes/codex-role/%s/%s' "$RP_WORK_ITEM" "$(rp_run_name "$1")"; }

# rp_gitlog <mode> <run>: reads $RP/log/git.cwd.log (every git call with its working
# directory, plus the stub codex's CHILD-START marker) through
# test/fixtures/role-process-gitlog.py. Modes: after, violations, fetches, verbs.
rp_gitlog() {
  python3 -I "$TEST_REPO_ROOT/test/fixtures/role-process-gitlog.py" "$1" "$RP/log/git.cwd.log" "$(rp_real "$2/clone")" "$(rp_real "$RP_PROJ")"
}

# rp_kill_supervisor <run> <n> (A131): kill -9 the supervisor that <run>/meta
# records, only while it is the live parent of the run's held stub (the n-th
# claude call), so a reused id is not signalled. Returns 0 once it is gone;
# otherwise prints why and returns 1, with no signal sent if unconfirmed.
rp_kill_supervisor() {
  local sup stub parent i=0
  sup="$(sed -n 's/^supervisor=//p' "$1/meta" 2>/dev/null | head -n 1)"
  case "$sup" in
    "" | *[!0-9]* | 0* | 1)
      echo "rp_kill_supervisor: $1/meta holds no usable supervisor id: '$sup'" >&2
      return 1 ;;
  esac
  stub="$(cat "$RP/stub/claude.$2.pid" 2>/dev/null)"
  parent="$(ps -o ppid= -p "$stub" 2>/dev/null | tr -d ' ')"
  if [ "$parent" != "$sup" ]; then
    echo "rp_kill_supervisor: the recorded supervisor $sup is not the parent of the held stub '$stub' (parent '$parent'); nothing signalled" >&2
    return 1
  fi
  kill -9 "$sup" 2>/dev/null
  while kill -0 "$sup" 2>/dev/null; do
    if [ "$i" -ge 100 ]; then
      echo "rp_kill_supervisor: supervisor $sup is alive 10 s after kill -9" >&2
      return 1
    fi
    sleep 0.1
    i=$((i + 1))
  done
  return 0
}

# rp_cleanup (A130): end every process the case started through rp_run (held
# stubs, supervisors, their children) with one KILL to the case's process group,
# sent only while its leader is a running job of this shell. No process is
# selected by name. Returns 1, and says why, when processes of the group are left.
rp_cleanup() {
  local group="${RP_GROUP:-}" i=0
  : >"$RP/hold-release" 2>/dev/null
  [ -n "$group" ] || return 0
  RP_GROUP=""
  if rp_group_running "$group"; then
    kill -KILL -- "-$group" 2>/dev/null
    wait "$group" 2>/dev/null
    while kill -0 -- "-$group" 2>/dev/null; do
      if [ "$i" -ge 100 ]; then
        echo "rp_cleanup: processes of group $group are alive 10 s after KILL" >&2
        return 1
      fi
      sleep 0.1
      i=$((i + 1))
    done
    return 0
  fi
  # The leader ended without this cleanup, so nothing is signalled (kill -0 sends
  # no signal). No group with the id, or a process that now has it: nothing of
  # the case is left. Otherwise the group has no leader and still has members.
  wait "$group" 2>/dev/null
  kill -0 -- "-$group" 2>/dev/null || return 0
  kill -0 "$group" 2>/dev/null && return 0
  echo "rp_cleanup: the leader of group $group ended; what is left of the group was not signalled" >&2
  return 1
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
  : >"$RP/log/git.cwd.log"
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

# --- the launcher's marker-command block (A69 addendum 2, D10 fix (a), D11) ------------
# What the child's stdin ends the brief with. Built here from the profile file
# and the addendum's fixed text, never from role-process.sh.

# rp_role_stage <role>: the stage of a role (the values `meta` binds).
rp_role_stage() {
  case "$1" in
    Product) printf Discovery ;; Architect) printf Planning ;; QA) printf Test ;;
    Developer) printf Implementation ;; Reviewer) printf Review ;;
  esac
}

# rp_emit_cmd <role> [effort] [sdg-path] [profile-file]: the command the block
# holds: the role's claude allow row ending in /model-record-emit.sh *), {SDG}
# resolved, Bash( and the trailing " *)" removed, then --role/--stage and
# --launch-effort <effort> (N1: the run's effort; default $RP_EFFORT).
rp_emit_cmd() {
  local role="$1" effort="${2:-$RP_EFFORT}" sdg="${3:-$RP_SDG}" prof="${4:-$RP_SDG/skills/role-contracts/process-profiles.tsv}" r rt kind item
  while IFS=$'\t' read -r r rt kind item || [ -n "$r" ]; do
    [ "$r" = "$role" ] && [ "$rt" = claude ] && [ "$kind" = allow ] || continue
    case "$item" in
      *'/model-record-emit.sh *)')
        item="${item//\{SDG\}/$sdg}"
        item="${item#Bash(}"
        item="${item% \*)}"
        printf '%s --role %s --stage %s --launch-effort %s' "$item" "$role" "$(rp_role_stage "$role")" "$effort"
        return 0
        ;;
    esac
  done <"$prof"
  return 1
}

# rp_marker_block <role> [effort]: the block of addendum 2, byte for byte (it starts
# with an empty line and ends with a newline). The Reviewer's paragraph also
# names --floor-basis; its line wrapping is the Developer's, so the Reviewer's
# block is compared with whitespace collapsed (rp_block_eq).
rp_marker_block() {
  local role="$1" c add
  c="$(rp_emit_cmd "$role" "${2:-$RP_EFFORT}")" || return 1
  add='`--model <your exact model id>`. Any other form is refused by your'
  [ "$role" != Reviewer ] || add='`--model <your exact model id>` and `--floor-basis '"'"'<one sentence>'"'"'`. Any other form is refused by your'
  printf '\n## Your model-record command (added by the launcher)\n\n'
  printf 'Run exactly this as one command, starting with this absolute path: no `cd`\n'
  printf 'before it, no `bash` in front, no relative path. Add only\n'
  printf '%s\n' "$add"
  printf 'permission profile. If the brief shows another form, use this one.\n\n'
  printf '    %s\n\nPaste its output unchanged as your report'"'"'s first line.\n' "$c"
  # #1236 (A187 D3): one empty line and the prevention line, copied from the record
  printf '\nEnd with your report: it is your last message. Start no background job or watch, and write nothing after the report.\n'
}

# --- #1236 (A187): stream events for the stubs and the note `wait` prints -------------
# rp_ev <events-file> <kind> <args...>: appends one JSONL event. A <text-file>'s
# content is the event's text, byte for byte. Kinds:
#   result <text-file>                  Claude closing result event
#   assistant <id|-> <text-file>...     Claude assistant message, one text block per
#                                       file; "-" leaves message.id out
#   subagent <id> <text-file>           the same, with parent_tool_use_id set
#   user <text-file>                    Claude user event with a text block (a brief)
#   tool-result <text-file>             Claude user event with a tool_result block
#   codex <event> <item-type> <text-file>   Codex item event
rp_ev() {
  python3 -I - "$@" <<'PY'
import json, sys
out, kind, args = sys.argv[1], sys.argv[2], sys.argv[3:]
def text(path):
    with open(path, encoding="utf-8", newline="") as f:
        return f.read()
def message(mid, files):
    m = {"role": "assistant", "content": [{"type": "text", "text": text(f)} for f in files]}
    if mid != "-":
        m["id"] = mid
    return m
if kind == "result":
    o = {"type": "result", "subtype": "success", "is_error": False, "result": text(args[0])}
elif kind == "assistant":
    o = {"type": "assistant", "parent_tool_use_id": None, "message": message(args[0], args[1:])}
elif kind == "subagent":
    o = {"type": "assistant", "parent_tool_use_id": "toolu_sub", "message": message(args[0], args[1:])}
elif kind == "user":
    o = {"type": "user", "message": {"role": "user", "content": [{"type": "text", "text": text(args[0])}]}}
elif kind == "tool-result":
    o = {"type": "user", "message": {"role": "user", "content": [
        {"type": "tool_result", "tool_use_id": "toolu_1", "content": text(args[0])}]}}
elif kind == "codex":
    item = {"id": "item_1", "type": args[1], "text": text(args[2])}
    if args[1] == "command_execution":
        item["aggregated_output"] = item["text"]
    o = {"type": args[0], "item": item}
else:
    sys.exit("rp_ev: unknown kind " + kind)
with open(out, "a", encoding="utf-8", newline="") as f:
    f.write(json.dumps(o) + "\n")
PY
}

# rp_note_line <run> <text-file>: the one line A187 D1 gives for that candidate.
rp_note_line() {
  printf 'note: an earlier message passes the line-1 marker check: stream=%s size=%s sha256=%s; it is not report.md, is not checked as complete and is not postable' \
    "$(rp_real "$1/stream.jsonl")" "$(wc -c <"$2" | tr -d ' ')" "$(rp_sha256 "$2")"
}

# rp_notes: how many lines of the last `wait` output speak of an earlier text.
rp_notes() { printf '%s\n' "$rp_out" | grep -Eic '^note:|earlier (message|text|report)|marker-first|stream='; }

# rp_snap <dir>: one hash of the directory's files and listing.
rp_snap() { (cd "$1" && find . -type f -print0 | sort -z | xargs -0 shasum 2>/dev/null; ls -la . | sed 1d) | shasum | cut -d' ' -f1; }

# rp_marker_line <role> <model>: the real model-record-emit.sh line.
rp_marker_line() { "$TEST_REPO_ROOT/skills/pre-merge-review/model-record-emit.sh" --role "$1" --model "$2"; }

# rp_expect_stdin <brief-file> <role> <out-file>: brief, then the block.
rp_expect_stdin() {
  { cat "$1"; rp_marker_block "$2"; } >"$3"
}

# rp_collapse <file>: whitespace runs squeezed to one space.
rp_collapse() { tr -s '[:space:]' ' ' <"$1"; }

# rp_stdin_eq <role> <brief> <stdin-file> <tag> [codex]: prints nothing when the
# file is the brief then the block (Reviewer: whitespace-collapsed), else one
# line. With "codex" the file may go on with the launcher's inputs block, which
# must come after the marker block (the part before its header is compared).
rp_stdin_eq() {
  local role="$1" brief="$2" got="$3" tag="$4" mode="${5:-}" want="$RP/expect.$$.$RANDOM" part="$RP/part.$$.$RANDOM"
  rp_expect_stdin "$brief" "$role" "$want"
  if [ ! -f "$got" ]; then echo "$tag: no stdin recorded"; rm -f "$want"; return 0; fi
  if [ "$mode" = codex ]; then
    awk '/^## Inputs \(exported by the launcher\)$/ { exit } { print }' "$got" >"$part"
    grep -q '^## Inputs (exported by the launcher)$' "$got" || echo "$tag: the Codex stdin has no inputs block"
  else
    cp "$got" "$part"
  fi
  if [ "$role" = Reviewer ]; then
    [ "$(rp_collapse "$want")" = "$(rp_collapse "$part")" ] || echo "$tag: stdin is not the brief then the marker block (whitespace collapsed)"
  elif [ "$mode" = codex ]; then
    head -c "$(wc -c <"$want")" "$part" | cmp -s - "$want" || echo "$tag: stdin does not begin with the brief then the marker block, byte for byte"
  else
    cmp -s "$want" "$part" || echo "$tag: stdin is not the brief then the marker block, byte for byte"
  fi
  rm -f "$want" "$part"
}

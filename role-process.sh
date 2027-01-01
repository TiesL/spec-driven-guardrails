#!/usr/bin/env bash
# role-process.sh — the one launcher Module that runs a pipeline role as a
# routed, detached process (#716, A69; docs/model-routing.md).
#
# Usage:
#   "$SPEC_DRIVEN_GUARDRAILS_DIR/role-process.sh" launch --runtime claude|codex
#       --model <id> --effort <label> --target issue:<n>|pr:<n> [--route-off '<human words>'] <prompt-file>
#   "$SPEC_DRIVEN_GUARDRAILS_DIR/role-process.sh" wait <run>
#   "$SPEC_DRIVEN_GUARDRAILS_DIR/role-process.sh" resume <run> <prompt-file>
#   "$SPEC_DRIVEN_GUARDRAILS_DIR/role-process.sh" post <run>
#
# Exit 0 when the verb did its job or reported a state, 1 when it refused (one
# line naming the reason; nothing started or posted), 2 for usage.
#
# Every child starts through route-child.sh (the routing lives there only),
# with its prompt on stdin from the run directory's prompt.md, under the
# permission profile of skills/role-contracts/process-profiles.tsv. A Claude
# child starts in the invoking top level. A Codex child starts only through
# codex-role-launch.sh (which execs route-child.sh) in <run>/clone, a fresh
# `git clone --no-local` of the invoking branch made for that launch; after
# the launch no git runs in that clone, and the role's branch is fetched into
# refs/remotes/codex-role/<issue>/<run name> of the invoking clone (A69
# addendum 3, A87). A Codex run is never resumed. The run directory is
# <git-common-dir>/sdg-runs/<issue>/<seq>-<stage>-<digest>/: inside the git
# directory, so untracked and local only. The detached supervisor
# (`role-process.sh _supervise <run>`) and, for Codex, the CLI's own -o file
# write into it; a Claude child could too, so the digest in the name (of the
# launch fields in meta) is checked by `post` and `resume`. `post` is the only
# outward action; the launcher never commits or pushes, and never deletes a
# role clone.
#
# The effort (#735, N1; A95): every launch pins it. <label> is one of low,
# medium, high, xhigh, max (the score table's labels that both runtimes can
# set). The child gets it as Claude's `--effort <label>` or Codex's
# `-c model_reasoning_effort=<label>`; meta records it and the digest seals it;
# a resume reuses the run's own effort. The marker command in the block ends in
# `--launch-effort <label>`, so the role's marker records what the launch set.
#
# Test seam: SDG_RUN_WAIT_SECONDS replaces the wait bound (WAIT_BOUND).
#
# Bash 3.2-compatible: no declare -A, no mapfile, no ${var,,}. JSON is read and
# written with python3 -I.

set -uo pipefail

self="$(cd "$(dirname -- "${BASH_SOURCE[0]}")" 2>/dev/null && pwd -P)/$(basename -- "${BASH_SOURCE[0]}")"
SDG="${SPEC_DRIVEN_GUARDRAILS_DIR:-$(dirname "$self")}"
SDG="${SDG%/}"

# shellcheck source=lib/model-record.sh
. "$SDG/lib/model-record.sh" || { echo "role-process: cannot read $SDG/lib/model-record.sh" >&2; exit 1; }
# shellcheck source=lib/changes.sh
. "$SDG/lib/changes.sh" || { echo "role-process: cannot read $SDG/lib/changes.sh" >&2; exit 1; }

ROUTE_CHILD="$SDG/route-child.sh"
CODEX_LAUNCH="$SDG/codex-role-launch.sh"
DISPATCH_CORE="$SDG/hooks/agent-dispatch.py"
ORCH_RULES="$SDG/skills/role-contracts/ORCHESTRATOR.md"
RULE_INVENTORY="$SDG/skills/role-contracts/orchestrator-rules.tsv"
PROFILES="$SDG/skills/role-contracts/process-profiles.tsv"

# The wait bound in seconds: under the default shell-tool time limit of a
# Claude Code Bash call (120 s), so one `wait` never outlives the call.
WAIT_BOUND=90
# OR13 continuation limits: a run over either is never resumed.
MAX_TOKENS=100000
MAX_TOOLS=60
# GitHub's comment limit, in characters; a longer report is refused, never cut.
MAX_COMMENT_CHARS=65536

usage() {
  sed -n '4,10p' "$self" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

refuse() { # <message>: one line, exit 1
  printf 'role-process: %s\n' "$1" >&2
  exit 1
}

# --- small readers -----------------------------------------------------------

meta_get() { # <run> <key>: the first value of key in meta (empty if none)
  sed -n "s/^$2=//p" "$1/meta" 2>/dev/null | head -n 1
}

one_line() { printf '%s' "$1" | tr '\n\t\r' '   '; }

# run_digest <run>: the first 16 hex digits of the SHA-256 of the run's bound
# launch fields, each as meta_get reads it (A69 addendum 1). The run directory's
# name ends in this digest; `post` and `resume` recompute it.
run_digest() {
  local k
  for k in runtime role stage model effort target issue session route route_off resumes top; do
    printf '%s=%s\n' "$k" "$(meta_get "$1" "$k")"
  done | python3 -I -c 'import hashlib,sys;print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest()[:16])'
}

# seal_run <run>: renames the claimed directory to <seq>-<stage>-<digest>
# and prints the new path. Call after the launch-time meta is complete and before
# any child starts.
seal_run() {
  local d
  d="$(run_digest "$1")" && [ -n "$d" ] || return 1
  mv "$1" "$1-$d" || return 1
  printf '%s\n' "$1-$d"
}

# verify_run <run> <message>: refuses unless meta still matches the run's name.
verify_run() {
  [ "${1##*-}" = "$(run_digest "$1")" ] || refuse "meta does not match the run's name; $2"
}

git_top() { # physical git top level of the current directory
  local t
  t="$(git rev-parse --show-toplevel 2>/dev/null)" && [ -n "$t" ] || return 1
  (cd -P "$t" 2>/dev/null && pwd -P)
}

git_common_dir() {
  local c
  c="$(git rev-parse --git-common-dir 2>/dev/null)" && [ -n "$c" ] || return 1
  (cd -P "$c" 2>/dev/null && pwd -P)
}

branch_issue() { # the issue number of the current branch (<type>/<n>-<slug>)
  local b rest n
  b="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)" || return 1
  case "$b" in */*) ;; *) return 1 ;; esac
  rest="${b#*/}"
  n="${rest%%-*}"
  [ "$n" != "$rest" ] || return 1
  case "$n" in '' | *[!0-9]*) return 1 ;; esac
  printf '%s\n' "$n"
}

tree_state() { # HEAD and the porcelain status of the current directory's tree
  git rev-parse HEAD 2>/dev/null || echo "no-HEAD"
  git status --porcelain=v1 --untracked-files=all 2>/dev/null
}

# tree_walk <dir>: the state of a role clone's work tree read from files only,
# never by git (a role could plant config that git would run). One line per
# path outside the top-level .git, sorted: escaped path, type, SHA-256 (of
# the content, or of a symlink's target, never followed).
tree_walk() {
  python3 -I - "$1" <<'PY'
import hashlib, json, os, stat, sys
top = sys.argv[1]
out = []
for root, dirs, files in os.walk(top):
    if root == top:
        dirs[:] = [d for d in dirs if d != ".git"]
        files = [f for f in files if f != ".git"]
    dirs.sort()
    for name in sorted(files) + [d for d in dirs if os.path.islink(os.path.join(root, d))]:
        p = os.path.join(root, name)
        rel = json.dumps(os.path.relpath(p, top), ensure_ascii=False)[1:-1]
        st = os.lstat(p)
        h = hashlib.sha256()
        if stat.S_ISLNK(st.st_mode):
            kind = "link"
            h.update(os.fsencode(os.readlink(p)))
        elif stat.S_ISREG(st.st_mode):
            kind = "file"
            with open(p, "rb") as f:
                for chunk in iter(lambda: f.read(1 << 20), b""):
                    h.update(chunk)
        else:
            kind = "other"
        out.append("%s\t%s\t%s" % (rel, kind, h.hexdigest()))
    dirs[:] = [d for d in dirs if not os.path.islink(os.path.join(root, d))]
for line in sorted(out):
    print(line)
PY
}

sha256_of() {
  python3 -I -c 'import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$1"
}

# profile_args <role> <runtime>: the child flags, one argument per line, built
# only from the profile file. Fails when the role has no rows (or Claude has
# not exactly one mode row).
profile_args() {
  local role="$1" runtime="$2" r rt kind item modes=0 rows=0 w
  [ -f "$PROFILES" ] || return 1
  while IFS=$'\t' read -r r rt kind item || [ -n "$r" ]; do
    case "$r" in '' | '#'* | role) continue ;; esac
    [ "$r" = "$role" ] && [ "$rt" = "$runtime" ] || continue
    item="${item//\{SDG\}/$SDG}"
    rows=$((rows + 1))
    case "$runtime:$kind" in
      claude:mode) modes=$((modes + 1)); printf '%s\n%s\n' --permission-mode "$item" ;;
      claude:allow) printf '%s\n%s\n' --allowedTools "$item" ;;
      claude:deny) printf '%s\n%s\n' --disallowedTools "$item" ;;
      codex:flag)
        set -f
        # shellcheck disable=SC2086
        for w in $item; do printf '%s\n' "$w"; done
        set +f
        ;;
      *) return 1 ;;
    esac
  done <"$PROFILES"
  [ "$rows" -gt 0 ] || return 1
  [ "$runtime" != claude ] || [ "$modes" = 1 ]
}

# emit_command <role> <effort>: the command a role runs for its model-record
# line, from the role's claude allow row ending in /model-record-emit.sh *) (A69
# addendum 2): the row's path, then --role, --stage and --launch-effort (the
# run's effort, N1). Refuses (exit 1) when there is not exactly one such row, or
# when the path needs shell quoting.
emit_command() {
  local role="$1" effort="$2" r rt kind item path="" rows=0 stage
  stage="$(role_stage "$role" 2>/dev/null)" || return 1
  while IFS=$'\t' read -r r rt kind item || [ -n "$r" ]; do
    [ "$r" = "$role" ] && [ "$rt" = claude ] && [ "$kind" = allow ] || continue
    case "$item" in
      *'/model-record-emit.sh *)')
        rows=$((rows + 1))
        item="${item//\{SDG\}/$SDG}"
        item="${item#Bash(}"
        path="${item% \*)}"
        ;;
    esac
  done <"$PROFILES"
  [ "$rows" = 1 ] || refuse "no marker-command row for $role in $PROFILES; nothing started"
  case "$path" in
    *[!A-Za-z0-9._/+-]*) refuse "the guardrails path needs quoting, so no command can match the profile row; nothing started" ;;
  esac
  printf '%s --role %s --stage %s --launch-effort %s\n' "$path" "$role" "$stage" "$effort"
}

# marker_block <role> <command>: the block appended to prompt.md after the
# brief (A69 addendum 2).
marker_block() {
  local add='`--model <your exact model id>`. Any other form is refused by your'
  [ "$1" != Reviewer ] || add='`--model <your exact model id>` and `--floor-basis '"'"'<one sentence>'"'"'`. Any other form is refused by your'
  printf '\n## Your model-record command (added by the launcher)\n\n'
  printf 'Run exactly this as one command, starting with this absolute path: no `cd`\n'
  printf 'before it, no `bash` in front, no relative path. Add only\n'
  printf '%s\n' "$add"
  printf 'permission profile. If the brief shows another form, use this one.\n\n'
  printf '    %s\n\nPaste its output unchanged as your report'"'"'s first line.\n' "$2"
  # #1236 (A187 D3): lowers the chance of a message after the report
  printf '\nEnd with your report: it is your last message. Start no background job or watch, and write nothing after the report.\n'
}

# stream_stats <runtime> <stream>: "agent<TAB>tokens<TAB>tools"; tokens is the
# raw context size at the last model call, n/a when unknown.
stream_stats() {
  python3 -I - "$1" "$2" <<'PY'
import json, sys
runtime, path = sys.argv[1], sys.argv[2]
agent, tokens, tools = "n/a", "n/a", 0
try:
    lines = open(path, encoding="utf-8", errors="replace").read().split("\n")
except OSError:
    lines = []
for line in lines:
    try:
        ev = json.loads(line)
    except ValueError:
        continue
    if not isinstance(ev, dict):
        continue
    if runtime == "claude":
        if ev.get("type") != "assistant":
            continue
        msg = ev.get("message") or {}
        for block in msg.get("content") or []:
            if isinstance(block, dict) and block.get("type") == "tool_use":
                tools += 1
        u = msg.get("usage")
        if isinstance(u, dict):
            tokens = sum(int(u.get(k) or 0) for k in (
                "input_tokens", "cache_read_input_tokens",
                "cache_creation_input_tokens", "output_tokens"))
    else:
        if agent == "n/a":
            for k in ("thread_id", "session_id"):
                if isinstance(ev.get(k), str) and ev[k]:
                    agent = ev[k]
                    break
        item = ev.get("item")
        if ev.get("type") == "item.completed" and isinstance(item, dict):
            t = str(item.get("type", ""))
            if t in ("command_execution", "file_change") or t.endswith("tool_call"):
                tools += 1
print("%s\t%s\t%s" % (agent, tokens, tools))
PY
}

# marker_line_ok <file> <stage>: line 1 is one well-formed model-record row
# for that stage.
marker_line_ok() {
  local first rows cls st
  first="$(head -n 1 "$1" 2>/dev/null)" || return 1
  rows="$(rec_scan model-record "$first")" || return 1
  [ -n "$rows" ] && [ "$(printf '%s\n' "$rows" | wc -l | tr -d ' ')" = 1 ] || return 1
  cls="$(printf '%s' "$rows" | cut -f2)"
  st="$(printf '%s' "$rows" | cut -f3)"
  [ "$cls" = ok ] && [ "$st" = "$2" ]
}

# earlier_note <run> <stage> <runtime>: the one note line (#1236, A187 D1) for
# the last message in the run's stream whose line 1 passes marker_line_ok, or
# nothing. Reads only; it names the stream, never quotes the message. Claude:
# `result` strings, and the text of top-level assistant messages joined per
# message.id (no user events, no subagents, nothing without an id). Codex:
# `agent_message` items.
earlier_note() {
  local run="$1" stage="$2" size sha first found=""
  while read -r size sha && IFS= read -r first; do
    if marker_line_ok <(printf '%s\n' "$first") "$stage"; then found="size=$size sha256=$sha"; fi
  done < <(
    python3 -I - "$3" "$run/stream.jsonl" 2>/dev/null <<'PY'
import hashlib, json, sys
runtime, path = sys.argv[1], sys.argv[2]
found, order = {}, 0  # key -> text, kept in the order each text last grew
for line in open(path, encoding="utf-8", errors="replace").read().split("\n"):
    try:
        ev = json.loads(line)
    except ValueError:
        continue
    if not isinstance(ev, dict):
        continue
    order += 1
    kind = ev.get("type")
    if runtime == "codex":
        item = ev.get("item")
        if kind == "item.completed" and isinstance(item, dict) \
                and item.get("type") == "agent_message" and isinstance(item.get("text"), str):
            found[order] = item["text"]
    elif kind == "result" and isinstance(ev.get("result"), str):
        found[order] = ev["result"]
    elif kind == "assistant" and ev.get("parent_tool_use_id") is None:
        msg = ev.get("message")
        if not isinstance(msg, dict) or not isinstance(msg.get("id"), str):
            continue
        for block in msg.get("content") or []:
            if isinstance(block, dict) and block.get("type") == "text" and isinstance(block.get("text"), str):
                found[msg["id"]] = found.pop(msg["id"], "") + block["text"]
for text in found.values():
    data = text.encode("utf-8", "surrogatepass")
    first = data.split(b"\n", 1)[0]
    if b"model-record:" in first:  # a cheap skip; marker_line_ok decides
        sys.stdout.buffer.write(b"%d %s\n%s\n" % (len(data), hashlib.sha256(data).hexdigest().encode(), first))
PY
  )
  [ -z "$found" ] || printf 'note: an earlier message passes the line-1 marker check: stream=%s %s; it is not report.md, is not checked as complete and is not postable\n' \
    "$run/stream.jsonl" "$found"
}

# add_evidence <line>: appends a non-empty line to EVIDENCE.
add_evidence() {
  [ -n "$1" ] || return 0
  if [ -n "$EVIDENCE" ]; then EVIDENCE="$EVIDENCE
$1"; else EVIDENCE="$1"; fi
}

supervisor_alive() { # <pid>
  [ -n "$1" ] || return 1
  grep -q -- '_supervise' <<< "$(ps -p "$1" -o command= 2>/dev/null)"
}

# classify <run>: sets STATE (line 1) and EVIDENCE (lines after the fields).
classify() {
  local run="$1" rc pid stage runtime
  EVIDENCE=""
  if [ ! -e "$run/exit" ]; then
    pid="$(meta_get "$run" supervisor)"
    if supervisor_alive "$pid"; then
      STATE=running
      return
    fi
    if [ ! -e "$run/exit" ]; then
      STATE="failed reason=supervisor-gone"
      EVIDENCE="$(tail -n 5 "$run/stderr.log" 2>/dev/null)"
      return
    fi
  fi
  rc="$(head -n 1 "$run/exit")"
  stage="$(meta_get "$run" stage)"
  runtime="$(meta_get "$run" runtime)"
  if [ "$runtime" = codex ] && [ "$rc" = 97 ]; then
    # F1-B: drift in the role clone's Git metadata (or a child that exits 97
    # itself; the stderr is shared, so exit 97 alone decides). Nothing was
    # fetched; the orchestrator removes the clone and reports a security event.
    STATE="failed reason=drift"
    EVIDENCE="$(grep '^codex-role-launch: drift:' "$run/stderr.log" 2>/dev/null)"
    codex_evidence "$run"
    return
  fi
  case "$rc" in
    2 | 3 | 4)
      if [ ! -s "$run/stream.jsonl" ]; then
        STATE="halt wrapper-exit=$rc"
        EVIDENCE="$(head -n 1 "$run/stderr.log" 2>/dev/null)"
        codex_evidence "$run"
        return
      fi
      ;;
  esac
  EVIDENCE="$(tail -n 5 "$run/stderr.log" 2>/dev/null)"
  classify_rest "$run" "$rc" "$stage" "$runtime"
  codex_evidence "$run"
}

# classify_rest <run> <rc> <stage> <runtime>: the states after a child ran.
classify_rest() {
  local run="$1" rc="$2" stage="$3" runtime="$4"
  if [ "$rc" != 0 ]; then
    STATE="failed reason=exit"
    return
  fi
  if [ "$runtime" = codex ] && [ "$(sed -n 1p "$run/fetch" 2>/dev/null)" != ok ]; then
    STATE="failed reason=fetch"
    EVIDENCE="$(tail -n 5 "$run/fetch.log" 2>/dev/null)"
    return
  fi
  if [ ! -s "$run/report.md" ]; then
    STATE="failed reason=no-report"
    add_evidence "$(earlier_note "$run" "$stage" "$runtime")"
    return
  fi
  if ! marker_line_ok "$run/report.md" "$stage"; then
    STATE="failed reason=marker"
    add_evidence "$(earlier_note "$run" "$stage" "$runtime")"
    return
  fi
  if [ "$(meta_get "$run" role)" = Reviewer ] && ! cmp -s "$run/tree-before" "$run/tree-after"; then
    STATE="failed reason=tree-changed"
    EVIDENCE="HEAD before=$(head -n 1 "$run/tree-before" 2>/dev/null) after=$(head -n 1 "$run/tree-after" 2>/dev/null)
$(diff <(tail -n +2 "$run/tree-before" 2>/dev/null) <(tail -n +2 "$run/tree-after" 2>/dev/null) | sed -n 's/^[<>] /changed: /p')"
    return
  fi
  STATE="done"
}

# codex_evidence <run>: for a Codex run, appends the role clone's path and, on
# done, the fetched ref and SHA to EVIDENCE.
codex_evidence() {
  local run="$1" add
  [ "$(meta_get "$run" runtime)" = codex ] || return 0
  add="clone=$run/clone"
  [ "$STATE" != "done" ] || add="$add
fetched=$(sed -n 2p "$run/fetch" 2>/dev/null) sha=$(sed -n 3p "$run/fetch" 2>/dev/null)"
  if [ -n "$EVIDENCE" ]; then EVIDENCE="$EVIDENCE
$add"; else EVIDENCE="$add"; fi
}

# fields <run>: the Pipeline log fields (line 2 of `wait`); sets TOKENS_RAW and
# TOOLS_N for resume.
fields() {
  local run="$1" runtime stats agent tokens tools continued=no
  runtime="$(meta_get "$run" runtime)"
  stats="$(stream_stats "$runtime" "$run/stream.jsonl")"
  agent="$(printf '%s' "$stats" | cut -f1)"
  TOKENS_RAW=n/a
  TOOLS_N=n/a
  if [ -e "$run/exit" ]; then
    TOOLS_N="$(printf '%s' "$stats" | cut -f3)"
    [ "$runtime" = claude ] && TOKENS_RAW="$(printf '%s' "$stats" | cut -f2)"
  fi
  [ "$runtime" = claude ] && agent="$(meta_get "$run" session)"
  [ -n "$agent" ] || agent=n/a
  tokens=n/a
  [ "$TOKENS_RAW" = n/a ] || tokens="$(( (TOKENS_RAW + 999) / 1000 ))k"
  tools="$TOOLS_N"
  [ -z "$(meta_get "$run" resumes)" ] || continued=yes
  printf 'agent=%s model=%s continued=%s rule=OR13 tokens=%s tools=%s runtime=%s route=%s\n' \
    "$agent" "$(meta_get "$run" model)" "$continued" "$tokens" "$tools" "$runtime" "$(meta_get "$run" route)"
}

# --- run directory and the supervisor ----------------------------------------

# claim_run <common-dir> <issue> <stage>: creates the next <seq>-<stage>
# directory with mkdir (atomic) and prints its path.
claim_run() {
  local base="$1/sdg-runs/$2" n=0 d s
  mkdir -p "$base" || return 1
  for d in "$base"/*-*; do
    [ -d "$d" ] || continue
    s="$(basename "$d")"
    s="${s%%-*}"
    case "$s" in '' | *[!0-9]*) continue ;; esac
    [ "$s" -le "$n" ] || n="$s"
  done
  n=$((n + 1))
  while ! mkdir "$base/$n-$3" 2>/dev/null; do
    n=$((n + 1))
    [ "$n" -lt 100000 ] || return 1
  done
  printf '%s\n' "$base/$n-$3"
}

route_of() { # <top> <route-off words>
  if [ -z "$2" ] && answered_yes "$1" process-model-routing; then echo routed; else echo off; fi
}

start_supervisor() { # <run>: detached, stdin from /dev/null, output to the run
  nohup "$self" _supervise "$1" </dev/null >"$1/supervisor.log" 2>&1 &
  printf 'supervisor=%s\nstarted=%s\n' "$!" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >>"$1/meta"
}

# role_tmp_ready <dir>: 0 when <dir> is a real directory of mode 700, made here when absent. A symlink or any other
# file type at the path is refused, as codex-role-launch.sh refuses it; nothing is written through a symlink.
role_tmp_ready() {
  [ ! -L "$1" ] || return 1
  if [ -e "$1" ]; then [ -d "$1" ] || return 1
  else mkdir -m 700 "$1" 2>/dev/null || return 1; fi
  chmod 700 "$1" 2>/dev/null
}

# dropped_env_keys <file>...: the keys each existing file names under `env`,
# NUL-terminated on stdout (A69 addendum 6). The files are the settings
# sources --setting-sources project drops: the user file and
# .claude/settings.local.json, the user, cwd and top rows of route-child.sh's
# SETTINGS_LOCATIONS. A missing file names no keys. One that exists but cannot
# be read, is not JSON, is not an object or has a non-object env: one line on
# stderr naming it, and exit 1 (fail closed; no partial list). A key that no
# environment entry can have (empty, or holding `=` or NUL) is left out.
dropped_env_keys() {
  python3 -I - "$@" <<'PY'
import json, os, sys

def verdict(text):
    try:
        data = json.loads(text)
    except ValueError:
        return "is not valid JSON", None
    if not isinstance(data, dict):
        return "is not a JSON object", None
    env = data.get("env", {})
    if not isinstance(env, dict):
        return "has an env that is not an object", None
    return None, env

keys = []
for path in sys.argv[1:]:
    if not os.path.lexists(path):
        continue
    try:
        with open(path, "rb") as handle:
            text = handle.read().decode("utf-8")
    except (OSError, UnicodeDecodeError) as error:
        problem = "cannot be read (%s)" % (getattr(error, "strerror", None) or "is not UTF-8 text")
    else:
        problem, env = verdict(text)
    if problem:
        print("role-process: the dropped settings source %s %s; no child started." % (path, problem),
              file=sys.stderr)
        sys.exit(1)
    keys.extend(k for k in env if k and "=" not in k and "\0" not in k)
sys.stdout.write("".join(k + "\0" for k in keys))
PY
}

cmd_supervise() {
  local run="$1" top runtime role model effort session resumes rc args=() a fields=() unsets=() routeoff=() n i
  [ -d "$run" ] || exit 2
  top="$(meta_get "$run" top)"
  runtime="$(meta_get "$run" runtime)"
  role="$(meta_get "$run" role)"
  model="$(meta_get "$run" model)"
  effort="$(meta_get "$run" effort)"
  session="$(meta_get "$run" session)"
  resumes="$(meta_get "$run" resumes)"
  while IFS= read -r a; do args+=("$a"); done < <(profile_args "$role" "$runtime")
  unset SDG_MODEL_ROUTE
  [ -z "$(meta_get "$run" route_off)" ] || { export SDG_MODEL_ROUTE=off; routeoff=(SDG_MODEL_ROUTE=off); }
  if [ "$runtime" = codex ]; then
    supervise_codex "$run" "$top" "$model" "$effort" ${args[@]+"${args[@]}"}
    return
  fi
  # A69 addendum 6 (#1069): the keys the dropped sources name under env are
  # removed from the child's inherited environment. Read here, before the cd,
  # so $PWD is the supervisor's starting directory.
  while IFS= read -r -d '' a; do fields+=("$a"); done < <(
    {
      dropped_env_keys "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json" \
        "$PWD/.claude/settings.local.json" "$top/.claude/settings.local.json"
      printf '%s\0' "$?"
    } 2>"$run/stderr.log"
  )
  n=${#fields[@]}
  if [ "$n" = 0 ] || [ "${fields[n - 1]}" != 0 ]; then
    echo 1 >"$run/exit.tmp"
    mv -f "$run/exit.tmp" "$run/exit"
    exit 1
  fi
  for ((i = 0; i < n - 1; i++)); do unsets+=(-u "${fields[i]}"); done
  cd -P "$top" || { echo 1 >"$run/exit.tmp"; mv -f "$run/exit.tmp" "$run/exit"; exit 1; }
  # The Claude child's private temporary directory, inside the run directory under the pipeline clone's git directory
  # (A108 addendum 1 D6): mode 700, and the caller's own TMPDIR is not handed down. It is never deleted here; it goes
  # away with the clone, as the Codex role's codex-role-tmp does. A symlink or a non-directory at the path: no child.
  if ! role_tmp_ready "$run/tmp"; then
    echo "role-process: the role temporary directory is a symlink, not a directory or cannot be made: $run/tmp" >"$run/stderr.log"
    echo 1 >"$run/exit.tmp"; mv -f "$run/exit.tmp" "$run/exit"; exit 1
  fi
  export TMPDIR="$run/tmp"
  if [ -n "$resumes" ]; then
    set -- claude -p --resume "$session" --model "$model" --effort "$effort" --output-format stream-json --verbose
  else
    set -- claude -p --model "$model" --effort "$effort" --session-id "$session" --output-format stream-json --verbose
  fi
  # A69 addendum 5 (#1069, Decision 86): only the project's settings load, for
  # launch and resume alike; before the profile flags, never a value of them.
  set -- "$@" --setting-sources project
  # What the launcher itself sets for the child is applied after the removals and wins over them: a dropped source that
  # names SDG_MODEL_ROUTE must not remove the launcher's own --route-off, nor one that names TMPDIR the run's private
  # directory (A108 addendum 4 Q6; AC7), at launch and at resume.
  env ${unsets[@]+"${unsets[@]}"} ${routeoff[@]+"${routeoff[@]}"} TMPDIR="$run/tmp" "$ROUTE_CHILD" claude -- "$@" ${args[@]+"${args[@]}"} \
    <"$run/prompt.md" >"$run/stream.jsonl" 2>"$run/stderr.log"
  rc=$?
  tree_state >"$run/tree-after"
  python3 -I - "$run/stream.jsonl" "$run/report.md" <<'PY'
import json, sys
text = None
for line in open(sys.argv[1], encoding="utf-8", errors="replace").read().split("\n"):
    try:
        ev = json.loads(line)
    except ValueError:
        continue
    if isinstance(ev, dict) and ev.get("type") == "result" and isinstance(ev.get("result"), str):
        text = ev["result"]
if text is not None:
    with open(sys.argv[2], "w", encoding="utf-8", newline="") as f:
        f.write(text)
PY
  printf '%s\n' "$rc" >"$run/exit.tmp"
  mv -f "$run/exit.tmp" "$run/exit"
}

# codex_home_record <run> (#1148 AC7; A136 amendment 3): <run>/codex-home, the
# resolved path of the home codex-role-launch.sh uses, ${CODEX_HOME:-$HOME/.codex},
# and one newline, for `merge-risk-run approve` to compare with its own. Called
# in the role clone, where a relative value resolves. Nothing in that home is
# opened, and the path is read from the environment, so it is in no argv. A home
# that is not a directory, or a failed write, leaves no path: the launch goes on.
codex_home_record() {
  python3 -I - "$1/codex-home" 2>/dev/null <<'PY' || :
import os, sys
home = os.environ.get("CODEX_HOME")
if not home and os.environ.get("HOME"):
    home = os.path.join(os.environ["HOME"], ".codex")
if home:
    path = os.path.realpath(home)
    if os.path.isdir(path):
        with open(sys.argv[1], "wb") as stream:
            stream.write(os.fsencode(path) + b"\n")
PY
}

# supervise_codex <run> <top> <model> <effort> <profile flags...>: the Codex child
# through codex-role-launch.sh in the role clone, then (A87 F1-A) the fetch of
# the role's branch from the invoking clone, unless the launcher reported
# drift (97). After the child starts, no git runs in or on the role clone.
supervise_codex() {
  local run="$1" top="$2" model="$3" effort="$4" clone="$1/clone" branch ref rc sha
  shift 4
  branch="$(meta_get "$run" branch)"
  ref="refs/remotes/codex-role/$(meta_get "$run" issue)/$(basename "$run")"
  if cd -P "$clone" 2>/dev/null; then
    codex_home_record "$run"
    "$CODEX_LAUNCH" -- codex exec -m "$model" -c "model_reasoning_effort=$effort" "$@" --json -o "$run/report.md" - \
      <"$run/prompt.md" >"$run/stream.jsonl" 2>"$run/stderr.log"
    rc=$?
  else
    echo "role-process: cannot enter the role clone $clone" >"$run/stderr.log"
    rc=1
  fi
  cd -P "$top" 2>/dev/null || cd /
  if [ "$rc" = 97 ]; then
    printf 'skipped\n' >"$run/fetch"
  else
    { head -n 1 "$run/tree-before"; tree_walk "$clone"; } >"$run/tree-after.tmp" 2>/dev/null
    if (cd -P "$top" && git fetch --no-tags --no-write-fetch-head "file://$clone" "refs/heads/$branch:$ref") \
      >"$run/fetch.log" 2>&1 \
      && sha="$(cd -P "$top" && git rev-parse -q --verify "$ref^{commit}")" && [ -n "$sha" ]; then
      printf 'ok\n%s\n%s\n' "$ref" "$sha" >"$run/fetch"
    else
      sha=fetch-failed
      printf 'failed\n' >"$run/fetch"
    fi
    { printf '%s\n' "$sha"; tail -n +2 "$run/tree-after.tmp"; } >"$run/tree-after"
    rm -f "$run/tree-after.tmp"
  fi
  printf '%s\n' "$rc" >"$run/exit.tmp"
  mv -f "$run/exit.tmp" "$run/exit"
}

# --- verbs -------------------------------------------------------------------

# make_role_clone <top> <common-dir> <branch> <dest> <log>: one fresh role
# clone for a Codex launch (A69 addendum 3, A87). --no-local, so no object file
# is hardlinked to the invoking clone (the role's .git is writable through the
# launcher's grant); never --shared, --reference or alternates. Then the
# invoking clone's active hooks: every hooks entry without a .sample suffix, a
# symlink as the same symlink, a file as a copy.
make_role_clone() {
  local top="$1" common="$2" branch="$3" dest="$4" log="$5" h n
  git clone -q --no-local --branch "$branch" -- "$top" "$dest" >"$log" 2>&1 || return 1
  [ -d "$dest/.git" ] && [ ! -L "$dest/.git" ] || return 1
  for h in "$common"/hooks/*; do
    n="${h##*/}"
    case "$n" in *.sample | '*') continue ;; esac
    if [ -L "$h" ]; then
      rm -f "$dest/.git/hooks/$n" && ln -s "$(readlink "$h")" "$dest/.git/hooks/$n" || return 1
    elif [ -f "$h" ]; then
      rm -f "$dest/.git/hooks/$n" && cp -p "$h" "$dest/.git/hooks/$n" || return 1
    fi
  done
}

# brief_check <prompt-file> <model>: the agent-dispatch core on a synthesized
# Agent call, failing closed: a deny, a note or a usage line is a refusal.
brief_check() {
  local err st
  err="$(mktemp "${TMPDIR:-/tmp}/role-process.XXXXXX")" || refuse "cannot create a temporary file"
  python3 -I -c '
import json, sys
prompt = open(sys.argv[1], encoding="utf-8").read()
print(json.dumps({"tool_name": "Agent", "tool_input": {
    "prompt": prompt, "model": sys.argv[2], "subagent_type": "general-purpose"}}))
' "$1" "$2" 2>"$err" | python3 -I "$DISPATCH_CORE" "$ORCH_RULES" "$RULE_INVENTORY" >/dev/null 2>>"$err"
  st=("${PIPESTATUS[@]}")
  if [ "${st[0]}" != 0 ] || [ "${st[1]}" != 0 ] || [ -s "$err" ]; then
    cat "$err" >&2
    rm -f "$err"
    if [ "${st[0]}" != 0 ]; then refuse "the prompt file is not readable UTF-8 text; nothing started"; fi
    refuse "the brief does not pass the dispatch check (hooks/agent-dispatch.py); nothing started"
  fi
  rm -f "$err"
}

cmd_launch() {
  local runtime="" model="" have_model=0 effort="" target="" route_off="" have_off=0 prompt=""
  local top common issue role stage run tnum tkind session="" route f cmd branch="" route_top
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --runtime) [ "$#" -ge 2 ] || usage; runtime="$2"; shift 2 ;;
      --model) [ "$#" -ge 2 ] || usage; model="$2"; have_model=1; shift 2 ;;
      --effort) [ "$#" -ge 2 ] || usage; effort="$2"; shift 2 ;;
      --target) [ "$#" -ge 2 ] || usage; target="$2"; shift 2 ;;
      --route-off) [ "$#" -ge 2 ] || usage; route_off="$2"; have_off=1; shift 2 ;;
      -*) usage ;;
      *) [ -z "$prompt" ] || usage; prompt="$1"; shift ;;
    esac
  done
  case "$runtime" in claude | codex) ;; *) usage ;; esac
  [ "$have_model" = 1 ] || usage
  case "$effort" in low | medium | high | xhigh | max) ;; *) usage ;; esac
  case "$target" in issue:[0-9]* | pr:[0-9]*) ;; *) usage ;; esac
  tkind="${target%%:*}"
  tnum="${target#*:}"
  case "$tnum" in *[!0-9]*) usage ;; esac
  [ -n "$prompt" ] && [ -f "$prompt" ] && [ -r "$prompt" ] || usage
  if [ "$have_off" = 1 ]; then
    case "$route_off" in *[![:space:]]*) ;; *) usage ;; esac
  fi

  top="$(git_top)" || refuse "not inside a git repository"
  common="$(git_common_dir)" || refuse "no git directory found"
  issue="$(branch_issue)" || refuse "the current branch names no work item (<type>/<n>-<slug>); nothing started"

  brief_check "$prompt" "$model"
  [ -n "$model" ] || refuse "an empty --model is not a model; nothing started"
  role="$(head -n 1 "$prompt" | sed -n 's/^ROLE SESSION:[[:space:]]*\([A-Za-z]*\).*/\1/p')"
  [ -n "$role" ] || refuse "the brief has no 'ROLE SESSION: <Role>' first line, and a launch is always a role dispatch; nothing started"
  stage="$(role_stage "$role" 2>/dev/null)" || refuse "unknown role '$role' in the brief; nothing started"
  profile_args "$role" "$runtime" >/dev/null || refuse "no permission profile for $role on $runtime in $PROFILES; nothing started"
  cmd="$(emit_command "$role" "$effort")" || exit 1

  run="$(claim_run "$common" "$issue" "$stage")" || refuse "cannot create the run directory under $common/sdg-runs/$issue"
  cp "$prompt" "$run/prompt.md" || { rm -rf "$run"; refuse "cannot copy the prompt file"; }
  route_top="$top"

  if [ "$runtime" = codex ]; then
    mkdir -p "$run/inputs"
    local nums="$issue"
    [ "$tkind" = issue ] && [ "$tnum" != "$issue" ] && nums="$nums $tnum"
    for f in $nums; do
      gh issue view "$f" --json number,title,body,comments >"$run/inputs/issue-$f.json" 2>"$run/inputs.err" \
        || { cat "$run/inputs.err" >&2; rm -rf "$run"; refuse "Codex input export failed: gh issue view $f; nothing started"; }
    done
    if [ "$tkind" = pr ]; then
      gh pr view "$tnum" --json number,title,body,headRefOid,comments,reviews >"$run/inputs/pr-$tnum.json" 2>"$run/inputs.err" \
        || { cat "$run/inputs.err" >&2; rm -rf "$run"; refuse "Codex input export failed: gh pr view $tnum; nothing started"; }
      gh pr diff "$tnum" >"$run/inputs/pr-$tnum.diff" 2>"$run/inputs.err" \
        || { cat "$run/inputs.err" >&2; rm -rf "$run"; refuse "Codex input export failed: gh pr diff $tnum; nothing started"; }
    fi
    rm -f "$run/inputs.err"
    branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)" || { rm -rf "$run"; refuse "cannot read the current branch; nothing started"; }
    make_role_clone "$top" "$common" "$branch" "$run/clone" "$run/clone.log" \
      || { cat "$run/clone.log" >&2 2>/dev/null; rm -rf "$run"; refuse "cannot make the role clone (git clone --no-local of $branch); nothing started"; }
    rm -f "$run/clone.log"
    # the clone is trusted until the child starts: its HEAD by git, its tree by the file walk
    { git -C "$run/clone" rev-parse HEAD 2>/dev/null || echo "no-HEAD"; tree_walk "$run/clone"; } >"$run/tree-before"
    route_top="$run/clone" # where the wrapper reads the adoption answer for this child
  else
    (cd "$top" && tree_state) >"$run/tree-before"
    session="$(python3 -I -c 'import uuid;print(uuid.uuid4())')" || { rm -rf "$run"; refuse "cannot create a session id"; }
  fi

  route="$(route_of "$route_top" "$route_off")"
  {
    printf 'runtime=%s\nrole=%s\nstage=%s\nmodel=%s\neffort=%s\ntarget=%s\nissue=%s\n' \
      "$runtime" "$role" "$stage" "$(one_line "$model")" "$effort" "$target" "$issue"
    printf 'session=%s\nroute=%s\nroute_off=%s\nresumes=\ntop=%s\n' "$session" "$route" "$(one_line "$route_off")" "$top"
    [ "$runtime" != codex ] || printf 'branch=%s\n' "$branch"
  } >"$run/meta"
  run="$(seal_run "$run")" || refuse "cannot seal the run directory"
  marker_block "$role" "$cmd" >>"$run/prompt.md"
  if [ "$runtime" = codex ]; then # after the rename, so the paths named are the final ones
    {
      printf '\n\n## Inputs (exported by the launcher)\n\n'
      printf 'This run has no network. Read the work item from these read-only files:\n\n'
      for f in "$run"/inputs/*; do printf -- '- %s\n' "$f"; done
    } >>"$run/prompt.md"
  fi
  start_supervisor "$run"
  printf 'run=%s\n' "$run"
  [ -z "$session" ] || printf 'session=%s\n' "$session"
}

run_arg() { # <run>: the run directory or a refusal
  [ -d "$1" ] && [ -f "$1/meta" ] || refuse "no run directory at '$1'"
  (cd "$1" && pwd -P)
}

cmd_wait() {
  [ "$#" = 1 ] || usage
  local run bound n=0
  run="$(run_arg "$1")" || exit 1
  bound="${SDG_RUN_WAIT_SECONDS:-$WAIT_BOUND}"
  case "$bound" in '' | *[!0-9]*) bound="$WAIT_BOUND" ;; esac
  while :; do
    classify "$run"
    [ "$STATE" = running ] || break
    [ "$n" -lt "$((bound * 5))" ] || break
    sleep 0.2
    n=$((n + 1))
  done
  printf '%s\n' "$STATE"
  fields "$run"
  [ -z "$EVIDENCE" ] || printf '%s\n' "$EVIDENCE"
}

cmd_resume() {
  [ "$#" = 2 ] || usage
  local run prompt issue new top common runtime session cmd
  run="$(run_arg "$1")" || exit 1
  [ "$(meta_get "$run" runtime)" != codex ] \
    || refuse "a Codex run is never resumed (A87, D860-3): a saved session's settings are unreviewed and its role clone is used; start a fresh run"
  prompt="$2"
  [ -f "$prompt" ] && [ -r "$prompt" ] || usage
  verify_run "$run" "nothing started"
  [ "$(meta_get "$run" role)" != Reviewer ] || refuse "a Reviewer run is never continued (OR12); start a fresh Reviewer"
  issue="$(branch_issue)" || refuse "the current branch names no work item; a run is never continued across work items (OR13)"
  [ "$issue" = "$(meta_get "$run" issue)" ] \
    || refuse "the run belongs to work item #$(meta_get "$run" issue), the current branch to #$issue; never continued across work items (OR13)"
  classify "$run"
  case "$STATE" in
    running) refuse "the run is still running; wait for it first" ;;
    halt*) refuse "the run ended in '$STATE': a halt to report, not a run to continue" ;;
  esac
  fields "$run" >/dev/null
  [ "$TOKENS_RAW" != n/a ] && [ "$TOOLS_N" != n/a ] \
    || refuse "the run reports tokens=n/a, so OR13's size limit cannot be shown; start a fresh run"
  [ "$TOKENS_RAW" -le "$MAX_TOKENS" ] || refuse "the run is over 100k tokens ($TOKENS_RAW); OR13 says start fresh"
  [ "$TOOLS_N" -le "$MAX_TOOLS" ] || refuse "the run is over 60 tool uses ($TOOLS_N); OR13 says start fresh"
  runtime="$(meta_get "$run" runtime)"
  session="$(meta_get "$run" session)"
  top="$(git_top)" || refuse "not inside a git repository"
  common="$(git_common_dir)" || refuse "no git directory found"
  cmd="$(emit_command "$(meta_get "$run" role)" "$(meta_get "$run" effort)")" || exit 1
  new="$(claim_run "$common" "$issue" "$(meta_get "$run" stage)")" || refuse "cannot create the run directory"
  cp "$prompt" "$new/prompt.md" || { rm -rf "$new"; refuse "cannot copy the prompt file"; }
  (cd "$top" && tree_state) >"$new/tree-before"
  {
    printf 'runtime=%s\nrole=%s\nstage=%s\nmodel=%s\neffort=%s\ntarget=%s\nissue=%s\n' "$runtime" \
      "$(meta_get "$run" role)" "$(meta_get "$run" stage)" "$(meta_get "$run" model)" "$(meta_get "$run" effort)" "$(meta_get "$run" target)" "$issue"
    printf 'session=%s\nroute=%s\nroute_off=\nresumes=%s\ntop=%s\n' "$session" "$(route_of "$top" "")" "$run" "$top"
  } >"$new/meta"
  new="$(seal_run "$new")" || refuse "cannot seal the run directory"
  marker_block "$(meta_get "$run" role)" "$cmd" >>"$new/prompt.md"
  start_supervisor "$new"
  printf 'run=%s\n' "$new"
}

cmd_post() {
  [ "$#" = 1 ] || usage
  local run report stage target tkind tnum text rows chars out url cid back sha_r sha_b
  run="$(run_arg "$1")" || exit 1
  report="$run/report.md"
  verify_run "$run" "nothing posted"
  classify "$run"
  [ "$STATE" = "done" ] || refuse "the run is '$STATE', not done; nothing posted"
  stage="$(meta_get "$run" stage)"
  marker_line_ok "$report" "$stage" || refuse "the first line is not one well-formed model-record marker for stage $stage; nothing posted"
  text="$(cat "$report")"
  rows="$(rec_scan model-record "$text")" || refuse "cannot read the report's model-record lines; nothing posted"
  [ "$(printf '%s\n' "$rows" | grep -c .)" = 1 ] \
    || refuse "the report holds a second model-record line (only one is allowed); nothing posted"
  chars="$(python3 -I -c 'import sys;print(len(open(sys.argv[1],encoding="utf-8").read()))' "$report")" \
    || refuse "the report is not UTF-8 text; nothing posted"
  [ "$chars" -le "$MAX_COMMENT_CHARS" ] \
    || refuse "the report is $chars characters, over GitHub's limit of $MAX_COMMENT_CHARS; it is never cut; nothing posted"
  target="$(meta_get "$run" target)"
  tkind="${target%%:*}"
  tnum="${target#*:}"
  [ "$stage" != Review ] || [ "$tkind" = pr ] || refuse "a Review run posts only to its PR, and this one targets $target; nothing posted"

  # The posted state is a directory: Edit and Write cannot remove one, and the
  # mkdir is atomic, so two concurrent posts cannot both comment.
  mkdir "$run/posted" 2>/dev/null || refuse "the run was already posted; nothing posted twice"
  out="$(gh "$tkind" comment "$tnum" --body-file "$report")" \
    || { rmdir "$run/posted" 2>/dev/null; refuse "gh $tkind comment $tnum failed; nothing posted"; }
  url="$(printf '%s\n' "$out" | grep -Eo 'https://[^[:space:]]*issuecomment-[0-9]+' | tail -n 1)"
  printf '%s\n' "${url:-unknown}" >"$run/posted/url"
  sha_r="$(sha256_of "$report")"
  cid="${url##*issuecomment-}"
  [ -n "$url" ] && [ -n "$cid" ] || refuse "posted, but gh printed no comment URL to read back: $out"
  back="$(mktemp "${TMPDIR:-/tmp}/role-process.XXXXXX")" || refuse "cannot create a temporary file"
  if ! gh api "repos/{owner}/{repo}/issues/comments/$cid" | python3 -I -c '
import json, sys
sys.stdout.write(json.load(sys.stdin)["body"])
' >"$back"; then
    rm -f "$back"
    refuse "posted $url, but the read-back failed; report sha256=$sha_r"
  fi
  if ! python3 -I -c '
import sys
a = open(sys.argv[1], "rb").read().rstrip(b"\n")
b = open(sys.argv[2], "rb").read().rstrip(b"\n")
sys.exit(0 if a == b else 1)
' "$report" "$back"; then
    sha_b="$(sha256_of "$back")"
    rm -f "$back"
    printf 'url=%s\nreport sha256=%s\nposted sha256=%s\n' "$url" "$sha_r" "$sha_b"
    refuse "the posted comment differs from report.md; nothing was edited or deleted"
  fi
  rm -f "$back"
  printf 'url=%s\nsha256=%s\n' "$url" "$sha_r"
}

verb="${1-}"
[ "$#" -gt 0 ] && shift
case "$verb" in
  launch) cmd_launch "$@" ;;
  wait) cmd_wait "$@" ;;
  resume) cmd_resume "$@" ;;
  post) cmd_post "$@" ;;
  _supervise) [ "$#" = 1 ] || usage; cmd_supervise "$1" ;;
  *) usage ;;
esac

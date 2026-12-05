# shellcheck shell=bash
# Shared helpers for S820-S827 (#813, A79): the reader follows `cd`, the guard
# judges the repository the command acts on.
# Needs: test/lib.sh sourced, sandbox_create done (for the guard helpers).

CD813_READER="$TEST_REPO_ROOT/hooks/read-command.py"
CD813_PARSE="$TEST_REPO_ROOT/test/fixtures/reader-cd-813.py"
CD813_GUARD="$TEST_REPO_ROOT/hooks/git-guardrails"

# rd_expect <label> <cwd|-> <command> <segment tokens> <expected state>
# The state ("c:<path>" or "u:<reason>") of the first segment whose tokens,
# joined by one space, equal <segment tokens>. Fails on a structure violation,
# a reader failure, a missing segment or a different state.
rd_expect() {
  local label="$1" cwd="$2" command="$3" segment="$4" expected="$5" out status line got=""
  out="$(python3 -I "$CD813_PARSE" "$CD813_READER" segments "$cwd" "$command" 2>&1)"
  status=$?
  if [ "$status" -ne 0 ]; then
    fail "$label — reader stream unusable (exit $status): $out"
    return 1
  fi
  while IFS= read -r line; do
    if [ "${line#*$'\t'}" = "$segment" ]; then
      got="${line%%$'\t'*}"
      break
    fi
  done <<<"$out"
  if [ -z "$got" ]; then
    fail "$label — no segment '$segment' in the stream: $(printf '%s' "$out" | tr '\n\t' '| ')"
    return 1
  fi
  [ "$got" = "$expected" ] || fail "$label — segment '$segment' has state '$got', expected '$expected'"
}

# rd_expect_u <label> <cwd|-> <command> <segment tokens>
# The segment's directory is unknown, whatever the reason word.
rd_expect_u() {
  local label="$1" cwd="$2" command="$3" segment="$4" out status line got=""
  out="$(python3 -I "$CD813_PARSE" "$CD813_READER" segments "$cwd" "$command" 2>&1)"
  status=$?
  if [ "$status" -ne 0 ]; then
    fail "$label — reader stream unusable (exit $status): $out"
    return 1
  fi
  while IFS= read -r line; do
    if [ "${line#*$'\t'}" = "$segment" ]; then
      got="${line%%$'\t'*}"
      break
    fi
  done <<<"$out"
  case "$got" in
    u:*) ;;
    '') fail "$label — no segment '$segment' in the stream: $(printf '%s' "$out" | tr '\n\t' '| ')" ;;
    *) fail "$label — segment '$segment' has state '$got', expected an unknown (u) state" ;;
  esac
}

# gd_run <session cwd> <command> [PATH prefix]: sets GD_STATUS and GD_ERR.
gd_run() {
  local cwd="$1" command="$2" extra="${3:-}" json
  json="$(printf '%s' "$command" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')"
  GD_ERR="$(printf '{"hook_event_name":"PreToolUse","tool_name":"Bash","cwd":"%s","tool_input":{"command":%s}}' \
    "$cwd" "$json" | PATH="${extra:+$extra:}$PATH" "$CD813_GUARD" 2>&1 >/dev/null)"
  GD_STATUS=$?
}

# gd_block <label> <session cwd> <command> [PATH prefix]
gd_block() {
  gd_run "$2" "$3" "${4:-}"
  [ "$GD_STATUS" -eq 2 ] || fail "$1 — not refused (exit $GD_STATUS): $3"
}

# gd_pass <label> <session cwd> <command> [PATH prefix]
gd_pass() {
  gd_run "$2" "$3" "${4:-}"
  [ "$GD_STATUS" -ne 2 ] || fail "$1 — wrongly refused: $3 :: $(printf '%s' "$GD_ERR" | head -1)"
}

# cd813_repos: two committed repositories in the sandbox, physical paths.
#   CD813_MAIN  on main      ($SANDBOX/main-repo)
#   CD813_WIP   on wip/1-x   ($SANDBOX/wip-repo)
# shellcheck disable=SC2034 # read by the sourcing case files
cd813_repos() {
  local m w
  m="$(fresh_project main-repo)"
  git -C "$m" commit -q --allow-empty -m start
  w="$(fresh_project wip-repo)"
  git -C "$w" commit -q --allow-empty -m start
  git -C "$w" checkout -q -b wip/1-x
  CD813_MAIN="$(cd "$m" && pwd -P)"
  CD813_WIP="$(cd "$w" && pwd -P)"
  CD813_ROOT="$(cd "$SANDBOX" && pwd -P)"
}

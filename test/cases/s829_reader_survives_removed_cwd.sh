#!/usr/bin/env bash
# S829 — with no cwd in the input and a removed working directory, the reader still answers and the guard fails closed (#813 AC2; A79 rule 1)
# Covers: F7
#
# The reader's base is the input cwd, or the process's own directory when the
# input has none. If that directory was removed, os.getcwd() raised, the reader
# exited 1 and the guard let every command through , `git push
# origin main` included. The base must stay empty instead, and a relative cd
# from an empty base is an unknown directory.
# Kill table:
#   crash-on-getcwd   reader exits 1 on a removed directory       -> .1 .2, .4 
#   relative-joined   a relative cd joined to an empty base       -> .2 (c record, not u)
#   open-on-unknown   guard passes when the directory is unknown  -> .3 .4

# Command texts are literal on purpose: the reader and the guard read them, no shell expands them.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/cd-813-helpers.sh disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/cd-813-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT
unset CDPATH
cd813_repos

# gone_run <label> <command...>: run the command from a working directory that no longer exists.
gone_run() {
  local label="$1"
  shift
  GONE_OUT="$(
    mkdir "$SANDBOX/gone" || exit 99
    cd "$SANDBOX/gone" || exit 99
    rmdir "$SANDBOX/gone" || exit 99
    "$@" 2>&1
  )"
  GONE_STATUS=$?
  [ "$GONE_STATUS" -ne 99 ] || fail "$label — could not set up the removed directory"
}

# .1 no cwd key, removed directory: the reader exits 0 and the stream is well formed
gone_run "S829.1" python3 -I "$CD813_PARSE" "$CD813_READER" segments - 'git status'
[ "$GONE_STATUS" -eq 0 ] || fail "S829.1 — reader did not answer (exit $GONE_STATUS): $GONE_OUT"

# .2 a relative cd from the empty base is unknown, reason unrecognized
gone_run "S829.2" python3 -I "$CD813_PARSE" "$CD813_READER" segments - 'cd sub && git commit -m x'
[ "$GONE_STATUS" -eq 0 ] || fail "S829.2 — reader did not answer (exit $GONE_STATUS): $GONE_OUT"
case "$GONE_OUT" in
  *"u:unrecognized"*"git commit -m x"*) ;;
  *) fail "S829.2 — 'git commit' after a relative cd has no u:unrecognized state: $(printf '%s' "$GONE_OUT" | tr '\n\t' '| ')" ;;
esac

# .3/.4 the guard, input without cwd, run from the removed directory, refuses
guard_gone() {
  local label="$1" command="$2" json
  json="$(printf '%s' "$command" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')"
  gone_run "$label" bash -c 'printf "%s" "$1" | "$2"' _ \
    "$(printf '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":%s}}' "$json")" "$CD813_GUARD"
  [ "$GONE_STATUS" -eq 2 ] || fail "$label — not refused (exit $GONE_STATUS): $command :: $(printf '%s' "$GONE_OUT" | head -1)"
}
guard_gone "S829.3 push main"        'git push origin main'
guard_gone "S829.3 push HEAD:main"   'git push origin HEAD:main'
guard_gone "S829.4 relative cd commit" 'cd sub && git commit -m x'

test_done

#!/usr/bin/env bash
# S1369 — a context scan of the merge gate that is killed with SIGKILL leaves no temporary file; #1190, A151.
# Covers: F66
#
# The record of mktemp's paths is the oracle, not a listing of a temporary directory: macOS mktemp without
# a template does not use TMPDIR first. Nothing here depends on timing: the scan is held in `sort` until it
# is killed, and the bound on the wait for that mark can only fail the case.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=test/fixtures/gate-v2-helpers.sh
. "$TEST_REPO_ROOT/test/fixtures/gate-v2-helpers.sh"

real_mktemp="$(command -v mktemp)"
record="$SANDBOX/mktemp-record"
mark="$SANDBOX/sort-reached"
scan=''

# Ends a scan that is still held and removes what a red run left: the real mktemp on macOS does not stay
# below TMPDIR, so removing the sandbox alone would not.
# shellcheck disable=SC2329 # run by the EXIT trap
cleanup() {
  local path
  [ -z "$scan" ] || kill -KILL -- "-$scan" 2>/dev/null
  if [ -f "$record" ]; then
    while IFS= read -r path; do
      [ -z "$path" ] || remove_tree "$path"
    done < "$record"
  fi
  sandbox_destroy
}
trap cleanup EXIT

# The recorder: run the real mktemp, note the path it printed, print that path.
rec_bin="$SANDBOX/recorder-bin"
mkdir -p "$rec_bin"
cat > "$rec_bin/mktemp" <<EOF
#!/usr/bin/env bash
path="\$("$real_mktemp" "\$@")" || exit
printf '%s\n' "\$path" >> "$record"
printf '%s\n' "\$path"
EOF
# The hold: leave a mark, then block until killed.
hold_bin="$SANDBOX/hold-bin"
mkdir -p "$hold_bin"
cat > "$hold_bin/sort" <<EOF
#!/usr/bin/env bash
: > "$mark"
exec sleep 600
EOF
chmod +x "$rec_bin/mktemp" "$hold_bin/sort"

# Names every recorded path that still exists, one failure each, and removes it.
none_left() { # <arm>
  local path
  while IFS= read -r path; do
    [ -e "$path" ] || [ -L "$path" ] || continue
    fail "$1: left behind: $path"
    remove_tree "$path"
  done < "$record"
}

# Recorder proof, first: one run outside scan mode, with a closing reference that answers HTTP 404. It shows
# that the recorder is reached and that this mode still removes its files.
: > "$record"
v2_base
v2_pr '' 'Fixes #999999'
v2_path="$rec_bin:$v2_bin:$PATH" v2_run "$v2_yes"
has 'closing reference #999999 does not exist and was ignored'
[ -s "$record" ] || fail 'recorder proof: the gate reached mktemp, but the record is empty'
none_left 'recorder proof'

# Kill arm, with a fresh record: one scan, started directly, in a process group of its own.
context="$SANDBOX/context"
mkdir -p "$context"
printf 'child' > "$context/kind"
printf 'Work item title\n2026-10-01T00:00:10Z\tbody\n' > "$context/detail"
: > "$context/comments"
: > "$context/reviews"
: > "$context/issues"
: > "$record"

set -m
(
  cd "$v2_plain" || exit 1
  PATH="$hold_bin:$rec_bin:$v2_bin:$PATH" exec bash "$TEST_REPO_ROOT/skills/pre-merge-review/model-record-gate.sh" \
    --epic-evaluate "$context"
) > "$SANDBOX/scan-out" 2> "$SANDBOX/scan-err" < /dev/null &
scan=$!
set +m

tries=0
while [ ! -e "$mark" ] && kill -0 "$scan" 2>/dev/null && [ "$tries" -lt 1200 ]; do
  sleep 0.1
  tries=$((tries + 1))
done
reached=0
[ ! -e "$mark" ] || reached=1
kill -KILL -- "-$scan" 2>/dev/null || kill -KILL "$scan" 2>/dev/null
wait "$scan" 2>/dev/null
status=$?
scan=''

[ "$reached" -eq 1 ] || fail "kill arm: the scan did not reach its hold point (status $status): $(cat "$SANDBOX/scan-out" "$SANDBOX/scan-err")"
[ "$status" -eq 137 ] || fail "kill arm: the scan was not ended by SIGKILL (status $status)"
none_left 'kill arm'

test_done

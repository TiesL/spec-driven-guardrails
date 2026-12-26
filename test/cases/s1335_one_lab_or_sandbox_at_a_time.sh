#!/usr/bin/env bash
# S1335 — A lab or sandbox past its last read is removed before the next one is built.
# Covers: F1, F117
#
# Issue #1160 AC6 (A143 E2, E6, E7). Seam: sandbox_create of test/lib.sh in a probe case run by hand
# (test/fixtures/run1160.sh), and the Lab constructor, cleanup() and main() of
# test/fixtures/merge-risk-run-1035/matrix.py (test/fixtures/run1160_labs.py). No repository, session or
# merge-risk case runs.
#
# Arms: sandbox labs (both without an argument).
#
# Falsifiers: labs or sandboxes kept until the end; a removed lab that still answers its paths, so an arm finds
# files "absent"; alongside ignored; a subshell's sandbox_create removing its parent's sandbox; keep ignored.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../fixtures/run1160.sh
. "$TEST_REPO_ROOT/test/fixtures/run1160.sh"

sandbox_create
trap 'r1160_cleanup; sandbox_destroy' EXIT

arm_sandbox() {
  r1160_setup second
  r1160_case a_twice <<'BODY'
sandbox_create
first="$SANDBOX"
printf '%s\n' "$first" >> "$R1160_REC/a_twice.sandbox"
sandbox_create
printf '%s\n' "$SANDBOX" >> "$R1160_REC/a_twice.sandbox"
if [ -e "$first" ]; then echo present; else echo gone; fi > "$R1160_REC/first"
[ -d "$SANDBOX/home" ] && : > "$R1160_REC/second-there"
BODY
  r1160_by_hand a_twice
  [ -e "$R1160_REC/second-there" ] || fail "S1335 (sandbox) — fixture: the second sandbox_create made no sandbox"
  [ "$(cat "$R1160_REC/first" 2>/dev/null)" = gone ] \
    || fail "S1335 (sandbox) — the first sandbox is still there after a second sandbox_create in the same shell"

  r1160_by_hand a_twice TEST_KEEP_SANDBOX=1
  [ "$(cat "$R1160_REC/first" 2>/dev/null)" = present ] \
    || fail "S1335 (sandbox, keep) — TEST_KEEP_SANDBOX=1 set: a second sandbox_create removed the first"

  # A subshell is not the same shell: its sandbox_create and sandbox_destroy leave the parent's sandbox.
  r1160_setup subshell
  r1160_case b_sub <<'BODY'
sandbox_create
mine="$SANDBOX"
echo x > "$mine/marker"
printf '%s\n' "$mine" >> "$R1160_REC/b_sub.sandbox"
inner="$(sandbox_create; printf '%s' "$SANDBOX")"
printf '%s\n' "$inner" >> "$R1160_REC/b_sub.sandbox"
[ -e "$mine/marker" ] || echo "sandbox_create in a command substitution" >> "$R1160_REC/parent-removed"
( sandbox_create; sandbox_destroy )
[ -e "$mine/marker" ] || echo "sandbox_destroy in a subshell" >> "$R1160_REC/parent-removed"
: > "$R1160_REC/b_sub.checked"
BODY
  r1160_by_hand b_sub
  [ -e "$R1160_REC/b_sub.checked" ] || fail "S1335 (subshell) — fixture: the probe did not reach its check"
  [ ! -s "$R1160_REC/parent-removed" ] \
    || fail "S1335 (subshell) — the parent's sandbox was removed by $(head -1 "$R1160_REC/parent-removed")"
}

arm_labs() {
  local problems status line
  problems="$(python3 -I "$TEST_REPO_ROOT/test/fixtures/run1160_labs.py" one-lab "$SANDBOX/labs")"
  status=$?
  [ "$status" -eq 0 ] || fail "S1335 (labs) — the driver exited $status"
  while IFS= read -r line; do
    [ -z "$line" ] || fail "S1335 (labs) — $line"
  done <<< "$problems"
}

[ "$#" -gt 0 ] || set -- sandbox labs
for arm in "$@"; do
  "arm_$arm"
done

test_done

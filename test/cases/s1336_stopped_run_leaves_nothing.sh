#!/usr/bin/env bash
# S1336 — A stopped suite run leaves nothing, whatever ended it.
# Covers: F1, F117
#
# Issue #1160 AC8 (A143 E1, E3, amendment 2). Seam: the real test/run.sh and test/lib.sh copied into the sandbox
# with probe cases (test/fixtures/run1160.sh), the runner started in its own process group by
# test/fixtures/run1160_drive.py, a signal to that group or to the runner alone.
#
# The arm `pins` checks the two platform properties the design rests on, on /bin/bash and on a bash 5 where one is
# installed: `set -m` gives a background function its own process group in a script without a terminal, and the
# EXIT trap runs on a signal. It does not run the harness, so it holds before the change too.
#
# Arms: pins int term hup kill ignore alone-term alone-hup (all without an argument).
#
# Falsifiers: a watcher left in the run's group (kill, ignore); removal by a trap on EXIT only (kill); a sandbox
# removed only by the case itself (every arm); a runner that waits for the removal when it is signalled (alone-*).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../fixtures/run1160.sh
. "$TEST_REPO_ROOT/test/fixtures/run1160.sh"

sandbox_create
trap 'r1160_cleanup; sandbox_destroy' EXIT

driver="$TEST_REPO_ROOT/test/fixtures/run1160_drive.py"
arms="${*:-pins int term hup kill ignore alone-term alone-hup}"

for arm in $arms; do
  if [ "$arm" = pins ]; then
    problems="$(python3 -I "$driver" pins "$SANDBOX/pins")"
    status=$?
  else
    r1160_setup "$arm"
    problems="$(python3 -I "$driver" stop "$arm" "$R1160_H" "$R1160_BASE" "$R1160_REC" "$R1160_BIN")"
    status=$?
  fi
  [ "$status" -eq 0 ] || fail "S1336 ($arm) — the driver exited $status"
  while IFS= read -r line; do
    [ -z "$line" ] || fail "S1336 ($arm) — $line"
  done <<< "$problems"
done

test_done

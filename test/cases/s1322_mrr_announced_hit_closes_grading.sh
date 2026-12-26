#!/usr/bin/env bash
# S1322 — a grading that met an announced credential hit is closed, also when a copy or a process is left (#1156
# AC3; A136 amendment 7, D16)
# Covers: F74
#
# Seam: the command-line seam of test/fixtures/merge-risk-run-1035/seam.md and
# its ledger (sections 6 and 11), with the offline Adapter, `grade` in a process
# of its own with the faults placed by the harness, then `seal`, `push`, `grade`
# and `report`, driven by test/fixtures/merge-risk-run-1035/stop_1156.py s1322.
# Every login is synthetic. An argument (`hit`, `report` or `control`) runs one
# arm.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/stop_1156.py" s1322 "$@")"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1322 — the fixture exited $status without naming a problem"
test_done

#!/usr/bin/env bash
# S1320 — a SIGTERM before the first grader leaves no grading start (#1156 AC1; A136 amendment 7, D14)
# Covers: F74
#
# Seam: the command-line seam of test/fixtures/merge-risk-run-1035/seam.md and
# its ledger (sections 6 and 11), with the offline Adapter, `grade` in a process
# of its own with one function of the runner held by the harness, driven by
# test/fixtures/merge-risk-run-1035/stop_1156.py s1320. Every login is
# synthetic. An argument (`open`, `stored`, `control` or `repeat`) runs one arm.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/stop_1156.py" s1320 "$@")"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1320 — the fixture exited $status without naming a problem"
test_done

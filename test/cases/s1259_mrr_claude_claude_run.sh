#!/usr/bin/env bash
# S1259 — a claude-claude run reports its lineup, approver and limits and verifies, both after a stop reply
#         and after going on (#1035 AC7, AC9; A107 addendum 6 §6, §10)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10): fetch to verify with a Claude-only store; results.json,
# results.md, check-public.
#
# Pass `quick` to skip the second arm, the whole 87-pair run.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1259 ${1:+"$1"})"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1259 — the matrix exited $status without naming a problem"
test_done

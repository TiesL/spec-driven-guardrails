#!/usr/bin/env bash
# S1259 — a gated run reports its approver, seats and limits and verifies, both after a stop reply and after
#         going on (#1035 AC7, AC9, AC11; A107 addendum 6 §5, §10)
# Covers: F74
#
# The file keeps its earlier name; it now holds the one-Claude, one-Codex run.
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10): fetch to verify; results.json, results.md, the trial
# report, the private run branch, check-public. Both arms always run; the second
# is the whole 87-pair run (A107 addendum 6, amendment 1).
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1259)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1259 — the matrix exited $status without naming a problem"
test_done

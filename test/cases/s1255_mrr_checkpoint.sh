#!/usr/bin/env bash
# S1255 — `run` stops after exactly the first three seed pairs and the first real-PR pair, and goes on only
#         with the report's hash and nothing changed (#1035 AC8, AC11; A107 addendum 6 §5)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10). The four pairs are computed from the manifest's order
# seed; dispatch, checkpoint and checkpoint-continued ledger entries;
# evidence/checkpoint/report.json; `run --continue-sha256`.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1255)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1255 — the matrix exited $status without naming a problem"
test_done

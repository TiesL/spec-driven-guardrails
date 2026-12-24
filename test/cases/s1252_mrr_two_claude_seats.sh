#!/usr/bin/env bash
# S1252 — two Claude seats: each launched on its own model and effort, probed for itself and judged against
#         its own baseline (#1035 AC4, AC6; A107 addendum 6 §1, §3)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10). Observation records (slot, model, effort, envelope,
# session directory); ledger receipts, pair seals, validations and
# availability entries.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1252)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1252 — the matrix exited $status without naming a problem"
test_done

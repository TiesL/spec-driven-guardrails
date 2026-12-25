#!/usr/bin/env bash
# S1311 — a session copy that vanishes stays in the ledger, and an unscanned copy is printed (#1148 AC9, AC13;
# A136 D9)
# Covers: F74
#
# Seam: `sweep_session` of test/behavior/merge-risk-run with a stand-in run and
# sessions built in a scratch directory, its ledger entries and printed lines,
# driven by test/fixtures/merge-risk-run-1035/safety_1148.py s1311. Synthetic
# login values only.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1311)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1311 — the fixture exited $status without naming a problem"
test_done

#!/usr/bin/env bash
# S1206 — one tree-end exception followed by confirmed retry permits normal sweep (#1113)
# Covers: F74
# Seam: deferred_1113.py s1206; seam.md section 9 (AC8 retry counterexample and AC11 behavioral distinction; A118 D2/D4).
# Behavior proof is run outside the restricted role sandbox; see QA report.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/deferred_1113.py" s1206)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1206 — the live harness exited $status without naming a problem"
test_done

#!/usr/bin/env bash
# S1200 — the generated import binds the checked system file with native distinguishing controls (#1113)
# Covers: F74
# Seam: deferred_1113.py s1200; seam.md section 9 (AC3; A118 D3).
# Behavior proof is run outside the restricted role sandbox; see QA report.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/deferred_1113.py" s1200)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1200 — the live harness exited $status without naming a problem"
test_done

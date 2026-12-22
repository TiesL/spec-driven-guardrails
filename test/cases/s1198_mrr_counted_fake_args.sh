#!/usr/bin/env bash
# S1198 — zero arguments and one empty argument have distinct closed fake-tool records (#1113)
# Covers: F74
# Seam: deferred_1113.py s1198; seam.md section 9 (AC1; A118 D1).
# Behavior proof is run outside the restricted role sandbox; see QA report.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/deferred_1113.py" s1198)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1198 — the live harness exited $status without naming a problem"
test_done

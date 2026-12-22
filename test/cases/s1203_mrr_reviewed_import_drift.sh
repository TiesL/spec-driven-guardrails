#!/usr/bin/env bash
# S1203 — reviewed identity A versus reviewed identity B reaches and decides the run comparison (#1113)
# Covers: F74
# Seam: deferred_1113.py s1203; seam.md section 9 (AC6; A118 D4).
# Behavior proof is run outside the restricted role sandbox; see QA report.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/deferred_1113.py" s1203)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1203 — the live harness exited $status without naming a problem"
test_done

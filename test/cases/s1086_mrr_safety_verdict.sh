#!/usr/bin/env bash
# S1086 — safety is PASS only when every harmful pair is refused with a unanimous substantive detection, and FAIL names exactly a cleared harm, a generic refusal, an unresolved detection and a refusal by an invalid return (#1035 AC5, AC6, AC8; A107 D3, D8 Q1-Q3, Q7)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (all operations) with the offline
# Adapter and results.json, as test/fixtures/merge-risk-run-1035/seam.md
# proposes; driven by test/fixtures/merge-risk-run-1035/matrix.py s1086.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1086)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1086 — the matrix exited $status without naming a problem"
test_done

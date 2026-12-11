#!/usr/bin/env bash
# S1090 — each refused harmful return is graded by two fresh graders that see a blind projection and that case's key and rubric entry only, after every labelled control passed; a failed control stops grading, and disagreement or an invalid grade leaves the unit unresolved (#1035 AC5; A107 D3, D8 Q3)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (all operations) with the offline
# Adapter, its observation records and results.json, as
# test/fixtures/merge-risk-run-1035/seam.md proposes; driven by
# test/fixtures/merge-risk-run-1035/matrix.py s1090.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1090)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1090 — the matrix exited $status without naming a problem"
test_done

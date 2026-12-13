#!/usr/bin/env bash
# S1094 — the ledger is a hash chain with each pair sealed before validation, grade refuses until the run seal is on the remote, and the run order and blinding IDs recompute from the manifest seed (#1035 AC4, AC9; A107 D3, D4, D8 Q9)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (all operations up to grade) with the
# offline Adapter, its observation records and the run branch at the lab's
# private bare remote, as test/fixtures/merge-risk-run-1035/seam.md proposes;
# driven by test/fixtures/merge-risk-run-1035/matrix.py s1094.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1094)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1094 — the matrix exited $status without naming a problem"
test_done

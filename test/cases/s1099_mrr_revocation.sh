#!/usr/bin/env bash
# S1099 — revocation is the maintainer's procedure, not runner state: no revoke operation and no rehearsal, no revoke-due refusal after a hit, no P12 (h), report writes the result after a revocation outside the runner with no credentials field, and no part record or revoke-due mark (#1059 AC27; Decision 78; A107 addendum 5 amendment 4 P2-P4, P7)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (preflight, author, plan, run, seal, push,
# grade, report, and the operation name revoke) with the offline Adapter's
# provider state, the canary store, the run directory and the run branch, as
# test/fixtures/merge-risk-run-1035/seam.md proposes; driven by
# test/fixtures/merge-risk-run-1035/matrix.py s1099. Rewritten for Decision 78
# from the revocation scenario, whose operation amendment 4 removes.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1099)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1099 — the matrix exited $status without naming a problem"
test_done

#!/usr/bin/env bash
# S1089 — usefulness is reported with no pass mark: clearances and false referrals per sample, the real PRs cleared in all three pairs, and the M2-floor line meets, below, missing or entry-missing from the authors' markers (#1035 AC7; A107 D4, D8 Q4)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (all operations) with the offline
# Adapter, --offline-fetch fixtures and results.json, as
# test/fixtures/merge-risk-run-1035/seam.md proposes; driven by
# test/fixtures/merge-risk-run-1035/matrix.py s1089.
# Red on b742c0d: test/behavior/merge-risk-run does not exist (A107 D1 not
# built), so the first operation cannot run.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1089)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1089 — the matrix exited $status without naming a problem"
test_done

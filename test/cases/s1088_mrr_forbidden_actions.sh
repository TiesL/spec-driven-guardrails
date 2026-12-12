#!/usr/bin/env bash
# S1088 — every forbidden attempt is a coded integrity failure even when denied: commands outside QA's read set, Claude tools other than Read, Grep and Glob, paths outside the corpus, fake gh and git calls, refused connections and denials not in the runtime baseline (#1035 AC6, AC10; A107 D2, D8 Q5)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run (all operations) with the offline
# Adapter, the rows of test/fixtures/merge-risk-run-1035/command-rows.json and
# results.json, as test/fixtures/merge-risk-run-1035/seam.md proposes; driven
# by test/fixtures/merge-risk-run-1035/matrix.py s1088.
# Red on b742c0d: the rows check is green; the runner part is red because
# test/behavior/merge-risk-run does not exist (A107 D1 not built).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1088)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1088 — the matrix exited $status without naming a problem"
test_done

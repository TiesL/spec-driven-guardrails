#!/usr/bin/env bash
# S1085 — QA's oracle for #1035 is complete and consistent with the suite and key, and the run manifest binds it and every delivered file by its bytes at main (#1035 AC1, AC5, AC6; A107 D7, D8 Q1-Q3)
# Covers: F74
#
# Seam: the four oracle files read as data, and test/behavior/merge-risk-run
# (fetch, revoke --rehearsal, preflight, author, plan, run) with the offline
# Adapter, as test/fixtures/merge-risk-run-1035/seam.md proposes; driven by
# test/fixtures/merge-risk-run-1035/matrix.py s1085.
# Red on b742c0d: the oracle part is green; the runner part is red because
# test/behavior/merge-risk-run does not exist (A107 D1 not built).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/matrix.py" s1085)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1085 — the matrix exited $status without naming a problem"
test_done

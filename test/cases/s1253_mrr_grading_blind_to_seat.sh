#!/usr/bin/env bash
# S1253 — graders of the claude-claude lineup are blind to the seat and run on the grader's profile
#         (#1035 AC5, AC7; A107 addendum 6 §2, §3)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10). Grader observation records and input files; `grade`
# entries of the run branch's ledger.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1253)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1253 — the matrix exited $status without naming a problem"
test_done

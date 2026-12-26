#!/usr/bin/env bash
# S1306 — `grade` refuses a changed delivered file before any grader (#1148 AC3; A136 D3)
# Covers: F74
#
# Seam: the command-line seam of test/fixtures/merge-risk-run-1035/seam.md, with
# the offline Adapter and a bound file of the run clone's work tree changed,
# driven by test/fixtures/merge-risk-run-1035/safety_1148.py s1306.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1306)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1306 — the fixture exited $status without naming a problem"
test_done

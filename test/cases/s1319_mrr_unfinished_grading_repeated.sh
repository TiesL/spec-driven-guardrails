#!/usr/bin/env bash
# S1319 — an unfinished grading is repeated whole, from a recorded start; a finished one never is (#1148; A136 D13)
# Covers: F74
#
# Seam: the command-line seam of test/fixtures/merge-risk-run-1035/seam.md and
# its ledger (sections 6 and 11), with the offline Adapter and a sleeping
# stand-in for its session script, driven by
# test/fixtures/merge-risk-run-1035/safety_1148.py s1319. Every login is
# synthetic.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1319)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1319 — the fixture exited $status without naming a problem"
test_done

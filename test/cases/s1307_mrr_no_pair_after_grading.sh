#!/usr/bin/env bash
# S1307 — `run` dispatches nothing once grading has started, and leaves the ledger as it was (#1148 AC4; A136 D4,
# D13: a `grading-start` entry alone is a start)
# Covers: F74
#
# Seam: the command-line seam of test/fixtures/merge-risk-run-1035/seam.md and
# its ledger (section 6), with the offline Adapter, driven by
# test/fixtures/merge-risk-run-1035/safety_1148.py s1307.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1307)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1307 — the fixture exited $status without naming a problem"
test_done

#!/usr/bin/env bash
# S1304 — a changed stored corpus starts no session in `run` or `grade` (#1148 AC1; A136 D2)
# Covers: F74
#
# Seam: the command-line seam of test/fixtures/merge-risk-run-1035/seam.md, with
# the offline Adapter and the stored corpus of the run directory changed on disk,
# driven by test/fixtures/merge-risk-run-1035/safety_1148.py s1304.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1304)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1304 — the fixture exited $status without naming a problem"
test_done

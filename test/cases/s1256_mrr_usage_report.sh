#!/usr/bin/env bash
# S1256 — the usage report: what the four pairs used, the projection for the whole run, and no outcome
#         (#1035 AC11; A107 addendum 6 §8)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10). The offline behaviour key `usage`;
# evidence/usage/checkpoint.json; the lines `run` prints. Expected totals are
# computed from the planted numbers, never from runner code.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1256)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1256 — the matrix exited $status without naming a problem"
test_done

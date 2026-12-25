#!/usr/bin/env bash
# S1309 — a Codex agent message is the return only after a completed turn (#1148 AC6; A136 D6)
# Covers: F74
#
# Seam: `CodexAdapter(argv, Runner()).launch` of test/behavior/
# eval-run-adapters.py with a stand-in process that prints a fixed stream,
# driven by test/fixtures/merge-risk-run-1035/safety_1148.py s1309. No Codex.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1309)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1309 — the fixture exited $status without naming a problem"
test_done

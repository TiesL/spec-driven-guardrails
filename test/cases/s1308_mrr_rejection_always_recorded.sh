#!/usr/bin/env bash
# S1308 — a valid rejection is recorded whatever the installed model list names (#1148 AC5; A136 D5)
# Covers: F74
#
# Seam: the command-line seam of test/fixtures/merge-risk-run-1035/seam.md
# section 10 (`fetch --approver-fallback-told`, `approve`, `run`), with a
# synthetic Codex model list, driven by
# test/fixtures/merge-risk-run-1035/safety_1148.py s1308.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1308)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1308 — the fixture exited $status without naming a problem"
test_done

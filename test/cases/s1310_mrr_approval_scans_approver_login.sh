#!/usr/bin/env bash
# S1310 — the approval report is scanned for the approver's own login, and `approve` refuses rather than scan without it (#1148 AC7; A136 D7)
# Covers: F74
#
# Seam: the command-line seam of test/fixtures/merge-risk-run-1035/seam.md
# (`approve`), in the lab's scratch HOME and CODEX_HOME with synthetic logins,
# driven by test/fixtures/merge-risk-run-1035/safety_1148.py s1310. No real
# login is read: the lab's environment takes neither HOME nor CODEX_HOME from
# the host.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1310)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1310 — the fixture exited $status without naming a problem"
test_done

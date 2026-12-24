#!/usr/bin/env bash
# S1251 — the credential gates follow the lineup: an unused credential must be absent, a used one present,
#         and no scan skips what the store holds (#1035 AC2, AC10; A107 addendum 6 §4)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10). Shapes of a `codex` entry in the lab store; preflight,
# plan, push and report lines; the run clone and the private remote.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1251)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1251 — the matrix exited $status without naming a problem"
test_done

#!/usr/bin/env bash
# S1250 — the lineup is chosen at fetch; claude-claude binds two Claude seats and needs no other runtime
#         (#1035 AC1, AC4, AC10; A107 addendum 6 §1-§5)
# Covers: F74
#
# Seam: test/behavior/merge-risk-run, command-line only, with the offline
# Adapter in a lab built by test/fixtures/merge-risk-run-1035/lineup_1035.py
# (seam.md section 10). `fetch --lineup claude-claude` with a Claude-only store;
# observation records; the manifest; the run directory's lineup.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1250)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1250 — the matrix exited $status without naming a problem"
test_done

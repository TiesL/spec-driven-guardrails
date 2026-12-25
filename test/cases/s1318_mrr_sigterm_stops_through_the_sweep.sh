#!/usr/bin/env bash
# S1318 — SIGTERM stops `grade`, `author` and `preflight` through the sweep, never as a judgment (#1148; A136 D12)
# Covers: F74
#
# Seam: the command-line seam of test/fixtures/merge-risk-run-1035/seam.md and
# its ledger (sections 6 and 11), with the offline Adapter and a sleeping
# stand-in for its session script, and a live `preflight` with stand-in runtimes
# under the real profile (section 8), driven by
# test/fixtures/merge-risk-run-1035/safety_1148.py s1318. Every login is
# synthetic: the lab's environment takes neither HOME nor CODEX_HOME from the
# host.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/safety_1148.py" s1318)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1318 — the fixture exited $status without naming a problem"
test_done

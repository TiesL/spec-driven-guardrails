#!/usr/bin/env bash
# S1258 — in the live Adapters a runtime's limit or server error text is no return, an unreported reset is
#         900 s, and Claude's cache classes are counted (#1035 AC6, AC11; A107 addendum 6 §7, §8)
# Covers: F74
#
# Seam: the live Adapter Interface of test/behavior/eval-run-adapters.py
# (Launch, Attempt, Runner, ClaudeAdapter, CodexAdapter, disposition) with a
# session made by eval-run-containment.py, loaded in-process by
# test/fixtures/merge-risk-run-1035/lineup_1035.py. The runtime is a stand-in
# Python process that prints given event lines; no sandbox, no proxy, no real
# runtime and no credential. Host-independent.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
problems="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-risk-run-1035/lineup_1035.py" s1258)"
status=$?
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$problems"
[ "$status" -eq 0 ] || [ -n "$problems" ] || fail "S1258 — the matrix exited $status without naming a problem"
test_done

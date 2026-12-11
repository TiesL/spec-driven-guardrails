#!/usr/bin/env bash
# S1064 — the Claude guard refuses an unscoped pkill or killall, wherever a role types it, in both hook input shapes (#986 AC1-AC3, AC6 (m)).
# Covers: F7
# Seam: hooks/git-guardrails with a PreToolUse JSON payload on stdin (Claude's shape, Codex's shape, and --kills-only as the wrapper's hook runs it); exit status, stdout and stderr only.
# SAFETY: no row is run. Each command is text in a payload; the fixture signals no process.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT

problems="$(python3 -I "$TEST_REPO_ROOT/test/fixtures/kill-guard-986.py" refuse 2>&1)" \
  || fail "S1064 — the fixture itself failed: $problems"
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<< "$problems"
test_done

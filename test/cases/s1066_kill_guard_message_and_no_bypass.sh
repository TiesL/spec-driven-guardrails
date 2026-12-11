#!/usr/bin/env bash
# S1066 — the refusal tells the role why and what to do, names no bypass, and nothing lifts it (#986 AC5, D986-2).
# Covers: F7
# Seam: hooks/git-guardrails with a PreToolUse JSON payload on stdin and, for the bypass rows, CLAUDE_WORKFLOW_GUARDRAILS_OFF=1 in the hook's environment or in the command text; stderr is the text the role receives.
# SAFETY: no row is run. Each command is text in a payload.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT

problems="$(python3 -I "$TEST_REPO_ROOT/test/fixtures/kill-guard-986.py" message 2>&1)" \
  || fail "S1066 — the fixture itself failed: $problems"
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<< "$problems"
test_done

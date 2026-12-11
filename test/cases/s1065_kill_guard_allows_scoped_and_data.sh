#!/usr/bin/env bash
# S1065 — the guard still allows restricted kills, non-signalling forms and text that only names the commands, and every other verdict is as before (#986 AC4, AC7).
# Covers: F7
# Seam: hooks/git-guardrails with a PreToolUse JSON payload on stdin; exit status, stdout and stderr only (the allowed rows must print nothing).
# SAFETY: no row is run. A restricted pkill row is text in a payload, never executed.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT

problems="$(python3 -I "$TEST_REPO_ROOT/test/fixtures/kill-guard-986.py" allow 2>&1)" \
  || fail "S1065 — the fixture itself failed: $problems"
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<< "$problems"
test_done

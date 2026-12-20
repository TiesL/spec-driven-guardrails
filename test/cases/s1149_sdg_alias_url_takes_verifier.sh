#!/usr/bin/env bash
# S1149 — In spec-driven-guardrails a PR URL or GH_REPO with an alias host takes the A88 verifier, not gh pr checks (#1091 AC4).
# Covers: F80, F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-alias-1091.py" "$TEST_REPO_ROOT" 1149 || fail "S1149 — In spec-driven-guardrails a PR URL or GH_REPO with an alias host takes the A88 verifier, not gh pr checks (#1091 AC4)."
test_done

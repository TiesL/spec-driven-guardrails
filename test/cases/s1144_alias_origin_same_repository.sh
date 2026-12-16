#!/usr/bin/env bash
# S1144 — An alias host in the origin is still the same repository, and the clone is still spec-driven-guardrails (#1091 AC5).
# Covers: F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-alias-1091.py" "$TEST_REPO_ROOT" 1144 || fail "S1144 — An alias host in the origin is still the same repository, and the clone is still spec-driven-guardrails (#1091 AC5)."
test_done

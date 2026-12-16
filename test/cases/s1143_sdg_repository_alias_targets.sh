#!/usr/bin/env bash
# S1143 — sdg_merge_repository calls a PR URL or GH_REPO that gh resolves to spec-driven-guardrails sdg (#1091 AC2).
# Covers: F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-alias-1091.py" "$TEST_REPO_ROOT" 1143 || fail "S1143 — sdg_merge_repository calls a PR URL or GH_REPO that gh resolves to spec-driven-guardrails sdg (#1091 AC2)."
test_done

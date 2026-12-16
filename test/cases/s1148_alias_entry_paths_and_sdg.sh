#!/usr/bin/env bash
# S1148 — Codex --merge-only, merge-preflight.sh and the spec-driven-guardrails origin judge an alias selector like the canonical host (#1091 AC3).
# Covers: F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-alias-1091.py" "$TEST_REPO_ROOT" 1148 || fail "S1148 — Codex --merge-only, merge-preflight.sh and the spec-driven-guardrails origin judge an alias selector like the canonical host (#1091 AC3)."
test_done

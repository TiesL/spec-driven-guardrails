#!/usr/bin/env bash
# S1154 — A /pull/ target whose scheme is not http(s) is unknown in spec-driven-guardrails, never other or sdg (#1095 AC4).
# Covers: F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-odd-1095.py" "$TEST_REPO_ROOT" 1154 || fail "S1154 — A /pull/ target whose scheme is not http(s) is unknown in spec-driven-guardrails, never other or sdg (#1095 AC4)."
test_done

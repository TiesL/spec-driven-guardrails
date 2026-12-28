#!/usr/bin/env bash
# S1384 — #1187 local macOS evidence run: a failing suite leaves a byte-exact, owner-only copy of its output.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-1187.py" "$TEST_REPO_ROOT" 1384 || fail "S1384 — a failing suite leaves a byte-exact, owner-only copy of its output"
test_done

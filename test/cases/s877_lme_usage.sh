#!/usr/bin/env bash
# S877 — #857 local macOS evidence run: malformed arguments exit 2 without lookup side effects.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 877 || fail "S877 — malformed arguments exit 2 without lookup side effects"
test_done

#!/usr/bin/env bash
# S883 — #857 local macOS evidence run: concurrent and stale-locked runs are serialized.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 883 || fail "S883 — concurrent and stale-locked runs are serialized"
test_done

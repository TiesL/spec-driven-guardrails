#!/usr/bin/env bash
# S878 — #857 local macOS evidence run: identity then unsharded suite in the fixed environment.
# Covers: F80, F43
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 878 || fail "S878 — identity then unsharded suite in the fixed environment"
test_done

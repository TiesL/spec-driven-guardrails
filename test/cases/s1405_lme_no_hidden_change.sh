#!/usr/bin/env bash
# S1405 — #1196 local macOS evidence run: nothing in the tested clone hides a changed tree from the check after the suite.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-1196.py" "$TEST_REPO_ROOT" 1405 || fail "S1405 — nothing in the tested clone hides a changed tree"
test_done

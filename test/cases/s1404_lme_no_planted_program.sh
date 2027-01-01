#!/usr/bin/env bash
# S1404 — #1196 local macOS evidence run: git after the suite runs no program that the tested clone names.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-1196.py" "$TEST_REPO_ROOT" 1404 || fail "S1404 — git after the suite runs no program that the tested clone names"
test_done

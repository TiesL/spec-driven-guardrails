#!/usr/bin/env bash
# S1407 — #1196 local macOS evidence run: an unchanged tree still publishes, from a copy that shares nothing, and --help states the limit.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-1196.py" "$TEST_REPO_ROOT" 1407 || fail "S1407 — an unchanged tree still publishes, and --help states the limit"
test_done

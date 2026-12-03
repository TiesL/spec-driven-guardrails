#!/usr/bin/env bash
# S889 — #857 local macOS evidence run: help and record comment state the evidence limit.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 889 || fail "S889 — help and record comment state the evidence limit"
test_done

#!/usr/bin/env bash
# S882 — #857 local macOS evidence run: timeout and interruption stop the process group without a record.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 882 || fail "S882 — timeout and interruption stop the process group without a record"
test_done

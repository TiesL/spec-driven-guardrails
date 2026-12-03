#!/usr/bin/env bash
# S886 — #857 local macOS evidence run: a runner absent from or different in M is refused.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 886 || fail "S886 — a runner absent from or different in M is refused"
test_done

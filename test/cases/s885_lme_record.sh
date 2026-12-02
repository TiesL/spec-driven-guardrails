#!/usr/bin/env bash
# S885 — #857 local macOS evidence run: the v1 record is canonical, complete and digest-bound.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 885 || fail "S885 — the v1 record is canonical, complete and digest-bound"
test_done

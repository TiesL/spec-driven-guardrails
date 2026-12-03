#!/usr/bin/env bash
# S884 — #857 local macOS evidence run: TEST_JOBS is bounded and recorded; duration is documented.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 884 || fail "S884 — TEST_JOBS is bounded and recorded; duration is documented"
test_done

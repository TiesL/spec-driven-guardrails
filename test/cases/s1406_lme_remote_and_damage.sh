#!/usr/bin/env bash
# S1406 — #1196 local macOS evidence run: a redirected remote hides no moved merge ref, and a damaged clone is refused.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-1196.py" "$TEST_REPO_ROOT" 1406 || fail "S1406 — a redirected remote hides no moved merge ref, and a damaged clone is refused"
test_done

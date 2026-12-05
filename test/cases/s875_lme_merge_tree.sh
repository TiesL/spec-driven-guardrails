#!/usr/bin/env bash
# S875 — #857 local macOS evidence run: the exact live merge tree runs in a newly created clone.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 875 || fail "S875 — the exact live merge tree runs in a newly created clone"
test_done

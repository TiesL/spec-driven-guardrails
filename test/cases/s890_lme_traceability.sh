#!/usr/bin/env bash
# S890 — #857 local macOS evidence run: F80 and F43 are covered and the Interface exists.
# Covers: F80, F43
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 890 || fail "S890 — F80 and F43 are covered and the Interface exists"
test_done

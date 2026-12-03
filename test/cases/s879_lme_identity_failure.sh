#!/usr/bin/env bash
# S879 — #857 local macOS evidence run: a failed identity check stops the run without a record.
# Covers: F80, F43
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 879 || fail "S879 — a failed identity check stops the run without a record"
test_done

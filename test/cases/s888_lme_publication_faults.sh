#!/usr/bin/env bash
# S888 — #857 local macOS evidence run: a lost, altered or foreign chunk or failed record post yields no record.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 888 || fail "S888 — a lost, altered or foreign chunk or failed record post yields no record"
test_done

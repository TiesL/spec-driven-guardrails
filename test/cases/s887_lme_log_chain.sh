#!/usr/bin/env bash
# S887 — #857 local macOS evidence run: the complete log is published as a linked chain before the record.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 887 || fail "S887 — the complete log is published as a linked chain before the record"
test_done

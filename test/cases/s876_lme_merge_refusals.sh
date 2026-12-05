#!/usr/bin/env bash
# S876 — #857 local macOS evidence run: a missing, malformed or moving merge identity yields no record.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 876 || fail "S876 — a missing, malformed or moving merge identity yields no record"
test_done

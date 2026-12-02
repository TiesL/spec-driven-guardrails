#!/usr/bin/env bash
# S881 — #857 local macOS evidence run: a failing or incomplete suite yields no record.
# Covers: F80, F43
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 881 || fail "S881 — a failing or incomplete suite yields no record"
test_done

#!/usr/bin/env bash
# S1385 — #1187 local macOS evidence run: every unpublished end keeps the output; only its own older files are removed.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-1187.py" "$TEST_REPO_ROOT" 1385 || fail "S1385 — every unpublished end keeps the output, and only its own older files are removed"
test_done

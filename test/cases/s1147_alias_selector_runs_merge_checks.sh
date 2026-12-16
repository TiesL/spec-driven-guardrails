#!/usr/bin/env bash
# S1147 — gh pr merge -R with an alias host runs every merge check and binds every gh call to the canonical host (#1091 AC3).
# Covers: F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-alias-1091.py" "$TEST_REPO_ROOT" 1147 || fail "S1147 — gh pr merge -R with an alias host runs every merge check and binds every gh call to the canonical host (#1091 AC3)."
test_done

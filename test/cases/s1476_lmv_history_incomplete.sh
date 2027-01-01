#!/usr/bin/env bash
# S1476 — #1200 local macOS evidence verify: a failed or incomplete history or run list read gives no cover.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 1476 || fail "S1476 — a failed or incomplete history read gives no cover"
test_done

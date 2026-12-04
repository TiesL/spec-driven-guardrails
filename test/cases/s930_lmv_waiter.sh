#!/usr/bin/env bash
# S930 — #858 local macOS evidence verify: the CI waiter ends only after evidence verifies.
# Covers: F80, F33, F43
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 930 || fail "S930 — the CI waiter ends only after evidence verifies"
test_done

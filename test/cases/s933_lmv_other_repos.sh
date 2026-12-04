#!/usr/bin/env bash
# S933 — #858 local macOS evidence verify: every other repository keeps the cd508b5 guard, preflight and waiter bytes.
# Covers: F80, F8, F33
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 933 || fail "S933 — every other repository keeps the cd508b5 guard, preflight and waiter bytes"
test_done

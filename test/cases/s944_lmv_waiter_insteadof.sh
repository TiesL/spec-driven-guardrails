#!/usr/bin/env bash
# S944 — #884 local macOS evidence: the waiter recognises SDG as the guard does under insteadOf.
# Covers: F80, F8, F33
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 944 || fail "S944 — the waiter recognises SDG as the guard does under insteadOf"
test_done

#!/usr/bin/env bash
# S943 — #884 local macOS evidence: the waiter and the guard relay pr.not-runnable and start nothing.
# Covers: F80, F8, F33
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 943 || fail "S943 — the waiter and the guard relay pr.not-runnable and start nothing"
test_done

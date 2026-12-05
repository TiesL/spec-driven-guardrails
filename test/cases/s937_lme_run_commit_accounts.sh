#!/usr/bin/env bash
# S937 — #884 local macOS evidence: run requires every commit authored and committed by the login, by account.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 937 || fail "S937 — run requires every commit authored and committed by the login, by account"
test_done

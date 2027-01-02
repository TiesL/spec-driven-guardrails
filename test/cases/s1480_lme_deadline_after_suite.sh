#!/usr/bin/env bash
# S1480 — #1200 local macOS evidence run: the wall deadline covers the checks and publication after the suite.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 1480 || fail "S1480 — the wall deadline covers the steps after the suite"
test_done

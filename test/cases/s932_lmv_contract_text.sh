#!/usr/bin/env bash
# S932 — #858 local macOS evidence verify: the accepted A83 contract text is placed with the guard.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 932 || fail "S932 — the accepted A83 contract text is placed with the guard"
test_done

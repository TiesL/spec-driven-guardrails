#!/usr/bin/env bash
# S921 — #858 local macOS evidence verify: only capacity-starved macOS jobs are coverable.
# Covers: F80, F43
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 921 || fail "S921 — only capacity-starved macOS jobs are coverable"
test_done

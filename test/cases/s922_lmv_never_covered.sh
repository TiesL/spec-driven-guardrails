#!/usr/bin/env bash
# S922 — #858 local macOS evidence verify: started, failed and unknown macOS jobs are never covered.
# Covers: F80, F43
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 922 || fail "S922 — started, failed and unknown macOS jobs are never covered"
test_done

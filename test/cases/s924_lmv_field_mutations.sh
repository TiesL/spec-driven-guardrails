#!/usr/bin/env bash
# S924 — #858 local macOS evidence verify: every record field mutation blocks, digest stale or recomputed.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 924 || fail "S924 — every record field mutation blocks, digest stale or recomputed"
test_done

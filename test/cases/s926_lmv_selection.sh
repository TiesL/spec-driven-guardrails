#!/usr/bin/env bash
# S926 — #858 local macOS evidence verify: record selection: duplicates, stale and paged records.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 926 || fail "S926 — record selection: duplicates, stale and paged records"
test_done

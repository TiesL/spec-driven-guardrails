#!/usr/bin/env bash
# S1483 — #1200 local macOS evidence run: a mode-000 directory does not keep the work directory.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 1483 || fail "S1483 — an unreadable directory does not keep the work directory"
test_done

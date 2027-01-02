#!/usr/bin/env bash
# S1481 — #1200 local macOS evidence run: once the record is sent, the report says that it may be on the PR.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 1481 || fail "S1481 — a sent record is never reported as an invalid run"
test_done

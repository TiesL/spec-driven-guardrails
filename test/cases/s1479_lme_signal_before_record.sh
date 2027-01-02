#!/usr/bin/env bash
# S1479 — #1200 local macOS evidence run: a signal before the record is sent posts no record.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 1479 || fail "S1479 — a signal before the record is sent posts no record"
test_done

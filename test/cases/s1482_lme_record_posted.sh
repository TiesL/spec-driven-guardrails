#!/usr/bin/env bash
# S1482 — #1200 local macOS evidence run: a signal or the deadline after the record is posted ends in exit 0.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 1482 || fail "S1482 — a posted record ends in exit 0"
test_done

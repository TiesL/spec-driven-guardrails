#!/usr/bin/env bash
# S1474 — #1200 local macOS evidence verify: an earlier attempt's reason counts only for the same execution.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 1474 || fail "S1474 — a reason counts only for the same execution"
test_done

#!/usr/bin/env bash
# S1475 — #1200 local macOS evidence verify: an original that ran, is missing or is not unique gives no cover.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 1475 || fail "S1475 — an original that ran, is missing or is not unique gives no cover"
test_done

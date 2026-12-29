#!/usr/bin/env bash
# S1387 — #1187 a hung-fetch arm's report tells a slow cleanup from a slow start, with no limit changed.
# Covers: F66
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=test/fixtures/hung-arm-1187.sh
. "$TEST_REPO_ROOT/test/fixtures/hung-arm-1187.sh"
hung_arm_1187_run 1387 || fail "S1387 — the report tells a slow cleanup from a slow start"
test_done

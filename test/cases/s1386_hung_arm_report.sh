#!/usr/bin/env bash
# S1386 — #1187 a hung-fetch arm prints every timing field, pass or fail; an unmeasured value reads absent.
# Covers: F66
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=test/fixtures/hung-arm-1187.sh
. "$TEST_REPO_ROOT/test/fixtures/hung-arm-1187.sh"
hung_arm_1187_run 1386 || fail "S1386 — a hung-fetch arm prints every timing field, and an unmeasured value reads absent"
test_done

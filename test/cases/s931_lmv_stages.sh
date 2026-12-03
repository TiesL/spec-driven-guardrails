#!/usr/bin/env bash
# S931 — #858 local macOS evidence verify: all four stages verify their own evidence.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 931 || fail "S931 — all four stages verify their own evidence"
test_done

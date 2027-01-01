#!/usr/bin/env bash
# S1473 — #1200 local macOS evidence verify: a carried-over capacity cancel stays coverable.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 1473 || fail "S1473 — a carried-over capacity cancel stays coverable"
test_done

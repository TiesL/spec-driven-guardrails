#!/usr/bin/env bash
# S925 — #858 local macOS evidence verify: log chain, log content and author faults block.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 925 || fail "S925 — log chain, log content and author faults block"
test_done

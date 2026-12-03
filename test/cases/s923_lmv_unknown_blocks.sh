#!/usr/bin/env bash
# S923 — #858 local macOS evidence verify: failed, garbled or slow lookups and bad merge identities block.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 923 || fail "S923 — failed, garbled or slow lookups and bad merge identities block"
test_done

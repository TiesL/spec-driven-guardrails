#!/usr/bin/env bash
# S1150 — PRD F8, ARCHITECTURE A115 and the Covers lines state the host-alias and URL-form rules (#1091 AC9).
# Covers: F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-alias-1091.py" "$TEST_REPO_ROOT" 1150 || fail "S1150 — PRD F8, ARCHITECTURE A115 and the Covers lines state the host-alias and URL-form rules (#1091 AC9)."
test_done

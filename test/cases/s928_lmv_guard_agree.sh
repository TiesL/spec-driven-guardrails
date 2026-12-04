#!/usr/bin/env bash
# S928 — #858 local macOS evidence verify: hook and merge-preflight.sh act on one verify verdict in SDG.
# Covers: F80, F8
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 928 || fail "S928 — hook and merge-preflight.sh act on one verify verdict in SDG"
test_done

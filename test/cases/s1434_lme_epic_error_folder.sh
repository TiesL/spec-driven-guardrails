#!/usr/bin/env bash
# S1434 — #1219 the local macOS evidence run sets the epic error folder; no workflow does.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-1219.py" "$TEST_REPO_ROOT" 1434 || fail "S1434 — the local evidence run sets the epic error folder; no workflow does"
test_done

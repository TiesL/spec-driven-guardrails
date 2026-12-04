#!/usr/bin/env bash
# S942 — #884 local macOS evidence: verify fails closed and reads the commit list only on the run-hint path.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 942 || fail "S942 — verify fails closed and reads the commit list only on the run-hint path"
test_done

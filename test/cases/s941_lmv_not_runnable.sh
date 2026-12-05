#!/usr/bin/env bash
# S941 — #884 local macOS evidence: verify reports blocked pr.not-runnable instead of the run hint.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 941 || fail "S941 — verify reports blocked pr.not-runnable instead of the run hint"
test_done

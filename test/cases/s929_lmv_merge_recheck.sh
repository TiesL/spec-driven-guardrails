#!/usr/bin/env bash
# S929 — #858 local macOS evidence verify: every merge attempt rechecks jobs, head, base and evidence.
# Covers: F80, F8
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 929 || fail "S929 — every merge attempt rechecks jobs, head, base and evidence"
test_done

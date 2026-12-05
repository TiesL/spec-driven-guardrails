#!/usr/bin/env bash
# S945 — #884 local macOS evidence: help and the public and reserved texts state the precondition in neutral words.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 945 || fail "S945 — help and the public and reserved texts state the precondition in neutral words"
test_done

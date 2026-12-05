#!/usr/bin/env bash
# S936 — #884 local macOS evidence: run refuses a PR from another repository, by another author or with missing origin fields.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 936 || fail "S936 — run refuses a PR from another repository, by another author or with missing origin fields"
test_done

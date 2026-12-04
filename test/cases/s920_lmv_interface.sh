#!/usr/bin/env bash
# S920 — #858 local macOS evidence verify: verify prints one typed verdict in four lines with its exit code.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 920 || fail "S920 — verify prints one typed verdict in four lines with its exit code"
test_done

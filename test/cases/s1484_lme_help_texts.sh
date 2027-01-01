#!/usr/bin/env bash
# S1484 — #1200 local macOS evidence: --help states the deadline coverage and what verify reads.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 1484 || fail "S1484 — --help states what the script does"
test_done

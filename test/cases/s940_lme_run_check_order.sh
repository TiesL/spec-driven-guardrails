#!/usr/bin/env bash
# S940 — #884 local macOS evidence: run checks lock, lookup, origin, state and commits before any clone.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 940 || fail "S940 — run checks lock, lookup, origin, state and commits before any clone"
test_done

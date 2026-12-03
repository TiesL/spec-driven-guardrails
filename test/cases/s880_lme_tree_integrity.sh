#!/usr/bin/env bash
# S880 — #857 local macOS evidence run: a mutated tested tree invalidates the run.
# Covers: F80
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 880 || fail "S880 — a mutated tested tree invalidates the run"
test_done

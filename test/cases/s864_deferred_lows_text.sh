#!/usr/bin/env bash
# S864 — #807 deferred lows, public CLI or contract text.
# Covers: F77
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/backlog-807-text.py" "$TEST_REPO_ROOT" || fail "S864 — deferred lows contract obligations absent"
test_done

#!/usr/bin/env bash
# S1146 — A spelling the guard cannot read stays unknown, never different, with each caller's existing consequence (#1091 AC7).
# Covers: F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-alias-1091.py" "$TEST_REPO_ROOT" 1146 || fail "S1146 — A spelling the guard cannot read stays unknown, never different, with each caller's existing consequence (#1091 AC7)."
test_done

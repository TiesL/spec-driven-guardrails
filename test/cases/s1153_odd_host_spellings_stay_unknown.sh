#!/usr/bin/env bash
# S1153 — The odd-host-spelling family of D119 stays unknown, never different, and each caller keeps its consequence (#1095 AC2).
# Covers: F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-odd-1095.py" "$TEST_REPO_ROOT" 1153 || fail "S1153 — The odd-host-spelling family of D119 stays unknown, never different, and each caller keeps its consequence (#1095 AC2)."
test_done

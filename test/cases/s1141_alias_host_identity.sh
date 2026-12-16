#!/usr/bin/env bash
# S1141 — A selector host that gh resolves to the origin's host (www., *.github.com, GH_HOST, *.ghe.com) is the origin's repository, never different (#1091 AC1).
# Covers: F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-alias-1091.py" "$TEST_REPO_ROOT" 1141 || fail "S1141 — A selector host that gh resolves to the origin's host (www., *.github.com, GH_HOST, *.ghe.com) is the origin's repository, never different (#1091 AC1)."
test_done

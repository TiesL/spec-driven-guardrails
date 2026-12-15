#!/usr/bin/env bash
# S1145 — Look-alike hosts, owners and repositories stay different and allowed without a warning (#1091 AC6).
# Covers: F8
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/merge-alias-1091.py" "$TEST_REPO_ROOT" 1145 || fail "S1145 — Look-alike hosts, owners and repositories stay different and allowed without a warning (#1091 AC6)."
test_done

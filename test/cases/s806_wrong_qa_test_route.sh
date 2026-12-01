#!/usr/bin/env bash
# S806 — a Developer who finds a QA test wrong stops and routes a test finding; it never patches the test (#684)
# Covers: F59, F60
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 -I "$TEST_REPO_ROOT/test/fixtures/qa-engineer-684-pins.py" 806 || fail "S806 — wrong QA test route missing from loaded contracts"
test_done

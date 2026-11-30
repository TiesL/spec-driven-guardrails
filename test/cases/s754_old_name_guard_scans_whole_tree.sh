#!/usr/bin/env bash
# S754 — the retired-role-name guard scans every text file, in walk and git mode, and names the planted file (#685 AC5, AC6; A70)
# Covers: F38
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
out="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/old-role-name-685.py" 754 2>&1)" || fail "S754 — $(printf '%s\n' "$out" | grep '^FAIL' | head -5)"
test_done

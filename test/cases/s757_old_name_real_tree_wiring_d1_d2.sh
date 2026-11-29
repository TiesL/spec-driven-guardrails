#!/usr/bin/env bash
# S757 — the real tree passes, ./check fails without the allow file, the dispatch-economy skill is reworded, no CHANGES row (#685 AC8, AC9; D1, D2; A70)
# Covers: F38
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
out="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/old-role-name-685.py" 757 2>&1)" || fail "S757 — $(printf '%s\n' "$out" | grep '^FAIL' | head -5)"
test_done

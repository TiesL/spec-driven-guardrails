#!/usr/bin/env bash
# S755 — the guard matches wrapped, prefixed and re-cased text and leaves comma, blank-line and other-word text clean (#685 AC7; A70)
# Covers: F38
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
out="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/old-role-name-685.py" 755 2>&1)" || fail "S755 — $(printf '%s\n' "$out" | grep '^FAIL' | head -5)"
test_done

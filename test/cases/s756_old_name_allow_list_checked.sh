#!/usr/bin/env bash
# S756 — the guard checks its allow file: stale, missing, duplicate, bad and unlisted-star rows fail, naming the path (#685 AC8; A70)
# Covers: F38
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
out="$(TMPDIR="$SANDBOX" python3 -I "$TEST_REPO_ROOT/test/fixtures/old-role-name-685.py" 756 2>&1)" || fail "S756 — $(printf '%s\n' "$out" | grep '^FAIL' | head -5)"
test_done

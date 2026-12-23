#!/usr/bin/env bash
# S1210 — ambiguous cancellation cannot skip a known release merge (A113 D21; D157/D158; #1052).
# Covers: F93
# Seam: the shared release-ancestry-1052.py driver, hook JSON (both modes), preflight,
# real Git config/history, and recorded fake-gh reads; no merge is executed.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/release-ancestry-1052.py" "$TEST_REPO_ROOT" 1210 || fail "S1210 — ambiguous cancellation cannot skip a known release merge (#1052)"
test_done

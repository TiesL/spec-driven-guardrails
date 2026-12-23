#!/usr/bin/env bash
# S1188 — OB107-OB112 cite OR49 with the expected decisions and OB11 keeps its heading and Then (#1052 AC11).
# Covers: F93
# Seam: test/fixtures/release-ancestry-1052.py (A113 D13): the hook's stdin JSON, --merge-only and
# merge-preflight.sh, a fake gh on PATH, the verifier stub next to the hook, real git history.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/release-ancestry-1052.py" "$TEST_REPO_ROOT" 1188 || fail "S1188 — OB107-OB112 cite OR49 with the expected decisions and OB11 keeps its heading and Then (#1052 AC11)"
test_done

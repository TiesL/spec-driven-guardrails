#!/usr/bin/env bash
# S1278 — an expected head followed by a line feed is refused at all three entry points; the exact head is not (#1119 AC1-AC4).
# Covers: F93
# Seam: test/fixtures/release-ancestry-1052.py (A113 D13): the hook's stdin JSON, --merge-only and
# merge-preflight.sh, a fake gh on PATH, the verifier stub next to the hook, real git history.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/release-ancestry-1052.py" "$TEST_REPO_ROOT" 1278 || fail "S1278 — an expected head followed by a line feed is refused at all three entry points; the exact head is not (#1119 AC1-AC4)"
test_done

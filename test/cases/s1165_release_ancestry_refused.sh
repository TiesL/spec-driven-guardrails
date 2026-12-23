#!/usr/bin/env bash
# S1165 — a squash or rebase that would drop main ancestry is refused, naming the newest imported commits (#1052 AC1).
# Covers: F93
# Seam: test/fixtures/release-ancestry-1052.py (A113 D13): the hook's stdin JSON, --merge-only and
# merge-preflight.sh, a fake gh on PATH, the verifier stub next to the hook, real git history.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/release-ancestry-1052.py" "$TEST_REPO_ROOT" 1165 || fail "S1165 — a squash or rebase that would drop main ancestry is refused, naming the newest imported commits (#1052 AC1)"
test_done

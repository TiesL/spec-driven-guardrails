#!/usr/bin/env bash
# S1193 — the effective command-local repository outranks the inherited selector (A113 D20; D150; #1052).
# Covers: F93
# Seam: test/fixtures/release-ancestry-1052.py (A113 D13): the hook's stdin JSON, a fake gh on PATH,
# the verifier stub next to the hook, real git history.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/release-ancestry-1052.py" "$TEST_REPO_ROOT" 1193 || fail "S1193 — the effective command-local repository outranks the inherited selector (#1052)"
test_done

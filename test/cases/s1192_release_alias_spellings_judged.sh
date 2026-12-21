#!/usr/bin/env bash
# S1192 — an alias spelling of this repository is judged by the release rule, under the canonical identity (A115 D8, #1091; #1052 AC5, AC8).
# Covers: F93
# Seam: test/fixtures/release-ancestry-1052.py (A113 D13): the hook's stdin JSON, a fake gh on PATH,
# the verifier stub next to the hook, real git history.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/release-ancestry-1052.py" "$TEST_REPO_ROOT" 1192 || fail "S1192 — an alias spelling of this repository is judged by the release rule, under the canonical identity (A115 D8; #1052 AC5, AC8)"
test_done

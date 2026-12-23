#!/usr/bin/env bash
# S1191 — merge-preflight.sh's usage and header name the new arguments; CHANGELOG.md has one #1052 entry (#1052 AC12).
# Covers: F93
# Seam: test/fixtures/release-ancestry-1052.py (A113 D13): the hook's stdin JSON, --merge-only and
# merge-preflight.sh, a fake gh on PATH, the verifier stub next to the hook, real git history.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/release-ancestry-1052.py" "$TEST_REPO_ROOT" 1191 || fail "S1191 — merge-preflight.sh's usage and header name the new arguments; CHANGELOG.md has one #1052 entry (#1052 AC12)"
test_done

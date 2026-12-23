#!/usr/bin/env bash
# S1180 — a PR whose base is established and is not release/* gets exactly the main merge base's output (#1052 AC8 a).
# Covers: F93
# Seam: test/fixtures/release-ancestry-1052.py (A113 D13): the hook's stdin JSON, --merge-only and
# merge-preflight.sh, a fake gh on PATH, the verifier stub next to the hook, real git history.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/release-ancestry-1052.py" "$TEST_REPO_ROOT" 1180 || fail "S1180 — a PR whose base is established and is not release/* gets exactly the main merge base's output (#1052 AC8 a)"
test_done

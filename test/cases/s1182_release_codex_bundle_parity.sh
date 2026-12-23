#!/usr/bin/env bash
# S1182 — the Codex guard bundle and the source guard agree and the bundle carries the rule (#1052 AC8 d).
# Covers: F93
# Seam: test/fixtures/release-ancestry-1052.py (A113 D13): the hook's stdin JSON, --merge-only and
# merge-preflight.sh, a fake gh on PATH, the verifier stub next to the hook, real git history.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/release-ancestry-1052.py" "$TEST_REPO_ROOT" 1182 || fail "S1182 — the Codex guard bundle and the source guard agree and the bundle carries the rule (#1052 AC8 d)"
test_done

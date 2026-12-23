#!/usr/bin/env bash
# S1213 — PR URL suffixes never select another PR (A113 D23; D162; #1052).
# Covers: F93
# Seam: test/fixtures/release-ancestry-1052.py; hook stdin JSON in both modes,
# numbered preflight, recorded fake gh and real git history; never execute a merge.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/release-ancestry-1052.py" "$TEST_REPO_ROOT" 1213 || fail "S1213 — PR URL suffixes never select another PR (#1052)"
test_done

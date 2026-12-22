#!/usr/bin/env bash
# S1212 — PR URL fragments retain numbered ancestry parity (A113 D23; D162; #1052).
# Covers: F93
# Seam: test/fixtures/release-ancestry-1052.py; hook stdin JSON in both modes,
# numbered preflight, recorded fake gh and real git history; never execute a merge.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/release-ancestry-1052.py" "$TEST_REPO_ROOT" 1212 || fail "S1212 — PR URL fragments retain numbered ancestry parity (#1052)"
test_done

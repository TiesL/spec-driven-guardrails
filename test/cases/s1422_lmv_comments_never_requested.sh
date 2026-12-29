#!/usr/bin/env bash
# S1422 — #1199 S923 fails when its deadline always ends a read before the comments read.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
copy="$(sandbox_copy_tracked tree)" && python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-1199.py" "$copy" S1422 \
  || fail "S1422 — S923 fails when its deadline always ends an earlier read"
test_done

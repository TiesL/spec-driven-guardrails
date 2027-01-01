#!/usr/bin/env bash
# S1421 — #1199 S923 ends its comments arm only after the comments request reached the fake.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
copy="$(sandbox_copy_tracked tree)" && python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-1199.py" "$copy" S1421 \
  || fail "S1421 — S923 ends its comments arm only after the comments request reached the fake"
test_done

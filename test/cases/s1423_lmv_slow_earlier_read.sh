#!/usr/bin/env bash
# S1423 — #1199 S942 holds when the reads before the commit list outlast the arm's first deadline.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
copy="$(sandbox_copy_tracked tree)" && python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-1199.py" "$copy" S1423 \
  || fail "S1423 — S942 holds when the reads before the commit list outlast the first deadline"
test_done

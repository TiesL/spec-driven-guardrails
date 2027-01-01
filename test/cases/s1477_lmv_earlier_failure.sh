#!/usr/bin/env bash
# S1477 — #1200 local macOS evidence verify: a shard that failed in an earlier attempt is not covered later.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 1477 || fail "S1477 — a shard that failed in an earlier attempt is not covered later"
test_done

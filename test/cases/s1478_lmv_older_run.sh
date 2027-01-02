#!/usr/bin/env bash
# S1478 — #1200 local macOS evidence verify: a shard that failed or still runs in an older run is not covered.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 1478 || fail "S1478 — a shard that failed or still runs in an older run is not covered"
test_done

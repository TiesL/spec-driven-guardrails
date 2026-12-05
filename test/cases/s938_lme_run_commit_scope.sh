#!/usr/bin/env bash
# S938 — #884 local macOS evidence: run judges exactly the commits B...H of the lookup, a merge of the base included.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 938 || fail "S938 — run judges exactly the commits B...H of the lookup, a merge of the base included"
test_done

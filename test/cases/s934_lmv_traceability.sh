#!/usr/bin/env bash
# S934 — #858 local macOS evidence verify: F80 traceability, the documented verify Interface and the kept pins.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 934 || fail "S934 — F80 traceability, the documented verify Interface and the kept pins"
test_done

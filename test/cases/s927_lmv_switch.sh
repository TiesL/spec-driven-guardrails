#!/usr/bin/env bash
# S927 — #858 local macOS evidence verify: the repository switch file holds a valid form, whichever state, and is read from the default branch.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-858.py" "$TEST_REPO_ROOT" 927 || fail "S927 — the repository switch file holds a valid form, whichever state, and is read from the default branch"
test_done

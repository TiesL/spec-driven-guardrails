#!/usr/bin/env bash
# S939 — #884 local macOS evidence: run fails closed on a bad or unreadable commit list.
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
python3 -I "$TEST_REPO_ROOT/test/fixtures/lme-857.py" "$TEST_REPO_ROOT" 939 || fail "S939 — run fails closed on a bad or unreadable commit list"
test_done

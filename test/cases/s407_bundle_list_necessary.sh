#!/usr/bin/env bash
# S407 — Removing each merge-relevant file changes a refusing verdict.
# Covers: F8, F47
# Issue #594 AC9. Public seams and isolated fixture: test/fixtures/codex-594.py.
# Link-2 arm (#767, A71 addendum 1 D3): the fake gh, state directory and yes
# project come from test/fixtures/link2-helpers.sh, passed to the fixture.
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"
command -v jq >/dev/null 2>&1 || { fail "S407 — jq is needed by the link-2 fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
LINK2_FAKEBIN="$(fake_gh_link2)"
link2_state
LINK2_PROJECT="$(link2_project link2-yes yes)"
export LINK2_FAKEBIN LINK2_PROJECT LINK2_HEAD_SHA
python3 -B "$TEST_REPO_ROOT/test/fixtures/codex-594.py" "$TEST_REPO_ROOT" 407

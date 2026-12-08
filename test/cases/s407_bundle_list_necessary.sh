#!/usr/bin/env bash
# S407 — Removing each merge-relevant file changes a refusing verdict.
# Covers: F8, F47
# Issue #594 AC9. Public seams and isolated fixture: test/fixtures/codex-594.py.
# Review-pair arm (#735, A97 addendum 5): the three score-lookup files, observed in the gate output.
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
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"
# shellcheck source=../fixtures/bundle-pair-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/bundle-pair-helpers.sh"
command -v jq >/dev/null 2>&1 || { fail "S407 — jq is needed by the link-2 fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
LINK2_FAKEBIN="$(fake_gh_link2)"
link2_state
LINK2_PROJECT="$(link2_project link2-yes yes)"
export LINK2_FAKEBIN LINK2_PROJECT LINK2_HEAD_SHA
# Review-pair arm (#735, A97 addendum 5): a gate run on PR 246 with ok Implementation and
# Review records; the arm checks checked versus not checked, never a score.
bundle_pair_world sonnet opus
python3 -B "$TEST_REPO_ROOT/test/fixtures/codex-594.py" "$TEST_REPO_ROOT" 407

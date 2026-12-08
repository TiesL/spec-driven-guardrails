#!/usr/bin/env bash
# S400 — Installed command preserves guard verdicts without the source link.
# Covers: F8, F47
# Issue #594 AC1, AC4; Review-pair parity arm (#735, A97 addendum 5). Public seams and isolated fixture: test/fixtures/codex-594.py.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"
# shellcheck source=../fixtures/bundle-pair-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/bundle-pair-helpers.sh"
command -v jq >/dev/null 2>&1 || { fail "S400 — jq is needed by the Review-pair arm's fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
# A97 addendum 5 (#735): the Review-pair arm, Implementation opus and Review sonnet against
# the visibly fake Fixture Hi / Fixture Lo table the fixture copies into its WF clone.
bundle_pair_world opus sonnet
bundle_pair_fixture_policy
python3 -B "$TEST_REPO_ROOT/test/fixtures/codex-594.py" "$TEST_REPO_ROOT" 400

#!/usr/bin/env bash
# S1005 — the D6 paragraph says what applies to a project with no ./check yet (#903 AC3)
# Covers: F76
#
# Seam: test/fixtures/wf903.py, group noproject. One sentence of the D6 paragraph
# is about a project with no ./check yet and says there is no automated check
# to run and that the other D6 conditions still hold. Controls: the sentence
# deleted; each of its two clauses dropped on its own.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf903-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf903_real noproject S1005
wf903_good S1005
wf903_positive noproject S1005
KEY="A project with no \`./check\` yet"
wf903_replace noproject S1005 "$KEY" "" "missing fact: no-check-yet"
wf903_replace noproject S1005 "$KEY" "A project with no \`./check\` yet has no automated check to run." "missing fact: other-conditions-hold"
wf903_replace noproject S1005 "$KEY" "A project with no \`./check\` yet is held to the other D6 conditions, which still hold." "missing fact: nothing-automated"

test_done

#!/usr/bin/env bash
# S1003 — ./check --no-tests occurs once in the D6 text, in the sentence that defines it and its condition (#903 AC1, AC3, AC8)
# Covers: F76
#
# Seam: test/fixtures/wf903.py, group flag. The flag occurs in exactly one scoped
# sentence, which is in the D6 paragraph and carries its definition ("except its
# test suite") and its condition ("defines that mode", "otherwise"). Controls:
# the flag planted without a definition in each of the five D6 places; the
# defining sentence without its condition; without its definition; the flag
# required of every project; a second, fully defined copy in the paragraph.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf903-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf903_real flag S1003
wf903_good S1003
wf903_positive flag S1003
wf903_plant_all flag S1003 "Run ./check --no-tests." "flag without its definition"
KEY="That is \`./check --no-tests\`"
wf903_replace flag S1003 "$KEY" "That is \`./check --no-tests\` (everything \`./check\` decides except its test suite)." "flag without its condition"
wf903_replace flag S1003 "$KEY" "That is \`./check --no-tests\` where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise." "flag without its definition"
wf903_replace flag S1003 "$KEY" "\`./check --no-tests\` is the static check." "flag without its condition"
wf903_replace flag S1003 "$KEY" "That is \`./check --no-tests\` (everything \`./check\` decides except its test suite), and the project's own \`./check\` defines that mode. Otherwise \`./check\` whole." "flag without its fallback"
# The defining sentence repeated in full is a second copy of the flag.
wf903_plant flag S1003 "2:25" "That is \`./check --no-tests\` (everything \`./check\` decides except its test suite) where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise." "flag in 2 scoped sentences"

test_done

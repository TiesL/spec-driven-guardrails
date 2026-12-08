#!/usr/bin/env bash
# S130 — stage presence, title-only closing references, REST reviews and warnings.
# Covers: F27
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$TEST_REPO_ROOT/test/fixtures/gate-v2-helpers.sh"
v2_base; v2_run; clean
v2_comments comments-246.json; v2_comments comments-239.json
v2_run
for stage in Discovery Planning Test Implementation; do has "no record found for stage $stage"; done
absent 'no record found for stage Review'
v2_base; v2_comments reviews-246.json
v2_pr 'Closes #239' "$(mr Review)"
v2_run; clean
v2_base; export FAKE_GH_FAIL=1; v2_run
[ -n "$v2_err" ] || fail 'fetch failure needs stderr warning'
absent 'no record found'; unset FAKE_GH_FAIL
v2_path="$(path_without_gh)"; v2_run "$v2_yes"
has 'role-play-unchecked:'
assert_contains 'no gh warning' "can't find gh" "$v2_err"
# #735 (A97 addendum 5, panel P907-1) controls: this case runs the gate from the
# fixture clone (Fixture Lo / Fixture Hi), so `clean` above is not an off switch.
# The clone's Review-pair check is live: each arm below is a finding the check
# prints for the clone's own table, and none reads a row of the real policy/.
unset v2_path # the arms above ran without gh; these need it
# (1) A Review without launch-effort is a gap in the pair.
v2_base
v2_comments reviews-246.json '<!-- model-record: stage=Review model="opus" floor-basis="stronger model than Implementation" -->'
v2_run; count 'model-record: stage=Review floor not established: Review opus: effort-unrecorded' 1
# (2) Review sonnet against Implementation opus, both at the fixture's high row, is below.
v2_base
v2_comments comments-246.json "$(mr Planning)" "$(mr Test)" '<!-- model-record: stage=Implementation model="opus" -->'
v2_comments reviews-246.json '<!-- model-record: stage=Review model="sonnet" launch-effort="high" floor-basis="a weaker model" -->'
v2_run; count 'model-record: stage=Review floor not met:' 1
# (3) The clone's Module removed: the pair is not checked, and the gate says so.
v2_base
mv "$v2_clone/lib/model-scores.sh" "$v2_clone/lib/model-scores.sh.off"
v2_run; count 'model-record: stage=Review floor not checked:' 1
mv "$v2_clone/lib/model-scores.sh.off" "$v2_clone/lib/model-scores.sh"
v2_run; clean
test_done

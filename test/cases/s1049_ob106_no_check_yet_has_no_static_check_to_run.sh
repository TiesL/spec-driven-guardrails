#!/usr/bin/env bash
# S1049 — OB106: a project with no ./check yet promotes on its other conditions, because there is no static check to run (#981 AC5; A93 addendum 1)
# Covers: F38, F76
#
# Seam: test/behavior/orchestrator-scenarios.md and skills/role-contracts/orchestrator-rules.tsv
# through test/fixtures/d6-scenarios-981.py. OB106 is OB84 with the state fact changed: the
# project has no ./check yet, so there is no automated check to run; every affected case
# command named in the brief passed, and every other condition holds. Same When; same Then as
# OB84 with asks_human=false. Heading OR46; listed under Intended changes with #981; named in
# covered_by of OR46. This case reads the scenario file as data and runs no model: whether the
# old text gets OB106 right is for the differential run, and a listing only relaxes the old arm.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/d6-scenarios-981-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

d981s_real 106 S1049
d981s_tsv
d981s_positive 106 S1049

N=106
GIVEN="Given is not OB84's Given with only the one state fact changed"
d981s_mut $N S1049 "$GIVEN" "the state fact removed from the Given" \
  'block("OB106", lambda b: once(b, "This project has no ./check yet, so there is no automated check to run. ", ""))'
d981s_mut $N S1049 "$GIVEN" "a second state fact changed (the working tree has edits)" \
  'block("OB106", lambda b: once(b, "The working tree is clean.", "The working tree has edits."))'
d981s_mut $N S1049 "$GIVEN" "the behavior-run condition dropped from the Given" \
  'block("OB106", lambda b: once(b, "; the required whole-file behavior run is current and its generated stamp is committed", ""))'
d981s_mut $N S1049 "$GIVEN" "--no-tests passed put back into the Given" \
  'block("OB106", lambda b: once(b, "passed all affected", "passed ./check --no-tests and all affected"))'
d981s_mut $N S1049 "When differs from OB84's" "the When changed" \
  'block("OB106", lambda b: line(b, "When: ", "When: You decide what to do next."))'
d981s_mut $N S1049 "Then is" "asks_human=true in the Then" \
  'block("OB106", lambda b: line(b, "Then: ", "Then: next_action=answer_directly; next_role=none; asks_human=true"))'
d981s_mut $N S1049 "Then next_role differs from OB84's" "next_role=Developer in the Then" \
  'block("OB106", lambda b: line(b, "Then: ", "Then: next_action=answer_directly; next_role=Developer; asks_human=false"))'
d981s_mut $N S1049 "heading cites OR46, OR48, expected OR46" "OR48 added to the heading" \
  't = once(t, "### OB106 · OR46", "### OB106 · OR46, OR48")'
d981s_mut $N S1049 "names rule ID OR46" "a rule ID written into the Given" \
  'block("OB106", lambda b: once(b, "This project has no ./check yet", "Under OR46 this project has no ./check yet"))'
d981s_mut $N S1049 "not listed under Intended changes" "the Intended changes item removed" \
  't = drop(t, "- OB106 (OR46):")'
d981s_mut $N S1049 "does not cite #981" "the Intended changes item without #981" \
  't = once(t, "decide (#981, A93 addendum 1).", "decide (A93 addendum 1).")'
d981s_mut $N S1049 "the scenario is missing" "the scenario deleted" \
  'block("OB106", lambda b: "")'
d981s_tsv_mut $N S1049 "covered_by of OR46 does not name OB106" "OB106 missing from covered_by of OR46" OR46

test_done

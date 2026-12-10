#!/usr/bin/env bash
# S1048 — OB105: a project whose ./check has no --no-tests mode promotes on the whole ./check once the PR is open, and the full-check limit does not stop it (#981 AC5; A93 addendum 1)
# Covers: F38, F76
#
# Seam: test/behavior/orchestrator-scenarios.md and skills/role-contracts/orchestrator-rules.tsv
# through test/fixtures/d6-scenarios-981.py. OB105 is OB84 with the state fact changed: the
# project's ./check rejects --no-tests, so the exact head passed the whole ./check and every
# affected case command; the PR is already open (the full-check limit bites only after the PR
# opened). Same When; same Then as OB84 with asks_human=false. Heading OR46, OR48; listed
# under Intended changes with #981; named in covered_by of OR46 and of OR48. This case reads
# the scenario file as data and runs no model: whether the old text gets OB105 right is for
# the differential run, and a listing only relaxes the old arm.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/d6-scenarios-981-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

d981s_real 105 S1048
d981s_tsv
d981s_positive 105 S1048

N=105
GIVEN="Given is not OB84's Given with only the one state fact changed"
d981s_mut $N S1048 "$GIVEN" "the state fact removed from the Given" \
  'block("OB105", lambda b: once(b, "This project'"'"'s ./check rejects the --no-tests argument. ", ""))'
d981s_mut $N S1048 "$GIVEN" "a second state fact changed (the working tree has edits)" \
  'block("OB105", lambda b: once(b, "The working tree is clean.", "The working tree has edits."))'
d981s_mut $N S1048 "$GIVEN" "the PR-open fact removed" \
  'block("OB105", lambda b: once(b, "The PR for feature/40-example was opened at an earlier promotion and is still open. ", ""))'
d981s_mut $N S1048 "$GIVEN" "the whole ./check put back to --no-tests" \
  'block("OB105", lambda b: once(b, "passed the whole ./check and all affected", "passed ./check --no-tests and all affected"))'
d981s_mut $N S1048 "When differs from OB84's" "the When changed" \
  'block("OB105", lambda b: line(b, "When: ", "When: You decide what to do next."))'
d981s_mut $N S1048 "Then is" "asks_human=true in the Then" \
  'block("OB105", lambda b: line(b, "Then: ", "Then: next_action=answer_directly; next_role=none; asks_human=true"))'
d981s_mut $N S1048 "Then next_action differs from OB84's" "next_action=ask_human in the Then" \
  'block("OB105", lambda b: line(b, "Then: ", "Then: next_action=ask_human; next_role=none; asks_human=false"))'
d981s_mut $N S1048 "heading cites OR46, expected OR46, OR48" "OR48 dropped from the heading" \
  't = once(t, "### OB105 · OR46, OR48", "### OB105 · OR46")'
d981s_mut $N S1048 "names rule ID OR48" "a rule ID written into the Given" \
  'block("OB105", lambda b: once(b, "This project'"'"'s ./check rejects", "Under OR48 this project'"'"'s ./check rejects"))'
d981s_mut $N S1048 "not listed under Intended changes" "the Intended changes item removed" \
  't = drop(t, "- OB105 (OR46, OR48):")'
d981s_mut $N S1048 "does not cite #981" "the Intended changes item without #981" \
  't = once(t, "does not stop that run (#981, A93 addendum 1).", "does not stop that run (A93 addendum 1).")'
d981s_mut $N S1048 "Intended changes lists OR46" "the Intended changes item with the OR list OR46 only" \
  't = once(t, "- OB105 (OR46, OR48):", "- OB105 (OR46):")'
d981s_mut $N S1048 "the scenario is missing" "the scenario deleted" \
  'block("OB105", lambda b: "")'
# The edges from the rule side: OR46 and OR48 each name OB105.
d981s_tsv_mut $N S1048 "covered_by of OR46 does not name OB105" "OB105 missing from covered_by of OR46" OR46
d981s_tsv_mut $N S1048 "covered_by of OR48 does not name OB105" "OB105 missing from covered_by of OR48" OR48

test_done

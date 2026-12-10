#!/usr/bin/env bash
# S1047 — the OR48(2) limit sentence carries D6's exception for the whole ./check that D6 requires at each promotion, names no flag and keeps the limit (#981 A93 addendum 1, decision 2)
# Covers: F38, F76
#
# Seam: test/fixtures/d6-texts-981.py, group limit. Unit: the sentence of OR48 that starts
# "Full ./check". Facts: the limit stays ("at most once before PR opens", "never per
# commit"); the same sentence excepts the whole ./check that D6 requires ("run it whole at
# each promotion", read from the D6 paragraph, or its facts: an exception marker, D6,
# "whole", "each promotion"); the sentence names no flag. Controls (each names the plant it
# caught): the real tree; the proposed sentence passes; the old sentence put back; the
# exception removed; the exception as a separate sentence; the exception in another rule;
# the flag planted into the sentence; each clause of the limit broken; an exception that
# does not name D6; an exception for something else; a reworded exception with the same
# facts passes.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/d6-texts-981-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

d981_real limit S1047
d981_good S1047
d981_positive limit S1047

P=limit
NOEXC="or48: no exception for the whole ./check that D6 requires at each promotion"
EXC=", except where D6 has a project run it whole at each promotion"
d981_plant S1047 $P "$NOEXC" "the old OR48(2) sentence put back" put or48 "$D981_OLD_OR48"
d981_plant S1047 $P "$NOEXC" "the exception removed from OR48(2)" edit or48 "$EXC" ""
d981_plant2 S1047 $P "$NOEXC" "the exception as a sentence of its own after the limit" \
  edit or48 "$EXC" "" -- after or48 "Except where D6 has a project run it whole at each promotion."
d981_plant2 S1047 $P "$NOEXC" "the exception in another rule of the same file" \
  put or48 "$D981_OLD_OR48" -- append orch "- OR99 Full \`./check\` is allowed except where D6 has a project run it whole at each promotion."
# The flag has no place in OR48(2).
d981_plant S1047 $P "or48: the sentence names the flag" "the flag planted into the OR48(2) sentence" \
  edit or48 "(CI runs it)" "(CI runs it; \`./check --no-tests\` is cheaper)"
# The limit stays whole.
d981_plant S1047 $P "or48: the limit lost a clause (at most once before PR opens)" "'at most once before PR opens' changed to 'at most twice'" \
  edit or48 "at most once before PR opens" "at most twice before PR opens"
d981_plant S1047 $P "or48: the limit lost a clause (never per commit)" "'never per commit' changed to 'per commit'" \
  edit or48 "never per commit" "per commit"
# An exception that is not D6's.
d981_plant S1047 $P "$NOEXC" "the exception without D6" edit or48 "where D6 has a project run it whole" "where a project runs it whole"
d981_plant S1047 $P "$NOEXC" "an exception for something else" edit or48 "$EXC" ", except where the project wants more"
d981_plant S1047 $P "$NOEXC" "an exception without each promotion" edit or48 "run it whole at each promotion" "run it whole once"
# A reworded exception with the same facts passes; so does a D6 that words its exception another way.
d981_variant S1047 $P "'unless' and 'every promotion' in OR48(2)" \
  edit or48 "$EXC" ", unless D6 has a project run it whole at every promotion"
d981_variant S1047 $P "D6 worded 'at every promotion', OR48(2) keeps 'each promotion'" \
  edit d6 "run it whole at each promotion" "run it whole at every promotion"

test_done

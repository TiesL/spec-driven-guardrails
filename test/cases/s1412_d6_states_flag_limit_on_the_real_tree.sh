#!/usr/bin/env bash
# S1412 — D6's groups states, flag and limit hold on the real tree, and a rewrite of a sentence they read turns the group red by its scenario (S1044, S1046, S1047), reworded sentences that keep every fact pass (#1198 AC4-AC7; A166 decision 3)
# Covers: F38, F76
#
# Seam: test/fixtures/d6-texts-981.py check GROUP ROOT, through the helpers of
# test/fixtures/d6-texts-981-cases.sh. Live arms: d981_real runs each group on the tree under test in place,
# read-only, so the bytes of a pull request are what it reads and nothing else (no pair file, no chain, no base
# commit, no git); a failure line names the scenario next to the group, S1044/states, S1046/flag or S1047/limit,
# then the problem line, which names the unit (shared:, or46:, policy:, or48:). Mutants and twins start from a
# copy of the three real files made here at run time (d981_live), never from the proposed sentences of the
# checker, so a rewrite of the live text is what they see. Each mutant is reported by the group that owns the
# rule, by the problem text it prints; a key that no longer occurs once in its sentence stops the case with
# "the plant failed: <label>", by name. Each group has accepting twins: a sentence reworded in words that no
# group reads (and, for flag, without the parentheses) keeps every fact and is not reported.
#   states  the three project states in the policy sentence, the Shared D6 sentence and OR46(e), and the other
#           conditions outside the group of the flag.
#   flag    the flag once in each contract file and in its sentence, with its condition, and once in the policy's
#           flag sentence.
#   limit   OR48(2): the two limit clauses, no flag, and the exception for the whole ./check that D6 requires.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/d6-texts-981-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

# --- Live arms: each group on the real tree, named by scenario and group --------------------------------
d981_real states S1044/states
d981_real flag S1046/flag
d981_real limit S1047/limit

# --- The copy of the real tree: it passes each group (the checks are satisfiable on it) -----------------
d981_live S1412
d981_positive states S1044
d981_positive flag S1046
d981_positive limit S1047

# --- states (S1044) ---------------------------------------------------------------------------------------
G=states
NONE='a project with no ./check yet has none to run is missing'
d981_plant S1044 $G "shared: state (a) $NONE" "state (a) removed from the Shared sentence" \
  edit shared "; a project with no \`./check\` yet has none to run" ""
d981_plant S1044 $G "or46: state (a) $NONE" "state (a) removed from OR46(e)" \
  edit or46 "; a project with no \`./check\` yet has none to run" ""
d981_plant S1044 $G "policy: state (a) $NONE" "state (a) removed from the policy sentence" \
  edit policy "has no automated check to run" "has nothing to say"
d981_plant S1044 $G "policy: state (a) the other D6 conditions still hold is missing" "the other D6 conditions clause removed from the policy sentence" \
  edit policy ", and the other D6 conditions still hold" ""
OTHER="other condition missing outside the flag's group"
d981_plant S1044 $G "shared: $OTHER (every affected case named in the brief)" "one other condition removed from the Shared sentence" \
  edit shared "every affected case named in the brief, " ""
d981_plant S1044 $G "or46: $OTHER (log full SHA, exact commands/results)" "one other condition removed from OR46(e)" \
  edit or46 "; log full SHA, exact commands/results" ""
d981_plant2 S1044 $G "shared: $OTHER (every affected case named in the brief)" "the other conditions moved inside the flag's parentheses (Shared)" \
  edit shared "none to run), every" "none to run; every" -- edit shared "behavior evidence." "behavior evidence)."
d981_plant2 S1044 $G "or46: $OTHER (every affected check in brief exit 0)" "the other conditions moved inside the flag's parentheses (OR46(e))" \
  edit or46 "none to run) and every" "none to run; and every" -- edit or46 "exact commands/results." "exact commands/results)."
d981_twin S1044 $G "static check reworded in each contract text, the policy sentence reworded" \
  edit shared "the project's static check" "the repository's static check" -- edit or46 "static check (" "static check step (" -- edit policy "A project with no" "Any project with no"

# --- flag (S1046) -----------------------------------------------------------------------------------------
G=flag
d981_plant S1046 $G "shared: the file names the flag 2 times" "a second flag added to the Shared file, after the unit" \
  after shared "Also run \`./check --no-tests\` every time."
d981_plant S1046 $G "or46: the file names the flag 2 times" "a second flag added to the OR46 file, after the unit" \
  after or46 "Also run \`./check --no-tests\` every time."
d981_plant S1046 $G "shared: the changed sentence names the flag 2 times" "a second flag added inside the Shared sentence" \
  edit shared "behavior evidence." "behavior evidence, via \`./check --no-tests\`."
d981_plant S1046 $G "or46: the changed sentence names the flag 2 times" "a second flag added inside OR46(e)" \
  edit or46 "exact commands/results." "exact commands/results (\`./check --no-tests\`)."
d981_plant S1046 $G "shared: the flag's sentence carries no condition" "the condition dropped from the Shared sentence" \
  edit shared "where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise" "always"
d981_plant S1046 $G "or46: the flag's sentence carries no condition" "the condition dropped from OR46(e)" \
  edit or46 "where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise" "always"
d981_plant S1046 $G "policy: the D6 flag sentence names the flag more than once" "the policy's flag sentence names the flag twice" \
  edit policy "(everything \`./check\` decides except its test suite)" "(everything \`./check --no-tests\` decides except its test suite)"
d981_twin S1046 $G "the Shared sentence reworded without parentheses" \
  edit shared "static check (\`./check --no-tests\`" "static check, \`./check --no-tests\`" -- edit shared "none to run), every" "none to run, every"
d981_twin S1046 $G "OR46(e) reworded without parentheses" \
  edit or46 "static check (\`./check --no-tests\`" "static check, \`./check --no-tests\`" -- edit or46 "none to run) and every" "none to run, and every"

# --- limit (S1047) ----------------------------------------------------------------------------------------
G=limit
d981_plant S1047 $G "or48: no exception for the whole ./check that D6 requires at each promotion" "the exception removed from OR48(2)" \
  edit or48 ", except where D6 has a project run it whole at each promotion" ""
d981_plant S1047 $G "or48: the sentence names the flag" "the flag planted in OR48(2)" \
  edit or48 "(CI runs it)" "(CI runs \`./check --no-tests\`)"
d981_plant S1047 $G "or48: the limit lost a clause (at most once before PR opens)" "the first limit clause broken" \
  edit or48 "at most once before PR opens" "at most twice before PR opens"
d981_plant S1047 $G "or48: the limit lost a clause (never per commit)" "the second limit clause broken" \
  edit or48 "never per commit" "also per commit"
d981_twin S1047 $G "OR48(2) reworded: unless, every promotion, CI also runs it" \
  edit or48 "except where D6 has a project run it whole at each promotion" "unless D6 has a project run it whole at every promotion" -- edit or48 "(CI runs it)" "(CI also runs it)"

test_done

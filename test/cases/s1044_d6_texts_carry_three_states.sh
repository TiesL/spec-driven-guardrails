#!/usr/bin/env bash
# S1044 — D6, the Shared D6 sentence and OR46(e) agree in all three project states, and each keeps its other conditions (#981 AC1-AC3)
# Covers: F38, F76
#
# Seam: test/fixtures/d6-texts-981.py, group states. Units: the D6 static-check clause of
# policy/WORKFLOW.md (two adjacent sentences), the Shared sentence that starts "D6 requires"
# and the OR46(e) sentence that starts "D6:". Per text and per state: (c) the flag with
# "defines that mode"; (b) "./check whole" with "otherwise"; (a) "no ./check yet" with
# "none to run" (policy: "no automated check to run" and "the other D6 conditions still
# hold"). The two contract texts also keep every other condition they hold today, outside the
# group that holds the flag, so that it holds in every state. Facts are regexes, never one
# wording. Controls (each names the plant it caught): the real tree; the proposed sentences
# pass; a reworded text with the same facts passes; the old sentence put back into each
# contract file; the (b), (a) and (c) clauses, and the flag itself, removed from each of the
# three texts; each other condition removed from each contract text; the other conditions
# moved inside the group of the flag; a contract file without its sentence.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/d6-texts-981-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

d981_real states S1044
d981_good S1044
d981_positive states S1044

P=states
# The old sentences put back (release head 0ff5ba2): all three states are reported.
d981_plant S1044 $P "shared: state (c) the flag has no condition" "the old Shared sentence put back" put shared "$D981_OLD_SHARED"
d981_plant S1044 $P "shared: state (b)" "the old Shared sentence put back" put shared "$D981_OLD_SHARED"
d981_plant S1044 $P "shared: state (a)" "the old Shared sentence put back" put shared "$D981_OLD_SHARED"
d981_plant S1044 $P "or46: state (c) the flag has no condition" "the old OR46(e) clause put back" put or46 "$D981_OLD_OR46"
d981_plant S1044 $P "or46: state (b)" "the old OR46(e) clause put back" put or46 "$D981_OLD_OR46"
d981_plant S1044 $P "or46: state (a)" "the old OR46(e) clause put back" put or46 "$D981_OLD_OR46"

# State (b): the whole-./check clause removed from each of the three texts.
WHOLE=", and \`./check\` whole otherwise"
d981_plant S1044 $P "shared: state (b)" "the whole-./check clause removed from the Shared sentence" edit shared "$WHOLE" ""
d981_plant S1044 $P "or46: state (b)" "the whole-./check clause removed from OR46(e)" edit or46 "$WHOLE" ""
d981_plant S1044 $P "policy: state (b)" "the whole-./check clause removed from the D6 clause" edit policy "$WHOLE" ""

# State (a): the no-./check clause removed from each of the three texts.
NONE="; a project with no \`./check\` yet has none to run"
d981_plant S1044 $P "shared: state (a)" "the no-./check clause removed from the Shared sentence" edit shared "$NONE" ""
d981_plant S1044 $P "or46: state (a)" "the no-./check clause removed from OR46(e)" edit or46 "$NONE" ""
d981_plant S1044 $P "policy: state (a)" "the no-./check sentence removed from the D6 clause" \
  edit policy "A project with no \`./check\` yet has no automated check to run, and the other D6 conditions still hold." ""
d981_plant S1044 $P "policy: state (a) the other D6 conditions still hold is missing" "the other-conditions clause removed from the D6 clause" \
  edit policy ", and the other D6 conditions still hold" ""

# State (c): the condition removed with the flag kept, and the flag removed with the condition kept.
COND="where the project's own \`./check\` defines that mode, and "
d981_plant S1044 $P "shared: state (c) the flag has no condition" "the condition removed from the Shared sentence" edit shared "$COND" ""
d981_plant S1044 $P "or46: state (c) the flag has no condition" "the condition removed from OR46(e)" edit or46 "$COND" ""
d981_plant S1044 $P "policy: state (c) the flag has no condition" "the condition removed from the D6 clause" edit policy "$COND" ""
FLAGCOND="\`./check --no-tests\` $COND"
d981_plant S1044 $P "shared: state (c) the flag is not named" "the flag removed from the Shared sentence" edit shared "$FLAGCOND" ""
d981_plant S1044 $P "or46: state (c) the flag is not named" "the flag removed from OR46(e)" edit or46 "$FLAGCOND" ""

# The other conditions of each contract text, each removed on its own.
d981_plant S1044 $P "other condition missing outside the flag's group (clean exact committed head)" "'a clean exact committed head' removed from the Shared sentence" \
  edit shared "a clean exact committed head, " ""
d981_plant S1044 $P "other condition missing outside the flag's group (every affected case named in the brief)" "'every affected case named in the brief' removed from the Shared sentence" \
  edit shared ", every affected case named in the brief" ""
d981_plant S1044 $P "other condition missing outside the flag's group (current OR48(1) behavior evidence)" "'current OR48(1) behavior evidence' removed from the Shared sentence" \
  edit shared ", and current OR48(1) behavior evidence" ""
d981_plant S1044 $P "other condition missing outside the flag's group (clean exact committed head)" "'clean exact committed head' removed from OR46(e)" \
  edit or46 "clean exact committed head; " ""
d981_plant S1044 $P "other condition missing outside the flag's group (every affected check in brief exit 0)" "'every affected check in brief exit 0' removed from OR46(e)" \
  edit or46 " and every affected check in brief exit 0" ""
d981_plant S1044 $P "other condition missing outside the flag's group (OR48(1) behavior evidence current for that commit)" "OR48(1) behavior evidence removed from OR46(e)" \
  edit or46 "; OR48(1) behavior evidence current for that commit" ""
d981_plant S1044 $P "other condition missing outside the flag's group (log full SHA, exact commands/results)" "the SHA and commands record removed from OR46(e)" \
  edit or46 "; log full SHA, exact commands/results" ""

# The other conditions moved inside the group of the flag: they would hold in state (c) only.
d981_plant S1044 $P "other condition missing outside the flag's group (every affected case named in the brief)" "the Shared conditions moved inside the flag's parentheses" \
  put shared "D6 requires a clean exact committed head, the project's static check (\`./check --no-tests\` where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise; a project with no \`./check\` yet has none to run; every affected case named in the brief; current OR48(1) behavior evidence)."
d981_plant S1044 $P "other condition missing outside the flag's group (every affected check in brief exit 0)" "the OR46(e) conditions moved inside the flag's parentheses" \
  put or46 "D6: clean exact committed head; static check (\`./check --no-tests\` where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise; a project with no \`./check\` yet has none to run; every affected check in brief exit 0; OR48(1) behavior evidence current for that commit; log full SHA, exact commands/results)."

# A sentence that is missing is reported, not passed.
d981_plant S1044 $P 'shared: no sentence starts with "D6 requires"' "the Shared sentence deleted" put shared "Every role follows the pipeline."
d981_plant S1044 $P 'or46: no sentence of OR46 starts with "D6:"' "the OR46(e) D6 clause deleted" put or46 "Promotion needs a clean head."

# Another wording with the same facts passes: the scan pins no one wording.
d981_variant S1044 $P "the Shared sentence with no parentheses and the three states in another order" \
  put shared "D6 requires a clean exact committed head, every affected case named in the brief, current OR48(1) behavior evidence and the project's static check, which is \`./check --no-tests\` where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise; a project with no \`./check\` yet has no check to run."
d981_variant S1044 $P "OR46(e) with the no-./check fact first" \
  put or46 "D6: clean exact committed head; static check (none to run for a project with no \`./check\` yet; otherwise \`./check --no-tests\` where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise) and every affected check in brief exit 0; OR48(1) behavior evidence current for that commit; log full SHA, exact commands/results."

test_done

#!/usr/bin/env bash
# S1045 — the Shared D6 sentence and OR46(e) carry D6's condition phrase byte for byte, and a later D6 edit turns the scan red (#981 AC1-AC3)
# Covers: F38, F76
#
# Seam: test/fixtures/d6-texts-981.py, group phrase. The phrase is read from the D6
# paragraph of policy/WORKFLOW.md (what follows the flag and its gloss: "where the
# project's own ./check defines that mode, and ./check whole otherwise" today); whitespace
# is normalised and backticks are dropped. Each contract unit must hold it exactly, and in
# the group that holds the flag. The one exact comparison of the scan: the texts are meant
# to be compared byte for byte, so a drift in either direction is reported. Controls (each
# names the plant it caught): the real tree; the proposed sentences pass; one word of the
# phrase changed in each contract text; the phrase reordered; the phrase kept outside the
# group of the flag; the phrase in the next sentence only; D6 edited with the contract texts
# unchanged (a word, and a reorder that keeps the facts); a D6 whose flag sentence has no
# readable phrase.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/d6-texts-981-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

d981_real phrase S1045
d981_good S1045
d981_positive phrase S1045

P=phrase
GOT="the condition phrase differs from D6's"
# One word of the phrase changed in each contract text.
d981_plant S1045 $P "shared: $GOT" "'defines' changed to 'offers' in the Shared sentence" edit shared "defines that mode" "offers that mode"
d981_plant S1045 $P "or46: $GOT" "'defines' changed to 'offers' in OR46(e)" edit or46 "defines that mode" "offers that mode"
d981_plant S1045 $P "shared: $GOT" "'own' dropped from the Shared sentence" edit shared "the project's own \`./check\`" "the project's \`./check\`"
d981_plant S1045 $P "or46: $GOT" "'own' dropped from OR46(e)" edit or46 "the project's own \`./check\`" "the project's \`./check\`"
# The phrase reordered, same facts.
d981_plant S1045 $P "shared: $GOT" "the phrase reordered in the Shared sentence" edit shared "and \`./check\` whole otherwise" "and otherwise \`./check\` whole"
d981_plant S1045 $P "or46: $GOT" "the phrase reordered in OR46(e)" edit or46 "and \`./check\` whole otherwise" "and otherwise \`./check\` whole"
# The phrase present, but not in the group that holds the flag.
d981_plant S1045 $P "shared: D6's condition phrase is not in the group of the flag" "the phrase kept outside the flag's parentheses (Shared)" \
  put shared "D6 requires a clean exact committed head, the project's static check (\`./check --no-tests\`; a project with no \`./check\` yet has none to run), where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise, every affected case named in the brief, and current OR48(1) behavior evidence."
# The phrase in the next sentence only: the scan reads the unit, not its neighbours.
d981_plant2 S1045 $P "shared: $GOT" "the phrase in the next sentence, the unit itself old" \
  put shared "$D981_OLD_SHARED" -- after shared "Static check: where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise."
d981_plant2 S1045 $P "or46: $GOT" "the phrase in the next sentence, the unit itself old" \
  put or46 "$D981_OLD_OR46" -- after or46 "Static check: where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise."
# The old sentences put back.
d981_plant S1045 $P "shared: $GOT" "the old Shared sentence put back" put shared "$D981_OLD_SHARED"
d981_plant S1045 $P "or46: $GOT" "the old OR46(e) clause put back" put or46 "$D981_OLD_OR46"

# D6 edited, the contract texts unchanged: both contract texts disagree with it.
d981_plant S1045 $P "shared: $GOT" "D6 edited ('defines' to 'offers'), Shared sentence unchanged" edit policy "defines that mode" "offers that mode"
d981_plant S1045 $P "or46: $GOT" "D6 edited ('defines' to 'offers'), OR46(e) unchanged" edit policy "defines that mode" "offers that mode"
d981_plant S1045 $P "shared: $GOT" "D6 reordered with the same facts, Shared sentence unchanged" edit policy "and \`./check\` whole otherwise" "and otherwise \`./check\` whole"
d981_plant S1045 $P "or46: $GOT" "D6 reordered with the same facts, OR46(e) unchanged" edit policy "and \`./check\` whole otherwise" "and otherwise \`./check\` whole"
# A D6 without a readable phrase is reported, never passed.
d981_plant S1045 $P "policy: the condition phrase cannot be read" "D6's flag sentence cut to 'That is the flag'" \
  edit policy "That is \`./check --no-tests\` (everything \`./check\` decides except its test suite) where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise." "That is \`./check --no-tests\`."
d981_plant S1045 $P "policy: the D6 condition phrase lacks a fact" "D6's phrase without 'defines that mode'" \
  edit policy "where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise" "where the project says so, and \`./check\` whole otherwise"

test_done

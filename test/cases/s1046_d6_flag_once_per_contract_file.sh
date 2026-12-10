#!/usr/bin/env bash
# S1046 — each contract file names ./check --no-tests once, in the changed sentence, with the condition (#981 AC4)
# Covers: F38, F76
#
# Seam: test/fixtures/d6-texts-981.py, group flag. AC4's scan: over skills/role-contracts/SKILL.md
# and skills/role-contracts/ORCHESTRATOR.md (whole files, whitespace normalised, backticks
# dropped) the flag occurs once per file; that one hit is inside the Shared sentence that
# starts "D6 requires" or the OR46(e) sentence that starts "D6:", and that sentence says
# "defines that mode" and "otherwise". The flag sentence of the D6 paragraph names it once.
# Controls (each names the plant it caught): the real tree; the proposed sentences pass; the
# old sentence put back into each contract file; a second unconditional flag appended to each
# file, added to the next sentence, and added inside the unit; a second flag in OR48(2); the
# flag moved out of its unit; the fallback dropped; D6's flag sentence naming the flag twice.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/d6-texts-981-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

d981_real flag S1046
d981_good S1046
d981_positive flag S1046

P=flag
NOCOND="the flag's sentence carries no condition"
# The old unconditional sentences put back.
d981_plant S1046 $P "shared: $NOCOND" "the old Shared sentence put back" put shared "$D981_OLD_SHARED"
d981_plant S1046 $P "or46: $NOCOND" "the old OR46(e) clause put back" put or46 "$D981_OLD_OR46"
# A second, unconditional flag in either file.
d981_plant S1046 $P "shared: the file names the flag 2 times, expected 1" "an unconditional flag appended to SKILL.md as a last paragraph" \
  append shared "Run \`./check --no-tests\` before every commit."
d981_plant S1046 $P "or46: the file names the flag 2 times, expected 1" "an unconditional flag appended to ORCHESTRATOR.md as a last paragraph" \
  append orch "- OR99 Run \`./check --no-tests\` before every commit."
d981_plant S1046 $P "shared: the file names the flag 2 times, expected 1" "an unconditional flag in the next sentence of the Shared line" \
  after shared "Run \`./check --no-tests\` first."
d981_plant S1046 $P "or46: the file names the flag 2 times, expected 1" "an unconditional flag in the next sentence of the OR46 line" \
  after or46 "Run \`./check --no-tests\` first."
d981_plant S1046 $P "shared: the changed sentence names the flag 2 times" "a second flag inside the Shared sentence" \
  edit shared "and current OR48(1) behavior evidence" "current OR48(1) behavior evidence and \`./check --no-tests\` exit 0"
d981_plant S1046 $P "or46: the changed sentence names the flag 2 times" "a second flag inside OR46(e)" \
  edit or46 "log full SHA" "log \`./check --no-tests\` and full SHA"
d981_plant S1046 $P "or46: the file names the flag 2 times, expected 1" "a flag in the OR48(2) sentence of the same file" \
  edit or48 "(CI runs it)" "(CI runs it; \`./check --no-tests\` is cheaper)"
# The one flag outside its unit: the file count holds, the unit does not.
d981_plant2 S1046 $P "shared: the changed sentence names the flag 0 times, expected 1" "the flag moved out of the Shared sentence into the next one" \
  put shared "D6 requires a clean exact committed head, the project's static check, every affected case named in the brief, and current OR48(1) behavior evidence." \
  -- after shared "Static check: \`./check --no-tests\` where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise; a project with no \`./check\` yet has none to run."
# The condition without its fallback.
d981_plant S1046 $P "shared: $NOCOND" "'./check whole otherwise' dropped from the Shared sentence" edit shared ", and \`./check\` whole otherwise" ""
d981_plant S1046 $P "or46: $NOCOND" "'./check whole otherwise' dropped from OR46(e)" edit or46 ", and \`./check\` whole otherwise" ""
# D6's own flag sentence stays single.
d981_plant S1046 $P "policy: the D6 flag sentence names the flag more than once" "D6's flag sentence naming the flag twice" \
  edit policy "where the project's own" "(\`./check --no-tests\`) where the project's own"
# A reworded text with the same facts passes.
d981_variant S1046 $P "the Shared sentence with no parentheses" \
  put shared "D6 requires a clean exact committed head, every affected case named in the brief, current OR48(1) behavior evidence and the project's static check, which is \`./check --no-tests\` where the project's own \`./check\` defines that mode, and \`./check\` whole otherwise; a project with no \`./check\` yet has no check to run."

test_done

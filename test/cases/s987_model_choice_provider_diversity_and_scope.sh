#!/usr/bin/env bash
# S987 — model-choice states which provider reviews, the diversity preferences as preferences and not floors, the scope against the A54 panel and F71, and what floor-basis names; the process-model-choice entry says the same.
# Covers: F88
#
# Issue #699 AC4, AC5, AC6, AC10 (A97 addendum 6, sections 6 and 7; PRD F88 items 4, 5, 6, 10). Seam: the contract text of skills/model-choice/SKILL.md,
# read paragraph by paragraph (`para_has_all`, test/fixtures/review-floor-helpers.sh), and the "Yes means" bullet of CHANGES.md's `process-model-choice`
# entry. Statements, never bytes (section 6 lets the Developer reword). The `quality-review-before-merge` entry is S191's; the Meaning versions are S981's.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"

R="$TEST_REPO_ROOT"
mc="$R/skills/model-choice/SKILL.md"
[ -f "$mc" ] || { fail "S987 — skills/model-choice/SKILL.md does not exist"; test_done; }
need() { # <label> <ere>...: one paragraph of model-choice holds every ERE
  local label="$1"
  shift
  para_has_all "$mc" "$@" || fail "S987 $label — no single paragraph of model-choice states it (patterns: $*)"
}

# --- AC4: the provider follows availability
need "AC4 either provider" 'either provider' 'clear'
need "AC4 the other provider when the author's has none" 'other provider' "author.?s provider" '(no|none|not)'

# --- AC5: diversity preferences, not floors
need "AC5 authors below the Review" '(Developer|QA|author)' 'less capable' 'Review'
need "AC5 the other provider's more capable model" 'one provider' 'more capable' 'other provider'
need "AC5 preferences, not floors" 'preference' '(not|never)[^.]*floors?' 'cheapest'

# --- AC10 (and AC9's placement): ordinary Review only; the A54 panel keeps >=; F71 is #646's
need "AC10 scope: ordinary Review, the panel keeps >=" 'ordinary Review' '(A54|panel)' '>='
need "AC10 scope: F71 left to #646" '(F71|#646|merge-risk)' '#646' '(own floor|left|predates)'

# --- AC4: what floor-basis names
need "AC4 floor-basis names ids, rows, efforts, scores and the provider relation" 'floor-basis' '(both|two) (runtime )?ids' \
  '(row|rows)' 'effort' '(both|two) scores' 'same provider' 'other provider'
need "AC3/AC4 floor-basis names a maintainer decision" 'floor-basis' 'maintainer' 'decision'

# --- CHANGES.md process-model-choice, "Yes means" (section 7)
yes="$(awk '$0 == "## process-model-choice" { e = 1; next } /^## / { e = 0 }
  e && /^- \*\*Yes means:\*\*/ { y = 1; print; next } e && y && /^- \*\*/ { y = 0 } e && y { print }' "$R/CHANGES.md" | tr '\n' ' ')"
[ -n "$yes" ] || fail "S987 — CHANGES.md process-model-choice has no 'Yes means' bullet"
for e in 'estimate' 'per job|each job|per task' '(not|never)[^.]*fixed per role' 'less capable' 'Review' 'preference' '(not|never)[^.]*floor'; do
  grep -qiE -- "$e" <<<"$yes" || fail "S987 CHANGES process-model-choice — 'Yes means' must match '$e' (estimate per job; authors below the Review as a preference, not a floor)"
done

test_done

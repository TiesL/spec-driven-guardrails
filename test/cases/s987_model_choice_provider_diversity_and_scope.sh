#!/usr/bin/env bash
# S987 — model-choice states which provider reviews, the diversity preferences as preferences and not floors, the scope against the A54 panel and F71, and what floor-basis names; the process-model-choice entry says the same.
# Covers: F88
#
# Issue #699 AC4, AC5, AC6, AC10 (A97 addendum 6, sections 6 and 7; PRD F88 items 4, 5, 6, 10). Seam: the contract text of skills/model-choice/SKILL.md,
# read paragraph by paragraph (`para_has_all`, test/fixtures/review-floor-helpers.sh), and the "Yes means" bullet of CHANGES.md's `process-model-choice`
# entry. Statements, never bytes (section 6 lets the Developer reword). The `quality-review-before-merge` entry is S191's; the Meaning versions are S981's.
#
# Amended by #1047 (A96 addendum 1, "Scenarios QA amends"; PRD F88 items 4, 5; human decision 36): for ordinary Review the provider comes before cost.
# Retired arms: "either provider may review when it clears", "the other provider when the author's has none", and "an author on a capable model of one
# provider is reviewed by a more capable model of the other provider". New arms, statements never bytes: (1) a provider other than Implementation's comes
# before a cheaper same-provider choice among those that clear, whatever the author's capability; (2) the same-provider fallback on the four closed
# "not available" cases, with floor-basis saying why; (3) the preference is never a floor and never a referral; (4) no text keeps the old provider rule;
# (5) the floor-basis paragraph asks a same-provider sentence for the reason, and its example carries one; (6) process-model-choice "Yes means" states (1)-(3).
# No arm makes the other provider a condition: each reads the text, never a choice the gate makes.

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

# --- #1047 (1): for Review, a provider other than Implementation's comes before a cheaper same-provider choice among those that clear
need "#1047 (1) other provider before cost" 'Review' '(provider other than|(other|another|different) provider than) Implementation' \
  '(before|first|ahead of|over a cheaper)' 'cheapest' 'clear'
need "#1047 (1) whatever the author's capability" '(provider other than|(other|another|different) provider than) Implementation' \
  '(whatever|regardless of|independent of|no matter)[^.]*(author|capab)'
# --- #1047 (2): the same-provider fallback, on the four closed cases, with floor-basis saying why
need "#1047 (2) same-provider fallback with the reason" "(Implementation.s provider|same.provider)" \
  '(no other provider|other provider is (not|un)available|not available)' 'usage limit' 'not set up' 'reserved' 'floor-basis' '(why|reason)'
# --- #1047 (3): a preference, never a floor and never a referral
need "#1047 (3) preference, not a floor, not a referral" 'provider' 'preference' '(not|never)[^.]*floor' '(not|never|no)[^.]*referr?al'

# --- #1047 (4): no text keeps the old provider rule
mc_flat="$(tr '\n' ' ' <"$mc" | tr -s ' ')"
for old in 'either provider may review' 'already on a capable model' 'cheapest-clearing rule stays? unchanged' \
  "author.?s provider has (no (model|choice)s? that clears?|none that clears?)"; do
  if grep -qiE -- "$old" <<<"$mc_flat"; then
    fail "S987 #1047 (4) — model-choice still states the old provider or cost rule: '$(grep -oiE -- "$old" <<<"$mc_flat" | head -1)'"
  fi
done

# --- AC5: diversity preferences, not floors (#1047: cost decides, for Review within the selected provider, so 'cheapest' or 'cost')
need "AC5 authors below the Review" '(Developer|QA|author)' 'less capable' 'Review'
need "AC5 preferences, not floors" 'preference' '(not|never)[^.]*floors?' '(cheapest|cost)'

# --- AC10 (and AC9's placement): ordinary Review only; the A54 panel keeps >=; F71 is #646's
need "AC10 scope: ordinary Review, the panel keeps >=" 'ordinary Review' '(A54|panel)' '>='
need "AC10 scope: F71 left to #646" '(F71|#646|merge-risk)' '#646' '(own floor|left|predates)'

# --- AC4: what floor-basis names
need "AC4 floor-basis names ids, rows, efforts, scores and the provider relation" 'floor-basis' '(both|two) (runtime )?ids' \
  '(row|rows)' 'effort' '(both|two) scores' 'same provider' 'other provider'
need "AC3/AC4 floor-basis names a maintainer decision" 'floor-basis' 'maintainer' 'decision'
# --- #1047 (5): a same-provider floor-basis also says why no other provider was available; the example carries such a reason
need "#1047 (5) floor-basis gives the same-provider reason" 'floor-basis' '(both|two) scores' 'same.provider' '(why|reason)' \
  '(no other provider|other provider (was|is) (not|un)available|not available)'
need "#1047 (5) the floor-basis example carries a reason" 'floor-basis' '(both|two) scores' \
  'same provider[:,;]? [^"]*(usage limit|not set up|reserved|none of|no other provider)'

# --- CHANGES.md process-model-choice, "Yes means" (section 7)
yes="$(awk '$0 == "## process-model-choice" { e = 1; next } /^## / { e = 0 }
  e && /^- \*\*Yes means:\*\*/ { y = 1; print; next } e && y && /^- \*\*/ { y = 0 } e && y { print }' "$R/CHANGES.md" | tr '\n' ' ')"
[ -n "$yes" ] || fail "S987 — CHANGES.md process-model-choice has no 'Yes means' bullet"
for e in 'estimate' 'per job|each job|per task' '(not|never)[^.]*fixed per role' 'less capable' 'Review' 'preference' '(not|never)[^.]*floor'; do
  grep -qiE -- "$e" <<<"$yes" || fail "S987 CHANGES process-model-choice — 'Yes means' must match '$e' (estimate per job; authors below the Review as a preference, not a floor)"
done
# #1047 (6): the "Yes means" states (1)-(3): the other provider first for Review, the same-provider fallback with floor-basis saying why, never a referral or a floor
for e in 'Review' '(provider other than|(other|another|different) provider than) Implementation' '(before|first|ahead of)' \
  "(Implementation.s provider|same.provider)" '(no other provider|not available)' 'floor-basis' '(why|reason)' \
  'preference' '(not|never|no)[^.]*referr?al'; do
  grep -qiE -- "$e" <<<"$yes" || fail "S987 #1047 (6) CHANGES process-model-choice — 'Yes means' must match '$e' (Review: other provider first; same-provider fallback with floor-basis saying why; a preference, never a referral or a floor)"
done

test_done

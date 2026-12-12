#!/usr/bin/env bash
# S988 — pre-merge-review's "Model choice" states the strict-and-different floor in bold, the referral without a silent fallback, the provider, what floor-basis names, and the finding that stays beside a maintainer decision.
# Covers: F88
#
# Issue #699 AC1, AC3, AC4, AC7 (A97 addendum 6, section 6, `skills/pre-merge-review/SKILL.md` "Model choice"; PRD F88 items 1, 3, 4, 7). Seam: the
# "Model choice" section of skills/pre-merge-review/SKILL.md, read paragraph by paragraph (`para_has_all`) and, for the bold floor, as one folded text.
# Statements, never bytes: S593 re-pins the file's bytes after Review (section 10); the old phrases are S980's.
#
# Amended by #1047 (A96 addendum 1, "Scenarios QA amends"; PRD F88 item 4; human decision 36): the arm "cheapest, of either provider, the other provider's
# when the author's has none" is replaced by S987's (1)-(3) for this section (a provider other than Implementation's before a cheaper same-provider choice;
# the same-provider fallback on the four closed cases with floor-basis saying why; a preference, never a floor or a referral), plus: no paragraph says
# "of either provider", and the floor-basis paragraph names the same-provider reason. Statements, never bytes; no arm makes the provider a condition.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"

pmr="$TEST_REPO_ROOT/skills/pre-merge-review/SKILL.md"
[ -f "$pmr" ] || { fail "S988 — skills/pre-merge-review/SKILL.md does not exist"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
sec="$SANDBOX/model-choice.md"
awk '/^## Model choice/ { f = 1; next } /^## / { f = 0 } f' "$pmr" >"$sec"
[ -s "$sec" ] || { fail "S988 — pre-merge-review has no '## Model choice' section"; test_done; }
need() { # <label> <ere>...
  local label="$1"
  shift
  para_has_all "$sec" "$@" || fail "S988 $label — no single paragraph of pre-merge-review's Model choice states it (patterns: $*)"
}

# --- AC1: the bold floor is strictly higher, on a different table model, and cites #699
bold="$(tr '\n' ' ' <"$sec" | grep -oE '\*\*[^*]+\*\*' | grep -iE 'strictly higher' | head -1)"
[ -n "$bold" ] || fail "S988 AC1 — the bold floor must say 'strictly higher' (Implementation's looked-up table score)"
for e in 'Implementation' 'different (table )?model'; do
  grep -qiE -- "$e" <<<"$bold" || fail "S988 AC1 — the bold floor must match '$e', got: $bold"
done
grep -qF '#699' "$sec" || fail "S988 — the Model choice section does not cite #699"
need "AC1 equal scores and the same model at another effort" 'equal scores?' 'same model' 'effort' '(does not|doesn.t|do not|never|not) (count|clear)'
need "AC1 same-model-exception stays ignored" 'same-model-exception' 'ignored'

# --- #1047: for Review the provider comes before cost (replaces "cheapest, of either provider")
need "#1047 (1) other provider before cost" '(provider other than|(other|another|different) provider than) Implementation' \
  '(before|first|ahead of|over a cheaper)' 'cheapest' 'clear'
need "#1047 (2) same-provider fallback with the reason" "(Implementation.s provider|same.provider)" \
  '(no other provider|other provider is (not|un)available|not available)' 'usage limit' 'not set up' 'reserved' 'floor-basis' '(why|reason)'
need "#1047 (3) preference, not a floor, not a referral" 'provider' 'preference' '(not|never)[^.]*floor' '(not|never|no)[^.]*referr?al'
sec_flat="$(tr '\n' ' ' <"$sec" | tr -s ' ')"
if grep -qiE -- 'of either provider' <<<"$sec_flat"; then
  fail "S988 #1047 — the Model choice section still takes the cheapest 'of either provider'"
fi

# --- AC3: referral with no silent fallback
need "AC3 referral without a silent fallback" 'refer' 'maintainer' '(never|not|no)[^.]*(silent|fall)' 'same model' 'lower model' 'higher effort'

# --- AC4: the floor-basis sentence
need "AC4 floor-basis names ids, rows, efforts, scores, provider and the decision" 'floor-basis' '(both|two) (runtime )?ids' \
  '(row|rows)' 'effort' '(both|two) scores' 'provider' 'maintainer'
need "#1047 floor-basis names the same-provider reason" 'floor-basis' '(both|two) scores' 'same.provider' \
  '(no other provider|other provider (was|is) (not|un)available|not available)'

# --- AC7: the gate and gate 2, and the finding that stays
need "AC7 floor not met" 'floor not met' 'not-evidenced' 'strictly higher' 'same (table )?model'
need "AC3/AC7 the finding stays on a maintainer decision" 'floor not met' "maintainer.?s? decision" '(stays|remains|still)'

test_done

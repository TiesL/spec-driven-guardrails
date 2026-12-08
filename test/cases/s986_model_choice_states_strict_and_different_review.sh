#!/usr/bin/env bash
# S986 — model-choice states the strict-and-different Review floor, its reason, the referral without a silent fallback, the maintainer decision beside the finding, and model and effort as a per-job estimate.
# Covers: F88
#
# Issue #699 AC1, AC3, AC6, AC7 (A97 addendum 6, section 6, `skills/model-choice/SKILL.md`; PRD F88 items 1, 3, 6, 7). Seam: the contract text of
# skills/model-choice/SKILL.md, read paragraph by paragraph (`para_has_all`, test/fixtures/review-floor-helpers.sh: a statement counts only when ONE
# paragraph holds it, so words scattered over unrelated sections cannot satisfy it), plus the Review row of the per-stage table. Statements, never bytes:
# section 6 lets the Developer reword, so every pattern is an idea from the design's bullet list, never a phrase taken from the Architect's sketch.
# Not here: the provider, diversity, scope and floor-basis statements (S987), pre-merge-review (S988), the one-rule search (S989), the old texts (S980).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"

mc="$TEST_REPO_ROOT/skills/model-choice/SKILL.md"
[ -f "$mc" ] || { fail "S986 — skills/model-choice/SKILL.md does not exist"; test_done; }
need() { # <label> <ere>...: one paragraph of model-choice holds every ERE
  local label="$1"
  shift
  para_has_all "$mc" "$@" || fail "S986 $label — no single paragraph of model-choice states it (patterns: $*)"
}

# --- AC6: model and effort are an estimate per job; parallelism and effort differentiation are situational
need "AC6 estimate per job" 'estimate' '(each|per) (job|task)' 'quality' 'token' '(not|never)[^.]*fixed per role'
need "AC6 situational" 'parallelism' 'effort differentiation' 'situational'

# --- the resolved-contradiction note: #699 supersedes the #392 sentence now, not "when #699 lands"
need "note: #699 supersedes" '#699' 'supersede' 'strictly higher' 'different (table )?model'
if grep -qiE 'when #699 lands|until then the Review comparison' "$mc"; then
  fail "S986 note — model-choice still defers the Review comparison to a future #699 ('when #699 lands' / 'until then')"
fi

# --- the Review row of the per-stage table
row="$(grep -E '^\| *Review *\|' "$mc" | head -1)"
[ -n "$row" ] || fail "S986 — model-choice's per-stage table has no Review row"
for e in 'strictly higher' 'Implementation' 'different (table )?model' 'floor-basis'; do
  grep -qiE -- "$e" <<<"$row" || fail "S986 Review row — must match '$e', got: $row"
done
if grep -qiE 'at least|not required' <<<"$row"; then
  fail "S986 Review row — still states the #735 floor ('at least' or 'not required'): $row"
fi

# --- AC1: strictly higher, on a different table model; equal scores; same model at another effort; aliases; cheapest
need "AC1 strictly higher and different" 'Review' 'Implementation' 'strictly higher' 'different (table )?model|different Model name'
need "AC1 equal scores do not clear" 'equal scores?[^.]*(do not|does not|don.t|doesn.t|never|not)[^.]*(clear|count|enough|pass)'
need "AC1 same model at another effort, with the reason" 'same model' 'effort' '(does not|doesn.t|do not|never|not) count' \
  'same (training )?data|blind spots?|overlook'
need "AC1 aliases are one model" 'runtime ids?' 'mapp' '(one|the same|a single) (table )?model'
need "AC1 cheapest among the clearing choices" 'cheapest' 'clear'

# --- AC3: referral, no silent fallback, a maintainer decision recorded beside the finding
need "AC3 referral without a silent fallback" 'refer' 'maintainer' '(never|not|no)[^.]*(silent|fall)' 'same model' 'lower model' 'higher effort'
need "AC3 maintainer decision in floor-basis, finding stays" "maintainer.?s? decision" 'floor-basis' 'finding' '(stays|remains|stands|still)'

# --- AC7: what the gate checks, and what is judged
need "AC7 floor not met" 'floor not met' '(not strictly higher|strictly higher)' 'same (table )?model'
need "AC7 judged list" 'judg' "maintainer.?s? decision" 'diversity' '(A54|panel)'

test_done

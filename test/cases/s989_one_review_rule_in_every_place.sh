#!/usr/bin/env bash
# S989 — every place that states the ordinary Review floor states the one strict-and-different rule, the skills' descriptions no longer state the old floor, and the Reviewer section and dispatch-economy state no floor.
# Covers: F88
#
# Issue #699 AC8 ("these state one rule consistent with AC1-AC6"; A97 addendum 6, sections 1-3, 6, 7; PRD F88 item 8). Seam: one statement unit per place,
# each read whole: model-choice's Review row, pre-merge-review's bold floor, OR28 (its continuation lines folded in), gate 2's row label as
# compliance-evidence.sh prints it, the "Yes means" bullet of CHANGES.md's quality-review-before-merge, and the reason texts of lib/model-scores.sh. Each unit
# must name "strictly higher" and a different (table) model and none may keep "at least" or "not required". The skills' frontmatter `description` is live
# contract text too (it is what a session sees in its skill list), so it may not state the old floor either, and (amendment 1) it says the strict-and-different rule or points to "Model choice". The old phrases in the body text are S980's;
# the exact OR28 line is S983's, the exact label S977's, the Module's behaviour S974's: this case checks only that they say the same thing.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

R="$TEST_REPO_ROOT"
mc="$R/skills/model-choice/SKILL.md"
pmr="$R/skills/pre-merge-review/SKILL.md"
rc="$R/skills/role-contracts/SKILL.md"
orch="$R/skills/role-contracts/ORCHESTRATOR.md"
eco="$R/skills/dispatch-economy/SKILL.md"
ce="$R/compliance-evidence.sh"
mod="$R/lib/model-scores.sh"
for f in "$mc" "$pmr" "$rc" "$orch" "$eco" "$ce" "$mod" "$R/CHANGES.md"; do
  [ -f "$f" ] || { fail "S989 — ${f#"$R"/} does not exist"; test_done; }
done

# one_rule <place> <text>: the unit states strictly higher on a different (table) model, and nothing of the old floor
one_rule() {
  local place="$1" txt
  txt="$(tr -s '[:space:]' ' ' <<<"$2")" # a phrase wrapped over a line break counts
  [ -n "${txt// /}" ] || { fail "S989 — $place: the unit was not found"; return; }
  grep -qiE 'strictly higher' <<<"$txt" || fail "S989 — $place does not say 'strictly higher': $(printf '%s' "$txt" | cut -c1-220)"
  grep -qiE 'different (table )?model' <<<"$txt" || fail "S989 — $place does not require a different (table) model: $(printf '%s' "$txt" | cut -c1-220)"
  if grep -qiE 'at least|not required' <<<"$txt"; then
    fail "S989 — $place still carries the #735 floor ('at least' or 'not required'): $(printf '%s' "$txt" | cut -c1-220)"
  fi
}

one_rule "model-choice's Review row" "$(grep -E '^\| *Review *\|' "$mc" | head -1)"
one_rule "pre-merge-review's bold floor" \
  "$(awk '/^## Model choice/ { f = 1; next } /^## / { f = 0 } f' "$pmr" | tr '\n' ' ' | grep -oE '\*\*[^*]+\*\*' | grep -iE 'Implementation' | head -1)"
one_rule "OR28" "$(awk '/^- OR28 / { f = 1; print; next } f && /^  / { print; next } f { exit }' "$orch" | tr '\n' ' ')"
one_rule "gate 2's row label" "$(grep -oE 'row "Review [^"]*Implementation[^"]*"' "$ce" | head -1)"
one_rule "CHANGES.md quality-review-before-merge, Yes means" \
  "$(awk '$0 == "## quality-review-before-merge" { e = 1; next } /^## / { e = 0 }
    e && /^- \*\*Yes means:\*\*/ { y = 1; print; next } e && y && /^- \*\*/ { y = 0 } e && y { print }' "$R/CHANGES.md" | tr '\n' ' ')"

# the Module's printed reasons are the two causes and the pass text (F88 item 2; section 1 owns the exact texts)
for t in ': same model' ': score not higher' ': score higher, different model'; do
  grep -qF -- "$t" "$mod" || fail "S989 — lib/model-scores.sh prints no '$t' (the Module's reasons, A97 addendum 6 section 1)"
done

# the frontmatter descriptions: live contract text, no old floor
desc() { awk 'NR == 1 && /^---$/ { f = 1; next } f && /^---$/ { exit } f' "$1" | tr -s '[:space:]' ' '; }
for f in "$pmr" "$mc"; do
  d="$(desc "$f")"
  [ -n "$d" ] || { fail "S989 — ${f#"$R"/} has no frontmatter"; continue; }
  if grep -qiE 'at least as (skilled|capable)|as skilled as' <<<"$d"; then
    fail "S989 — the description of ${f#"$R"/} still states the old floor (at least as skilled or capable as the author): $(printf '%s' "$d" | cut -c1-220)"
  fi
done

# pre-merge-review's description states the amended rule or points to it (A97 addendum 6, amendment 1: strictly higher on a different (table) model, or a
# pointer to the "Model choice" section). The statement is pinned, never the bytes.
pd="$(desc "$pmr")"
if ! grep -qiE 'model choice' <<<"$pd"; then
  one_rule "the description of skills/pre-merge-review/SKILL.md (no pointer to Model choice)" "$pd"
fi

# the Reviewer section of role-contracts and dispatch-economy state no Review floor (F88 item 8: no change expected there)
rev="$(awk '/^## Reviewer/ { f = 1; next } /^## / { f = 0 } f' "$rc")"
[ -n "$rev" ] || fail "S989 — role-contracts has no '## Reviewer' section"
for unit in "role-contracts' Reviewer section|$rev" "dispatch-economy|$(cat "$eco")"; do
  if grep -qiE 'at least as (skilled|capable)|strictly higher|more capable than|floor score' <<<"${unit#*|}"; then
    fail "S989 — ${unit%%|*} states a Review floor; the one rule lives in model-choice and pre-merge-review"
  fi
done

test_done

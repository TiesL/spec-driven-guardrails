#!/usr/bin/env bash
# S1030 — the v0.12.0 CHANGELOG section's #735 floor clause and Codex pending-changes.sh instruction are true (#943, AC1-AC2).
# Covers: F15
#
# Pinned to the frozen v0.12.0 section (D4: release notes are not changed after
# the release). This is NOT a version-neutral convention case like S284/S286:
# it reads the text of one section and never needs an edit.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

r="$TEST_REPO_ROOT"
cl="$r/CHANGELOG.md"
orch="$r/skills/role-contracts/ORCHESTRATOR.md"

[ -f "$cl" ] || fail "S1030 — CHANGELOG.md is missing"
[ -f "$orch" ] || fail "S1030 — $orch is missing"

# Whitespace-folded text; sentences and clauses, one per line.
norm() { tr '\n' ' ' | tr -s ' '; }
trim() { sed -e 's/^ *//' -e 's/ *$//' | grep -v '^$'; }
sentences() { norm | awk '{ gsub(/\. /, ".\n"); print }' | trim; }
clauses() { norm | awk '{ gsub(/\. /, ".\n"); gsub(/; /, ";\n"); print }' | trim; }

section="$(changelog_section "$cl" '## v0.12.0' | norm)"
[ -n "$section" ] || fail "S1030 — CHANGELOG has no non-empty '## v0.12.0' section"
# The #735 bullet inside that section, up to the next bullet or blank line.
e735="$(changelog_section "$cl" '## v0.12.0' \
  | awk '/^- #735:/{f=1;print;next} f&&(/^- #[0-9]+:/||/^$/){exit} f' | norm)"
[ -n "$e735" ] || fail "S1030 — the v0.12.0 section has no '- #735:' entry"

# AC1 (ii): a floor sentence naming a source must exist (deletion guard), and
# the entry must not say floors are "not qualitatively" stated: model-choice
# still has "Floor, stated qualitatively" and judges the floor, then states a score.
floor_src="$(sentences <<<"$e735" | grep 'floor' | grep -E 'OR[0-9]+|model-choice' || true)"
[ -n "$floor_src" ] \
  || fail "S1030 — no sentence in the #735 entry states a floor and names a source (OR<n> or model-choice); floor sentence deleted?"
if grep -qiE '(not|instead of|rather than) qualitatively|no longer qualitative' <<<"$e735"; then
  fail "S1030 — the #735 entry says floors are 'not qualitatively' stated; model-choice SKILL.md still has 'Floor, stated qualitatively'"
fi

# AC1 (i): every OR<n> a floor sentence names must itself state a floor score in
# ORCHESTRATOR.md (only OR28 does); pre-merge-review states only the Review
# stage's floor as a score, so no clause may credit it with each stage's floor
# unless it scopes that to Review.
if [ -n "$floor_src" ]; then
  for n in $(printf '%s\n' "$floor_src" | grep -oE 'OR[0-9]+' | sort -u); do
    grep -qF 'floor score' <<<"$(grep -E "^- $n " "$orch")" \
      || fail "S1030 — $n is named in a #735 floor sentence but states no floor score in ORCHESTRATOR.md"
  done
fi
each_stage='(each|every|all) stages?.?s? floors?|floors? (of|for|at) (each|every|all) stages?'
review_only='Review stage|Review-stage|Review.s floor|Review only|only'
credit="$(clauses <<<"$e735" | grep 'pre-merge-review' | grep -E "$each_stage" | grep -vE "$review_only" || true)"
[ -z "$credit" ] \
  || fail "S1030 — the #735 entry credits pre-merge-review with each stage's floor: ${credit:0:120}"

# AC2: the Codex sentence names the adopter's project as the argument, still
# says Codex sessions do not run pending-changes.sh at start, and still points
# at "the two questions" (deletion guards for the last two).
grep -qF 'pending-changes.sh <project>' <<<"$section" \
  || fail "S1030 — the v0.12.0 section has no 'pending-changes.sh <project>'"
codex="$(sentences <<<"$section" | grep 'Codex' | grep 'pending-changes\.sh' | grep -i 'not run' | grep 'start' || true)"
[ -n "$codex" ] \
  || fail "S1030 — no Codex sentence in the v0.12.0 section says Codex sessions do not run pending-changes.sh at start"
grep -qF 'two questions' <<<"$section" \
  || fail "S1030 — the v0.12.0 section no longer points at 'the two questions'"

test_done

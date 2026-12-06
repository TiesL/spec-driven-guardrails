#!/usr/bin/env bash
# S981 — model-choice, pre-merge-review, the shared role-contracts paragraph, CHANGES and the README state the table rule once and consistently, require the per-stage record, and leave F71 and the merge-risk panel untouched.
# Covers: F87
#
# Issue #735 AC2 (A95 Rule, "Never fix a model, tier or score in a floor", Recording; A97 checked versus judged; PR split table). Seam: the contract text, read paragraph
# by paragraph (a rule counts only when ONE paragraph holds it, so scattered words cannot satisfy it). The per-role record is tested as contract text (Architect finding F2):
# whether a dispatch wrote it is a judged item, not a gated one. No exact sentence is pinned, only that the required ideas stand together. D5's file name sits in
# ONE function, `d5_text_arms`; the table's path is required to be ONE path, `policy/MODEL-SCORES.md` (D7, decided). The inert F71 text and skills/merge-risk-panel/ are compared with the base
# commit, so a change there is red whatever else is true.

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
pmr="$R/skills/pre-merge-review/SKILL.md"
rc="$R/skills/role-contracts/SKILL.md"
orch="$R/skills/role-contracts/ORCHESTRATOR.md"
base=da9682fb4805b184cd6bac9a0e3bfd5ea1d255df
for f in "$mc" "$pmr" "$rc" "$orch"; do [ -f "$f" ] || { fail "S981 — ${f#"$R"/} does not exist"; test_done; }; done

# --- model-choice: the principle, three parts, once -----------------------------------
grep -qiE '^#+ .*never fix a model, tier or score' "$mc" \
  || fail "S981 AC2 — model-choice has no section 'Never fix a model, tier or score in a floor' (the old 'Never name a model or tier' is resolved once, A95)"
para_has_all "$mc" 'floor score' 'table' 'cost' 'task' \
  || fail "S981 AC2 — no single model-choice paragraph states the three parts: a task-specific floor stated as a floor score, the table entry as evidence, and cost among eligible choices"
para_has_all "$mc" 'no (skill|rule|template|prompt)|never (fix|name|state)' 'floor' 'score' 'model' \
  || fail "S981 AC2 — model-choice does not say that no skill, rule or prompt fixes a model, tier or score as a floor"
para_has_all "$mc" 'exact' '(model|entry|row)' 'effort' 'table' 'score' \
  || fail "S981 AC2 — model-choice does not say the evidence is the table's exact model and effort entry, never read from a name or a neighbouring row"
para_has_all "$mc" 'Review' 'Implementation' 'score' 'table' 'refer' \
  || fail "S981 AC2 — model-choice does not state Review's comparison with Implementation through the table, with a missing entry referred"
# the recording section: floor, floor score, selected entry, its score, the cost reason
for f in "$mc" "$rc"; do
  para_has_all "$f" 'record' 'floor score' '(entry|row)' 'score' 'cost' \
    || fail "S981 AC2 — ${f#"$R"/} has no paragraph that requires the record of the floor, the floor score, the selected table entry and its score, and the cost reason"
done
# what is checked and what is judged
para_has_all "$mc" 'gate' 'judg' '(floor score|cost)' 'Review' \
  || fail "S981 AC2/A97 — model-choice does not say that the Review pair is checked by the gate and the floor score and cost of the other stages are judged"
# launch-effort: the carrier, set by the launcher only
for f in "$mc" "$pmr" "$rc"; do
  grep -qF 'launch-effort' "$f" || fail "S981 AC2 — ${f#"$R"/} does not name launch-effort"
done
para_has_all "$mc" 'launch-effort' 'launch' '(set|sets|supplied|supplies)' '(self-reported|unverified|not verified)' \
  || fail "S981 AC2 — model-choice does not say launch-effort is set by the launch and, like model, self-reported"
# the table is named by ONE path, the undated live table (D7), and the dated snapshot is not named as a source
for f in "$mc" "$pmr"; do
  paths="$(grep -oE 'policy/MODEL-SCORES[A-Za-z0-9_.-]*\.md' "$f" | sort -u)"
  [ "$(printf '%s\n' "$paths" | grep -c .)" -eq 1 ] || fail "S981 AC2 — ${f#"$R"/} must name exactly one score-table path, got: $(printf '%s' "$paths" | tr '\n' ' ')"
  [ "$paths" = policy/MODEL-SCORES.md ] || fail "S981 AC2/D7 — ${f#"$R"/} must name policy/MODEL-SCORES.md (the dated file policy/MODEL-SCORES-2026-11-11.md is a frozen snapshot, not the source), got: $(printf '%s' "$paths" | tr '\n' ' ')"
  [ -f "$R/policy/MODEL-SCORES.md" ] || fail "S981 AC2 — ${f#"$R"/} names policy/MODEL-SCORES.md, which is not a file"
done

# --- pre-merge-review "Model choice" ----------------------------------------------------
para_has_all "$pmr" 'Review' 'Implementation' 'table' 'score' \
  || fail "S981 AC2 — pre-merge-review's Model choice does not state the table-based comparison with Implementation"
para_has_all "$pmr" 'gate' 'compliance-evidence|collector' 'table|score' \
  || fail "S981 AC2/A97 — pre-merge-review does not say what the gate and the collector check through the table"

# --- the shared model-record paragraph of role-contracts ---------------------------------
para_has_all "$rc" 'first line' 'model-record-emit' 'launch-effort' \
  || fail "S981 AC2 — the shared model-record paragraph of role-contracts does not mention launch-effort next to the emit command"

# --- D5-dependent: the mapping's file name, named where a role finds the rule -------------
d5_text_arms() {
  grep -qF 'policy/model-ids.tsv' "$mc" || fail "S981 D5 — model-choice does not name the id mapping policy/model-ids.tsv"
}
d5_text_arms

# --- CHANGES.md: each meaning version moves up one, once (A97) ----------------------------
ver() { # <file text on stdin> <entry id>
  awk -v id="$1" '$0 == "## " id { e = 1; next } /^## / { e = 0 } e && /^- \*\*Meaning version:\*\*/ { match($0, /[0-9]+/); print substr($0, RSTART, RLENGTH); exit }'
}
if git -C "$R" cat-file -e "$base:CHANGES.md" 2>/dev/null; then
  for id in quality-review-before-merge process-model-choice; do
    was="$(git -C "$R" show "$base:CHANGES.md" | ver "$id")"
    now="$(ver "$id" <"$R/CHANGES.md")"
    [ -n "$was" ] && [ "$now" = "$((was + 1))" ] || fail "S981 AC2 — CHANGES.md: the $id meaning version must move up exactly one from $was, got '$now'"
  done
fi
for id in quality-review-before-merge process-model-choice; do
  body="$(awk -v id="$id" '$0 == "## " id { e = 1; next } /^## / { e = 0 } e' "$R/CHANGES.md")"
  grep -qiE 'score' <<<"$body" && grep -qiE 'table' <<<"$body" || fail "S981 AC2 — CHANGES.md $id does not describe the table-driven rule (score, table)"
done

# --- README Reference row: the table is not merge-risk evidence any more; the Module has a row
if grep -E '^\|.*merge-risk-evidence\.sh.*MODEL-SCORES' "$R/README.md" >/dev/null; then
  fail "S981 — the README Reference row still lists the score table among the merge-risk evidence"
fi
grep -qE '^\|.*lib/model-scores\.sh' "$R/README.md" || fail "S981 — the README Reference table has no row for lib/model-scores.sh"

# --- F71 and the merge-risk panel are untouched (AC2's last clause, A96 scope) ----------------
if git -C "$R" cat-file -e "$base:PRD.md" 2>/dev/null; then
  sec() { awk '/^### F71 /{f=1} f&&/^### F[0-9]+ /&&!/^### F71 /{exit} f'; }
  was="$(git -C "$R" show "$base:PRD.md" | sec | shasum -a 256)"
  now="$(sec <"$R/PRD.md" | shasum -a 256)"
  [ "$was" = "$now" ] || fail "S981 AC2 — the PRD.md F71 section changed against the base ($base)"
  [ -n "$(sec <"$R/PRD.md")" ] || fail "S981 — the PRD.md F71 section was not found"
  if ! git -C "$R" diff --quiet "$base" -- skills/merge-risk-panel 2>/dev/null; then
    fail "S981 AC2 — skills/merge-risk-panel/ changed against the base ($base)"
  fi
fi

test_done

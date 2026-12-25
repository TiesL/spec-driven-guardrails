#!/usr/bin/env bash
# S981 — model-choice, pre-merge-review, the shared role-contracts paragraph, CHANGES and the README state the table rule once and consistently, require the per-stage record, and leave F71 and the merge-risk panel untouched.
# Covers: F87
#
# Issue #735 AC2 (A95 Rule, "Never fix a model, tier or score in a floor", Recording; A97 checked versus judged; PR split table). Seam: the contract text, read paragraph
# by paragraph (a rule counts only when ONE paragraph holds it, so scattered words cannot satisfy it). The per-role record is tested as contract text (Architect finding F2):
# whether a dispatch wrote it is a judged item, not a gated one. No exact sentence is pinned, only that the required ideas stand together. D5's file name sits in
# ONE function, `d5_text_arms`; the table's path is required to be ONE path, `policy/MODEL-SCORES.md` (D7, decided). The inert F71 text and skills/merge-risk-panel/ are compared with the base
# commit, so a change there is red whatever else is true,
# except the one replacement A132 addendum 1 names in the panel's RISK-REVIEW.md (#1023).

# shellcheck disable=SC2329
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
# Amended by #1047 (Decision 59 = B; A96 addendum 1 Decision 8): process-model-choice moves up once more, 3 to 4, for the Review provider order,
# so it stands exactly two above its value at the base (#735 once, #1047 once); quality-review-before-merge stays exactly one above.
ver() { # <file text on stdin> <entry id>
  awk -v id="$1" '$0 == "## " id { e = 1; next } /^## / { e = 0 } e && /^- \*\*Meaning version:\*\*/ { match($0, /[0-9]+/); print substr($0, RSTART, RLENGTH); exit }'
}
if git -C "$R" cat-file -e "$base:CHANGES.md" 2>/dev/null; then
  for pair in quality-review-before-merge:1 process-model-choice:2; do
    id="${pair%:*}" up="${pair##*:}"
    was="$(git -C "$R" show "$base:CHANGES.md" | ver "$id")"
    now="$(ver "$id" <"$R/CHANGES.md")"
    [ -n "$was" ] && [ "$now" = "$((was + up))" ] || fail "S981 AC2 — CHANGES.md: the $id meaning version must move up exactly $up from $was (#735; process-model-choice also #1047), got '$now'"
  done
fi
for id in quality-review-before-merge process-model-choice; do
  body="$(awk -v id="$id" '$0 == "## " id { e = 1; next } /^## / { e = 0 } e' "$R/CHANGES.md")"
  grep -qiE 'score' <<<"$body" && grep -qiE 'table' <<<"$body" || fail "S981 AC2 — CHANGES.md $id does not describe the table-driven rule (score, table)"
done

# --- README Reference row: the table is not merge-risk evidence any more.
if grep -E '^\|.*merge-risk-evidence\.sh.*MODEL-SCORES' "$R/README.md" >/dev/null; then
  fail "S981 — the README Reference row still lists the score table among the merge-risk evidence"
fi

# #953 AC13 and AC14: model-selection attribution and installation inventory
# are independent. Mutate just the live paragraph while retaining Reference.
python3 -I - "$R" <<'PY' || fail "S981/#953 — README attribution or Codex bundle inventory failed (see above)"
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
readme = (root / "README.md").read_text()
live = "policy/MODEL-SCORES.md"
snapshot = "policy/MODEL-SCORES-2026-11-11.md"
score_files = ("lib/model-scores.sh", live, "policy/model-ids.tsv")

def selects_live(text):
    paragraphs = [p for p in re.split(r"\n[ \t]*\n", text) if "Model selection follows" in p]
    return len(paragraphs) == 1 and re.findall(r"policy/MODEL-SCORES[^\s`<>]*\.md", paragraphs[0]) == [live]

errors = []
if selects_live(readme):
    paragraph = next(p for p in re.split(r"\n[ \t]*\n", readme) if "Model selection follows" in p)
    mutant = readme.replace(paragraph, paragraph.replace(live, snapshot, 1), 1)
    reference = re.split(r"(?m)^## Reference\s*$", readme, maxsplit=1)
    mutant_reference = re.split(r"(?m)^## Reference\s*$", mutant, maxsplit=1)
    if len(reference) != 2 or mutant_reference[1:] != reference[1:] or selects_live(mutant):
        errors.append("S981/#953 dated-path mutant must fail with the original Reference inventory")
    else:
        print("S981/#953 dated-path mutant rejected with the original Reference inventory")
else:
    errors.append("S981/#953 Model selection paragraph must cite only policy/MODEL-SCORES.md")

manifest = (root / "adapters/codex/guard-bundle.list").read_text().splitlines()
repo_only = re.search(r"(?ms)^\*\*This repo's own internals\*\*[^\n]*\n(.*?)(?=^\*\*[^\n]+\*\*|^#{1,6} |\Z)", readme)
hook = re.search(r"(?ms)^### Codex merge hook\s*\n(.*?)(?=^#{1,3} |\Z)", readme)
for path in score_files:
    if path not in manifest:
        errors.append(f"S981/#953 guard-bundle.list lacks {path}")
    if hook is None or "--hooks" not in hook[1] or f"`{path}`" not in hook[1]:
        errors.append(f"S981/#953 optional Codex merge hook inventory must document {path}")
    if repo_only is None or f"`{path}`" in repo_only[1]:
        errors.append(f"S981/#953 repository-only inventory must exclude {path}")
for error in errors:
    print(error, file=sys.stderr)
sys.exit(bool(errors))
PY

# #953 AC12: use the section's opening note, beside the retained floor text.
# Apply the same assertion to the historical PRD as a negative control.
prd_pointer() {
  local id="$1" note
  note="$(awk -v id="$id" '$0 ~ "^### " id " " { s=1; next } s && /^#/ { exit } s && NF { p=1; print; next } p { exit }')"
  if [ "$id" = F68 ]; then
    para_has_all /dev/stdin 'supersess|supersed' 'F87/F88' 'A54 D3' 'panel' 'at least|>=|≥' <<<"$note"
  else
    para_has_all /dev/stdin 'supersess|supersed' 'F87/F88' 'ordinary Review' 'strictly higher' 'different.*model' <<<"$note"
  fi
}
old_prd="$(git -C "$R" show 480c71da224541674f2d77f64909df3821d7466a:PRD.md 2>/dev/null)" || old_prd=''
for id in F11 F39 F68; do
  prd_pointer "$id" <"$R/PRD.md" || fail "S981/#953 PRD $id — opening supersession note must give the governing floor"
  [ -n "$old_prd" ] || continue
  if prd_pointer "$id" <<<"$old_prd"; then
    fail "S981/#953 PRD $id — prior PRD survived the local pointer assertion"
  else
    printf 'S981/#953 prior PRD rejected: %s lacks the local floor pointer\n' "$id"
  fi
done

# --- F71 and the merge-risk panel are untouched (AC2's last clause, A96 scope) ----------------
if git -C "$R" cat-file -e "$base:PRD.md" 2>/dev/null; then
  sec() { awk '/^### F71 /{f=1} f&&/^### F[0-9]+ /&&!/^### F71 /{exit} f'; }
  was="$(git -C "$R" show "$base:PRD.md" | sec | shasum -a 256)"
  now="$(sec <"$R/PRD.md" | shasum -a 256)"
  [ "$was" = "$now" ] || fail "S981 AC2 — the PRD.md F71 section changed against the base ($base)"
  [ -n "$(sec <"$R/PRD.md")" ] || fail "S981 — the PRD.md F71 section was not found"
  # A132 addendum 1: the panel folder is as it was at the base, with ONE named replacement in RISK-REVIEW.md.
  panel=skills/merge-risk-panel
  risk="$panel/RISK-REVIEW.md"
  old_words='prompt/ignored emitter --effort/name/variant/'
  new_words='prompt/name/variant/'
  panel_problem() { # <repo dir> <base rev>; prints why the folder differs beyond the decided replacement
    local raw meta path om nm
    raw="$(git -C "$1" diff --raw --no-renames "$2" -- "$panel")" || { echo "git diff failed"; return 0; }
    while IFS=$'\t' read -r meta path; do
      [ -n "$meta" ] || continue
      read -r om nm _ <<<"${meta#:}"
      [ "$path" = "$risk" ] || { echo "$path differs"; return 0; }
      [ "$om" = "$nm" ] || { echo "$path changed mode $om to $nm"; return 0; }
    done <<<"$raw"
    python3 -I - "$1" "$2" "$risk" "$old_words" "$new_words" <<'PY' || echo "the comparison of $risk could not run"
import subprocess, sys
repo, rev, path, old, new = sys.argv[1:]
was = subprocess.run(["git", "-C", repo, "show", rev + ":" + path], check=True, capture_output=True).stdout
with open(repo + "/" + path, "rb") as f:
    now = f.read()
if was.count(old.encode()) != 1:
    print("%s: the old words occur %d times in the base, expected once" % (path, was.count(old.encode())))
elif now != was.replace(old.encode(), new.encode()):
    print("%s is not its base bytes with exactly the decided replacement" % path)
PY
  }
  why="$(panel_problem "$R" "$base")"
  [ -z "$why" ] || fail "S981 AC2 — skills/merge-risk-panel/ differs from the base ($base) beyond A132 addendum 1's replacement: $why"

  # Red proof, on a copy of the base folder: the decided replacement alone is green, each planted difference is red.
  sandbox_create
  trap sandbox_destroy EXIT
  plant="$SANDBOX/panel"
  git init -q "$plant"
  other=""
  while IFS= read -r p; do
    mkdir -p "$plant/$(dirname "$p")"
    git -C "$R" show "$base:$p" >"$plant/$p"
    [ "$p" = "$risk" ] || other="$p"
  done < <(git -C "$R" ls-tree -r --name-only "$base" -- "$panel")
  git -C "$plant" add -A
  git -C "$plant" commit -q -m base
  [ -n "$other" ] || fail "S981/panel-fixture — the base folder holds no second file"
  replace() { # <new words>: the base file with the old words replaced
    git -C "$plant" checkout -q -- .
    python3 -I -c 'import sys; p, o, n = sys.argv[1:]; b = open(p, "rb").read(); open(p, "wb").write(b.replace(o.encode(), n.encode()))' \
      "$plant/$risk" "$old_words" "$1"
  }
  red() {
    local found
    found="$(panel_problem "$plant" HEAD)"
    if [ -n "$found" ]; then printf 'S981 panel plant rejected: %s (%s)\n' "$1" "$found"; else fail "S981/panel-plant — $1 is not red"; fi
  }
  replace "$new_words"
  why="$(panel_problem "$plant" HEAD)"
  [ -z "$why" ] || fail "S981/panel-plant — the decided replacement alone is red: $why"
  git -C "$plant" checkout -q -- .
  red 'the folder without the replacement'
  replace "$new_words"; echo 'planted' >>"$plant/$risk"; red 'a second difference in RISK-REVIEW.md'
  replace "$new_words"; echo 'planted' >>"$plant/$other"; red 'a difference in another file of the folder'
  replace 'prompt/name/effort/variant/'; red 'a different replacement'
  replace "$new_words"; chmod +x "$plant/$risk"; red 'a changed mode of RISK-REVIEW.md'
  chmod -x "$plant/$risk"
  replace "$new_words"; chmod +x "$plant/$other"; red 'a changed mode of another file'
fi

test_done

#!/usr/bin/env bash
# S980 — no live contract, script or CHANGES text still states the old rule: floors are qualitative only, the Review floor is judged on the model alone, effort is neither chosen nor checked, and no script can rank two models.
# Covers: F87, F88
#
# Issue #735 AC2 ("explicitly resolve the current qualitative-only and model-only/effort-ignored rules instead of leaving contradictory live instructions"; A95, A97;
# Architect report finding F3: the list of live files is longer than the issue's). Seam: a whole-text search, whitespace collapsed (a phrase wrapped over a line break
# counts) and comment markers removed, over the live files #735's PR owns. A match is excused only inside a sentence that marks itself as history or as superseded
# (superseded, replaced, no longer, formerly, previously, used to, history, retired, #244, #392, #424), the way S238 and S240 excuse theirs.
# Widened by #699 (AC8; A97 addendum 6, section 11) to the old wording #699 owns: "at least as capable", "at least Implementation's", "score at least" and
# "score below" (the Review floor before the strict-and-different rule) in every searched file plus lib/model-scores.sh; "a different model is not required"
# and "Different model not required" everywhere but the A54 D3 panel text (role-contracts SKILL.md, where it states D3-b on purpose); and the panel's live-index
# wording ("Intelligence Index", "artificialanalysis", "date read", "index score") in skills/role-contracts/SKILL.md. README's release table rows (lines that
# start with "| `v") are released text (the D4 convention) and are not searched.
# History is not searched either: ARCHITECTURE.md, PRD.md, CHANGELOG.md, CHANGES-ARCHIEF.md, TEST-SCENARIOS.md, prep/, test/.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

R="$TEST_REPO_ROOT"
files="skills/model-choice/SKILL.md skills/pre-merge-review/SKILL.md skills/role-contracts/SKILL.md skills/role-contracts/ORCHESTRATOR.md skills/role-contracts/orchestrator-rules.tsv skills/pre-merge-review/model-record-gate.sh compliance-evidence.sh README.md"
phrases=(
  "judged on the model alone"
  "on the model alone"
  "neither chosen nor (checked|recorded)"
  "never name a model or tier"
  "can.?t rank two (different )?models"
  "no script can (say which is more capable|rank)"
  "no effort is recorded"
  "same model at (a )?lower effort meets"
  "effort is not compared"
)
# #699 (AC8): the old Review floor, searched in every file
p699_floor=(
  "at least as capable"
  "at least Implementation.?s"
  "score at least"
  "score below"
)
# #699 (AC8): "a different model is not required", searched everywhere but the panel text
p699_diff=(
  "different model (is )?not required"
)
# #699 (AC8, AC9): the panel's live-index wording, searched in skills/role-contracts/SKILL.md
p699_panel=(
  "Intelligence Index"
  "artificialanalysis"
  "date read"
  "index score"
)
excuse='superseded|replaced|no longer|formerly|previously|used to|history|retired|#244|#392|#424'

# flat <text>: comment markers and line breaks collapsed, one sentence per line
flat() {
  sed -E 's/^[[:space:]]*#+[[:space:]]?//' | tr '\n' ' ' | sed -E 's/[[:space:]]+/ /g; s/\. /.\
/g'
}
scan() { # <label> [<extra phrase>...] <text on stdin>
  local label="$1" body ph s hit
  shift
  body="$(flat)"
  for ph in "${phrases[@]}" "$@"; do
    hit=""
    while IFS= read -r s; do
      grep -qiE -- "$ph" <<<"$s" || continue
      # the shared model-record paragraph's sentence cites #424 itself, so it is never excused by that
      [ "$ph" = "no effort is recorded" ] || { grep -qiE -- "$excuse" <<<"$s" && continue; }
      hit="$s"
      break
    done <<<"$body"
    [ -z "$hit" ] || fail "S980 — $label still states the old rule ('$ph'): $(printf '%s' "$hit" | cut -c1-200)"
  done
}

for f in $files; do
  [ -f "$R/$f" ] || { fail "S980 — $f does not exist"; continue; }
  case "$f" in
    skills/role-contracts/SKILL.md) scan "$f" "${p699_floor[@]}" "${p699_panel[@]}" <"$R/$f" ;;
    README.md) grep -vE '^\| `v' "$R/$f" | scan "$f" "${p699_floor[@]}" "${p699_diff[@]}" ;;
    *) scan "$f" "${p699_floor[@]}" "${p699_diff[@]}" <"$R/$f" ;;
  esac
done
# the Module's predicate texts (#699: the reason set is `same model` and `score not higher`)
f=lib/model-scores.sh
[ -f "$R/$f" ] || fail "S980 — $f does not exist"
[ ! -f "$R/$f" ] || scan "$f" "${p699_floor[@]}" <"$R/$f"
# controls: the widened phrases are seen, and the panel's D3-b sentence is not refused there
ctl="$(printf '%s\n' 'The Review floor: Review score at least Implementation.' | flat)"
grep -qiE 'score at least' <<<"$ctl" || fail "S980 control — a #699 phrase is not seen by the flattened scan"
panel_ok="$(printf '%s\n' "Each member's table score must be at least the author's (\`>=\`); a different model is not" 'required here, because ordinary Review only.' | flat)"
for ph in "${p699_floor[@]}" "${p699_panel[@]}"; do
  ! grep -qiE -- "$ph" <<<"$panel_ok" || fail "S980 control — the panel's D3-b sentence must not match the phrases searched in role-contracts ('$ph')"
done
# the dispatch-line example and the rule names
if grep -qE 'no-effort-argument' "$R/skills/role-contracts/orchestrator-rules.tsv"; then
  fail "S980 — orchestrator-rules.tsv: OR29 is still named no-effort-argument (its text now says effort is recorded where the launch set it): $(grep -n 'no-effort-argument' "$R/skills/role-contracts/orchestrator-rules.tsv" | cut -c1-120)"
fi

# CHANGES.md: the live "Yes means" text of the two entries #735 changes (older Meaning-version notes are history)
yes_means() { # <entry id>
  awk -v id="$1" '
    $0 == "## " id { e = 1; next }
    /^## / { e = 0 }
    e && /^- \*\*Yes means:\*\*/ { y = 1; print; next }
    e && /^- \*\*/ { y = 0 }
    e && y { print }' "$R/CHANGES.md"
}
for id in quality-review-before-merge process-model-choice; do
  txt="$(yes_means "$id")"
  [ -n "$txt" ] || { fail "S980 — CHANGES.md has no Yes-means text for $id"; continue; }
  scan "CHANGES.md $id (Yes means)" "${p699_floor[@]}" "${p699_diff[@]}" <<<"$txt"
  one_line="$(printf '%s\n' "$txt" | tr '\n' ' ' | sed -E 's/[[:space:]]+/ /g')"
  if ! grep -qiE '(re-?dispatch|dispatch.{0,80}(again|anew)).{0,80}explicit (launch )?effort|explicit (launch )?effort.{0,80}(re-?dispatch|dispatch.{0,80}(again|anew))' <<<"$one_line"; then
    fail "S980/#953 $id — an otherwise mappable Review without launch effort must be dispatched again with explicit effort"
  fi
  for required in 'effort-unrecorded|Review.{0,90}(without|no |lack|missing).{0,45}launch[- ]effort' 'author.{0,115}(highest|maximum)' '(other|remaining).{0,65}(gap|lookup)|lookup.{0,65}(other|remaining)' '(no|none|absence).{0,45}(choice|eligible|clear)' 'maintainer'; do
    grep -qiE "$required" <<<"$one_line" \
      || fail "S980/#953 $id — Yes means must keep the author maximum and refer other gaps or no eligible choice (missing '$required')"
  done
done

# #953 AC11: check the register itself, where a reader of the historic debt
# lands. The fixture alias lookup and its missing-map control are in S190.
debt_errors() {
  local debt floor_debt alias_debt required
  debt="$(awk '/^##+ Technical debt/{d=1; next} d && /^##+ /{exit} d')"
  floor_debt="$(grep -iE '^\|.*(model-only Review floor|floor is judged on the model alone)' <<<"$debt")"
  alias_debt="$(grep -iE '^\|.*Short model aliases' <<<"$debt")"
  for required in 'supersed' 'F87/F88' 'launch-effort' 'trigger.*(fired|met|supersed)'; do
    grep -qiE "$required" <<<"$floor_debt" || printf 'model-only debt must record supersession and the fired launch-effort trigger (missing %s)\n' "$required"
  done
  for required in 'history|historic' 'policy/model-ids\.tsv' 'exact' 'unmapped' '(cannot|can.t) establish a passing Review pair'; do
    grep -qiE "$required" <<<"$alias_debt" || printf 'alias debt must name the exact mapping and remaining historic gap (missing %s)\n' "$required"
  done
}
debt_result="$(debt_errors <"$R/PRD.md")"
[ -z "$debt_result" ] || fail "S980/#953 — $debt_result"
if old_prd="$(git -C "$R" show 480c71da224541674f2d77f64909df3821d7466a:PRD.md 2>/dev/null)"; then
  before_errors="$(debt_errors <<<"$old_prd")"
  for row in 'model-only debt' 'alias debt'; do
    if grep -Fq "$row" <<<"$before_errors"; then
      printf 'S980/#953 prior PRD rejected: %s\n' "$(grep -m1 -F "$row" <<<"$before_errors")"
    else
      fail "S980/#953 — prior PRD must fail the $row assertion"
    fi
  done
fi

# no second copy of the table under skills/ (A95: Violated when a second copy exists)
if grep -rqE '^\|[[:space:]]*(Anthropic|OpenAI)[[:space:]]*\|' "$R/skills" 2>/dev/null; then
  fail "S980 — a table row ('| Anthropic |' or '| OpenAI |') sits under skills/: $(grep -rnE '^\|[[:space:]]*(Anthropic|OpenAI)[[:space:]]*\|' "$R/skills" | head -2 | cut -c1-120)"
fi

test_done

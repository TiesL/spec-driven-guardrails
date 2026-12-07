#!/usr/bin/env bash
# S980 — no live contract, script or CHANGES text still states the old rule: floors are qualitative only, the Review floor is judged on the model alone, effort is neither chosen nor checked, and no script can rank two models.
# Covers: F87
#
# Issue #735 AC2 ("explicitly resolve the current qualitative-only and model-only/effort-ignored rules instead of leaving contradictory live instructions"; A95, A97;
# Architect report finding F3: the list of live files is longer than the issue's). Seam: a whole-text search, whitespace collapsed (a phrase wrapped over a line break
# counts) and comment markers removed, over the live files #735's PR owns. A match is excused only inside a sentence that marks itself as history or as superseded
# (superseded, replaced, no longer, formerly, previously, used to, history, retired, #244, #392, #424), the way S238 and S240 excuse theirs.
# Not searched, because #699's PR owns them: the A54 panel's "Intelligence Index" text in skills/role-contracts/SKILL.md, and the strictness wording.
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
excuse='superseded|replaced|no longer|formerly|previously|used to|history|retired|#244|#392|#424'

# flat <text>: comment markers and line breaks collapsed, one sentence per line
flat() {
  sed -E 's/^[[:space:]]*#+[[:space:]]?//' | tr '\n' ' ' | sed -E 's/[[:space:]]+/ /g; s/\. /.\
/g'
}
scan() { # <label> <text on stdin>
  local label="$1" body ph s hit
  body="$(flat)"
  for ph in "${phrases[@]}"; do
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
  scan "$f" <"$R/$f"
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
  scan "CHANGES.md $id (Yes means)" <<<"$txt"
done

# no second copy of the table under skills/ (A95: Violated when a second copy exists)
if grep -rqE '^\|[[:space:]]*(Anthropic|OpenAI)[[:space:]]*\|' "$R/skills" 2>/dev/null; then
  fail "S980 — a table row ('| Anthropic |' or '| OpenAI |') sits under skills/: $(grep -rnE '^\|[[:space:]]*(Anthropic|OpenAI)[[:space:]]*\|' "$R/skills" | head -2 | cut -c1-120)"
fi

test_done

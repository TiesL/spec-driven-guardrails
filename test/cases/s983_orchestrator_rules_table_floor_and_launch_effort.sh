#!/usr/bin/env bash
# S983 — OR28, OR29 and OR31 of the orchestrator's rules state the table-driven floor and the launch effort, OR29 is renamed to match, and the dispatch-line example shows the new fields.
# Covers: F87
#
# Issue #735 AC2 (A95 Recording and Effort; A97 PR split: OR28, OR29, OR31, the name of OR29 in orchestrator-rules.tsv, the dispatch-line example in dispatch-economy). Seam: the rule
# lines of skills/role-contracts/ORCHESTRATOR.md, the rule table, and the worked Pipeline log example. What an unrecorded effort resolves to (D2) is NOT pinned: no assertion
# here says which row stands for it. Strictness, diversity and the per-job estimate are #699's (F88) and are not asserted. Not asserted either, because only the new
# text can produce them: the sha256 of OR29's new line in test/fixtures/orchestrator-core-pins.tsv (S311 reads it; whoever writes the new OR29 line re-pins it in the same commit).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

R="$TEST_REPO_ROOT"
orch="$R/skills/role-contracts/ORCHESTRATOR.md"
tsv="$R/skills/role-contracts/orchestrator-rules.tsv"
eco="$R/skills/dispatch-economy/SKILL.md"
[ -f "$orch" ] || { fail "S983 — ORCHESTRATOR.md does not exist"; test_done; }

rule() { grep -E "^- $1 " "$orch" | head -1; } # the rule line, with its continuation lines folded in
rule_text() {
  awk -v id="$1" '
    $0 ~ "^- " id " " { f = 1; print; next }
    f && /^(- OR[0-9]+ |#|$)/ { exit }
    f && /^  / { print; next }
    f { exit }' "$orch" | tr '\n' ' '
}
need() { # <label> <rule id> <ere>...
  local label="$1" id="$2" txt e
  shift 2
  txt="$(rule_text "$id")"
  [ -n "$txt" ] || { fail "S983 $label — rule $id not found in ORCHESTRATOR.md"; return; }
  for e in "$@"; do grep -qiE -- "$e" <<<"$txt" || fail "S983 $label — $id must match '$e', got: $(printf '%s' "$txt" | cut -c1-260)"; done
}

# OR28: the floor is a score judged per job, the evidence is the table, Review is anchored to Implementation's looked-up score
need "OR28 floor score" OR28 'floor score' 'table' 'model-choice'
need "OR28 Review" OR28 'Review' "Implementation" 'score'
need "OR28 per stage" OR28 'per stage' 'never one model'
if grep -qiE 'at least as capable as Implementation.s recorded model' <<<"$(rule_text OR28)"; then
  fail "S983 OR28 — still anchors Review to Implementation's recorded MODEL (the comparison is on the table's score)"
fi
# the rule names no model, tier or score (a floor is judged at dispatch time against the table)
for id in OR28 OR29 OR31; do
  txt="$(rule_text "$id")"
  if grep -qiE '\b(opus|sonnet|haiku|fable|gpt-?[0-9]|gemini|llama)\b|claude-[a-z]+-[0-9]|\bscore of [0-9]|\bscore (>=|at least) [0-9]' <<<"$txt"; then
    fail "S983 $id — names a model, tier or fixed score: $(printf '%s' "$txt" | cut -c1-200)"
  fi
done

# OR29: every dispatch sets the effort, in the launch command or as the dispatch tool's `effort` argument; it is recorded as launch-effort only where the dispatch set it
need "OR29 launch-effort" OR29 'launch-effort' 'launch'
need "OR29 dispatch tool" OR29 'dispatch tool' '`effort` argument'
if grep -qiE '(takes|has|exposes|accepts) no effort|no effort (parameter|argument|setting)' <<<"$(rule_text OR29)"; then
  fail "S983 OR29 — still says the dispatch tool takes no effort"
fi
need "OR29 self-reported" OR29 '(self-reported|not verified|unverified|never (the role|a role).s own)'
# OR31: the emit command carries --launch-effort only when the launch set it
need "OR31 flag" OR31 'model-record-emit' '--launch-effort' 'only when|only if|solely when'
need "OR31 role" OR31 '--role'

# the rule table: OR29 keeps its row, and its name no longer says that no effort is passed
[ -f "$tsv" ] || { fail "S983 — orchestrator-rules.tsv does not exist"; test_done; }
n29="$(awk -F'\t' '$1 == "OR29" { print $2 }' "$tsv")"
[ -n "$n29" ] || fail "S983 — orchestrator-rules.tsv has no OR29 row"
[ "$n29" != no-effort-argument ] || fail "S983 — OR29 is still named no-effort-argument in orchestrator-rules.tsv"
case "$n29" in *no-effort*) fail "S983 — OR29's new name must not say no effort is passed, got '$n29'" ;; esac
for id in OR28 OR31; do
  awk -F'\t' -v id="$id" '$1 == id { f = 1 } END { exit !f }' "$tsv" || fail "S983 — orchestrator-rules.tsv lost the $id row"
done

# the worked Pipeline log example: a dispatch line carries model, effort, score and floor-score (A95, Recording)
ex="$(awk '/^## Worked Pipeline log example/ { f = 1; next } /^## / { f = 0 } f' "$eco")"
for field in ' model=' ' effort=' ' score=' ' floor-score='; do
  grep -qF -- "$field" <<<"$(grep -E '^- (Implementation|Test|Planning|Review|Discovery) agent=' <<<"$ex" | head -1)" \
    || fail "S983 — the first worked dispatch line has no '$field' field (dispatch-economy's example)"
done
grep -qE 'effort=(max|xhigh|high|medium|low|non-reasoning|unrecorded)\b' <<<"$ex" || fail "S983 — the example's effort must be a table label or 'unrecorded'"

test_done

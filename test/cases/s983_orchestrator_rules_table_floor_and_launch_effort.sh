#!/usr/bin/env bash
# S983 — OR28, OR29 and OR31 of the orchestrator's rules state the table-driven floor and the launch effort, OR29 is renamed to match, and the dispatch-line example shows the new fields.
# Covers: F87, F88
#
# Issue #735 AC2 (A95 Recording and Effort; A97 PR split: OR28, OR29, OR31, the name of OR29 in orchestrator-rules.tsv, the dispatch-line example in dispatch-economy). Seam: the rule
# lines of skills/role-contracts/ORCHESTRATOR.md, the rule table, and the worked Pipeline log example. What an unrecorded effort resolves to (D2) is NOT pinned: no assertion
# here says which row stands for it. Not asserted either: the sha256 of OR29's line in test/fixtures/orchestrator-core-pins.tsv (S311 reads it; the #699 pin is
# section 8 of A97 addendum 6).
#
# Amended by #699 (A97 addendum 6, section 3; F88; AC1, AC3, AC6): OR28 and OR29 are the decided #699 lines of A97 addendum 2 ("#699's PR, recommended now"),
# confirmed byte for byte by addendum 6. The two lines are copied below from the design, never derived from the candidate; the statement arms say what they carry:
# Review strictly higher on a different table model, referral when none clears or a lookup gaps, model and effort an estimate per job (not fixed per role),
# effort differentiation and parallelism situational for now.
#
# Amended by #1047 (A96 addendum 1, Decision 6 and "Scenarios QA amends"; PRD F88 item 4; human decision 36): OR28 and OR39 equal, byte for byte, the two
# lines Decision 6 stipulates, copied below from the addendum, never from the candidate. Statement arms: OR28 puts a provider other than Implementation's
# first among the clearing Review choices; gives the same-provider fallback with the reason logged on the Review's dispatch line, never as `reason=`; and
# says "never a floor, never a referral". OR39 says "for Review other provider first". Mutation control: Decision 6's OR28 with its "Preference only"
# sentence removed fails the statement arm (written here from the design literal, never edited from the candidate).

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

# Exact rules: OR28 and OR39 are A96 addendum 1 Decision 6's lines (#1047), which keep A97 addendum 7's D2-ii re-dispatch.
# OR29 is unchanged from A97 addendum 6 section 3.
# Read with `read -d ''` from a here-document, not `$(cat <<EOF ...)`: bash 3.2 (macOS /bin/bash) cannot parse an apostrophe inside a here-document in `$(...)`.
IFS= read -r -d '' OR28_1047 <<'EOF' || true
- OR28 Before each dispatch, assess stage floor per `model-choice`: what would a weaker model get wrong? State it as floor score against tracked score table; never fix model, tier or score in a rule. Model and effort (`launch-effort` where dispatch sets it): estimate per job, quality against token efficiency, not fixed per role. Choose cheapest clearing it per stage, never one model for whole run; for Review, provider before cost. Review: table score strictly higher than Implementation's looked-up score, and different table model. Among Review choices clearing it, take cheapest of a provider other than Implementation's (table Provider column), whatever author's capability. No other provider available (usage limit, not set up, reserved by maintainer, none clears): cheapest clearing same-provider choice; log why on Review's dispatch line (prose, never `reason=`) and give it as brief's cost reason (OR30). Preference only: never a floor, never a referral. For Review's `effort-unrecorded` gap (D2-ii), dispatch the Review again with an explicit effort. Refer other lookup gaps and no eligible choice to the maintainer (OR39). Choose now. A mechanical dispatch (no judgment: re-run, rebase, rename): cheapest model; log floor reason (OR39).
EOF
OR28_1047="${OR28_1047%$'\n'}"
IFS= read -r -d '' OR39_1047 <<'EOF' || true
- OR39 Model, floor clear: cheapest model clearing floor per `model-choice`, for Review other provider first (OR28); ask only when no available model clearly clears demanding floor. Log: dispatch line.
EOF
OR39_1047="${OR39_1047%$'\n'}"
IFS= read -r -d '' OR29_699 <<'EOF' || true
- OR29 Set effort on every dispatch: in launch command, or as dispatch tool's `effort` argument. Choose it per job, like model; effort differentiation and parallelism situational for now. Marker records it as `launch-effort` only when dispatch set it; never from session default or own guess. Model and effort both self-reported, unverified. Unrecorded effort: rule in `model-choice`.
EOF
OR29_699="${OR29_699%$'\n'}"
[ "$(rule OR28)" = "$OR28_1047" ] || fail "S983/#1047 — OR28 differs from A96 addendum 1 Decision 6's line: $(rule OR28 | cut -c1-200)"
[ "$(rule OR39)" = "$OR39_1047" ] || fail "S983/#1047 — OR39 differs from A96 addendum 1 Decision 6's line: $(rule OR39 | cut -c1-200)"
[ "$(rule OR29)" = "$OR29_699" ] || fail "S983/#699 — OR29 differs from the stipulated #699 line: $(rule OR29 | cut -c1-200)"
# #699: the statements the lines carry (AC1, AC3, AC6)
need "OR28 strict and different (#699 AC1)" OR28 'Review' 'strictly higher' "Implementation" 'different table model'
need "OR28 referral (#953 AC1)" OR28 'effort-unrecorded.*dispatch the Review again with an explicit effort' 'refer other lookup gaps and no eligible choice to the maintainer'
need "OR28 estimate per job (#699 AC6)" OR28 'estimate per job' 'not fixed per role' 'token efficiency'
need "OR29 per job, situational (#699 AC6)" OR29 'per job' 'situational'
if grep -qiE 'different model not required|different model is not required' <<<"$(rule_text OR28) $(rule_text OR29)"; then
  fail "S983/#699 — OR28 or OR29 still says a different model is not required"
fi

# #1047: the provider order, the fallback and its logged reason, a preference only (statement arms on the text, never a choice made)
or28_1047_arms() { # <OR28 text>: prints one line per arm it misses
  local t="$1"
  grep -qiE 'for Review, provider before cost' <<<"$t" || echo "provider before cost for Review"
  grep -qiE 'Review choices clearing it, take cheapest of a provider other than Implementation' <<<"$t" \
    || echo "cheapest clearing Review choice of a provider other than Implementation's"
  grep -qiE 'No other provider available[^.]*usage limit[^.]*not set up[^.]*reserved[^.]*none clears' <<<"$t" \
    || echo "the four closed 'not available' cases"
  grep -qiE 'cheapest clearing same-provider choice' <<<"$t" || echo "the same-provider fallback"
  grep -qiE "log why on Review's dispatch line[^.]*never \`?reason=" <<<"$t" || echo "the reason on the Review's dispatch line, never as reason="
  grep -qiE 'never a floor, never a referral' <<<"$t" || echo "never a floor, never a referral"
}
miss="$(or28_1047_arms "$(rule_text OR28)")"
[ -z "$miss" ] || fail "S983/#1047 — OR28 does not state: $(tr '\n' ';' <<<"$miss")"
need "OR39 Review other provider first (#1047)" OR39 'for Review other provider first' 'OR28'
# mutation control: the design line without its "Preference only" sentence must fail the arm
mutant="${OR28_1047/ Preference only: never a floor, never a referral./}"
[ "$mutant" != "$OR28_1047" ] || fail "S983/#1047 control — the design OR28 lost its 'Preference only' sentence (control cannot be built)"
grep -qF 'never a floor, never a referral' <<<"$(or28_1047_arms "$mutant")" \
  || fail "S983/#1047 control — OR28 without 'Preference only: never a floor, never a referral.' still passes the statement arm"
[ -z "$(or28_1047_arms "$OR28_1047")" ] || fail "S983/#1047 control — the design OR28 itself fails the statement arms: $(or28_1047_arms "$OR28_1047" | tr '\n' ';')"

# #953 AC2: the brief supplies each value, including the selected entry's
# own score independently of the floor score.
need "OR30 dispatch scope (#953 AC2)" OR30 'every role dispatch' 'continuations' 'fresh Review rounds'
need "OR30 choice record (#953 AC2)" OR30 'qualitative floor' 'floor score' 'selected table entry.*model and effort' 'its score' 'cost reason'
need "OR30 unavailable value (#953 AC2)" OR30 'reason and applicable gap action' 'legitimately unavailable'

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

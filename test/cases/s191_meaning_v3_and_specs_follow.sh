#!/usr/bin/env bash
# S191 — quality-review-before-merge is at meaning version 5 (the Review floor is
# a table score, #735; v4 was the model-alone floor, #424), and the specs, registry
# row and architecture follow.
# (The file keeps its v3 name: the #392 floor-basis rules it pins are unchanged;
# #424 moved the version and removed effort from the floor. The process-model-choice
# equivalent is S239.)
#
# Amended by #735 (A97 addendum 4, finding 3; A95 "The limit, restated"; A97 "Meaning
# versions"): the version is 5 and the v4 text of "Yes means" is retired: "judged on the
# model", "neither chosen nor checked", the revisit trigger "when the dispatch tool gains an
# effort parameter" (it fired), "same model at a lower effort meets the floor ... accepted
# risk", and "two different models stay the Reviewer's judgment" (A97's checked/judged
# split replaces it). Kept: the A33 checks of ARCHITECTURE.md (A33 is history; the addenda
# supersede it) and this repository's own row, which may end in v4 or v5 (as S239).
#
# Amended by #699 (A97 addendum 6, section 7; F88): the entry text changes, the version
# stays 5 (#699 ships in the same release as #735, A97 "Meaning versions"). "Yes means"
# now states the strict-and-different floor (strictly higher, on a different table
# model; the same model at another effort does not count) and that the gate flags a
# pair that is not strictly higher or is the same table model; "a different model is
# not required" is gone, and the entry names #699 next to #735. Statements, not bytes.
# Covers: F9, F39, F88
#
# Issue #392, R4/R6, AC7/AC10, A24/A25. Seam: the CHANGES.md entry and the
# documents themselves, read as text; the adopter-facing re-surfacing is
# S141 (v1, v2 and v3 answers re-surface; since #735 the quiet version is v5) and the snapshot sync is
# S90. Not asserted: that `./check` as a whole passes (the Developer runs it).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"
# shellcheck source=../../lib/changes.sh disable=SC1091
. "$TEST_REPO_ROOT/lib/changes.sh"

changes="$TEST_REPO_ROOT/CHANGES.md"
id="quality-review-before-merge"

# --- AC7: the entry --------------------------------------------------------
version="$(changes_meaning_version "$id" "$changes")"
[ "$version" = "5" ] || fail "S191/AC7 — $id must be at Meaning version 5 (#735: the Review floor is a table score; v4 was #424), got '${version:-<empty>}'"

entry="$(awk -v id="$id" '
  $0 == "## " id { inside = 1; next }
  inside && /^## / { exit }
  inside { print }
' "$changes")"
[ -n "$entry" ] || { fail "S191 — no CHANGES.md entry for $id"; test_done; }

tmp_entry="$(mktemp "${TMPDIR:-/tmp}/s191.XXXXXX")"
tmp_yes="$(mktemp "${TMPDIR:-/tmp}/s191.XXXXXX")"
trap 'rm -f "$tmp_entry" "$tmp_yes"' EXIT
printf '%s\n' "$entry" > "$tmp_entry"
# the "Yes means" field alone (to the next "- **" field), as one paragraph
awk '/^- \*\*Yes means:\*\*/ { f = 1 } f && /^- \*\*/ && !/^- \*\*Yes means:\*\*/ { exit } f { print }' "$tmp_entry" | LC_ALL=C tr '\n' ' ' | LC_ALL=C tr -s ' ' > "$tmp_yes"
[ -s "$tmp_yes" ] || fail "S191 — the $id entry has no '- **Yes means:**' field"

# the Meaning version note says why (#392) and what the adopter does
grep -qE '\*\*Meaning version:\*\*[[:space:]]*5' <<<"$entry" || fail "S191/AC7 — the Meaning version field does not start with 5"
grep -q '#392' <<<"$entry" || fail "S191/AC7 — the entry does not cite #392 (why the version moved to 3, kept as history)"
grep -q '#424' <<<"$entry" || fail "S191/AC7 — the entry does not cite #424 (why the version moved to 4, kept as history)"
grep -q '#735' <<<"$entry" || fail "S191/AC7 — the entry does not cite #735 (why the version moved to 5)"
grep -q '#699' <<<"$entry" || fail "S191/#699 — the entry does not cite #699 (the strict-and-different floor, same version as #735)"
grep -q '#413' <<<"$entry" || fail "S191/AC7 — the entry does not cite #413 (effort removed)"
# #699 (F88, A97 addendum 6 section 7): strictly higher, on a different table model, with a floor-basis
para_has_all "$tmp_yes" 'strictly higher' 'Implementation' 'floor-basis' \
  || fail "S191/#699 — 'Yes means' must state the floor: a score strictly higher than Implementation's, with a floor-basis"
para_has_all "$tmp_yes" 'different (table )?model' \
  || fail "S191/#699 — 'Yes means' must require a different (table) model"
para_has_all "$tmp_yes" 'same (table )?model' '(another|other|a higher|any) effort' '(not|n.t|never|no)' \
  || fail "S191/#699 — 'Yes means' must say the same model at another effort does not count"
para_has_all "$tmp_yes" 'gate' 'strictly higher' 'same (table )?model' \
  || fail "S191/#699 — 'Yes means' must say the gate flags a pair that is not strictly higher or is the same table model"
if grep -qiE 'at least as capable|different model (is )?not required' "$tmp_yes"; then
  fail "S191/#699 — 'Yes means' still states the #735 floor ('at least as capable' or 'a different model is not required')"
fi
# #735 (A95, A97): the floor is a score against the maintainer's table; the v4 model-alone text is gone
para_has_all "$tmp_yes" 'floor' 'score' 'table' \
  || fail "S191/#735 — 'Yes means' must state the Review floor as a table score (A95)"
if grep -qiE 'neither chosen nor checked|judged on the model( alone)?[ ,.:]|same model at (a )?lower effort (meets|clears)|when the dispatch tool gains an effort parameter' "$tmp_yes"; then
  fail "S191/#735 — 'Yes means' still carries the retired v4 text (model-alone floor, effort neither chosen nor checked, the fired revisit trigger or the accepted-risk limit)"
fi
if grep -qiE 'flags a same-model review at[[:space:]]+lower effort|same model at[[:space:]]+lower Review effort is a finding' <<<"$(tr '\n' ' ' < "$tmp_yes")"; then
  fail "S191/AC4 — 'Yes means' still says a lower same-model effort is a finding"
fi
if grep -qE 'same-model-exception' <<<"$entry"; then
  grep -qiE 'legacy|retired|ignored|replaced' <<<"$entry" \
    || fail "S191/AC7 — the entry mentions same-model-exception without saying it is retired/ignored"
fi
# the gate is now where the rule reaches a session
test_source_match -qE '\*\*Reaches session:\*\*.*gate: *skills/pre-merge-review/model-record-gate\.sh' <<<"$entry" \
  || fail "S191/AC7 — Reaches session must name gate: skills/pre-merge-review/model-record-gate.sh (A24)"
# unchanged parts of the rule
for must in 'fresh context' 'complexity' 'dependencies' 'spec-' 'Findings go into the PR'; do
  grep -qiF -- "$must" <<<"$entry" || fail "S191/AC7 — the rest of the entry must be unchanged: '$must' is gone"
done

# #427 adds grammar without another meaning bump.
for term in 'column 0' 'control' '<' '>'; do
 grep -qF "$term" <<<"$entry" || fail "S191 grammar lacks $term"
done

# --- this repo's own adoption row: v4 until #735's PR re-confirms it, then v5 (as S239) ---
row="$(grep -E "^\| *$id *\|" "$TEST_REPO_ROOT/WORKFLOW-ADOPTION.md")"
[ -n "$row" ] || fail "S191/AC10 — WORKFLOW-ADOPTION.md has no $id row"
last="$(printf '%s' "$row" | grep -oE '\(meaning v[0-9]+\)' | tail -1)"
case "$last" in "(meaning v4)" | "(meaning v5)") : ;; *) fail "S191/AC4 — this repo's own $id row must end with (meaning v4) or, once re-confirmed for #735, (meaning v5), got '${last:-none}'" ;; esac
case "$row" in
  *"#424"*) : ;;
  *) fail "S191/AC4 — the re-confirmed row must say why (cite #424)" ;;
esac

# --- AC10: specs follow -------------------------------------------------------
arch="$TEST_REPO_ROOT/ARCHITECTURE.md"
grep -qE '^### A24( |$)' "$arch" || fail "S191/AC10 — ARCHITECTURE.md has no ### A24 entry (the Review floor and floor-basis)"
test_source_match -qE '^### A25( |$)' "$arch" || fail "S191/AC10 — ARCHITECTURE.md has no ### A25 entry (effort scale, lib/model-record.sh)"
a24="$(awk '/^### A24( |$)/ { f = 1; next } f && /^### / { exit } f { print }' "$arch")"
a25="$(awk '/^### A25( |$)/ { f = 1; next } f && /^### / { exit } f { print }' "$arch")"
grep -q 'floor-basis' <<<"$a24" || fail "S191/AC10 — A24 does not describe floor-basis"
test_source_match -q 'lib/model-record.sh' <<<"$a25" || fail "S191/AC10 — A25 does not name lib/model-record.sh"
grep -qE 'low *< *medium *< *high' <<<"$a25" || fail "S191/AC10 — A25 does not state the effort scale low < medium < high (kept as history)"
# #424: A25 is marked superseded and A33 is added
grep -qiE 'superseded' <<<"$a25" || fail "S191/#424 — A25 must be marked superseded (effort left the floor)"
grep -qE '^### A33( |$)' "$arch" || fail "S191/#424 — ARCHITECTURE.md has no ### A33 entry (the emitter without effort, the model-only floor)"
a33="$(awk '/^### A33( |$)/ { f = 1; next } f && /^### / { exit } f { print }' "$arch")"
grep -q 'neither chosen nor checked' <<<"$a33" || fail "S191/#424 — A33 must state the limit: effort is neither chosen nor checked"
grep -q 'when the dispatch tool gains an effort parameter' <<<"$a33" || fail "S191/#424 — A33 must carry the revisit trigger"

# the short-alias debt (human decision 4) is closed by #1023 (D208): the row is gone
# alias_closed <PRD file>: one line per problem
alias_closed() {
  local debt
  debt="$(awk '/^## Technical debt/ { f = 1; next } f && /^## / { exit } f { print }' "$1")"
  [ -n "$debt" ] || echo "PRD.md has no Technical debt register to read"
  ! grep -qE '^\| Short model aliases' <<<"$debt" \
    || echo "PRD.md's Technical debt register still has the closed row on short model aliases (#1023)"
}
p="$(alias_closed "$TEST_REPO_ROOT/PRD.md")"
[ -z "$p" ] || fail "S191/AC10 — $p"
# controls: a planted row and a missing register are both reported
printf '## Technical debt\n\n| Short model aliases (`opus`) x | why |\n' >"$tmp_entry"
[ -n "$(alias_closed "$tmp_entry")" ] || fail "S191 control — a planted short-alias row passes"
printf '# no register\n' >"$tmp_entry"
[ -n "$(alias_closed "$tmp_entry")" ] || fail "S191 control — a PRD without a register passes"

# the lib exists (the shared module A25 introduces)
[ -f "$TEST_REPO_ROOT/lib/model-record.sh" ] || fail "S191/AC10 — lib/model-record.sh does not exist"

test_done

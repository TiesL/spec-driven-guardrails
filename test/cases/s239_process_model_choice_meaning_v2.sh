#!/usr/bin/env bash
# S239 — process-model-choice moves to meaning version 3 (the score table drives the choice, #735; v2 was #424), quality-review-before-merge to 5, each exactly once; process-multi-agent-roles is now v5 (#1169); this repo's own rows re-confirm; adopters answered under the old version are re-surfaced.
# Covers: F9, F26, F39, F87
#
# Amended by #735 (A97, Meaning versions: "process-model-choice and quality-review-before-merge move up one version each, once, in #735's PR"): the versions are 3 and 5, the
# "Yes means" text states the table rule instead of the model-alone floor, and an adopter answered at v2 is re-surfaced. This repo's own WORKFLOW-ADOPTION.md rows
# are not asserted at one version (the design does not say whether #735's PR re-confirms them: the maintainer's adoption decision); either the old or the new suffix passes.
# Amended by #1047 (Decision 59 = B; A96 addendum 1 Decision 8): process-model-choice moves 3 to 4 (the Review provider order) and its Meaning version note
# cites #1047; quality-review-before-merge stays 5. The own-row arm widens by one version, (meaning v2), v3 or v4, so the maintainer's later re-confirmation
# stays green; adopters answered under v1, v2 or v3 are re-surfaced as now v4, and a (meaning v4) row is quiet.
# Issue #424 (V3; A33a), AC4. The adoption-registry rule (#254) counts a
# removed obligation as material, so `process-model-choice` (whose "Yes means"
# said every stage records "which model/effort") bumps from the absent
# version (= 1) to 2, and `quality-review-before-merge` from 3 to 4 (S191
# pins its text). Both move once, in this slice. `process-multi-agent-roles`
# retains the v2 #427 guard and carries v4 for #645/#646 while retaining v3 stage selection and epic inheritance (amended by #1169: now v5, for the Reviewer
# security checklist, A146 addendum 2). Each "Yes means" states that the floor is judged
# on the model and effort is neither chosen nor checked, with the revisit
# trigger "when the dispatch tool gains an effort parameter". Seam: CHANGES.md
# and WORKFLOW-ADOPTION.md as text, and pending-changes.sh run on fixture
# projects (re-surfacing, S141's mechanism).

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
adoption="$TEST_REPO_ROOT/WORKFLOW-ADOPTION.md"
sandbox_create
trap sandbox_destroy EXIT

# ===== each row moves once ==================================================
[ "$(changes_meaning_version quality-review-before-merge "$changes")" = "5" ] \
  || fail "S239/#735 — quality-review-before-merge must be at Meaning version 5 (one up from #424's 4), got '$(changes_meaning_version quality-review-before-merge "$changes")'"
[ "$(changes_meaning_version process-model-choice "$changes")" = "4" ] \
  || fail "S239/#1047 — process-model-choice must be at Meaning version 4 (#735's 3, moved once more by #1047, Decision 59), got '$(changes_meaning_version process-model-choice "$changes")'"
pmar="$(changes_meaning_version process-multi-agent-roles "$changes")"
[ "$pmar" = 5 ] || fail "S239 — multi-agent meaning must now be v5 (#1169)"

# ===== the process-model-choice entry =======================================
entry="$(awk -v id="process-model-choice" '
  $0 == "## " id { inside = 1; next }
  inside && /^## / { exit }
  inside { print }
' "$changes")"
[ -n "$entry" ] || { fail "S239 — no CHANGES.md entry for process-model-choice"; test_done; }
tmp_entry="$(mktemp "${TMPDIR:-/tmp}/s239.XXXXXX")"
tmp_yes="$(mktemp "${TMPDIR:-/tmp}/s239.XXXXXX")"
trap 'rm -f "$tmp_entry" "$tmp_yes"; sandbox_destroy' EXIT
printf '%s\n' "$entry" > "$tmp_entry"
awk '/^- \*\*Yes means:\*\*/ { f = 1 } f && /^- \*\*/ && !/^- \*\*Yes means:\*\*/ { exit } f { print }' "$tmp_entry" | LC_ALL=C tr '\n' ' ' | LC_ALL=C tr -s ' ' > "$tmp_yes"
[ -s "$tmp_yes" ] || fail "S239 — the process-model-choice entry has no '- **Yes means:**' field"

grep -qE '\*\*Meaning version:\*\*[[:space:]]*4' <<<"$entry" || fail "S239/#1047 — the Meaning version field does not start with 4"
mv_note="$(awk '/^- \*\*Meaning version:\*\*/ { f = 1; print; next } f && /^- \*\*/ { exit } f { print }' <<<"$entry")"
grep -q '#1047' <<<"$mv_note" \
  || fail "S239/#1047 — the Meaning version note does not cite #1047 (why the version moved to 4)"
grep -qiE 'score' <<<"$entry" && grep -qiE 'table' <<<"$entry" || fail "S239/#735 — the Meaning version note must say that the score table drives the choice"
para_has_all "$tmp_yes" 'floor' 'score' 'table' 'cost' \
  || fail "S239/#735 — 'Yes means' must say the floor is stated as a score against the maintainer's table, with cost among the choices that clear it"
! grep -qiE 'neither chosen nor checked|judged on the model( alone)?[ ,.:]|same model at (a )?lower effort meets|never a model name or tier' "$tmp_yes" \
  || fail "S239/#735 — 'Yes means' still states the model-alone rule or the qualitative-only rule: $(cut -c1-200 "$tmp_yes")"
para_has_all "$tmp_yes" 'records? which model' \
  || fail "S239/AC4 — 'Yes means' must still say every stage records which model was used"
# the unchanged parts of the rule
for must in 'own demands' 'cheapest'; do
  grep -qiF -- "$must" "$tmp_yes" || fail "S239/AC4 — the rest of 'Yes means' must be unchanged: '$must' is gone"
done
test_source_match -qE '\*\*Reaches session:\*\*.*gate: *skills/pre-merge-review/model-record-gate\.sh' <<<"$entry" \
  || fail "S239/AC4 — Reaches session must still name the model-record gate"

# ===== this repo's own adoption rows re-confirm at the new versions ===========
row_pmc="$(grep -E '^\| *process-model-choice *\|' "$adoption")"
[ -n "$row_pmc" ] || fail "S239/AC4 — WORKFLOW-ADOPTION.md has no process-model-choice row"
last="$(printf '%s' "$row_pmc" | grep -oE '\(meaning v[0-9]+\)' | tail -1)"
case "$last" in "(meaning v2)" | "(meaning v3)" | "(meaning v4)") : ;; *) fail "S239/AC4 — this repo's own process-model-choice row must end with (meaning v2) or, once re-confirmed for #735, (meaning v3), or for #1047, (meaning v4), got '${last:-none}'" ;; esac
case "$row_pmc" in *"#424"*) : ;; *) fail "S239/AC4 — the re-confirmed process-model-choice row must say why (cite #424)" ;; esac
row_qrbm="$(grep -E '^\| *quality-review-before-merge *\|' "$adoption")"
last="$(printf '%s' "$row_qrbm" | grep -oE '\(meaning v[0-9]+\)' | tail -1)"
case "$last" in "(meaning v4)" | "(meaning v5)") : ;; *) fail "S239/AC4 — this repo's own quality-review-before-merge row must end with (meaning v4) or, once re-confirmed for #735, (meaning v5), got '${last:-none}'" ;; esac
# #427 reconfirms the multi-agent row at v2
row_pmar="$(grep -E '^\| *process-multi-agent-roles *\|' "$adoption")"
grep -qE '\(meaning v2\)' <<<"$row_pmar" || fail "S239/AC4 — process-multi-agent-roles must be re-confirmed at v2 (#427)"

# ===== adopters answered under the old version are re-surfaced ================
resurface() { # label, notes, expect-substring-or-QUIET
  local label="$1" notes="$2" want="$3" project out
  project="$(fresh_project "$label")"
  git -C "$project" commit -q --allow-empty -m start
  cat > "$project/WORKFLOW-ADOPTION.md" <<EOF2
# Adoption of shared workflow changes

| Change | Answer | Date | Notes |
|---|---|---|---|
| process-model-choice | yes | 2026-09-16 | $notes |
EOF2
  out="$("$TEST_REPO_ROOT/pending-changes.sh" "$project" 2>&1)"
  # only the lines about this row, so a failure message stays short
  out="$(grep -E 'process-model-choice|meaning has changed' <<<"$out" || true)"
  if [ "$want" = QUIET ]; then
    case "$out" in
      *"process-model-choice"*) fail "S239 $label — a row re-confirmed at (meaning v4) must stay quiet, got: $out" ;;
    esac
  else
    case "$out" in
      *"process-model-choice"*"$want"*) : ;;
      *) fail "S239 $label — expected a re-surfacing notice containing '$want', got: $out" ;;
    esac
    case "$out" in
      *"meaning has changed"*) : ;;
      *) fail "S239 $label — the row must be in the 'meaning has changed' block, got: $out" ;;
    esac
    if grep -qE '^  - process-model-choice — Does this project apply' <<<"$out"; then
      fail "S239 $label — a re-surfaced row wrongly appeared in the never-answered list"
    fi
  fi
}
resurface answered-v1 "answered under the first text" "answered under meaning v1, now v4"
resurface answered-v1-marked "re-confirmed (meaning v1)" "answered under meaning v1, now v4"
resurface answered-v2 "re-confirmed for #424 (meaning v2)" "answered under meaning v2, now v4"
resurface answered-v3 "re-confirmed for #735 (meaning v3)" "answered under meaning v3, now v4"
resurface reconfirmed-v4 "re-confirmed for #1047 (meaning v4)" QUIET

test_done

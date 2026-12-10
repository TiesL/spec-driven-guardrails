#!/usr/bin/env bash
# S190 — compliance-evidence.sh gate 2 reports the Review floor honestly:
# since #735 the floor is the tracked score table, read through lib/model-scores.sh
# and the id mapping: a pair whose Review row scores at least the Implementation row
# is evidenced, a lower one is not-evidenced, any lookup gap is indeterminate;
# legacy effort and same-model-exception attributes are read without error and
# ignored (only launch-effort selects a row).
# Covers: F39, F87, F88
#
# Amended by #699 (A97 addendum 6, section 11; F88): a pair on one table model is
# not-evidenced (`same model`), so an arm whose purpose is "the legacy effort or
# the legacy exception changes nothing" now uses Implementation claude-sonnet-5
# (40) and Review claude-opus-5 (50), and an arm that relied on the same model
# passing is a `same model` arm (not-evidenced, the evidence says `same model`).
#
# Amended by #735 (A97): the model-alone verdicts (same model evidenced, different
# models unverifiable-from-artifacts) are replaced by the table verdicts, run from a
# sandbox clone with a FIXTURE table and mapping (test/fixtures/model-score-helpers.sh).
# Every marker here carries launch-effort="high" (D2-ii: a Review without one is a gap, S977), and
# the fixture maps claude-sonnet-5 to a 40-at-high model and claude-opus-5 to a
# 50-at-high model. The new verdicts are S977's; this file keeps its own arms.
#
# Issue #392, R2/R3, AC4/AC5/AC6, A24/A25 and the human decisions of
# 2026-10-03. Seam: the collector's table (gate 2's row: status + evidence
# cell) for PR 279, against a recording fake gh (compliance-evidence-
# fixture.sh). The AC1 worked example and the pre-existing #302/#336 arms
# (S150, updated for #424) cover the exact evidence wording; this file pins
# verdicts and the few phrases that must not read as a verified capability.
# Issue #424 (V3, A33/A33a) removed the effort branch of gate 2 and the
# effort from the inter-issue conflict key: the cases below that used to pin
# an effort verdict now pin the model-only one.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

script="$TEST_REPO_ROOT/compliance-evidence.sh"
[ -x "$script" ] || { fail "S190 — compliance-evidence.sh is missing or not executable"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"
clone="$(ms_clone s190clone)"
script="$clone/compliance-evidence.sh"
# shellcheck source-path=SCRIPTDIR/..
# shellcheck source=../compliance-evidence-fixture.sh
. "$(dirname "${BASH_SOURCE[0]}")/../compliance-evidence-fixture.sh"

SHA="cccccccccccccccccccccccccccccccccccccccc"

# emit <body-var-name>: the fake-gh lines that print each marker of a
# newline-separated list as a TEXT record, or fail when the list is FAIL.
emit() {
  local list="$1" m
  if [ "$list" = "FAIL" ]; then
    printf '    echo "simulated failure" >&2\n    exit 1 ;;\n'
    return
  fi
  if [ -n "$list" ]; then
    while IFS= read -r m; do
      [ -n "$m" ] && printf "    printf 'TEXT\\\\t%%s\\\\n' '%s'\n" "$m"
    done <<<"$list"
  fi
  printf '    exit 0 ;;\n'
}

# ce <title> <pr-comment markers|FAIL> <issue-265 markers|FAIL> [<issue-266 markers|FAIL>]
# Runs the collector; sets ce_out.
ce() {
  local title="$1" prc="$2" c265="$3" c266="${4-}"
  {
    echo 'case "$*" in'
    echo '  __CALL_A__)'
    printf "    printf 'HEAD\\\\t%s\\\\n'\n" "$SHA"
    echo "    printf 'STATE\\tOPEN\\n'"
    printf "    printf 'TITLE\\\\t%%s\\\\n' '%s'\n" "$title"
    echo "    printf 'TEXT\\t\\n'"
    echo '    exit 0 ;;'
    echo '  __CALL_A_COMMENTS__)'
    emit "$prc"
    echo '  __CALL_A_REVIEWS__)'
    echo "    printf ''"
    echo '    exit 0 ;;'
    echo '  __CALL_B__)'
    printf "    printf 'check\\\\tSUCCESS\\\\tpass\\\\n'\n"
    echo '    exit 0 ;;'
    echo '  __CALL_C265__)'
    emit "$c265"
    if [ -n "$c266" ]; then
      echo '  __CALL_C266__)'
      emit "$c266"
    fi
    echo 'esac'
    echo 'exit 1'
  } | run_build_fake_gh "$SHA"
  local bin
  bin="$(cat "$FAKEGH_OUT")"
  ce_out="$(PATH="$bin:$PATH" "$script" 279 2>/dev/null)"
}

mk() { # stage model legacy-effort [extra]: a legacy effort (ignored) and launch-effort high (#735)
  printf '<!-- model-record: stage=%s model="%s" effort="%s" launch-effort="high"%s -->' "$1" "$2" "$3" "${4:+ $4}"
}
FB='floor-basis="stronger model, the diff is a mechanical rename"'

# check <label> <want status> <pr comment markers> [issue265 [issue266 [title]]]
check() {
  local label="$1" want="$2" prc="$3" c265="${4-}" c266="${5-}" title="${6:-Closes #265}"
  ce "$title" "$prc" "$c265" "$c266"
  assert_table_shape "S190 $label" "$ce_out"
  got="$(row_status "$ce_out" 2)"
  [ "$got" = "$want" ] || fail "S190 — $label: gate 2 should be '$want', got '$got' ($(row_evidence "$ce_out" 2))"
}

nl=$'\n'
impl_m="$(mk Implementation claude-sonnet-5 medium)"

# ===== #699: the same model is not-evidenced, whatever the legacy effort ====
same_model() { # <label> <markers>: not-evidenced, and the evidence says same model
  check "$1" not-evidenced "$2"
  case "$(row_evidence "$ce_out" 2)" in *"same model"*) : ;; *) fail "S190/#699 — $1: the evidence must say 'same model', got: $(row_evidence "$ce_out" 2)" ;; esac
}
same_model "same model, equal legacy effort" "$impl_m$nl$(mk Review claude-sonnet-5 medium "$FB")"
same_model "same model, Review higher legacy effort" "$impl_m$nl$(mk Review claude-sonnet-5 high "$FB")"
same_model "same model, Review LOWER legacy effort" "$impl_m$nl$(mk Review claude-sonnet-5 low "$FB")"
# ===== the legacy effort changes nothing on a passing pair (40 against 50) ====
check "Lo to Hi, equal legacy effort" evidenced "$impl_m$nl$(mk Review claude-opus-5 medium "$FB")"
check "Lo to Hi, Review higher legacy effort" evidenced "$impl_m$nl$(mk Review claude-opus-5 high "$FB")"
check "Lo to Hi, Review LOWER legacy effort (the old not-evidenced case)" evidenced "$impl_m$nl$(mk Review claude-opus-5 low "$FB")"
ev="$(row_evidence "$ce_out" 2)"
# the basis is named: the model-only floor on self-reported model strings
BT='`'
for need in "Fixture Beta" 40; do
  grep -qF -- "$need" <<<"$ev" || fail "S190/#735 — the evidenced basis must quote the table row and score ('$need'), got: $ev"
done
case "$ev" in
  *"model alone"*) fail "S190/#735 — the basis must not describe the old model-alone floor, got: $ev" ;;
esac
case "$ev" in
  *"${BT}low${BT}"* | *"${BT}medium${BT}"* | *"Review effort"* | *"Implementation effort"*) fail "S190 — gate 2's evidence must quote no recorded effort (#424), got: $ev" ;;
esac
# #735: ids are compared through the mapping only; label styles that normalize_model folded together are unmapped ids now
check "label styles that are not in the mapping: a gap, never a pass" indeterminate "$(mk Implementation claude-sonnet-5-20260101 high)$nl$(mk Review 'Sonnet 5' medium "$FB")"
case "$(row_evidence "$ce_out" 2)" in *id-unmapped*) : ;; *) fail "S190/#735 — the gap code id-unmapped must be quoted, got: $(row_evidence "$ce_out" 2)" ;; esac
check "effort values are not compared (HIGH vs Low)" evidenced "$(mk Implementation claude-sonnet-5 HIGH)$nl$(mk Review claude-opus-5 Low "$FB")"
# markers with NO legacy effort attribute (what the emitter prints from #424 on), plus launch-effort
mkn() { printf '<!-- model-record: stage=%s model="%s" launch-effort="high"%s -->' "$1" "$2" "${3:+ $3}"; }
same_model "same model, no legacy effort attribute on either marker" "$(mkn Implementation claude-sonnet-5)$nl$(mkn Review claude-sonnet-5 "$FB")"
check "different models, no legacy effort attribute: the table decides (50 against 40)" evidenced "$(mkn Implementation claude-sonnet-5)$nl$(mkn Review claude-opus-5 "$FB")"

# ===== different models: the table decides (#735, A97) =====================
for pair in "low high" "high low" "medium medium"; do
  ri="${pair% *}"; rr="${pair#* }"
  check "different models, a higher Review row (legacy Implementation $ri, Review $rr)" evidenced \
    "$(mk Implementation claude-sonnet-5 "$ri")$nl$(mk Review claude-opus-5 "$rr" "$FB")"
done
ev="$(row_evidence "$ce_out" 2)"
for need in "Fixture Beta" "Fixture Alpha" 40 50; do
  grep -qF -- "$need" <<<"$ev" || fail "S190/#735 — the evidence must quote both rows and both scores ('$need'), got: $ev" 
done
check "different models, a LOWER Review row" not-evidenced \
  "$(mk Implementation claude-opus-5 high)$nl$(mk Review claude-sonnet-5 high "$FB")"
for need in "Fixture Alpha" "Fixture Beta" 50 40; do
  grep -qF -- "$need" <<<"$(row_evidence "$ce_out" 2)" || fail "S190/#735 — the not-evidenced reason must quote both rows and both scores ('$need'), got: $(row_evidence "$ce_out" 2)"
done
check "different models without floor-basis: the verdict does not read it" evidenced \
  "$(mk Implementation claude-sonnet-5 medium)$nl$(mk Review claude-opus-5 medium)"
# #953 AC11: keep the evidence identical and add only the exact alias
# mapping in this case's clone. The legacy id has no score on its own.
alias_pair="$impl_m$nl$(mk Review opus low "$FB")"
check "historic alias without an exact mapping" indeterminate "$alias_pair"
alias_evidence="$(row_evidence "$ce_out" 2)"
for needle in id-unmapped opus; do
  grep -qF "$needle" <<<"$alias_evidence" || fail "S190/#953 — unmapped alias evidence must name $needle, got: $alias_evidence"
done
printf 'opus\tFixture Alpha\n' >>"$clone/$MS_MAP_REL"
check "the same historic alias with an exact mapping" evidenced "$alias_pair"
case "$(row_evidence "$ce_out" 2)" in *"Fixture Alpha"*50*) : ;; *) fail "S190/#953 — the alias must resolve to Fixture Alpha's score 50, got: $(row_evidence "$ce_out" 2)" ;; esac

# ===== quoted unknown / missing legacy effort on a passing pair (#699: Lo to Hi) ==========
# Well-formed optional effort is ignored; unquoted effort is a near-miss.
check "Review effort session-default" evidenced "$impl_m$nl$(mk Review claude-opus-5 session-default "$FB")"
check "Review effort unknown" evidenced "$impl_m$nl$(mk Review claude-opus-5 unknown "$FB")"
check "Implementation effort unknown" evidenced "$(mk Implementation claude-sonnet-5 unknown)$nl$(mk Review claude-opus-5 high "$FB")"
check "Review legacy effort missing" evidenced "$impl_m$nl<!-- model-record: stage=Review model=\"claude-opus-5\" launch-effort=\"high\" $FB -->"
check "Implementation legacy effort missing" evidenced "<!-- model-record: stage=Implementation model=\"claude-sonnet-5\" launch-effort=\"high\" -->$nl$(mk Review claude-opus-5 high "$FB")"
check "Review effort unquoted: latest near-miss" indeterminate "$impl_m$nl<!-- model-record: stage=Review model=\"claude-sonnet-5\" effort=low $FB -->"
# and a missing legacy effort with DIFFERENT models is the table verdict (50 against 40)
check "different models, legacy effort missing on both" evidenced \
  "<!-- model-record: stage=Implementation model=\"claude-sonnet-5\" launch-effort=\"high\" -->$nl<!-- model-record: stage=Review model=\"claude-opus-5\" launch-effort=\"high\" $FB -->"
# the existing no-quoted-model branch is unchanged
check "unquoted model: indeterminate as before" indeterminate \
  "<!-- model-record: stage=Implementation model=claude-sonnet-5 effort=medium -->$nl$(mk Review claude-sonnet-5 medium "$FB")"
check "no Review marker: not-evidenced as before" not-evidenced "$impl_m"

# ===== Word-boundary attribute extraction ==================================
check "reviewer-model before required model: latest near-miss" indeterminate \
  "$impl_m$nl<!-- model-record: stage=Review reviewer-model=\"claude-opus-5\" model=\"claude-sonnet-5\" effort=\"low\" $FB -->"
# #699: model is Implementation's, so the pair is the same model; had reviewer-model replaced it, the pair would pass
same_model "valid order: reviewer-model never replaces model" \
  "$impl_m$nl<!-- model-record: stage=Review model=\"claude-sonnet-5\" reviewer-model=\"claude-opus-5\" effort=\"low\" launch-effort=\"high\" $FB -->"
same_model "peak-effort before effort: ignored, the same model is read" \
  "$impl_m$nl<!-- model-record: stage=Review model=\"claude-sonnet-5\" peak-effort=\"high\" effort=\"low\" launch-effort=\"high\" $FB -->"

# ===== AC5: legacy same-model-exception: ignored ===========================
# #699: the ignored exception never rescues a same-model pair
same_model "legacy exception plus lower legacy effort: ignored, the same model is not evidenced" \
  "$impl_m$nl$(mk Review claude-sonnet-5 low "$FB same-model-exception=\"only model available\"")"
same_model "legacy exception with an empty reason, equal effort" \
  "$impl_m$nl$(mk Review claude-sonnet-5 medium "$FB same-model-exception=\"\"")"
for exc in "" 'same-model-exception="x"'; do
  check "legacy exception on different models changes nothing ($exc): the table decides" evidenced \
    "$impl_m$nl$(mk Review claude-opus-5 medium "$FB $exc")"
done
ev="$(row_evidence "$ce_out" 2)"
case "$ev" in
  *same-model-exception*) fail "S190 — the table must not mention a same-model-exception any more, got: $ev" ;;
esac

# ===== inter-issue agreement on model and launch effort (#953 AC3) ====
# Two closing issues carry the Implementation marker (the PR carries none);
# the PR carries the Review marker.
two="Closes #265, closes #266"
rev="$(mk Review claude-opus-5 high "$FB")"   # #699: Lo to Hi, so the no-conflict arms are evidenced
# The launch efforts agree here. Which raw model id the score pair uses is
# not pinned in this arm, so it only asserts that no conflict is reported.
check_no_conflict() { # <label> <prc> <c265> <c266> <title>
  ce "$5" "$2" "$3" "$4"
  case "$(row_status "$ce_out" 2)" in evidenced | not-evidenced | indeterminate) : ;; *) fail "S190 — $1: unexpected status" ;; esac
  ! grep -qi 'conflict' <<<"$(row_evidence "$ce_out" 2)" || fail "S190 — $1: the evidence must report no conflict, got: $(row_evidence "$ce_out" 2)"
}
check_no_conflict "two issues, Implementation markers agree after normalization" \
  "$rev" "$(mk Implementation claude-sonnet-5 medium)" "$(mk Implementation Sonnet-5 medium)" "$two"
# Same model and launch effort, different legacy effort: no conflict.
check "two issues, same model but different legacy effort: NO conflict" evidenced \
  "$rev" "$(mk Implementation claude-sonnet-5 medium)" "$(mk Implementation claude-sonnet-5 high)" "$two"
check "two issues, same model but different legacy effort, order swapped: NO conflict" evidenced \
  "$rev" "$(mk Implementation claude-sonnet-5 high)" "$(mk Implementation claude-sonnet-5 medium)" "$two"
check "two issues, one marker with an effort and one without: NO conflict" evidenced \
  "$rev" "$(mk Implementation claude-sonnet-5 medium)" "$(mkn Implementation claude-sonnet-5)" "$two"
check "two issues, different models: conflict (unchanged)" indeterminate \
  "$rev" "$(mk Implementation claude-sonnet-5 medium)" "$(mk Implementation claude-opus-5 medium)" "$two"
# the same on the Review stage (Implementation on the PR)
check "two issues, Review markers differ in legacy effort only: NO conflict" evidenced \
  "$impl_m" "$(mk Review claude-opus-5 medium "$FB")" "$(mk Review claude-opus-5 high "$FB")" "$two"
# a conflict, when there is one, quotes no effort
check "two issues, different models: the conflict text names models, not efforts" indeterminate \
  "$rev" "$(mk Implementation claude-sonnet-5 medium)" "$(mk Implementation claude-opus-5 high)" "$two"
case "$(row_evidence "$ce_out" 2)" in
  *"(effort"*) fail "S190 — the conflict evidence must not quote an effort (#424), got: $(row_evidence "$ce_out" 2)" ;;
esac
# the PR's own marker still outranks an issue-side one (no conflict)
check "PR-side marker wins over an issue's planned marker (no conflict)" evidenced \
  "$impl_m$nl$(mk Review claude-opus-5 low "$FB")" "$(mk Review claude-opus-5 high "$FB")"
# a legacy exception on one of two otherwise equal issue markers is no disagreement
check "two issues, equal model, one legacy exception: no conflict" evidenced \
  "$impl_m" "$(mk Review claude-opus-5 medium "$FB same-model-exception=\"x\"")" "$(mk Review claude-opus-5 medium "$FB")" "$two"

# ===== AC6: the lookup-failure guard (#302/#336) still applies ============
# markers only on closing issue 265, the PR comments fetch fails: a
# superseding PR marker cannot be ruled out, whatever the legacy efforts
# (an unread marker must never produce a definite verdict either way).
both_low="$(mk Implementation claude-sonnet-5 medium)$nl$(mk Review claude-sonnet-5 low "$FB")"
both_eq="$(mk Implementation claude-sonnet-5 medium)$nl$(mk Review claude-sonnet-5 medium "$FB")"
check "PR comments fetch fails, issue markers lower effort" indeterminate FAIL "$both_low"
check "PR comments fetch fails, issue markers equal effort" indeterminate FAIL "$both_eq"
# two closing issues, one fetch fails, the markers come from the other
check "two issues, one fetch fails, lower effort" indeterminate "" "$both_low" FAIL "$two"
check "two issues, one fetch fails, equal effort" indeterminate "" "$both_eq" FAIL "$two"
# An unread closing issue may carry the newest candidate even when both
# readable PR markers agree; A37 requires uncertainty for either relationship.
check "one issue lookup fails, markers on the PR, lower legacy effort: latest authority unknown" indeterminate "$both_low" FAIL
check "one issue lookup fails, markers on the PR, equal effort: latest authority unknown" indeterminate "$both_eq" FAIL
check "one issue lookup fails, different models on the PR: latest authority unknown" indeterminate \
  "$(mk Implementation claude-sonnet-5 medium)$nl$(mk Review claude-opus-5 medium "$FB")" FAIL
# absent marker + failed lookup: indeterminate as before
check "Review marker absent and a lookup failed: indeterminate as before" indeterminate "$impl_m" FAIL

test_done

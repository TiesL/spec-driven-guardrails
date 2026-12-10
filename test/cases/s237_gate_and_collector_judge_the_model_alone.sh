#!/usr/bin/env bash
# S237 — the gate and the collector read the score table and ignore legacy effort, including in inter-issue comparisons.
# Covers: F39, F40, F87, F88
#
# Amended by #735 (A95, A97): the model-alone verdicts are replaced by the table verdicts. The gate and the collector run from a sandbox clone with a FIXTURE table and mapping
# (test/fixtures/model-score-helpers.sh); every marker carries launch-effort="high" (D2-ii: a Review without one is a gap, S977). The fixture maps claude-sonnet-5 to a 40-at-high model and
# claude-opus-5 to a 50-at-high model: the "different models" arms are a pass now (the table decides; S977 and S976 own the matrix). What this file keeps: legacy
# effort attributes are read without error and never interpreted (AC2, AC6), and gate 1 reads presence and model only.
# #953 AC3 adds launch-effort to the collector's existing normalized-model key (S977).
#
# Issue #424 (V3; A33 as amended by A33a), AC2, AC3, AC6. One PR, read by both
# scripts (the gate against a data-driven fake gh, the collector against a
# recording fake gh), with LEGACY `effort` attributes in the markers (this
# repo's own pipeline still emits `effort="unknown"`, and 395 live markers
# carry one): they are read without error and never interpreted.
#   AC2: same model, legacy efforts low (Review) and high (Implementation):
#        the gate prints no effort line (no line at all), and collector gate 2
#        is `evidenced`, its basis named as the model-only floor on
#        self-reported model strings.
#   AC3: different models with a floor-basis: gate 2 is
#        `unverifiable-from-artifacts` and quotes the floor-basis, whatever
#        the efforts (or none).
#   AC6: two closing issues whose Implementation markers name the same model
#        with different legacy efforts: no conflict; gate 1 reads presence and
#        model only (a marker with an odd, empty or missing effort is still a
#        recorded stage). A conflict between DIFFERENT models still names
#        the models only.
# The two gate rows' labels no longer say effort (exact text pinned here and in
# S150's worked example). Seam: the gate's stdout and the collector's table.
#
# Amended by #699 (A97 addendum 6, section 11; F88): a pair on one table model is
# `floor not met: ... same model` (gate) and not-evidenced (gate 2). The AC2 arms
# keep their purpose (a legacy effort is never interpreted) on Implementation
# claude-sonnet-5 (40) and Review claude-opus-5 (50), and the same model with
# legacy efforts low and high is one `same model` arm, whatever the efforts.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"

command -v jq >/dev/null 2>&1 || { fail "S237 — jq is needed by the fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
rf_gate_setup
rf_out=""
rf_status=0 # set by rf_gate "$RF_PLAIN" "$gate"
# shellcheck source-path=SCRIPTDIR/..
# shellcheck source=../compliance-evidence-fixture.sh
. "$(dirname "${BASH_SOURCE[0]}")/../compliance-evidence-fixture.sh"
script="$TEST_REPO_ROOT/compliance-evidence.sh"
export CE_ID=S237
ce_out=""
# shellcheck source=../fixtures/ce-review-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/ce-review-helpers.sh"
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"
clone="$(ms_clone s237clone)"
gate="$clone/skills/pre-merge-review/model-record-gate.sh"
script="$clone/compliance-evidence.sh"
# #735: every marker carries launch-effort="high" next to the legacy attribute under test
marker() { printf '<!-- model-record: stage=%s model="%s" effort="%s" launch-effort="high"%s -->' "$1" "$2" "$3" "${4:+ $4}"; }
marker_ne() { printf '<!-- model-record: stage=%s model="%s" launch-effort="high"%s -->' "$1" "$2" "${3:+ $3}"; }
mk() { printf '<!-- model-record: stage=%s model="%s" effort="%s" launch-effort="high"%s -->' "$1" "$2" "$3" "${4:+ $4}"; }
check_no_conflict() { # <label> <prc> <c265> <c266> <title>
  ce "$5" "$2" "$3" "$4"
  case "$(row_status "$ce_out" 2)" in evidenced | not-evidenced | indeterminate) : ;; *) fail "S237 — $1: unexpected status" ;; esac
  ! grep -qi 'conflict' <<<"$(row_evidence "$ce_out" 2)" || fail "S237 — $1: the evidence must report no conflict, got: $(row_evidence "$ce_out" 2)"
}

nl=$'\n'
BT='`'
M="claude-sonnet-5"
O="claude-opus-5"
FBX='floor-basis="stronger model, the diff is a mechanical rename"'

# ===== AC2: legacy efforts low vs high, on a passing pair (#699: Lo to Hi) ===
# the gate: no output at all, and in particular no line that mentions effort
rf_data "$(marker Implementation "$M" high)" "$(marker Review "$O" low "$FBX")"
rf_gate "$RF_PLAIN" "$gate"
[ "$rf_status" -eq 0 ] || fail "S237 AC2 gate — exit $rf_status"
[ -z "$rf_out" ] || fail "S237 AC2 gate — Review at legacy effort low vs Implementation at high, a passing pair: expected no output (no effort line), got: '$rf_out'"
! grep -qi 'effort' <<<"$rf_out" || fail "S237 AC2 gate — no line may mention effort, got: '$rf_out'"
# #699: the same model with those legacy efforts is one same-model finding, and names no effort
rf_data "$(marker Implementation "$M" high)" "$(marker Review "$M" low "$FBX")"
rf_gate "$RF_PLAIN" "$gate"
[ "$(rf_findings)" -eq 1 ] && grep -qE -- '^model-record: stage=Review floor not met: .*: same model$' <<<"$rf_out" \
  || fail "S237 AC2 gate — the same model at legacy efforts low and high: exactly one 'floor not met: ... same model' finding, got: '$rf_out'"
! grep -qi 'effort' <<<"$rf_out" || fail "S237 AC2 gate — no line may mention effort, got: '$rf_out'"
check "AC2 same model, legacy efforts low and high: same model" not-evidenced "$(mk Implementation "$M" high)$nl$(mk Review "$M" low "$FBX")"
grep -qF 'same model' <<<"$(row_evidence "$ce_out" 2)" || fail "S237 AC2 collector — the same-model verdict must say 'same model', got: $(row_evidence "$ce_out" 2)"

# the collector: gate 2 evidenced, basis named
check "AC2 Lo to Hi, legacy efforts low and high" evidenced "$(mk Implementation "$M" high)$nl$(mk Review "$O" low "$FBX")"
ev="$(row_evidence "$ce_out" 2)"
for need in "Fixture Beta" 40; do
  grep -qF -- "$need" <<<"$ev" || fail "S237 AC2 collector — the evidence must quote the table row and score ('$need'), got: $ev"
done
grep -qiE 'model alone|model-only|only on the model' <<<"$ev" && fail "S237 AC2 collector — the old model-alone basis must be gone, got: $ev"
case "$ev" in
  *"${BT}low${BT}"* | *"${BT}high${BT}"* | *"effort ${BT}"*) fail "S237 AC2 collector — the evidence must quote no recorded effort, got: $ev" ;;
esac
# the same verdict whatever the efforts are, or if there are none, or if they are odd
for pair in "high low" "low low" "medium high" "unknown unknown" "session-default high" "max low"; do
  ri="${pair% *}"; rr="${pair#* }"
  check "AC2 Lo to Hi (Implementation $ri, Review $rr)" evidenced "$(mk Implementation "$M" "$ri")$nl$(mk Review "$O" "$rr" "$FBX")"
done
check "AC2 Lo to Hi, no legacy effort attribute at all" evidenced \
  "<!-- model-record: stage=Implementation model=\"$M\" launch-effort=\"high\" -->$nl<!-- model-record: stage=Review model=\"$O\" launch-effort=\"high\" $FBX -->"
check "AC2 same model, unquoted effort on Review is syntax near-miss" indeterminate "$(mk Implementation "$M" high)$nl<!-- model-record: stage=Review model=\"$M\" effort=low $FBX -->"
check "AC2 Lo to Hi, empty legacy effort on Implementation" evidenced "<!-- model-record: stage=Implementation model=\"$M\" effort=\"\" launch-effort=\"high\" -->$nl$(mk Review "$O" low "$FBX")"
# the lookup-failure guard (#302/#336) is unchanged: an unread marker can still overturn the verdict
check "AC2 guard: PR comments fetch fails, markers on the issue" indeterminate FAIL "$(mk Implementation "$M" medium)$nl$(mk Review "$M" low "$FBX")"

# ===== AC3: different models are decided by the table (#735), whatever the legacy efforts =====
for pair in "low high" "high low" "unknown unknown"; do
  ri="${pair% *}"; rr="${pair#* }"
  check "AC3 different models, a higher Review row (legacy Implementation $ri, Review $rr)" evidenced "$(mk Implementation "$M" "$ri")$nl$(mk Review "$O" "$rr" "$FBX")"
  ev="$(row_evidence "$ce_out" 2)"
  for need in "Fixture Beta" "Fixture Alpha" 40 50; do
    grep -qF -- "$need" <<<"$ev" || fail "S237 AC3 — gate 2 must quote both rows and both scores ('$need'), got: $ev"
  done
done
check "AC3 different models, a LOWER Review row" not-evidenced "$(mk Implementation "$O" high)$nl$(mk Review "$M" high "$FBX")"
check "AC3 different models, no legacy effort attribute" evidenced \
  "<!-- model-record: stage=Implementation model=\"$M\" launch-effort=\"high\" -->$nl<!-- model-record: stage=Review model=\"$O\" launch-effort=\"high\" $FBX -->"
# the gate: a passing pair of different models is no finding, a failing one is exactly one
rf_data "$(marker Implementation "$M" high)" "$(marker Review "$O" low "$FBX")"
rf_gate "$RF_PLAIN" "$gate"
[ -z "$rf_out" ] || fail "S237 AC3 gate — a passing pair of different models: no finding, got: '$rf_out'"
rf_data "$(marker Implementation "$O" high)" "$(marker Review "$M" low "$FBX")"
rf_gate "$RF_PLAIN" "$gate"
not_met='^model-record: stage=Review floor not met: '
[ "$(rf_findings)" -eq 1 ] && grep -qE -- "$not_met" <<<"$rf_out" || fail "S237 AC3 gate — a failing pair: exactly one 'floor not met' finding, got: '$rf_out'"
! grep -qi 'effort' <<<"$(printf '%s' "$rf_out" | sed -E 's/launch-effort//g; s/\([^)]*\)//g')" || fail "S237 AC3 gate — no finding names a legacy effort comparison, got: '$rf_out'"

# ===== AC6: legacy effort is not in the conflict key, and gate 1 reads model only ===
two="Closes #265, closes #266"
rev="$(mk Review "$O" high "$FBX")"   # #699: Lo to Hi, so the no-conflict arms are evidenced
check "AC6 two issues, same model, different legacy efforts: no conflict" evidenced \
  "$rev" "$(mk Implementation "$M" low)" "$(mk Implementation "$M" high)" "$two"
ev="$(row_evidence "$ce_out" 2)"
! grep -qi 'conflict' <<<"$ev" || fail "S237 AC6 — no conflict may be reported for an effort-only difference, got: $ev"
check "AC6 two issues, same model, one effort and none" evidenced \
  "$rev" "$(mk Implementation "$M" low)" "<!-- model-record: stage=Implementation model=\"$M\" launch-effort=\"high\" -->" "$two"
check_no_conflict "AC6 two issues, same model with other label style, different efforts" \
  "$rev" "$(mk Implementation claude-sonnet-5 low)" "$(mk Implementation 'Sonnet 5' high)" "$two"
check "AC6 two issues, different models: conflict, models only" indeterminate \
  "$rev" "$(mk Implementation "$M" low)" "$(mk Implementation "$O" high)" "$two"
ev="$(row_evidence "$ce_out" 2)"
case "$ev" in
  *"$M"*"$O"* | *"$O"*"$M"*) : ;;
  *) fail "S237 AC6 — the model conflict must name both models, got: $ev" ;;
esac
case "$ev" in
  *"(effort"*) fail "S237 AC6 — the model conflict must not quote an effort, got: $ev" ;;
esac
# gate 1 (row 1): presence and model only
ce "Closes #265" "$(mk Planning "$M" low)$nl$(mk Test "$M" high)$nl$(mk Implementation "$M" medium)" "$(mk Discovery "$M" unknown)"
assert_table_shape "S237 gate 1 baseline" "$ce_out"
[ "$(row_status "$ce_out" 1)" = "evidenced" ] || fail "S237 AC6 gate 1 — four stages recorded (Discovery on the issue): expected evidenced, got '$(row_status "$ce_out" 1)' ($(row_evidence "$ce_out" 1))"
ce "Closes #265" "<!-- model-record: stage=Planning model=\"$M\" -->$nl<!-- model-record: stage=Test model=\"$M\" effort=\"\" -->$nl<!-- model-record: stage=Implementation model=\"$M\" effort=high -->" "<!-- model-record: stage=Discovery model=\"$M\" effort=\"unknown\" -->"
[ "$(row_status "$ce_out" 1)" = "indeterminate" ] || fail "S237 AC6 gate 1 — unquoted legacy effort is syntax near-miss: expected indeterminate, got '$(row_status "$ce_out" 1)' ($(row_evidence "$ce_out" 1))"
case "$(row_evidence "$ce_out" 1)" in
  *stage=Implementation*near-miss*) :;;
  *) fail "S237 AC6 gate 1 — unquoted effort must be named as unreadable syntax";;
esac
# the gate (script): a stage marker with no effort is complete
rf_data "$(marker_ne Implementation "$M")" "$(marker_ne Review "$O" "$FBX")"   # #699: Lo to Hi
rf_gate "$RF_PLAIN" "$gate"
[ -z "$rf_out" ] || fail "S237 AC6 gate — markers without a legacy effort (the emitter's output) must give no finding, got: '$rf_out'"

# #953: the same compatibility branch holds when Review is the disputed stage.
check "AC6 two Review records with differing legacy efforts and equal launch efforts" evidenced \
  "$(mk Implementation "$M" high)" "$(mk Review "$O" low "$FBX")" "$(mk Review "$O" max "$FBX")" "$two"

# ===== the two model rows: gate 1's label is unchanged; gate 2's label no longer describes the old floor =====
ce "Closes #265" "$(mk Implementation "$M" medium)$nl$(mk Review "$M" medium "$FBX")" ""
lbl1="$(printf '%s\n' "$ce_out" | sed -n '3p' | sed -E 's/^\| (.*) \| ([a-z-]+) \| (.*) \|$/\1/')"
lbl2="$(printf '%s\n' "$ce_out" | sed -n '4p' | sed -E 's/^\| (.*) \| ([a-z-]+) \| (.*) \|$/\1/')"
[ "$lbl1" = "$GATE1" ] || fail "S237 labels — row 1 must read '$GATE1', got '$lbl1'"
case "$lbl2" in
  Review*Implementation*) : ;;
  *) fail "S237 labels — row 2 must still be the Review against Implementation row, got '$lbl2'" ;;
esac
case "$lbl2" in
  *"model alone"* | *"not machine-checked"* | *"recorded judgment"*) fail "S237 labels — row 2 must not describe the old model-alone floor, got '$lbl2'" ;;
esac
case "$lbl1$lbl2" in
  *[Ee]ffort*) fail "S237 labels — the model rows must not name effort" ;;
esac

test_done

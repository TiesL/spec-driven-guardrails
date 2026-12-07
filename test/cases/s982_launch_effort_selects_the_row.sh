#!/usr/bin/env bash
# S982 — only `launch-effort` selects a table row: the gate and the collector read it, never the legacy `effort` attribute, and a value that is not a table label is a gap.
# Covers: F87, F88
#
# Issue #735 AC2 (A95, Effort: Carrier; A33 keeps `effort` and `--effort` ignored). Seam: `model-record-gate.sh 246` and `compliance-evidence.sh 279` from
# SANDBOX CLONES holding the FIXTURE table and mapping (S976, S977). Either both sides carry `launch-effort`, or the arm compares two bundles
# that differ only in a legacy attribute, or (D2-ii) a side carries only a legacy `effort`: an author
# then counts at its model's highest row, a Review is `effort-unrecorded`.
# Amended by #699 (A97 addendum 6; F88): one table model on both sides is `same
# model` whatever the rows, so the arms where the launch effort picks the row use
# two models (beta-1: max 45, high 40, low 20; alpha-1: max 60, high 50, low 30),
# and the same model at a higher launch effort is a `same model` arm.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"

command -v jq >/dev/null 2>&1 || { fail "S982 — jq is needed by the fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
rf_gate_setup
rf_out=""
rf_status=0 # set by rf_gate
# shellcheck source-path=SCRIPTDIR/..
# shellcheck source=../compliance-evidence-fixture.sh
. "$(dirname "${BASH_SOURCE[0]}")/../compliance-evidence-fixture.sh"
clone="$(ms_clone s982clone)"
gate="$clone/skills/pre-merge-review/model-record-gate.sh"
script="$clone/compliance-evidence.sh"
export CE_ID=S982
ce_out=""
# shellcheck source=../fixtures/ce-review-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/ce-review-helpers.sh"
nl=$'\n'

m() { # <Stage> <id> <attrs after model, verbatim>
  printf '<!-- model-record: stage=%s model="%s" %s -->' "$1" "$2" "$3"
}
gate_out() { # <impl marker> <review marker>
  rf_data "$1" "$2"
  rf_gate "$RF_PLAIN" "$gate"
}
ev() { row_evidence "$ce_out" 2; }

# --- the launch effort picks the row on each side ---------------------------------
gate_out "$(m Implementation beta-1 'launch-effort="low"')" "$(m Review alpha-1 "launch-effort=\"low\" $FB")"
[ -z "$rf_out" ] || fail "S982 gate — Implementation beta-1 at low (20), Review alpha-1 at low (30): a pass, got: '$rf_out'"
gate_out "$(m Implementation beta-1 'launch-effort="max"')" "$(m Review alpha-1 "launch-effort=\"low\" $FB")"
grep -q 'floor not met' <<<"$rf_out" && grep -qF 45 <<<"$rf_out" || fail "S982 gate — Implementation beta-1 at max (45), Review alpha-1 at low (30): floor not met at the launch-effort row, got: '$rf_out'"
check "collector: the Review's launch effort max" evidenced "$(m Implementation beta-1 'launch-effort="high"')$nl$(m Review alpha-1 "launch-effort=\"max\" $FB")"
check "collector: the Review's launch effort low" not-evidenced "$(m Implementation beta-1 'launch-effort="high"')$nl$(m Review alpha-1 "launch-effort=\"low\" $FB")"
# #699: a higher launch effort never makes the same model pass
gate_out "$(m Implementation alpha-1 'launch-effort="low"')" "$(m Review alpha-1 "launch-effort=\"max\" $FB")"
grep -qE 'floor not met: .*: same model$' <<<"$rf_out" || fail "S982 gate — Implementation at low (30), Review on the same model at max (60): same model, got: '$rf_out'"
check "collector: the same model at a higher launch effort" not-evidenced "$(m Implementation alpha-1 'launch-effort="low"')$nl$(m Review alpha-1 "launch-effort=\"max\" $FB")"

# --- the legacy effort never selects, and never changes a verdict -----------------
gate_out "$(m Implementation alpha-1 'launch-effort="high"')" "$(m Review beta-1 "launch-effort=\"high\" $FB")"
plain_gate="$rf_out"
gate_out "$(m Implementation alpha-1 'effort="low" launch-effort="high"')" "$(m Review beta-1 "effort=\"max\" launch-effort=\"high\" $FB")"
[ "$rf_out" = "$plain_gate" ] || fail "S982 gate — a legacy effort must not change the output: '$plain_gate' against '$rf_out'"
grep -qF 'floor not met' <<<"$rf_out" && grep -qF 40 <<<"$rf_out" || fail "S982 gate — the rows are the launch-effort ones (50 against 40), got: '$rf_out'"
check "collector: a legacy effort does not change the verdict" not-evidenced \
  "$(m Implementation alpha-1 'effort="low" launch-effort="high"')$nl$(m Review beta-1 "effort=\"max\" launch-effort=\"high\" $FB")"
plain_ev="$(ev)"
check "collector: the same bundle without legacy efforts" not-evidenced "$(m Implementation alpha-1 'launch-effort="high"')$nl$(m Review beta-1 "launch-effort=\"high\" $FB")"
[ "$(ev)" = "$plain_ev" ] || fail "S982 collector — the evidence must not depend on a legacy effort: '$plain_ev' against '$(ev)'"

# --- a legacy effort alone is no launch-effort (D2-ii): the author counts at its highest row, the Review is a gap
gate_out "$(m Implementation alpha-1 'launch-effort="high"')" "$(m Review beta-1 "effort=\"max\" $FB")"
[ "$(rf_findings)" -eq 1 ] && grep -qF 'stage=Review floor not established: Review beta-1: effort-unrecorded; dispatch the Review again with an explicit effort' <<<"$rf_out" \
  || fail "S982 gate — a Review with only a legacy effort is effort-unrecorded, got: '$rf_out'"
gate_out "$(m Implementation beta-1 'effort="low"')" "$(m Review alpha-1 "launch-effort=\"low\" $FB")"
grep -q 'floor not met' <<<"$rf_out" && grep -qF 45 <<<"$rf_out" || fail "S982 gate — an author with only a legacy effort low counts at its highest row (45), not low (20): reviewer 30 must fail, got: '$rf_out'"
check "collector: a Review with only a legacy effort" indeterminate "$(m Implementation alpha-1 'launch-effort="high"')$nl$(m Review beta-1 "effort=\"max\" $FB")"
[[ "$(ev)" == *effort-unrecorded* ]] || fail "S982 collector — the evidence must quote effort-unrecorded, got: $(ev)"
check "collector: an author with only a legacy effort counts at its highest row" not-evidenced "$(m Implementation beta-1 'effort="low"')$nl$(m Review alpha-1 "launch-effort=\"low\" $FB")"

# --- a value that is not a table label is a gap, never coerced ---------------------
for bad in turbo HIGH "very high"; do
  gate_out "$(m Implementation alpha-1 'launch-effort="high"')" "$(m Review alpha-1 "launch-effort=\"$bad\" $FB")"
  case "$rf_out" in
    *"floor not met"* | "") fail "S982 gate — launch-effort '$bad' is no table label: want a gap or a not-checked finding, got: '$rf_out'" ;;
  esac
done
check "collector: an unknown launch-effort label" indeterminate "$(m Implementation alpha-1 'launch-effort="high"')$nl$(m Review alpha-1 "launch-effort=\"turbo\" $FB")"

test_done

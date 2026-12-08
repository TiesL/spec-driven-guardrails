#!/usr/bin/env bash
# S189 — model-record-gate.sh checks the Review floor it CAN check: the floor
# is judged on the model alone (effort is neither chosen nor checked, #424);
# every Review marker carries a floor-basis; legacy `effort` and
# same-model-exception attributes are read without error and ignored.
# Covers: F39, F88
#
# Issue #392, R2/R3/R6, AC3/AC4/AC5/AC9, A24/A25 and the human decisions of
# 2026-10-03. Seam: the installed gate script run for PR 246 against a
# data-driven fake gh (fixtures/pipeline-371-helpers.sh), its stdout lines
# and exit status. Finding text beyond the `model-record:` prefix and the
# name of the missing thing is deliberately not pinned. Different models: no
# capability finding at all (no ordering a script can check; superseded by
# amendment #735 below). Issue #424
# (V3, A33/A33a) removed the same-model lower-effort finding and the
# per-field effort check; the cases below that used to pin them now pin
# silence, and a marker with no effort attribute is complete.
#
# Amendment #735 (A95-A97): the gate ranks the pair through the score table and
# the id mapping, byte for byte, with `floor not met` / `floor not established`
# findings (S976 owns that matrix). Here the sandbox clone holds a fixture table
# and mapping whose ids are one-row models (Sonnet 35, Opus 50), so the pair
# verdict does not depend on an unrecorded effort: every Review marker here carries launch-effort="high" (the helpers in review-floor-helpers.sh add it; D2-ii makes a Review without one a gap, S976). Four arms flipped and are rewritten below: a
# lighter Review model, label styles that normalize_model used to fold, a dated
# snapshot id, and a short alias. Every other arm keeps its silence or its
# single floor-basis finding.
#
# Amendment #699 (A97 addendum 6, section 11; F88): a Review on Implementation's
# table model is exactly one `floor not met: ... same model` finding, whatever
# the legacy effort or exception says. An arm whose purpose is "the legacy effort
# or exception changes nothing" on a passing pair now uses Implementation Sonnet
# (35) and Review Opus (50); an arm that relied on the same model passing is a
# `same_model` arm, and its legacy attributes still change nothing.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"

script="$TEST_REPO_ROOT/skills/pre-merge-review/model-record-gate.sh"
[ -x "$script" ] || { fail "S189 — model-record-gate.sh is missing or not executable"; test_done; }
command -v jq >/dev/null 2>&1 || { fail "S189 — jq is needed by the fake gh"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
rf_gate_setup
# #735 (A97): the gate now also judges the Review pair through the score table.
# This scenario guards the floor-basis and legacy-attribute checks, and its ids
# are invented, so it runs a clone holding the legacy fixture table and mapping
# (test/fixtures/model-score-helpers.sh).
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"
ms_clone_dir="$(ms_legacy_clone s189clone)"
RF_GATE="$ms_clone_dir/skills/pre-merge-review/model-record-gate.sh"
rf_out=""
rf_status=0 # set by rf_gate

FB='floor-basis="same model as Implementation at higher effort"'

# silent <label> <impl> <review> [more markers...]: no output, exit 0.
silent() {
  local label="$1"
  shift
  rf_data "$@"
  rf_gate
  [ "$rf_status" -eq 0 ] || fail "S189 — $label: gate exited $rf_status"
  [ -z "$rf_out" ] || fail "S189 — $label: expected no findings, got: $rf_out"
}
# same_model <label> <markers...>: exactly one finding, the #699 same-model one.
same_model() {
  local label="$1"
  shift
  one_finding "$label" '^model-record: stage=Review floor not met: Review .* against Implementation .*: same model$' "$@"
}
# one_finding <label> <ere that the single finding line must match> <markers...>
one_finding() {
  local label="$1" ere="$2"
  shift 2
  rf_data "$@"
  rf_gate
  [ "$rf_status" -eq 0 ] || fail "S189 — $label: gate exited $rf_status (findings are non-blocking)"
  [ "$(rf_findings)" -eq 1 ] || fail "S189 — $label: expected exactly one finding line, got: $rf_out"
  case "$rf_out" in
    "model-record:"*) : ;;
    *) fail "S189 — $label: the finding must start with the model-record: prefix, got: $rf_out" ;;
  esac
  grep -qiE -- "$ere" <<<"$rf_out" || fail "S189 — $label: the finding does not match /$ere/, got: $rf_out"
  ! grep -q '^role-played: ' <<<"$rf_out" || fail "S189 — $label: a #392 finding must never use the role-played: prefix (the merge guard blocks on it)"
}

# ===== #424 AC2: the legacy effort is never read =====
# Same model, any legacy effort pair: one and the same finding, the #699 same-model
# one (the legacy effort never changes it). The old "Review recorded lower effort"
# finding is gone.
same_model "same model, Review lower (low < high)" \
  "$(marker Implementation Sonnet high)" "$(marker Review Sonnet low "$FB")"
same_model "same model, Review lower (medium < high)" \
  "$(marker Implementation Sonnet high)" "$(marker Review Sonnet medium "$FB")"
same_model "same model, Review lower (low < medium)" \
  "$(marker Implementation Sonnet medium)" "$(marker Review Sonnet low "$FB")"
same_model "same model, equal effort" "$(marker Implementation Sonnet high)" "$(marker Review Sonnet high "$FB")"
same_model "same model, Review higher" "$(marker Implementation Sonnet medium)" "$(marker Review Sonnet high "$FB")"
# flipped by #735 (A95: no folding, no prefix match): ids that normalize_model
# folded together are different, unmapped ids. The finding is the pair finding
# and nothing about effort.
one_finding "label styles are no longer folded: an unmapped id is not established" 'floor not established.*id-unmapped' \
  "$(marker Implementation claude-sonnet-5 high)" "$(marker Review 'Sonnet 5' low "$FB")"
one_finding "snapshot dates are no longer folded: an unmapped id is not established" 'floor not established.*id-unmapped' \
  "$(marker Implementation claude-sonnet-5-20260101 high)" "$(marker Review claude-sonnet-5-20260301 low "$FB")"
same_model "effort values compare nothing (LOW < High)" \
  "$(marker Implementation Sonnet High)" "$(marker Review Sonnet LOW "$FB")"
# no output at all may talk about effort
rf_data "$(marker Implementation Sonnet high)" "$(marker Review Sonnet low "$FB")"
rf_gate
! grep -qi 'effort' <<<"$rf_out" || fail "S189 — the gate must print no effort line at all (#424), got: $rf_out"

# ===== Different models: no capability finding either ======================
silent "different models, Review lower legacy effort" \
  "$(marker Implementation Sonnet high)" "$(marker Review Opus low "$FB")"
# flipped by #735 (A97): a lighter Review model is the finding the gate used to
# be unable to make (it was a documented false pass).
one_finding "different models, Review is the lighter model: floor not met" 'floor not met' \
  "$(marker Implementation Opus high)" "$(marker Review Sonnet high "$FB")"
# flipped by #735 (A95): a short alias the mapping lists is the same model as
# its full id (this fixture lists `opus` and `claude-opus-5` as one model), so
# the pair is no longer "a different model"; the legacy effort still changes
# nothing. Under #699 the same-model pair is `floor not met: ... same model`.
same_model "short alias and full id are one mapped model, lower legacy effort: same model" \
  "$(marker Implementation claude-opus-5 high)" "$(marker Review opus low "$FB")"

# ===== Legacy / odd / missing effort: read without error, never a finding ==
# (#699: a passing pair, Sonnet to Opus, so only the legacy effort could make a finding)
silent "Review effort session-default" "$(marker Implementation Sonnet high)" "$(marker Review Opus session-default "$FB")"
silent "Review effort unknown" "$(marker Implementation Sonnet high)" "$(marker Review Opus unknown "$FB")"
silent "Implementation effort unknown" "$(marker Implementation Sonnet unknown)" "$(marker Review Opus low "$FB")"
silent "effort outside low|medium|high (max)" "$(marker Implementation Sonnet max)" "$(marker Review Opus low "$FB")"
# a marker with NO effort attribute (what the emitter prints from now on) is
# complete: the #402 "no quoted effort" finding is gone
same_model "no effort attribute on either marker (emitter output of #424), same model" \
  "$(marker_ne Implementation Sonnet)" "$(marker_ne Review Sonnet "$FB")"
silent "no effort attribute, different models" \
  "$(marker_ne Implementation Sonnet)" "$(marker_ne Review Opus "$FB")"
silent "Review effort missing, Implementation legacy" \
  "$(marker Implementation Sonnet high)" "<!-- model-record: stage=Review model=\"Opus\" launch-effort=\"high\" $FB -->"
silent "Implementation effort missing, Review legacy" \
  "<!-- model-record: stage=Implementation model=\"Sonnet\" -->" "$(marker Review Opus low "$FB")"
# Unquoted attributes are v2 near-misses, independently covered by S257/S202.
# model is still checked: the #402 per-field check is reduced to model only
# Strict model follows stage directly; extra quoted attrs follow model.
# #699: model is Implementation's, so the pair is the same model; had reviewer-model replaced it, the gate would be silent
same_model "reviewer-model after model is just an attribute" \
 "$(marker Implementation sonnet high)" \
 "<!-- model-record: stage=Review model=\"sonnet\" launch-effort=\"high\" reviewer-model=\"opus\" $FB -->"
# ===== Latest marker wins (tail -1), per stage =============================
# (#699: an earlier same-model Review is replaced by a later passing one)
silent "a later Review round replaces an earlier one" \
  "$(marker Implementation Sonnet high)" "$(marker Review Sonnet low "$FB")" "$(marker Review Opus high "$FB")"
silent "a later lower-legacy-effort Review round is no finding either" \
  "$(marker Implementation Sonnet high)" "$(marker Review Opus high "$FB")" "$(marker Review Opus low "$FB")"
silent "the latest Implementation marker wins" \
  "$(marker Implementation Opus high)" "$(marker Implementation Sonnet low)" "$(marker Review Opus low "$FB")"

# ===== AC9/A24: floor-basis on EVERY Review marker =========================
# (#699: on the same model the pair finding stands beside the floor-basis one)
rf_data "$(marker Implementation Sonnet high)" "$(marker Review Sonnet high)"
rf_gate
[ "$(rf_findings)" -eq 2 ] && grep -q 'floor-basis' <<<"$rf_out" && grep -qE ': same model$' <<<"$rf_out" \
  || fail "S189 — floor-basis missing, same model: the floor-basis finding and the same-model finding, got: $rf_out"
# #424 AC2: the floor-basis line is about the model; no finding line mentions effort
! grep -qi 'effort' <<<"$rf_out" || fail "S189 — the floor-basis finding must not mention effort (the floor is on the model alone, #424), got: $rf_out"
one_finding "floor-basis missing, different models" 'floor-basis' \
  "$(marker Implementation Sonnet high)" "$(marker Review Opus high)"
one_finding "floor-basis empty" 'floor-basis' \
  "$(marker Implementation Sonnet high)" "$(marker Review Opus high 'floor-basis=""')"
silent "floor-basis present, different models" "$(marker Implementation Sonnet high)" "$(marker Review Opus high "$FB")"
silent "the floor-basis text is never verified (any sentence passes)" \
  "$(marker Implementation Sonnet high)" "$(marker Review Opus low 'floor-basis="x"')"
# only the LATEST Review marker's floor-basis counts
silent "earlier Review without floor-basis, later with" \
  "$(marker Implementation Sonnet high)" "$(marker Review Opus high)" "$(marker Review Opus high "$FB")"
one_finding "earlier Review with floor-basis, later without" 'floor-basis' \
  "$(marker Implementation Sonnet high)" "$(marker Review Opus high "$FB")" "$(marker Review Opus high)"
# no floor-basis requirement on the other four stages
silent "Implementation needs no floor-basis" "$(marker Implementation Sonnet high)" "$(marker Review Opus high "$FB")"
# both findings at once
rf_data "$(marker Implementation Sonnet high)" "$(marker Review Opus low)"
rf_gate
[ "$(rf_findings)" -eq 1 ] || fail "S189 — lower legacy effort AND no floor-basis: expected only the floor-basis finding (effort gives none), got: $rf_out"
grep -q 'floor-basis' <<<"$rf_out" || fail "S189 — the one finding must be the floor-basis one, got: $rf_out"

# ===== AC5/R3: legacy same-model-exception is ignored completely ===========
# (#699: the exception never rescues a same-model pair)
same_model "legacy exception plus lower legacy effort: ignored, the same model stays a finding" \
  "$(marker Implementation Sonnet high)" "$(marker Review Sonnet low "$FB same-model-exception=\"only one model available\"")"
one_finding "legacy exception does not stand in for floor-basis" 'floor-basis' \
  "$(marker Implementation Sonnet high)" "$(marker Review Opus high 'same-model-exception="only one model available"')"
same_model "legacy exception + floor-basis, equal effort: no finding because of it" \
  "$(marker Implementation Sonnet high)" "$(marker Review Sonnet high "$FB same-model-exception=\"only one model available\"")"
same_model "legacy exception with an EMPTY reason is simply ignored" \
  "$(marker Implementation Sonnet high)" "$(marker Review Sonnet high "$FB same-model-exception=\"\"")"
silent "legacy exception on different models" \
  "$(marker Implementation Sonnet high)" "$(marker Review Opus high "$FB same-model-exception=\"x\"")"
same_model "same model, equal effort, no exception: the #244 finding is gone (the #699 one stands)" \
  "$(marker Implementation Sonnet medium)" "$(marker Review Sonnet medium "$FB")"
rf_data "$(marker Implementation Sonnet high)" "$(marker Review Sonnet high "$FB")"
rf_gate
! grep -q 'same-model-exception' <<<"$rf_out" || fail "S189 — no output may ask for a same-model-exception any more, got: $rf_out"

# ===== Missing stages stay the existing findings; no extra claims ==========
rf_data "$(marker Implementation Sonnet high)"
rf_gate
case "$rf_out" in
  *"no record found for stage Review"*) : ;;
  *) fail "S189 — Review missing: the existing 'no record found for stage Review' line is expected, got: $rf_out" ;;
esac
[ "$(rf_findings)" -eq 1 ] || fail "S189 — Review missing: only the missing-stage line, no floor-basis/effort claim about a marker that is not there, got: $rf_out"
rf_data "$(marker Review Sonnet low "$FB")"
rf_gate
case "$rf_out" in
  *"no record found for stage Implementation"*) : ;;
  *) fail "S189 — Implementation missing: expected the existing missing-stage line, got: $rf_out" ;;
esac
[ "$(rf_findings)" -eq 1 ] || fail "S189 — Implementation missing: no effort comparison without both markers, got: $rf_out"

# ===== Opted-in project: findings never gain the role-played: prefix =======
id="process-multi-agent-roles"
optin="$(fresh_project optin)"
write_adoption "$optin/WORKFLOW-ADOPTION.md" "$id" yes
# the shape of a real dispatched run: one comment per stage
rf_data "$(marker Implementation Sonnet high)"
json_comments "$FAKE_GH_DATA/reviews-246.json" "$(marker Review Sonnet low)"
rf_gate "$optin"
grep -q 'floor-basis' <<<"$rf_out" || fail "S189 — opted-in project: the floor-basis finding is expected, got: $rf_out"
! grep -qi 'lower effort' <<<"$rf_out" || fail "S189 — opted-in project: no lower-effort finding any more (#424), got: $rf_out"
! grep -q '^role-played: ' <<<"$rf_out" || fail "S189 — a dispatched run with only model-record findings must produce no role-played: line, got: $rf_out"

# ===== The gate finds lib/model-record.sh through a symlinked skills dir ====
# (adopted projects get skills/ as a symlink into the clone; the gate must
# resolve it, as it does for lib/changes.sh).
linked="$SANDBOX/linked-project"
mkdir -p "$linked/.claude"
ln -s "$ms_clone_dir/skills" "$linked/.claude/skills"
rf_data "$(marker Implementation Sonnet high)" "$(marker Review Sonnet low)"
rf_gate "$RF_PLAIN" "$linked/.claude/skills/pre-merge-review/model-record-gate.sh"
grep -q 'floor-basis' <<<"$rf_out" || fail "S189 — run through a symlinked skills dir, the floor-basis finding is missing (lib not found?), got: $rf_out"

test_done

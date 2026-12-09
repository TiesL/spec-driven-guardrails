#!/usr/bin/env bash
# S976 — the model-record gate compares the Review and Implementation pair through the Module and prints one non-blocking finding for a failed or unestablished floor, and nothing for a pass.
# Covers: F87, F88
#
# Issue #735 AC1, AC2 (A97, Mechanical: the Review pair). Seam: `model-record-gate.sh 246` run from a SANDBOX CLONE that holds a FIXTURE table and mapping
# (test/fixtures/model-score-helpers.sh: the scripts find their policy files from their own real directory and there is no environment override), against the
# data-driven fake gh of S189. Markers carry `launch-effort` except in the D2-ii arms (an author without one counts at its model's highest row; a Review without one is
# `effort-unrecorded`; S973 owns the rule itself); the legacy `effort` attribute is never read (S982). Findings use the `model-record:` prefix, never `role-played:`, and the exit status stays 0. #699 (A97 addendum 6, section 1; F88) makes the
# predicate strict and different: the reasons are `same model` (checked first, whatever the scores) and `score not higher` (equal scores included); a pass prints
# nothing. Those arms, and the AC3 arm (a `floor-basis` that names a maintainer decision keeps the finding), are in ONE function, `sd_gate_arms`.
# Finding shapes (A97): `model-record: stage=Review floor not met: ...<reason>`, `model-record: stage=Review floor not established: <Review|Implementation> <id>: <gap-code>; <action>` (<action> is `dispatch the Review again with an explicit effort` for `effort-unrecorded`, else `refer to the maintainer`),
# `model-record: stage=Review floor not checked: <reason>`. A pass prints nothing: the output equals the output of a bundle with no pair check.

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

command -v jq >/dev/null 2>&1 || { fail "S976 — jq is needed by the fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
rf_gate_setup
rf_out=""
rf_status=0 # set by rf_gate
clone="$(ms_clone s976clone)"
gate="$clone/skills/pre-merge-review/model-record-gate.sh"
FB='floor-basis="stronger model, the diff is a mechanical rename"'

lm() { # <Stage> <id> <launch-effort> [<extra attrs>]
  printf '<!-- model-record: stage=%s model="%s" launch-effort="%s"%s -->' "$1" "$2" "$3" "${4:+ $4}"
}
run_pair() { # <impl-id> <impl-effort> <review-id> <review-effort> [<gate path>]
  rf_data "$(lm Implementation "$1" "$2")" "$(lm Review "$3" "$4" "$FB")"
  rf_gate "$RF_PLAIN" "${5:-$gate}"
}
lines_matching() { printf '%s\n' "$rf_out" | grep -cE -- "$1"; }
only_one() { # <label> <ere>: exactly one finding line, it matches
  [ "$(rf_findings)" -eq 1 ] || { fail "S976 $1 — expected exactly one finding, got $(rf_findings): '$rf_out'"; return 1; }
  grep -qE -- "$2" <<<"$rf_out" || fail "S976 $1 — the finding must match '$2', got: '$rf_out'"
}
no_blocking() { # <label>
  [ "$rf_status" -eq 0 ] || fail "S976 $1 — exit $rf_status, want 0"
  ! grep -q '^role-played:' <<<"$rf_out" || fail "S976 $1 — a floor finding must never start with role-played: (it would block a merge), got: '$rf_out'"
}

# --- the baseline: a bundle with no Review/Implementation comparison to make ----
rf_data "$(lm Implementation alpha-1 high)"
rf_gate "$RF_PLAIN" "$gate"
baseline="$rf_out"

# --- a passing pair prints exactly what the baseline prints (no new line) ------
run_pair beta-1 high alpha-1 high
no_blocking "pass"
case "$rf_out" in *"floor not"*) fail "S976 pass — a passing pair adds no finding, got: '$rf_out'" ;; esac
[ -z "$rf_out" ] || fail "S976 pass — a clean bundle with a passing pair prints nothing, got: '$rf_out'"
: "$baseline"

# --- a failing pair: one finding, naming both ids, both table models, efforts and scores
run_pair alpha-1 high beta-1 high
no_blocking "fail"
only_one "fail" '^model-record: stage=Review floor not met: '
for need in alpha-1 beta-1 "Fixture Alpha" "Fixture Beta" 50 40 'score not higher'; do
  grep -qF -- "$need" <<<"$rf_out" || fail "S976 fail — the finding must name '$need', got: '$rf_out'"
done
# the same model, a lower effort: still a failed floor, and the reason is the same model (#699)
run_pair alpha-1 max alpha-1 low
only_one "same model, lower effort" '^model-record: stage=Review floor not met: .*: same model$'
# an author at the table's top against any other reviewer: never silence
run_pair alpha-1 max gamma-1 high
only_one "author at the top" '^model-record: stage=Review floor not met: '

# --- a gap: one finding, the side, the id, the code, and the referral ----------
run_pair alpha-1 high ghost-1 high
no_blocking "gap review"
only_one "gap, Review side" '^model-record: stage=Review floor not established: Review ghost-1: entry-missing; refer to the maintainer'
run_pair nope-1 high alpha-1 max
only_one "gap, Implementation side (a missing author entry is never a pass)" '^model-record: stage=Review floor not established: Implementation nope-1: id-unmapped; refer to the maintainer'
run_pair alpha-1 medium alpha-1 high
only_one "gap, effort without a row (no interpolation)" '^model-record: stage=Review floor not established: Implementation alpha-1: entry-missing; refer to the maintainer'
run_pair dup-1 high alpha-1 high
only_one "gap, duplicate row" ': entry-ambiguous; refer to the maintainer'
run_pair amb-1 high alpha-1 high
only_one "gap, ambiguous id" ': id-ambiguous; refer to the maintainer'

# --- D2-ii: an unrecorded effort. The author counts at its model's highest row; the Review is a gap
ln() { # <Stage> <id> [<extra attrs>]: a marker with no launch-effort
  printf '<!-- model-record: stage=%s model="%s"%s -->' "$1" "$2" "${3:+ $3}"
}
rf_data "$(lm Implementation alpha-1 high)" "$(ln Review beta-1 "$FB")"
rf_gate "$RF_PLAIN" "$gate"
no_blocking "unrecorded Review"
only_one "Review without launch-effort" '^model-record: stage=Review floor not established: Review beta-1: effort-unrecorded; dispatch the Review again with an explicit effort$'
rf_data "$(lm Implementation beta-1 high)" "$(ln Review alpha-1 "$FB")"
rf_gate "$RF_PLAIN" "$gate"
only_one "Review without launch-effort, though every row would pass (never silent)" '^model-record: stage=Review floor not established: Review alpha-1: effort-unrecorded; dispatch the Review again with an explicit effort$'
rf_data "$(ln Implementation beta-1)" "$(lm Review alpha-1 high "$FB")"   # author 45 (highest row), reviewer 50
rf_gate "$RF_PLAIN" "$gate"
no_blocking "unrecorded author, passing"
[ -z "$rf_out" ] || fail "S976 an author without launch-effort at 45 against a Review at 50 passes and prints nothing, got: '$rf_out'"
rf_data "$(ln Implementation beta-1)" "$(lm Review alpha-1 low "$FB")"   # author 45 (not its low row 20), reviewer 30
rf_gate "$RF_PLAIN" "$gate"
only_one "author without launch-effort counts at its highest row" '^model-record: stage=Review floor not met: '
for need in beta-1 alpha-1 "Fixture Beta" "Fixture Alpha" unrecorded 45 30 'score not higher'; do
  grep -qF -- "$need" <<<"$rf_out" || fail "S976 unrecorded author — the finding must name '$need' (effort-used unrecorded, the highest row's score), got: '$rf_out'"
done

# --- the Review floor-basis text is never read: a lying basis changes nothing --
rf_data "$(lm Implementation alpha-1 high)" "$(lm Review beta-1 high 'floor-basis="same provider, higher score, clears the floor"')"
rf_gate "$RF_PLAIN" "$gate"
only_one "floor-basis claims a pass" '^model-record: stage=Review floor not met: '
rf_data "$(lm Implementation alpha-1 high)" "$(lm Review beta-1 high)"
rf_gate "$RF_PLAIN" "$gate"
[ "$(lines_matching 'stage=Review marker has no floor-basis')" -eq 1 ] || fail "S976 — a Review marker without floor-basis keeps its existing finding, got: '$rf_out'"
[ "$(lines_matching 'floor not met')" -eq 1 ] || fail "S976 — and the pair is still checked, got: '$rf_out'"

# --- the latest records decide; reader rules are the existing ones -------------
# #699: Implementation at 40; the earlier Review at 35 fails, the later one at 50 on another model passes
rf_data "$(lm Implementation beta-1 high)" "$(lm Review solo-1 high "$FB")" "$(lm Review gamma-1 high "$FB")"
rf_gate "$RF_PLAIN" "$gate"
[ "$(lines_matching 'floor not')" -eq 0 ] || fail "S976 latest Review — an earlier failing Review is superseded by a later passing one, got: '$rf_out'"
rf_data "$(lm Implementation beta-1 high)" "$(lm Implementation alpha-1 max)" "$(lm Review gamma-1 high "$FB")"
rf_gate "$RF_PLAIN" "$gate"
only_one "latest Implementation" '^model-record: stage=Review floor not met: Review gamma-1 .*Implementation alpha-1 '
# a latest near-miss skips the dependent check: only the existing finding appears
rf_data "$(lm Implementation alpha-1 max)" '<!-- model-record: stage=Review model=beta-1 launch-effort="low" '"$FB"' -->'
rf_gate "$RF_PLAIN" "$gate"
[ "$(lines_matching 'floor not')" -eq 0 ] || fail "S976 near-miss Review — no pair comparison on an unreadable latest record, got: '$rf_out'"
grep -q 'unreadable' <<<"$rf_out" || fail "S976 near-miss Review — the existing 'latest record is unreadable' finding stays, got: '$rf_out'"
# a missing stage is the existing line and no comparison
rf_data "$(lm Review alpha-1 high "$FB")"
rf_gate "$RF_PLAIN" "$gate"
grep -q 'no record found for stage Implementation' <<<"$rf_out" || fail "S976 no Implementation — the existing absence finding stays, got: '$rf_out'"
[ "$(lines_matching 'floor not')" -eq 0 ] || fail "S976 no Implementation — nothing to compare, got: '$rf_out'"

# --- the pair check never fails open on an unreadable policy -------------------
mk_broken() { # <name> <relative path to remove>
  local d
  d="$(ms_clone "$1")"
  rm -f "$d/$2"
  printf '%s' "$d"
}
d="$(mk_broken s976-nomod "$MS_MODULE_REL")"
run_pair beta-1 high alpha-1 high "$d/skills/pre-merge-review/model-record-gate.sh"
only_one "the Module is missing" '^model-record: stage=Review floor not checked: '
for rel in "$MS_TABLE_REL" "$MS_MAP_REL"; do
  d="$(mk_broken "s976-no-$(basename "$rel")" "$rel")"
  run_pair beta-1 high alpha-1 high "$d/skills/pre-merge-review/model-record-gate.sh"
  only_one "policy file $rel is missing (never silent)" '^model-record: stage=Review floor not (checked|established)'
  no_blocking "policy file $rel is missing"
done

# --- the #699 predicate: strictly higher, on a different table model ----------
fails_for() { # <label> <reason>: exactly one `floor not met` finding, ending in the reason, naming no retired text
  only_one "$1" "^model-record: stage=Review floor not met: Review .* against Implementation .*: $2\$" || return 0
  case "$rf_out" in *"score below"* | *"score at least"*) fail "S976 $1 — a retired reason text is printed: '$rf_out'" ;; esac
}
sd_gate_arms() {
  run_pair alpha-1 low alpha-1 max
  fails_for "same model at a higher effort and a higher score (60 against 30; same model is checked first)" "same model"
  for need in alpha-1 "Fixture Alpha" 60 30; do
    grep -qF -- "$need" <<<"$rf_out" || fail "S976 same model — the finding must name '$need', got: '$rf_out'"
  done
  run_pair alpha-1 high alpha-1 high
  fails_for "same model at the same effort (equal scores on one model)" "same model"
  run_pair alpha-1 low alpha-short max
  fails_for "two runtime ids mapped to one table model" "same model"
  run_pair alpha-1 high gamma-1 high
  fails_for "equal scores on two models (50 against 50)" "score not higher"
  run_pair beta-1 max gamma-1 high
  no_blocking "pass, other provider"
  [ -z "$rf_out" ] || fail "S976 a strictly higher score on another model (other provider) prints nothing, got: '$rf_out'"
  # AC3: no model scores above the author (alpha-1 max, 60); the Review proceeds on a
  # maintainer decision recorded in floor-basis, and the finding stays beside it
  rf_data "$(lm Implementation alpha-1 max)" "$(lm Review alpha-1 max 'floor-basis="maintainer decision on #699: no higher-scoring model is available, so the same model reviews; same provider"')"
  rf_gate "$RF_PLAIN" "$gate"
  no_blocking "maintainer decision, same model"
  fails_for "a Review on a recorded maintainer decision (same model) keeps the finding" "same model"
  rf_data "$(lm Implementation alpha-1 max)" "$(lm Review gamma-1 high 'floor-basis="maintainer decision on #699: no higher-scoring model is available, so the other provider reviews at 50 against 60; other provider"')"
  rf_gate "$RF_PLAIN" "$gate"
  fails_for "a Review on a recorded maintainer decision (lower score) keeps the finding" "score not higher"
  ! grep -q 'no floor-basis' <<<"$rf_out" || fail "S976 — a Review with a floor-basis gets no missing-floor-basis finding, got: '$rf_out'"
}
sd_gate_arms

test_done

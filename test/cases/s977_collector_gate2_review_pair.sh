#!/usr/bin/env bash
# S977 — compliance-evidence.sh gate 2 judges the Review and Implementation pair through the Module: pass is evidenced, fail is not-evidenced, a gap is indeterminate, and the old model-alone texts are gone.
# Covers: F87, F88
#
# Issue #735 AC1, AC2 (A97, Mechanical). Seam: the collector's table (gate 2's row: status and evidence cell) for PR 279, against the recording fake gh of
# S237, run from a SANDBOX CLONE that holds a FIXTURE table and mapping (S976 explains why a clone). Markers carry `launch-effort` except in the D2-ii arms (an author without one counts
# at its model's highest row; a Review without one is indeterminate, `effort-unrecorded`; S973 owns the rule). Evidence for `evidenced` and `not-evidenced` quotes both table rows and both scores; for `indeterminate` it quotes the gap code. #699 (A97 addendum 6, sections 1
# and 2; F88) makes the predicate strict and different and gate 2's label say so: the arms are in ONE function, `sd_gate2_arms`, which also pins the
# label byte for byte (the other collector cases check only its lead, test/compliance-evidence-fixture.sh). The lookup-failure guard (A37) is unchanged, and
# `normalize_model` no longer decides this verdict (ids are compared through the mapping only).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/model-score-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/model-score-helpers.sh"

command -v jq >/dev/null 2>&1 || { fail "S977 — jq is needed by the fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
# shellcheck source-path=SCRIPTDIR/..
# shellcheck source=../compliance-evidence-fixture.sh
. "$(dirname "${BASH_SOURCE[0]}")/../compliance-evidence-fixture.sh"
clone="$(ms_clone s977clone)"
script="$clone/compliance-evidence.sh"
export CE_ID=S977
ce_out=""
# shellcheck source=../fixtures/ce-review-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/ce-review-helpers.sh"

nl=$'\n'
lm() { # <Stage> <id> <launch-effort> [<extra attrs>]
  printf '<!-- model-record: stage=%s model="%s" launch-effort="%s"%s -->' "$1" "$2" "$3" "${4:+ $4}"
}
ev() { row_evidence "$ce_out" 2; }
has() { # <label> <needle>...
  local label="$1" n
  shift
  for n in "$@"; do grep -qF -- "$n" <<<"$(ev)" || fail "S977 $label — the evidence must contain '$n', got: $(ev)"; done
}

# --- pass: evidenced, both rows and both scores quoted -------------------------
check "reviewer row above the author's" evidenced "$(lm Implementation beta-1 high)$nl$(lm Review alpha-1 high "$FB")"
has "pass evidence" "Fixture Beta" "Fixture Alpha" 40 50
check "pass, models of two providers" evidenced "$(lm Implementation beta-1 max)$nl$(lm Review gamma-1 high "$FB")"

# --- fail: not-evidenced, both rows and scores quoted --------------------------
check "reviewer row below the author's" not-evidenced "$(lm Implementation alpha-1 high)$nl$(lm Review beta-1 high "$FB")"
has "fail evidence" "Fixture Alpha" "Fixture Beta" 50 40
check "fail, the same model at a lower effort" not-evidenced "$(lm Implementation alpha-1 max)$nl$(lm Review alpha-1 low "$FB")"
check "fail, the author at the table's top" not-evidenced "$(lm Implementation alpha-1 max)$nl$(lm Review gamma-1 high "$FB")"

# --- gap: indeterminate, the gap code quoted ------------------------------------
check "gap, Review id unmapped" indeterminate "$(lm Implementation alpha-1 high)$nl$(lm Review nope-1 high "$FB")"
has "gap evidence (unmapped)" id-unmapped nope-1
check "gap, Implementation id unmapped (a missing author entry is never a pass)" indeterminate "$(lm Implementation nope-1 high)$nl$(lm Review alpha-1 max "$FB")"
has "gap evidence (author unmapped)" id-unmapped nope-1
check "gap, mapped model with no row" indeterminate "$(lm Implementation alpha-1 high)$nl$(lm Review ghost-1 high "$FB")"
has "gap evidence (no row)" entry-missing
check "gap, effort with no row (no interpolation)" indeterminate "$(lm Implementation alpha-1 medium)$nl$(lm Review alpha-1 high "$FB")"
has "gap evidence (effort without a row)" entry-missing
check "gap, duplicate row" indeterminate "$(lm Implementation dup-1 high)$nl$(lm Review alpha-1 high "$FB")"
has "gap evidence (duplicate)" entry-ambiguous
check "gap, ambiguous id" indeterminate "$(lm Implementation amb-1 high)$nl$(lm Review alpha-1 high "$FB")"
has "gap evidence (ambiguous id)" id-ambiguous
# D2-ii: a Review without launch-effort is indeterminate even where every row would pass; the legacy effort never fills it in
ln() { # <Stage> <id> [<extra attrs>]: a marker with no launch-effort
  printf '<!-- model-record: stage=%s model="%s"%s -->' "$1" "$2" "${3:+ $3}"
}
check "gap, Review without launch-effort" indeterminate "$(lm Implementation beta-1 high)$nl$(ln Review alpha-1 "$FB")"
has "gap evidence (effort-unrecorded)" effort-unrecorded alpha-1
check "gap, Review with only the legacy effort attribute" indeterminate "$(lm Implementation beta-1 high)$nl$(ln Review alpha-1 'effort="max" '"$FB")"
has "gap evidence (legacy effort is not a launch-effort)" effort-unrecorded
# an author without launch-effort counts at its model's highest row (45), never at its low row
check "pass, author without launch-effort at its highest row (45 against 50)" evidenced "$(ln Implementation beta-1)$nl$(lm Review alpha-1 high "$FB")"
has "unrecorded author evidence" "Fixture Beta" "Fixture Alpha" 45 50 unrecorded
check "fail, author without launch-effort counts at 45, not 20 (reviewer 30)" not-evidenced "$(ln Implementation beta-1)$nl$(lm Review alpha-1 low "$FB")"
has "unrecorded author evidence (fail)" 45 30 unrecorded
# ids that normalize_model folds together are NOT the same model any more: only the mapping says so
check "ids that differ only in case or separators are unmapped, not equal" indeterminate \
  "$(lm Implementation Alpha-1 high)$nl$(lm Review alpha-1 high "$FB")"
has "no normalisation" id-unmapped

# --- the old verdict, and its texts, are gone -----------------------------------
for pair in "alpha-1 beta-1" "beta-1 alpha-1" "alpha-1 nope-1" "beta-1 alpha-1"; do
  # shellcheck disable=SC2086
  set -- $pair
  ce "Closes #265" "$(lm Implementation "$1" high)$nl$(lm Review "$2" high "$FB")" ""
  [ "$(row_status "$ce_out" 2)" != unverifiable-from-artifacts ] || fail "S977 — different models are never unverifiable-from-artifacts any more ($pair), got: $(ev)"
  case "$(ev)" in
    *"model alone"* | *"capability ordering isn't machine-checked"* | *"effort is not compared"*) fail "S977 — a verdict text still describes the old model-alone floor ($pair): $(ev)" ;;
  esac
done

# --- the legacy effort never decides ---------------------------------------------
check "legacy effort and legacy exception are ignored" evidenced \
  "$(lm Implementation beta-1 high 'effort="max"')$nl$(lm Review alpha-1 high 'effort="low" same-model-exception="x" '"$FB")"

# --- the guard is unchanged (A37): an unread source can hold a newer marker -------
check "PR comments fetch fails, markers on the issue" indeterminate FAIL "$(lm Implementation beta-1 high)$nl$(lm Review alpha-1 high "$FB")"
check "one issue lookup fails, a passing pair on the PR" indeterminate "$(lm Implementation beta-1 high)$nl$(lm Review alpha-1 high "$FB")" FAIL
check "one issue lookup fails, a failing pair on the PR" indeterminate "$(lm Implementation alpha-1 high)$nl$(lm Review beta-1 high "$FB")" FAIL
# the existing branches stay
check "no Review marker" not-evidenced "$(lm Implementation alpha-1 high)"
check "unquoted model" indeterminate "<!-- model-record: stage=Implementation model=alpha-1 launch-effort=\"high\" -->$nl$(lm Review alpha-1 high "$FB")"

# --- the #699 predicate: strictly higher, on a different table model ------------
sd_gate2_arms() {
  local row
  check "same model at a higher effort and a higher score (60 against 30)" not-evidenced "$(lm Implementation alpha-1 low)$nl$(lm Review alpha-1 max "$FB")"
  has "same model evidence" "Fixture Alpha" 60 30 "same model"
  check "same model at the same effort (equal scores on one model)" not-evidenced "$(lm Implementation alpha-1 high)$nl$(lm Review alpha-1 high "$FB")"
  has "same model evidence (equal)" "same model"
  check "two runtime ids mapped to one table model" not-evidenced "$(lm Implementation alpha-1 low)$nl$(lm Review alpha-short max "$FB")"
  has "alias evidence" "same model"
  check "equal scores on two models (50 against 50)" not-evidenced "$(lm Implementation alpha-1 high)$nl$(lm Review gamma-1 high "$FB")"
  has "equal scores evidence" "Fixture Alpha" "Fixture Gamma" 50 "score not higher"
  check "a lower score on another model" not-evidenced "$(lm Implementation alpha-1 high)$nl$(lm Review beta-1 high "$FB")"
  has "lower score evidence" "score not higher"
  check "a strictly higher score on another model" evidenced "$(lm Implementation beta-1 high)$nl$(lm Review alpha-1 high "$FB")"
  has "pass evidence (strict)" "score higher, different model"
  case "$(ev)" in *"score at least"* | *"score below"*) fail "S977 — a retired reason text is quoted: $(ev)" ;; esac
  # AC3/AC7: a recorded maintainer decision in floor-basis does not make the pair evidenced
  check "a Review on a recorded maintainer decision (same model) stays not-evidenced" not-evidenced \
    "$(lm Implementation alpha-1 max)$nl$(lm Review alpha-1 max 'floor-basis="maintainer decision on #699: no higher-scoring model is available, so the same model reviews; same provider"')"
  has "maintainer decision evidence" "same model"
  # the row label states the strict rule (section 2), byte for byte
  row="$(printf '%s\n' "$ce_out" | sed -n 4p)"
  case "$row" in
    "| Review more capable than Implementation (Review's score in the score table strictly higher than Implementation's, on a different table model) | "*) : ;;
    *) fail "S977 — gate 2's row label must be the strict rule's, got: $row" ;;
  esac
}
sd_gate2_arms

# #953 AC3: exercise real timestamps via the JSON fake REST source.
# The older fixture above gives all records the same timestamp.
two='Closes #265, closes #266'
three='Closes #265, closes #266, closes #267'
data="$SANDBOX/s977-dated"
mkdir -p "$data"
rest_bin="$(fake_gh_rest "$data")"
printf '[]\n' >"$data/reviews-279.json"
dated() { printf '%sT00:00:00Z\t%s' "$1" "$2"; }
old() { dated 2026-01-02 "$1"; }
latest() { dated 2026-01-03 "$1"; }
recent() { dated 2026-01-04 "$1"; }
pr_review="$(recent "$(lm Review gamma-1 high "$FB")")"
pr_pair="$(recent "$(lm Implementation alpha-1 low)")$nl$pr_review"
dated_comments() {
  jq -Rn '[inputs | select(length > 0) | split("\t") | {created_at: .[0], body: .[1]}]' <<<"$1" >"$2"
}
ce_dated() {
  json_pr "$data/pr-279.json" "$1" '' &&
    dated_comments "$2" "$data/comments-279.json" &&
    dated_comments "$3" "$data/comments-265.json" &&
    dated_comments "$4" "$data/comments-266.json" || return 1
  ce_out="$(FAKE_GH_DATA="$data" PATH="$rest_bin:$PATH" "$script" 279 2>/dev/null)"
}
check_dated() {
  local label="$1" want="$2"
  shift 2
  ce_dated "$@" || fail "S977/#953 $label — collector must exit 0 for advisory evidence"
  assert_table_shape "S977/#953 $label" "$ce_out"
  [ "$(row_status "$ce_out" 2)" = "$want" ] \
    || fail "S977/#953 $label — expected $want, got $(row_status "$ce_out" 2): $(ev)"
}

check_dated 'newer PR pair wins when closing issues agree' evidenced "$two" "$pr_pair" \
  "$(latest "$(lm Implementation alpha-1 max)")" "$(latest "$(lm Implementation alpha-1 max)")"
has '#953 newer PR winner' 'score higher, different model' 30 50

conflict_both_orders() {
  local stage="$1" left="$2" right="$3" left_label="$4" right_label="$5" order c265 c266 evidence effort
  for order in given swapped; do
    c265="$left"; c266="$right"
    [ "$order" = given ] || { c265="$right"; c266="$left"; }
    ce_dated "$two" "$pr_pair" "$(latest "$c265")" "$(latest "$c266")" \
      || fail "S977/#953 $stage $left_label/$right_label ($order) — collector must exit 0 for advisory evidence"
    assert_table_shape "S977/#953 $stage $left_label/$right_label ($order)" "$ce_out"
    evidence="$(ev)"
    if [ "$(row_status "$ce_out" 2)" != indeterminate ] || ! grep -qi 'conflict' <<<"$evidence"; then
      fail "S977/#953 $stage $left_label/$right_label ($order) — expected inter-issue conflict and indeterminate, got $(row_status "$ce_out" 2): $evidence"
      continue
    fi
    has "#953 $stage $left_label/$right_label ($order)" "$stage" '#265' '#266'
    for effort in "$left_label" "$right_label"; do
      [ "$effort" != unrecorded ] || effort='unrecorded|absent|no launch-effort|missing'
      grep -qiE "(^|[^[:alnum:]_-])($effort)([^[:alnum:]_-]|$)" <<<"$evidence" \
        || fail "S977/#953 $stage ($order) — conflict evidence must identify $effort: $evidence"
    done
  done
}
conflict_both_orders Implementation "$(lm Implementation alpha-1 low)" "$(lm Implementation alpha-1 max)" low max
conflict_both_orders Implementation "$(lm Implementation alpha-1 low)" "$(ln Implementation alpha-1)" low unrecorded
conflict_both_orders Review "$(lm Review gamma-1 low "$FB")" "$(lm Review gamma-1 high "$FB")" low high
conflict_both_orders Review "$(lm Review gamma-1 high "$FB")" "$(ln Review gamma-1 "$FB")" high unrecorded
printf '%s\n' '| BetaCo | Fixture Gamma | xhigh | 50 | 2026-01-02 | vT1 |' >>"$clone/$MS_TABLE_REL"
conflict_both_orders Review "$(lm Review gamma-1 xhigh "$FB")" "$(lm Review gamma-1 high "$FB")" xhigh high

check_dated 'agreement uses latest issue records and ignores legacy effort' evidenced "$two" "$pr_review" \
  "$(old "$(lm Implementation alpha-1 max)")$nl$(latest "$(lm Implementation alpha-1 low 'effort="high"')")" \
  "$(latest "$(lm Implementation alpha-1 low 'effort="max"')")"
has '#953 latest issue winner' 'score higher, different model' 30 50
check_dated 'empty and absent launch effort agree' evidenced "$two" "$pr_review" \
  "$(latest "$(lm Implementation beta-1 '')")" "$(latest "$(ln Implementation beta-1)")"
has '#953 unrecorded winner' unrecorded 45 50
check_dated 'unread third issue takes precedence over a readable conflict' indeterminate "$three" "$pr_pair" \
  "$(latest "$(lm Implementation alpha-1 low)")" "$(latest "$(lm Implementation alpha-1 max)")"
has "#953 unread-source precedence" "lookup failed"
! grep -qi 'conflict' <<<"$(ev)" || fail "S977/#953 unread-source precedence — the readable conflict cannot outrank the unread issue: $(ev)"

test_done

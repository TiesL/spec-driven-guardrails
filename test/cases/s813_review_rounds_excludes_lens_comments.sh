#!/usr/bin/env bash
# S813 — review-rounds.sh counts the #792 shape as two Review rounds, numbers and planning-after over counted rounds only, and names each left-out lens-Adapter comment
# Covers: F42
#
# Issue #804 AC1, AC2, AC3; Architect A74. Seam: the real review-rounds.sh and the
# real lib behind the recording fake gh (S216 pattern), REST data in the #792
# shape: a round-1 Reviewer comment, two lens-Adapter comments (a Review record
# whose floor-basis starts `Lens-Adapter run <n>`), a round-2 Reviewer comment.
#
# Kill table (sandbox mutations this case must not survive):
#   no-flag     the script calls rr_rounds without --exclude-lens (4 rounds, no lens line)
#   no-renumber lens bodies dropped but later rounds not renumbered (round 1 then 4)
#   first-only  only the first lens comment is left out (3 rounds)
#   planning    planning-after reports the uncounted number (4)

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/review-floor-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-floor-helpers.sh"
# shellcheck source=../fixtures/review-rounds-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-rounds-helpers.sh"

RR_SCRIPT="$TEST_REPO_ROOT/review-rounds.sh"
[ -x "$RR_SCRIPT" ] || { fail "S813 — review-rounds.sh is missing or not executable"; test_done; }
command -v jq >/dev/null 2>&1 || { fail "S813 — jq is needed by the fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
rr_setup

rr_out="" rr_err=""
rr_status=0
NL=$'\n'
T1=2026-10-01T10:00:00Z T2=2026-10-02T10:00:00Z T3=2026-10-03T10:00:00Z
T4=2026-10-04T10:00:00Z T5=2026-10-05T10:00:00Z
rev="$(rr_review)"
pln="$(rr_planning)"
lens() { marker Review claude-sonnet-5 high "floor-basis=\"Lens-Adapter run $1; security lens\""; }
notlens() { marker Review claude-sonnet-5 high "floor-basis=\"Reviewer run $1; security lens\""; }

expect_view() { # <label> <want, newline separated, of every review-round/lens/planning/summary line>
  local label="$1" want="$2" got
  [ "$rr_status" -eq 0 ] || fail "S813/$label — exit $rr_status, expected 0"
  got="$(printf '%s\n' "$rr_out" | LC_ALL=C grep -E '^(review-round|lens-comment|planning-after|review-rounds): ')"
  [ "$got" = "$want" ] || fail "S813/$label — expected '$(printf '%s' "$want" | LC_ALL=C tr '\n' '|')', got '$(printf '%s' "$got" | LC_ALL=C tr '\n' '|')'"
  grep -q '^note: severity is not machine-readable' <<<"$rr_out" || fail "S813/$label — the fixed severity note is missing"
}

A_WANT="review-round: 1 at=$T1
lens-comment: after=1 at=$T2
lens-comment: after=1 at=$T3
review-round: 2 at=$T4
review-rounds: 2"

# arm A: the #792 shape, all comments
rr_reset
rr_json "$FAKE_GH_DATA/comments-$RR_PR.json" created_at \
  "$T1" "round 1${NL}${rev}" "$T2" "lens 1${NL}$(lens 1)" "$T3" "lens 2${NL}$(lens 2)" "$T4" "round 2${NL}${rev}"
rr_run "$RR_PR"
expect_view "A #792 shape" "$A_WANT"

# arm B: a Planning record on the issue after round 2 refers to round 2, not 4
rr_json "$FAKE_GH_DATA/comments-$RR_ISSUE.json" created_at "$T5" "plan${NL}${pln}"
rr_run "$RR_PR" "$RR_ISSUE"
expect_view "B planning-after" "review-round: 1 at=$T1
lens-comment: after=1 at=$T2
lens-comment: after=1 at=$T3
review-round: 2 at=$T4
planning-after: 2
review-rounds: 2"

# arm C: one lens comment in a PR review, one in a comment
rr_reset
rr_json "$FAKE_GH_DATA/comments-$RR_PR.json" created_at \
  "$T1" "round 1${NL}${rev}" "$T3" "lens 2${NL}$(lens 2)" "$T4" "round 2${NL}${rev}"
rr_json "$FAKE_GH_DATA/reviews-$RR_PR.json" submitted_at "$T2" "lens 1${NL}$(lens 1)"
rr_run "$RR_PR"
expect_view "C both endpoints" "$A_WANT"

# arm D: two lens comments and no Reviewer comment after them
rr_reset
rr_json "$FAKE_GH_DATA/comments-$RR_PR.json" created_at \
  "$T1" "round 1${NL}${rev}" "$T2" "lens 1${NL}$(lens 1)" "$T3" "lens 2${NL}$(lens 2)"
rr_run "$RR_PR"
expect_view "D no verdict yet" "review-round: 1 at=$T1
lens-comment: after=1 at=$T2
lens-comment: after=1 at=$T3
review-rounds: 1"

# control: the same data with a non-lens floor-basis counts four, no lens line
rr_reset
rr_json "$FAKE_GH_DATA/comments-$RR_PR.json" created_at \
  "$T1" "round 1${NL}${rev}" "$T2" "x${NL}$(notlens 1)" "$T3" "y${NL}$(notlens 2)" "$T4" "round 2${NL}${rev}"
rr_run "$RR_PR"
expect_view "control Reviewer floor-basis" "review-round: 1 at=$T1
review-round: 2 at=$T2
review-round: 3 at=$T3
review-round: 4 at=$T4
review-rounds: 4"

test_done

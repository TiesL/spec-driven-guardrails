#!/usr/bin/env bash
# S814 — rr_rounds --exclude-lens: a lens comment takes no round number and returns as an L row, the prefix test is exact, any other Review body still counts, a bad flag returns 2
# Covers: F42
#
# Issue #804 AC1, AC2, AC4; Architect A74. Seam: rr_rounds of lib/review-rounds.sh
# sourced alone (S250 pattern), rows in and rows out.
#
# Kill table:
#   case-insens  a case-insensitive prefix test (variant f becomes L)
#   glob         a Lens-Adapter* glob (variants d, e become L)
#   position     a prefix test anywhere in the value (variant h becomes L)
#   p-rows       the flag also drops P rows
#   l-advances   an L row advances n
#   default      the flag-less call prints an L row or excludes lens bodies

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
# shellcheck source=../fixtures/review-rounds-lib-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/review-rounds-lib-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT
rrl_init "S814" || test_done

NL=$'\n'
BT='`'
T1=2026-10-01T10:00:00Z T2=2026-10-02T10:00:00Z T3=2026-10-03T10:00:00Z
T4=2026-10-04T10:00:00Z T5=2026-10-05T10:00:00Z
rev="$(rr_review)"
pln="$(rr_planning)"
done_m="$(rr_done)"
fb() { marker Review claude-sonnet-5 high "floor-basis=\"$1\""; }
lens1="$(fb 'Lens-Adapter run 1; x')"
lens2="$(fb 'Lens-Adapter run 2; x')"

# feed_flag <flags...> -- rows: prints rr_rounds output
feed_args() { local rows="$1"; shift; rr_rounds "$@" <<<"$rows"; }
call() { # <mode> <rows> [<args>...]
  local mode="$1" rows="$2"
  shift 2
  rh_run "$mode" feed_args "$rows" "$@"
}

for mode in $RH_MODES; do
  # --- the #792 shape ---
  rows="$(rrl_row "$T1" comment "r1${NL}${rev}")"$'\n'"$(rrl_row "$T2" comment "l1${NL}${lens1}")"$'\n'
  rows="$rows$(rrl_row "$T3" comment "l2${NL}${lens2}")"$'\n'"$(rrl_row "$T4" comment "r2${NL}${rev}")"$'\n'
  rows="$rows$(rrl_row "$T5" issue "plan${NL}${pln}")"
  call "$mode" "$rows" --exclude-lens
  want="R:1:$T1:comment
L:1:$T2:comment
L:1:$T3:comment
R:2:$T4:comment
P:2:$T5:issue"
  [ "$RH_RC" -eq 0 ] || fail "S814/792 [$mode] — exit $RH_RC: $RH_ERR"
  rrl_nf >/dev/null || fail "S814/792 [$mode] — a row without six fields: $RH_OUT"
  [ "$(rrl_view)" = "$want" ] || fail "S814/792 [$mode] — with the flag expected '$(printf '%s' "$want" | LC_ALL=C tr '\n' '|')', got '$(rrl_view | LC_ALL=C tr '\n' '|')'"
  call "$mode" "$rows"
  want="R:1:$T1:comment
R:2:$T2:comment
R:3:$T3:comment
R:4:$T4:comment
P:4:$T5:issue"
  [ "$(rrl_view)" = "$want" ] || fail "S814/default [$mode] — without the flag expected '$(printf '%s' "$want" | LC_ALL=C tr '\n' '|')', got '$(rrl_view | LC_ALL=C tr '\n' '|')'"

  # --- prefix boundaries: one ordinary round, then one variant body ---
  variant() { # <label> <L|R> <body>
    local label="$1" want_kind="$2" body="$3" r
    r="$(rrl_row "$T1" comment "r1${NL}${rev}")"$'\n'"$(rrl_row "$T2" comment "$body")"
    call "$mode" "$r" --exclude-lens
    [ "$RH_RC" -eq 0 ] || { fail "S814/$label [$mode] — exit $RH_RC: $RH_ERR"; return; }
    got="$(rrl_view | LC_ALL=C sed -n '2p')"
    case "$want_kind" in
      L) [ "$got" = "L:1:$T2:comment" ] || fail "S814/$label [$mode] — expected an L row after round 1, got '$got'" ;;
      R) [ "$got" = "R:2:$T2:comment" ] || fail "S814/$label [$mode] — expected round 2, got '$got'" ;;
      P) [ "$got" = "P:1:$T2:comment" ] || fail "S814/$label [$mode] — expected a P row, got '$got'" ;;
    esac
  }
  variant "a prefix run" L "x${NL}$(fb 'Lens-Adapter run 1; x')"
  variant "b exact" L "x${NL}$(fb 'Lens-Adapter')"
  variant "c colon" L "x${NL}$(fb 'Lens-Adapter: x')"
  variant "d Lens-Adapterx" R "x${NL}$(fb 'Lens-Adapterx')"
  variant "e Lens-Adapter2" R "x${NL}$(fb 'Lens-Adapter2')"
  variant "f lower case" R "x${NL}$(fb 'lens-adapter run 1')"
  variant "g leading space" R "x${NL}$(fb ' Lens-Adapter')"
  variant "h not at start" R "x${NL}$(fb 'Reviewer; Lens-Adapter')"
  variant "i no floor-basis" R "x${NL}$(marker Review claude-sonnet-5 high)"
  variant "j near-miss" R '<!-- model-record: stage=Review model="x" floor-basis="Lens-Adapter run 1 no closing'
  variant "k legacy" R "legacy${NL}${done_m}"
  variant "l fenced lens, live ordinary" R "Example:${NL}\`\`\`${NL}${lens1}${NL}\`\`\`${NL}${rev}"
  variant "l tilde" R "Example:${NL}~~~${NL}${lens1}${NL}~~~${NL}${rev}"
  variant "l blockquote" R "> ${lens1}${NL}${rev}"
  variant "l code span" R "see ${BT}${lens1}${BT}${NL}${rev}"
  variant "m Planning first, lens second" P "${pln}${NL}${lens1}"
  variant "n ordinary first, lens second" R "${rev}${NL}${lens1}"

  # a lens comment before any counted round: L row with n=0, no round spent
  r="$(rrl_row "$T1" comment "l${NL}${lens1}")"$'\n'"$(rrl_row "$T2" comment "r${NL}${rev}")"
  call "$mode" "$r" --exclude-lens
  [ "$(rrl_view)" = "L:0:$T1:comment
R:1:$T2:comment" ] || fail "S814/lens-first [$mode] — got '$(rrl_view | LC_ALL=C tr '\n' '|')'"
  # an issue-source lens body gives no row
  call "$mode" "$(rrl_row "$T1" issue "l${NL}${lens1}")" --exclude-lens
  [ -z "$RH_OUT" ] || fail "S814/issue-lens [$mode] — an issue lens body gave a row: '$RH_OUT'"
  # a P row after only a lens comment is dropped
  call "$mode" "$(rrl_row "$T1" comment "l${NL}${lens1}")"$'\n'"$(rrl_row "$T2" issue "p${NL}${pln}")" --exclude-lens
  [ "$(rrl_view)" = "L:0:$T1:comment" ] || fail "S814/p-after-lens-only [$mode] — got '$(rrl_view | LC_ALL=C tr '\n' '|')'"

  # --- a bad argument: nothing on stdout, a line on stderr, return 2 ---
  for bad in "--exclude-lenses" "--exclude-lens=1" "-x" ""; do
    call "$mode" "$(rrl_row "$T1" comment "r${NL}${rev}")" "$bad"
    [ "$RH_RC" -eq 2 ] || fail "S814/bad-arg [$mode] — '$bad' returned $RH_RC, expected 2"
    [ -z "$RH_OUT" ] || fail "S814/bad-arg [$mode] — '$bad' printed on stdout: '$RH_OUT'"
    [ -n "$RH_ERR" ] || fail "S814/bad-arg [$mode] — '$bad' printed nothing on stderr"
  done
  call "$mode" "$(rrl_row "$T1" comment "r${NL}${rev}")" --exclude-lens --exclude-lens
  [ "$RH_RC" -eq 2 ] && [ -z "$RH_OUT" ] || fail "S814/bad-arg [$mode] — two arguments returned $RH_RC with stdout '$RH_OUT'"
done

test_done

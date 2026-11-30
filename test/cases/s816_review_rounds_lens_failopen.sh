#!/usr/bin/env bash
# S816 — review-rounds.sh with lens comments stays fail-open and locale-safe: a failed fetch or an unreadable marker gives a stderr warning, no count and no lens line, exit 0
# Covers: F42
#
# Issue #804 AC6; Architect A74. Seam: the S217/S234 fake gh and tool shims on the
# #792 shape. Kill table:
#   zero-on-fail  a failed rr_rounds --exclude-lens read prints review-rounds: 0
#   early-lens    a lens line printed before the failure is known
#   locale        a missing LC_ALL=C changes the UTF-8 arm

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
[ -x "$RR_SCRIPT" ] || { fail "S816 — review-rounds.sh is missing or not executable"; test_done; }
command -v jq >/dev/null 2>&1 || { fail "S816 — jq is needed by the fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
rr_setup

rr_out="" rr_err=""
rr_status=0
NL=$'\n'
T1=2026-10-01T10:00:00Z T2=2026-10-02T10:00:00Z T3=2026-10-03T10:00:00Z T4=2026-10-04T10:00:00Z
rev="$(rr_review)"
lens() { marker Review claude-sonnet-5 high "floor-basis=\"Lens-Adapter run $1; security lens\""; }
seed() {
  rr_reset
  rr_json "$FAKE_GH_DATA/comments-$RR_PR.json" created_at \
    "$T1" "round 1${NL}${rev}" "$T2" "lens 1${NL}$(lens 1)" "$T3" "lens 2${NL}$(lens 2)" "$T4" "round 2${NL}${rev}"
}
no_output() { # <label>: warning on stderr, no count, no lens line, exit 0
  [ "$rr_status" -eq 0 ] || fail "S816/$1 — exit $rr_status, expected 0"
  grep -qi 'warning' <<<"$rr_err" || fail "S816/$1 — no warning on stderr: '$rr_err'"
  [ -z "$rr_out" ] || fail "S816/$1 — stdout was not empty: '$rr_out'"
}

# baseline: the lens PR counts 2 with two lens lines (else the arms below are vacuous)
seed
rr_run "$RR_PR"
[ "$(rr_lines '^review-rounds: ')" = "review-rounds: 2" ] && [ "$(rr_lines '^lens-comment: ' | wc -l | tr -d ' ')" = 2 ] \
  || fail "S816/baseline — the lens PR did not give 2 rounds and 2 lens lines: $rr_out"

# A, B: a failed endpoint
seed; FAKE_GH_FAIL=1 rr_run "$RR_PR"; no_output "A failed fetch"
seed; rm -f "${FAKE_GH_DATA:?}/reviews-${RR_PR:?}.json"; rr_run "$RR_PR"; no_output "B reviews unreadable"

# C: gh absent
seed
nogh="$SANDBOX/nogh"
mkdir -p "$nogh"
for p in /usr/bin/* /bin/*; do
  b="${p##*/}"
  [ "$b" = gh ] && continue
  [ -e "$nogh/$b" ] || ln -s "$p" "$nogh/$b" 2>/dev/null
done
if [ -z "$(PATH="$nogh" command -v gh 2>/dev/null)" ]; then
  rr_out="$(cd "$RR_CWD" && PATH="$nogh" "$RR_SCRIPT" "$RR_PR" 2>"$SANDBOX/e")"; rr_status=$?; rr_err="$(cat "$SANDBOX/e")"
  no_output "C gh absent"
fi

# D: lib unreadable (a copy of the script without its lib)
seed
cp "$RR_SCRIPT" "$SANDBOX/rr-copy.sh"
rr_out="$(cd "$RR_CWD" && PATH="$RR_BIN:$PATH" bash "$SANDBOX/rr-copy.sh" "$RR_PR" 2>"$SANDBOX/e")"; rr_status=$?; rr_err="$(cat "$SANDBOX/e")"
no_output "D lib missing"

# E: a tool shim that fails inside rr_rounds
for tool in tr sort grep; do
  seed
  shim="$SANDBOX/shim-$tool"
  mkdir -p "$shim"
  printf '#!/bin/sh\necho x >> "%s/ran"\nexit 2\n' "$shim" >"$shim/$tool"
  chmod +x "$shim/$tool"
  rr_out="$(cd "$RR_CWD" && PATH="$shim:$RR_BIN:$PATH" "$RR_SCRIPT" "$RR_PR" 2>"$SANDBOX/e")"; rr_status=$?; rr_err="$(cat "$SANDBOX/e")"
  if [ -s "$shim/ran" ]; then
    no_output "E $tool shim"
  else
    fail "S816/E $tool shim — the shim never ran, so the arm proves nothing"
  fi
done

# F: a UTF-8 locale gives the same output as LC_ALL=C, also with an invalid byte on a lens marker line
seed
rr_json "$FAKE_GH_DATA/comments-$RR_PR.json" created_at \
  "$T1" "round 1${NL}${rev}" "$T2" "lens 1${NL}$(lens 1)${NL}caf$(printf '\303\251') $(printf '\377')" "$T3" "lens 2${NL}$(lens 2)" "$T4" "round 2${NL}${rev}"
rr_run "$RR_PR"; want="$rr_out"
c_view="$(printf '%s\n' "$want" | LC_ALL=C grep -E '^(review-round|lens-comment|review-rounds)')"
[ "$(rr_lines '^review-rounds: ')" = "review-rounds: 2" ] || fail "S816/F — the C-locale run did not count 2: $want"
for loc in en_US.UTF-8 C.UTF-8; do
  locale -a 2>/dev/null | grep -qix "${loc//-/}\|$loc" || [ "$loc" = en_US.UTF-8 ] || continue
  got="$(cd "$RR_CWD" && LC_ALL= LANG="$loc" PATH="$RR_BIN:$PATH" "$RR_SCRIPT" "$RR_PR" 2>/dev/null)"
  [ "$got" = "$want" ] || fail "S816/F — under LANG=$loc the output differs from the C-locale output"
done
: "$c_view"
grep -q '^export LC_ALL=C' "$RR_SCRIPT" || fail "S816/F — the script no longer begins with export LC_ALL=C"

test_done

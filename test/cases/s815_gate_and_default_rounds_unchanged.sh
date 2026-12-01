#!/usr/bin/env bash
# S815 — the carry-forward gate and the default round definition do not move: the gate reads all four #792 bodies with its output byte-equal, rr_rounds without the flag is unchanged, and script and gate agree when no lens comment exists
# Covers: F42
#
# Issue #804 AC5 (amended by A74); Architect A74. Seam: byte comparison against the
# base tree 5466525 (git archive, extracted outside the repo) for the gate and the
# flag-less lib output; the two real scripts on the same fake data for agreement
# (S253 pattern). A regression guard: green before and after the change, so the
# arms are proven by mutation, not by a red run. Kill table:
#   gate-flag    the gate calls rr_rounds --exclude-lens (the lens finding goes missing)
#   default-excl the default excludes lens (the #792 shape prints 2 rounds flag-less)
#   disagree     script and gate disagree on a PR with no lens comment
#   stray-L      a flag-less L row
#   skills-edit  any edit under skills/ or to the gate
# The base-tree arms are skipped (with a note) when the base commit is not in this clone.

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

BASE=5466525
RRS="$TEST_REPO_ROOT/review-rounds.sh"
GATE="$TEST_REPO_ROOT/skills/pre-merge-review/finding-carryforward-gate.sh"
[ -x "$RRS" ] && [ -x "$GATE" ] || { fail "S815 — review-rounds.sh or the gate is missing or not executable"; test_done; }
command -v jq >/dev/null 2>&1 || { fail "S815 — jq is needed by the fake gh"; test_done; }
sandbox_create
trap sandbox_destroy EXIT
rr_setup

rr_out="" rr_err=""
rr_status=0
NL=$'\n'
T0=2026-09-30T09:00:00Z T1=2026-10-01T10:00:00Z T2=2026-10-02T10:00:00Z T3=2026-10-03T10:00:00Z T4=2026-10-04T10:00:00Z
rev="$(rr_review)"
lens() { marker Review claude-sonnet-5 high "floor-basis=\"Lens-Adapter run $1; security lens\""; }
op() { rr_finding "$1" open; }

have_base=0
BASE_TREE="$SANDBOX/base-tree"
if git -C "$TEST_REPO_ROOT" cat-file -e "$BASE^{commit}" 2>/dev/null; then
  mkdir -p "$BASE_TREE"
  if git -C "$TEST_REPO_ROOT" archive "$BASE" | tar -x -C "$BASE_TREE" 2>/dev/null; then have_base=1; fi
fi
[ "$have_base" -eq 1 ] || echo "S815 — note: base commit $BASE not in this clone, base-tree arms skipped"

# static: the gate and skills/ are untouched, the gate never passes the flag
if [ "$have_base" -eq 1 ]; then
  cmp -s "$BASE_TREE/skills/pre-merge-review/finding-carryforward-gate.sh" "$GATE" || fail "S815/gate-bytes — the gate differs from $BASE"
  if ! diff -r "$BASE_TREE/skills" "$TEST_REPO_ROOT/skills" >/dev/null 2>&1; then
    fail "S815/skills — something under skills/ differs from $BASE"
  fi
fi
if grep -q -- '--exclude-lens' "$GATE"; then fail "S815/gate-flag — the gate source contains --exclude-lens"; fi

# the #792 shape with a finding open in lens 1, dropped by lens 2 and by round 2
seed_lens() {
  rr_reset
  rr_json "$FAKE_GH_DATA/comments-$RR_PR.json" created_at \
    "$T1" "round 1${NL}${rev}" "$T2" "lens 1${NL}$(lens 1)${NL}$(op f)" "$T3" "lens 2${NL}$(lens 2)" "$T4" "round 2${NL}${rev}"
}
run_in() { # <script> -> sets rr_out rr_err rr_status
  rr_script_run "$1" "$RR_PR"
}
seed_lens
run_in "$GATE"
work_out="$rr_out" work_err="$rr_err" work_st="$rr_status"
printf '%s\n' "$work_out" | LC_ALL=C grep -q '^finding-carryforward: f was open in the previous round and is missing from this one' \
  || fail "S815/lens-finding — the gate did not report the finding the lens comments carry: $work_out"
if [ "$have_base" -eq 1 ]; then
  run_in "$BASE_TREE/skills/pre-merge-review/finding-carryforward-gate.sh"
  [ "$rr_out" = "$work_out" ] && [ "$rr_err" = "$work_err" ] && [ "$rr_status" = "$work_st" ] \
    || fail "S815/gate-bytes — the gate's stdout, stderr or status differ from $BASE on the lens PR"
fi

# a PR with no lens comment: script and gate agree; the script's output equals the base script's
rr_reset
rr_json "$FAKE_GH_DATA/comments-$RR_PR.json" created_at \
  "$T1" "round 1${NL}${rev}${NL}$(op x)" "$T2" "round 2${NL}${rev}" "$T3" "round 3${NL}${rev}"
run_in "$RRS"
new_rrs="$rr_out"
grep -q '^lens-comment:' <<<"$new_rrs" && fail "S815/no-lens — a lens-comment line on a PR without a lens comment"
[ "$(grep -c '^review-round: ' <<<"$new_rrs")" = 3 ] || fail "S815/agree — the script did not count 3 rounds: $new_rrs"
run_in "$GATE"
[ "$(rr_gate_slugs)" = "x" ] || fail "S815/agree — the gate did not walk the same 3 rounds (reported '$(rr_gate_slugs)')"
if [ "$have_base" -eq 1 ]; then
  run_in "$BASE_TREE/review-rounds.sh"
  [ "$rr_out" = "$new_rrs" ] || fail "S815/script-bytes — review-rounds.sh differs from $BASE on a PR without a lens comment"
fi

# the flag-less lib: same rows as the base lib, never an L row
rows="$(printf '%s\t%s\t-\t%s\n' "$T1" comment "r1${NL}${rev}" | LC_ALL=C tr '\n' '\001' | LC_ALL=C sed 's/\x01$/\n/')"
build_rows() {
  local t b
  for pair in "$T1|r1${NL}${rev}" "$T2|l${NL}$(lens 1)" "$T3|l${NL}$(lens 2)" "$T4|r2${NL}${rev}"; do
    t="${pair%%|*}"; b="${pair#*|}"
    printf '%s\tcomment\t-\t%s\n' "$t" "$(printf '%s' "$b" | LC_ALL=C tr '\n' '\001')"
  done
}
rows="$(build_rows)"
new_lib="$( (. "$TEST_REPO_ROOT/lib/review-rounds.sh"; rr_rounds <<<"$rows") )"
printf '%s\n' "$new_lib" | LC_ALL=C grep -q '^L' && fail "S815/stray-L — a flag-less L row"
[ "$(printf '%s\n' "$new_lib" | LC_ALL=C grep -c '^R')" = 4 ] || fail "S815/default — the flag-less lib did not print four R rows for the #792 shape"
if [ "$have_base" -eq 1 ]; then
  base_lib="$( (. "$BASE_TREE/lib/review-rounds.sh"; rr_rounds <<<"$rows") )"
  [ "$base_lib" = "$new_lib" ] || fail "S815/lib-bytes — the flag-less rr_rounds output differs from $BASE"
fi

test_done

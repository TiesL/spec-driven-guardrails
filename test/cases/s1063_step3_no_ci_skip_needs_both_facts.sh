#!/usr/bin/env bash
# S1063 — a reader applying step 3 is told to skip to step 4 only when the project has no workflow and `gh pr checks` reports no checks (#998 AC2)
# Covers: F33, F55
#
# Seam: step 3 of "Wrapping up" in the four copies, applied in order to four project states
# by the reader model in test/fixtures/wf998.py (`table`). The states are the issue's three,
# (i) no workflow and no checks reported, (ii) a workflow and no checks reported yet (the
# run has not registered), (iii) a workflow and a pending or failed check, and a fourth that
# is QA's: (iv) no workflow and a check from another CI service. The three of the issue
# cannot falsify a variant that skips on "no workflow" alone: it answers (i), (ii) and (iii)
# as the accepted sentence does and differs only at (iv). The expected tables are typed in
# this case, not in the fixture, so the reader model and its oracle are two texts.
# Controls: the accepted sentence in place gives skip, wait, wait, wait; a variant that skips
# on "no checks reported" alone, one on "no workflow" alone, one on either fact, one with no
# condition, one that names no step 4, and the accepted sentence after the waiter instruction
# each give a different table, as do two paraphrases not derived from the accepted wording.
# A mutation that applies to nothing fails the case.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf998-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf998_recorded S1063

# tbl I II III IV: the table as the fixture prints it.
tbl() { printf 'i: %s\nii: %s\niii: %s\niv: %s' "$@"; }
flat() { printf '%s' "$1" | tr '\n' ' '; }
GOOD_TABLE="$(tbl skip wait wait wait)"

# wf998_four ROOT: the copies under ROOT whose table is not GOOD_TABLE, one line each.
wf998_four() {
  local f t
  for f in $WF998_FILES; do
    [ -f "$1/$f" ] || { echo "$f: missing file"; continue; }
    t="$(wf998 table "$1/$f" 2>&1)" || { echo "$f: $(flat "$t")"; continue; }
    [ "$t" = "$GOOD_TABLE" ] || echo "$f: $(flat "$t")"
  done
}
make_tree() {
  local f
  rm -rf "$1"
  for f in $WF998_FILES; do
    mkdir -p "$1/$(dirname "$f")"
    cp "$SANDBOX/good.md" "$1/$f"
  done
  if [ -n "${2:-}" ]; then cp "$3" "$1/$2"; fi
}
nlines() { local n=0 l; while IFS= read -r l; do [ -z "$l" ] || n=$((n + 1)); done <<<"$1"; echo "$n"; }

# The real files: (i) is told to skip, (ii), (iii) and (iv) reach the waiter.
while IFS= read -r line; do
  [ -z "$line" ] || fail "S1063/real — expected '$(flat "$GOOD_TABLE")' but $line"
done <<<"$(wf998_four "$TEST_REPO_ROOT")"

# Positive control.
wf998_good S1063
t="$(wf998 table "$SANDBOX/good.md")"
[ "$t" = "$GOOD_TABLE" ] || fail "S1063/control — the accepted sentence in place gives '$(flat "$t")'"
make_tree "$SANDBOX/tree"
[ -z "$(wf998_four "$SANDBOX/tree")" ] || fail "S1063/control — four good copies are reported: $(wf998_four "$SANDBOX/tree" | tr '\n' '|')"

# Negative controls: the variant file, the table it must give, and a note. The variant is
# reported in each of the four copies in turn, and only there.
#   checks-alone     skips (ii) as well: the run has not registered yet, the waiter is still needed
#   workflow-alone   skips (iv) as well: a check from another CI service exists and is waited for
#   either           both of those
#   unconditional    skips every state
#   no-step4         names no step 4 for (i)
#   after-waiter     (i) reaches the waiter instruction before the sentence
check_variant() { # ID FILE EXPECTED-TABLE
  local id="$1" file="$2" want="$3" got f out
  got="$(wf998 table "$file")"
  [ "$got" = "$want" ] || fail "S1063/neg-$id — expected '$(flat "$want")' but a reader gets '$(flat "$got")'"
  [ "$got" != "$GOOD_TABLE" ] || fail "S1063/neg-$id — the variant answers as the accepted sentence does, so it proves nothing"
  for f in $WF998_FILES; do
    make_tree "$SANDBOX/t2" "$f" "$file"
    out="$(wf998_four "$SANDBOX/t2")"
    [ "$(nlines "$out")" = 1 ] && [[ "$out" == "$f: "* ]] \
      || fail "S1063/neg-$id/$f — expected only $f reported (got: $(printf '%s' "$out" | tr '\n' '|'))"
  done
}
for spec in "checks-alone|$(tbl skip skip wait wait)" "workflow-alone|$(tbl skip wait wait skip)" \
  "either|$(tbl skip skip wait skip)" "unconditional|$(tbl skip skip skip skip)" \
  "no-step4|$(tbl skip-no-step4 wait wait wait)" "after-waiter|$(tbl wait wait wait wait)"; do
  name="${spec%%|*}"
  wf998_mut S1063 "$name" || continue
  check_variant "$name" "$SANDBOX/m.$name" "${spec#*|}"
done

# Two paraphrases that are not the accepted sentence with a part cut out.
for spec in "para-checks|If \`gh pr checks <pr-number>\` reports no checks, the PR has nothing to wait for: skip the rest of this step and go to step 4.|$(tbl skip skip wait wait)" \
  "para-workflow|If the project has no CI workflow yet, the PR has nothing to wait for: skip the rest of this step and go to step 4.|$(tbl skip wait wait skip)"; do
  name="${spec%%|*}"
  rest="${spec#*|}"
  wf998 swap "$SANDBOX/good.md" "$SANDBOX/m.$name" "${rest%|*}" 2>"$SANDBOX/m.err" \
    || { fail "S1063/$name — the swap did not apply: $(cat "$SANDBOX/m.err")"; continue; }
  check_variant "$name" "$SANDBOX/m.$name" "${rest##*|}"
done

test_done

#!/usr/bin/env bash
# S1062 — step 3 holds the accepted no-CI skip sentence once, directly after its first sentence and before the waiter sentence, in all four copies; no other byte of steps 3 and 4 changes (#998 AC1)
# Covers: F33, F55
#
# Seam: step 3 and step 4 of "Wrapping up" in policy/WORKFLOW.md, WORKFLOW.md,
# adapters/codex/AGENTS.md and the root AGENTS.md, read through test/fixtures/wf998.py.
# The sentence is reserved text, accepted exactly as written (R8): pinned byte for byte,
# once in step 3 (nowhere else in the file), after the first sentence and before the
# sentence that holds wait-for-ci.sh. "No other byte" is a comparison with the text of
# both steps before #998, recorded in test/fixtures/wf998-step{3,4}-base.txt with a
# SHA-256 each (test/fixtures/wf998-cases.sh), not read from a commit.
# Controls: a scratch copy with the sentence in place passes; each mutation (twice,
# elsewhere in the file, after the waiter, before the first sentence, one word changed, one
# byte changed elsewhere in step 3, one in step 4, one extra space, dropped) is reported by
# name, in each of the four copies in turn and in no other copy. A mutation that applies to
# nothing fails the case.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/wf998-cases.sh"

sandbox_create
trap sandbox_destroy EXIT

wf998_recorded S1062

# The accepted sentence and the two sentences it sits between, typed here once more so the
# placement has a second oracle that does not go through the fixture.
# shellcheck disable=SC2016  # the backticks are literal text
sentence='If the project has no CI workflow yet (nothing under `.github/workflows/`) and `gh pr checks <pr-number>` says no checks are reported, the PR has nothing to wait for: skip the rest of this step and go to step 4.'
[ "$(wf998 sentence)" = "$sentence" ] || fail "S1062 — the fixture's sentence is not the accepted wording typed in this case"
needle="asking prematurely just costs a round trip. ${sentence} Don't poll"

# wf998_four ROOT: one "FILE: problems" line per copy under ROOT that has a problem.
wf998_four() {
  local f p
  for f in $WF998_FILES; do
    [ -f "$1/$f" ] || { echo "$f: missing file"; continue; }
    p="$(wf998 check "$1/$f" 2>&1)" || { echo "$f: $(printf '%s' "$p" | tr '\n' ';')"; continue; }
    [ -z "$p" ] || echo "$f: $(printf '%s' "$p" | tr '\n' ';')"
  done
}
# make_tree DIR [FILE MUTANT]: all four copies are the good file, except FILE (mutant).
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

# The real files: all four carry it, in place, and nothing else of steps 3 and 4 moved.
while IFS= read -r line; do
  [ -z "$line" ] || fail "S1062/real — $line"
done <<<"$(wf998_four "$TEST_REPO_ROOT")"
for f in $WF998_FILES; do
  [ -f "$TEST_REPO_ROOT/$f" ] || continue
  [ "$(grep -cF -- "$needle" "$TEST_REPO_ROOT/$f")" = 1 ] \
    || fail "S1062/real-context — $f: the sentence is not between \"...just costs a round trip.\" and \"Don't poll\" (once)"
done

# Positive control: the recorded base with the sentence put in place passes, and the second
# oracle agrees with the fixture on it.
wf998_good S1062
p="$(wf998 check "$SANDBOX/good.md")"
[ -z "$p" ] || fail "S1062/control — the sentence in place is reported: $(printf '%s' "$p" | tr '\n' ';')"
[ "$(grep -cF -- "$needle" "$SANDBOX/good.md")" = 1 ] || fail "S1062/control — the context literal does not hold in the control file"
make_tree "$SANDBOX/tree"
[ -z "$(wf998_four "$SANDBOX/tree")" ] || fail "S1062/control — four good copies are reported: $(wf998_four "$SANDBOX/tree" | tr '\n' '|')"

# Negative controls: NAME:PROBLEM. Each mutation of a good copy is reported as PROBLEM, and
# applied to one of the four copies at a time it is reported for that copy only.
for pair in dup:step3-count elsewhere:outside-step3 after-waiter:place-before-waiter \
  before-first:place-after-first wording:step3-wording other-step3:step3-bytes \
  other-step4:step4-bytes space:step3-bytes drop:step3-missing; do
  name="${pair%%:*}"
  want="${pair#*:}"
  wf998_mut S1062 "$name" || continue
  grep -q "^$want:" <<<"$(wf998 check "$SANDBOX/m.$name")" \
    || fail "S1062/neg-$name — the mutation was not reported as $want (got: $(wf998 check "$SANDBOX/m.$name" | cut -d: -f1 | tr '\n' ' '))"
  for f in $WF998_FILES; do
    make_tree "$SANDBOX/t2" "$f" "$SANDBOX/m.$name"
    out="$(wf998_four "$SANDBOX/t2")"
    [ "$(nlines "$out")" = 1 ] && [[ "$out" == "$f: "*"$want:"* ]] \
      || fail "S1062/neg-$name/$f — expected only $f reported as $want (got: $(printf '%s' "$out" | tr '\n' '|'))"
  done
done

test_done

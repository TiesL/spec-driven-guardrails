#!/usr/bin/env bash
# S965 — a heading inside a fenced code block is not an ID, a duplicate, a target or a marker scope (#760 AC2)
# Covers: F13
#
# Seam: the command line of templates/check-traceability.sh on fixture project
# directories (exit status, stderr). A91 (#760).
# Falsifiers: a fenced `### F9` reported uncovered, counted as a duplicate,
# resolving a Covers: token, or taking a pending marker; a marker under
# `### F2: b` reported as an ERROR row. Under #916 and Decision 34, the
# fenced-marker fixture exits 0 without a pending or misplaced marker finding.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

script="$TEST_REPO_ROOT/templates/check-traceability.sh"
[ -x "$script" ] || { fail "missing or not executable: templates/check-traceability.sh"; test_done; }

sandbox_create
trap sandbox_destroy EXIT

# build <name> <prd> <scenarios>: a fixture project; prints its path.
build() {
  local path="$SANDBOX/$1"
  mkdir -p "$path"
  printf '%s
' "$2" > "$path/PRD.md"
  printf '%s
' "$3" > "$path/TEST-SCENARIOS.md"
  echo "$path"
}

# run <project>: sets OUT and RC (CI unset: the commit-time mode is not used).
run() { OUT="$(env -u CI "$script" "$@" 2>&1)"; RC=$?; }

# names <file> <line> <text>: one output line holds file:line and the text.
names() {
  local l
  while IFS= read -r l; do
    case "$l" in *"$1:$2"*"$3"*) return 0 ;; esac
  done <<<"$OUT"
  return 1
}

fence_tick='```'
fence_tilde='~~~'

for f in "$fence_tick" "$fence_tilde"; do
  tag="$f"
  # Only occurrence of ### F9 is fenced: not uncovered.
  p="$(build fz "### F1 — a
$f
### F9 — in a fence
$f" '### S1 — x
**Covers:** F1')"
  run "$p"
  [ "$RC" -eq 0 ] || fail "S965 [$tag] — fenced F9 gave exit $RC: $OUT"
  case "$OUT" in *F9*) fail "S965 [$tag] — fenced F9 is mentioned: $OUT" ;; esac

  # A real F9 outside plus a fenced one: not a duplicate.
  p="$(build fd "### F1 — a
### F9 — real
$f
### F9 — in a fence
$f" '### S1 — x
**Covers:** F1, F9')"
  run "$p"
  [ "$RC" -eq 0 ] || fail "S965 [$tag] — real F9 plus fenced F9 gave exit $RC: $OUT"
  case "$OUT" in *"more than once"*) fail "S965 [$tag] — fenced F9 counted as a duplicate: $OUT" ;; esac

  # Fenced F9 only: not a resolvable Covers: target.
  p="$(build ft "### F1 — a
$f
### F9 — in a fence
$f" '### S1 — x
**Covers:** F1, F9')"
  run "$p"
  [ "$RC" -ne 0 ] || fail "S965 [$tag] — a Covers: token resolved to a fenced F9"
  assert_contains "S965 [$tag] — unresolved F9 named" "refers to F9" "$OUT"

  # The same rule in the scenarios file: a fenced ### S9 beside a real one.
  p="$(build fs "### F1 — a" "### S9 — real
**Covers:** F1
$f
### S9 — in a fence
$f")"
  run "$p"
  [ "$RC" -eq 0 ] || fail "S965 [$tag] — scenarios file: fenced S9 gave exit $RC: $OUT"
  case "$OUT" in *"more than once"*) fail "S965 [$tag] — scenarios file: fenced S9 counted twice: $OUT" ;; esac

  # A closed fence ends: a heading after it is read again.
  p="$(build fa "### F1 — a
$f
text
$f
### F2 — after the fence" '### S1 — x
**Covers:** F1')"
  run "$p"
  [ "$RC" -ne 0 ] || fail "S965 [$tag] — heading after a closed fence was not read"
  assert_contains "S965 [$tag] — F2 after the fence reported" "F2 has no scenario covering it" "$OUT"
done

# A longer opening fence is not closed by a shorter run: the F9 stays hidden.
p="$(build flong "### F1 — a
\`\`\`\`
\`\`\`
### F9 — still in the fence
\`\`\`\`" '### S1 — x
**Covers:** F1')"
run "$p"
[ "$RC" -eq 0 ] || fail "S965 — four-backtick fence closed by three: $OUT"

# Marker under a punctuated heading is a marker, not an ERROR row.
p="$(build mk "### F1 — a
### F2: b
**Covered by:** pending (#760)" '### S1 — x
**Covers:** F1')"
run --allow-pending "$p"
[ "$RC" -eq 0 ] || fail "S965 — marker under '### F2: b' gave exit $RC: $OUT"
case "$OUT" in *"malformed or misplaced"*) fail "S965 — marker under '### F2: b' is an ERROR row: $OUT" ;; esac
assert_contains "S965 — marker attaches to F2" "F2 is pending its scenarios (#760)" "$OUT"

# Marker under a fenced ### F9 attaches to no ID.
p="$(build mf "### F1 — a
$fence_tick
### F9 — in a fence
**Covered by:** pending (#760)
$fence_tick" '### S1 — x
**Covers:** F1')"
run --allow-pending "$p"
case "$OUT" in *"F9 is pending"*) fail "S965 — a marker under a fenced F9 attached to F9: $OUT" ;; esac
case "$OUT" in *"malformed or misplaced"*) fail "S965 — the fenced marker was reported as misplaced: $OUT" ;; esac
[ "$RC" -eq 0 ] || fail "S965 — a marker inside a fence gave exit $RC: $OUT"

test_done "S965"

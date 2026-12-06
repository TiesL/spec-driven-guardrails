#!/usr/bin/env bash
# S964 — a heading ID followed by punctuation is read as an ID (#760 AC1)
# Covers: F13
#
# Seam: the command line of templates/check-traceability.sh on fixture project
# directories (exit status, stderr). A91 (#760).
# Falsifiers: F2 under `### F2: b`, `### F2. b` or `### F2—b` escapes link 1
# (exit 0); `### F2 b` stops being reported; `### Fix 2: x` becomes an ID.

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

scen='### S1 — only scenario
**Covers:** F1'

# Each heading form for F2 must be read as an ID: F2 is uncovered, by name.
for form in '### F2: b' '### F2. b' '### F2—b' '### F2 b'; do
  p="$(build "ac1" "### F1 — a
$form" "$scen")"
  run "$p"
  [ "$RC" -ne 0 ] || fail "S964 — '$form': exit 0, F2 escaped link 1: $OUT"
  assert_contains "S964 — '$form' names F2" "F2 has no scenario covering it" "$OUT"
done

# Headings that are not IDs behave as before: no ID, no finding.
for form in '### Fix 2: x' '### F2.1 x' '### F2:b' '### F1-name'; do
  p="$(build "ac1n" "### F1 — a
$form" "$scen")"
  run "$p"
  [ "$RC" -eq 0 ] || fail "S964 — '$form' is not an ID but gave exit $RC: $OUT"
  case "$OUT" in *"F2 has no scenario"*) fail "S964 — '$form' was read as ID F2: $OUT" ;; esac
done

# A punctuated heading that is covered passes (the form is read, not rejected).
p="$(build "ac1c" "### F1 — a
### F2: b" '### S1 — x
**Covers:** F1, F2')"
run "$p"
[ "$RC" -eq 0 ] || fail "S964 — covered '### F2: b' gave exit $RC: $OUT"
assert_contains "S964 — covered run prints ok" "traceability: ok" "$OUT"

test_done "S964"

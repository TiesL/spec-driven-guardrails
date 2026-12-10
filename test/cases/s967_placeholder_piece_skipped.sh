#!/usr/bin/env bash
# S967 — a Covers: piece that is entirely one placeholder stays skipped; any other piece with < is reported (#760 AC3)
# Covers: F13
#
# Seam: the command line of templates/check-traceability.sh on fixture project
# directories (exit status, stderr). A91 (#760).
# Falsifiers: `<F1>`, `<F1, S2>`, `<F1>, <S2>` or the scaffold line
# `<F<n>>` gives a finding or a failing exit; a piece with text outside its
# angle brackets (`<F1> and F2`, `<F1> <F2>`, `x<F1>`, `F<1>`) passes.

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

prd='### F1 — a'
base='### S1 — real coverage
**Covers:** F1

### S2 — placeholder'

for ph in '<F1>' '<F1, S2>' '<F1>, <S2>' '<F<n>>' 'F1, <F2>'; do
  p="$(build ph "$prd" "$base
**Covers:** $ph")"
  run "$p"
  [ "$RC" -eq 0 ] || fail "S967 — placeholder '$ph' gave exit $RC: $OUT"
  case "$OUT" in *"Covers: field"*) fail "S967 — placeholder '$ph' was reported: $OUT" ;; esac
  assert_contains "S967 — '$ph' run prints ok" "traceability: ok" "$OUT"
done

for bad in '<F1> <F2>' '<F1> and F2' 'x<F1>' 'F<1>' '<F1' 'F1>' '<F1>x'; do
  p="$(build bad "$prd" "$base
**Covers:** $bad")"
  run "$p"
  [ "$RC" -ne 0 ] || fail "S967 — piece '$bad' passed"
  n="$(grep -nF -x -- "**Covers:** $bad" "$p/TEST-SCENARIOS.md" | head -1 | cut -d: -f1)"
  names TEST-SCENARIOS.md "$n" "$bad" || fail "S967 — no finding names TEST-SCENARIOS.md:$n and '$bad': $OUT"
done

test_done "S967"

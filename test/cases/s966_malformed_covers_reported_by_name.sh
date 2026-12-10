#!/usr/bin/env bash
# S966 — a malformed Covers: field is reported by file, line and text, and the run fails (#760 AC3)
# Covers: F13
#
# Seam: the command line of templates/check-traceability.sh on fixture project
# directories (exit status, stderr). A91 (#760).
# Falsifiers: any of the six forms passes (exit 0), or fails without a line
# naming the file, the line number and the offending text. The forms sit on a
# line after a valid, fully covering field, so only the malformed line can
# fail the run. An empty piece is reported on the line that holds the comma
# (A91 Decision 3); the next line is prose.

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

prd='### F1 — a
### F2 — b'
valid='### S1 — covers all
**Covers:** F1, F2

### S2 — the malformed one'

# check <label> <file: S|P> <line text> <text the finding must hold>
check() {
  local label="$1" where="$2" bad="$3" want="$4" p file n
  if [ "$where" = P ]; then
    p="$(build "m$label" "$prd

$bad" "$valid")"
    file="PRD.md"
    n="$(grep -nF -x -- "$bad" "$p/PRD.md" | head -1 | cut -d: -f1)"
  else
    p="$(build "m$label" "$prd" "$valid
$bad")"
    file="TEST-SCENARIOS.md"
    n="$(grep -nF -x -- "$bad" "$p/TEST-SCENARIOS.md" | head -1 | cut -d: -f1)"
  fi
  run "$p"
  [ "$RC" -ne 0 ] || fail "S966 [$label] — exit 0 for '$bad': $OUT"
  names "$file" "$n" "$want" \
    || fail "S966 [$label] — no finding names $file:$n and '$want': $OUT"
  case "$OUT" in *"traceability: ok"*) fail "S966 [$label] — printed ok: $OUT" ;; esac
}

check colon-outside S '**Covers**: F2' '**Covers**: F2'
check no-bold S 'Covers: F2' 'Covers: F2'
check bulleted S '- **Covers:** F2' '- **Covers:** F2'
check trailing-comma S '**Covers:** F1,' 'F1,'
check inner-lt S '**Covers:** F<1>' 'F<1>'
check text-and-placeholder S '**Covers:** <F1> and F2' '<F1> and F2'
check prd-no-bold P 'Covers: F2' 'Covers: F2'
check prd-lt P '**Covers:** F<1>' 'F<1>'

# The continuation line is not read as a field: the comma line carries the finding.
p="$(build cont "$prd" "$valid
**Covers:** F1,
F2")"
run "$p"
[ "$RC" -ne 0 ] || fail "S966 [continued] — exit 0 for a list continued on the next line"
n="$(grep -nF -x -- '**Covers:** F1,' "$p/TEST-SCENARIOS.md" | head -1 | cut -d: -f1)"
names TEST-SCENARIOS.md "$n" 'F1,' || fail "S966 [continued] — no finding names TEST-SCENARIOS.md:$n: $OUT"

# Other near-misses of the same class: indented, quoted, lower case.
for bad in '  **Covers:** F2' '> **Covers:** F2' '**covers:** F2'; do
  p="$(build nm "$prd" "$valid
$bad")"
  run "$p"
  [ "$RC" -ne 0 ] || fail "S966 [near-miss] — exit 0 for '$bad'"
  n="$(grep -nF -x -- "$bad" "$p/TEST-SCENARIOS.md" | head -1 | cut -d: -f1)"
  names TEST-SCENARIOS.md "$n" "$bad" || fail "S966 [near-miss] — no finding for '$bad': $OUT"
done

# Prose that only mentions the field is not a near-miss (T5 stays prose).
p="$(build prose "$prd" "$valid
Notes mention Covers: F2 in running text.")"
# The malformed S2 above is absent here: S2 has no field, so the run is clean.
run "$p"
[ "$RC" -eq 0 ] || fail "S966 [prose] — running text was reported: $OUT"

test_done "S966"

#!/usr/bin/env bash
# S971 — a code fence that never closes is an error naming the line where it opened (#760 AC2, A91 Decision 4)
# Covers: F13
#
# Seam: the command line of templates/check-traceability.sh on fixture project
# directories (exit status, stderr). A91 (#760).
# Falsifiers: an unclosed fence passes (exit 0), is closed silently at end of
# file, or the finding does not name the file and the opening line. Fences
# hold no ID heading here, so only the unclosed fence can fail the run.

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

scen='### S1 — x
**Covers:** F1, F3'

for f in '```' '~~~'; do
  # Opened at line 2 of PRD.md, never closed; a heading follows.
  p="$(build uf "### F1 — a
$f
plain text, no heading
### F3 — never read" "$scen")"
  run "$p"
  [ "$RC" -eq 1 ] || fail "S971 [$f] — unclosed fence: expected exit 1, got $RC: $OUT"
  names PRD.md 2 "" || fail "S971 [$f] — no finding names PRD.md:2: $OUT"
  assert_contains "S971 [$f] — the finding says the fence is not closed" "never closed" "$OUT"

  # The same in the scenarios file.
  p="$(build us "### F1 — a
### F3 — c" "### S1 — x
**Covers:** F1, F3
$f
text")"
  run "$p"
  [ "$RC" -eq 1 ] || fail "S971 [$f] — unclosed fence in scenarios: expected exit 1, got $RC: $OUT"
  names TEST-SCENARIOS.md 3 "" || fail "S971 [$f] — no finding names TEST-SCENARIOS.md:3: $OUT"
done

# A closing run shorter than the opening run does not close it.
p="$(build short "### F1 — a
\`\`\`\`
text
\`\`\`" '### S1 — x
**Covers:** F1')"
run "$p"
[ "$RC" -eq 1 ] || fail "S971 — a three-backtick run closed a four-backtick fence: exit $RC: $OUT"
names PRD.md 2 "" || fail "S971 — no finding names PRD.md:2: $OUT"

# A balanced fence is fine.
p="$(build ok "### F1 — a
\`\`\`
text
\`\`\`" '### S1 — x
**Covers:** F1')"
run "$p"
[ "$RC" -eq 0 ] || fail "S971 — a balanced fence gave exit $RC: $OUT"

test_done "S971"

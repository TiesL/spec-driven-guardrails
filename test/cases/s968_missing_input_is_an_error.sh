#!/usr/bin/env bash
# S968 — a missing PRD.md, a missing TEST-SCENARIOS.md or a missing project path is an error naming it (#760 AC4)
# Covers: F13
#
# Seam: the command line of templates/check-traceability.sh on fixture project
# directories (exit status, stderr). A91 (#760).
# Falsifiers: exit 0 for a missing input, a message that does not name the
# missing file or path, or a failing exit for the fresh-scaffold state (both
# files, no Covers: field yet), which stays a warning with exit 0.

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

# No PRD.md.
p="$SANDBOX/noprd"; mkdir -p "$p"
printf '### S1 — x\n**Covers:** F1\n' > "$p/TEST-SCENARIOS.md"
run "$p"
[ "$RC" -eq 1 ] || fail "S968 — no PRD.md: expected exit 1, got $RC: $OUT"
assert_contains "S968 — no PRD.md names the file" "PRD.md" "$OUT"

# No TEST-SCENARIOS.md.
p="$SANDBOX/noscen"; mkdir -p "$p"
printf '### F1 — a\n' > "$p/PRD.md"
run "$p"
[ "$RC" -eq 1 ] || fail "S968 — no TEST-SCENARIOS.md: expected exit 1, got $RC: $OUT"
assert_contains "S968 — no TEST-SCENARIOS.md names the file" "TEST-SCENARIOS.md" "$OUT"

# Neither file: both are named.
p="$SANDBOX/empty"; mkdir -p "$p"
run "$p"
[ "$RC" -eq 1 ] || fail "S968 — empty project: expected exit 1, got $RC: $OUT"
assert_contains "S968 — empty project names PRD.md" "PRD.md" "$OUT"
assert_contains "S968 — empty project names TEST-SCENARIOS.md" "TEST-SCENARIOS.md" "$OUT"

# A path that does not exist.
run /nonexistent
[ "$RC" -eq 1 ] || fail "S968 — /nonexistent: expected exit 1, got $RC: $OUT"
assert_contains "S968 — /nonexistent names the path" "/nonexistent" "$OUT"

# The fresh-scaffold state: both files, no Covers: field yet. Unchanged.
p="$(build fresh '### F1 — a' '### S1 — x')"
run "$p"
[ "$RC" -eq 0 ] || fail "S968 — both files, no Covers: field: expected exit 0, got $RC: $OUT"
assert_contains "S968 — the existing warning" "doesn't carry any Covers: fields yet" "$OUT"

test_done "S968"

#!/usr/bin/env bash
# S1081 — link 1 ignores fields, markers and near-misses inside code fences (#916 AC2)
# Covers: F13

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

script="$TEST_REPO_ROOT/templates/check-traceability.sh"
sandbox_create
trap sandbox_destroy EXIT
project="$SANDBOX/project"
mkdir -p "$project"
prd="$project/PRD.md"
scenarios="$project/TEST-SCENARIOS.md"

expect() {
  local label="$1" want_status="$2" want_err="$3" out rc err want_out=''
  shift 3
  out="$(env -u CI "$script" "$@" "$project" 2>"$SANDBOX/stderr")"
  rc=$?
  err="$(cat "$SANDBOX/stderr")"
  [ "$want_status" -ne 0 ] || want_out='traceability: ok'
  [ "$rc" -eq "$want_status" ] && [ "$out" = "$want_out" ] && [ "$err" = "$want_err" ] \
    || fail "S1081 — $label expected exit $want_status, stderr [$want_err]; got exit $rc, stdout [$out], stderr [$err]"
}

for fence in '```' '~~~'; do
  printf '### F1 — covered\n' > "$prd"
  for field in '**Covers:** F1,' '- **Covers:** F2' 'Covers: F3'; do
    printf '%s\n' '### S1 — scenario' '**Covers:** F1' "$fence" "$field" "$fence" > "$scenarios"
    expect "$fence hides $field" 0 ''

    printf '%s\n' '### S1 — scenario' '**Covers:** F1' "$field" > "$scenarios"
    case "$field" in
      '**Covers:** F1,')
        finding="'F1,' in a Covers: field has an empty piece — a Covers: field is one line of comma-separated IDs, with no trailing comma"
        ;;
      *)
        finding="'$field' looks like a Covers: field but is not one — write **Covers:** at the start of the line"
        ;;
    esac
    expect "unfenced $field still gives a finding" 1 "traceability: TEST-SCENARIOS.md:3: $finding"
  done

  printf '%s\n' '### F1 — covered' '### F2 — uncovered' > "$prd"
  printf '%s\n' '### S1 — scenario' '**Covers:** F1' "$fence" '**Covers:** F2' "$fence" > "$scenarios"
  expect "$fence hides the only reference to F2" 1 'traceability: F2 has no scenario covering it'

  marker='**Covered by:** pending (#1)'
  printf '%s\n' '### S1 — scenario' '**Covers:** F1' > "$scenarios"
  printf '%s\n' '### F1 — covered' "$fence" "$marker" "$fence" > "$prd"
  expect "$fence hides the marker under the real F1 heading" 0 ''
  printf '%s\n' '### F1 — covered' "$marker" > "$prd"
  expect 'unfenced marker is rejected in strict mode' 1 \
    'traceability: F1 still carries a pending marker (#1) — it must not reach a merge'

  printf '%s\n' '### F1 — covered' '### F2 — uncovered' "$fence" "$marker" "$fence" > "$prd"
  expect "$fence hides the only pending marker for F2" 1 'traceability: F2 has no scenario covering it' --allow-pending

  printf '%s\n' '### F1 — covered' '### F2 — pending' "$marker" "$fence" '**Covered by:** malformed' "$fence" > "$prd"
  expect "$fence hides a second marker while the real marker is accepted" 0 \
    'traceability: warning — F2 is pending its scenarios (#1): accepted at commit time only; promotion and CI reject the marker' --allow-pending

  printf '%s\n' '### F1 — covered' > "$prd"
  printf '%s\n' '### S1 — scenario' '**Covers:** F1' "$fence" 'text' > "$scenarios"
  expect "unclosed $fence is still an error" 1 \
    'traceability: TEST-SCENARIOS.md:3: a code fence opened here is never closed — no heading after it is read'
done

test_done "S1081"

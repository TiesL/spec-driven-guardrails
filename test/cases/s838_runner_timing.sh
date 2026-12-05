#!/usr/bin/env bash
# S838 — timing records and reports across successful, failing and empty runs.
# Covers: F1
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/runner829.sh"
sandbox_create
trap sandbox_destroy EXIT
runner829_fixture
runner829_case alpha 'sleep 0.1; exit 0'
runner829_case bravo 'exit 7'
runner829_run good unset alpha
runner829_run bad unset bravo
runner829_run empty unset nowhere
[ "$(cat "$RUNNER829_DIR/good.rc")" = 0 ] || fail 'S838 — successful filtered run changed its exit code'
[ "$(cat "$RUNNER829_DIR/bad.rc")" = 1 ] || fail 'S838 — failing filtered run changed its suite exit code'
[ "$(cat "$RUNNER829_DIR/empty.rc")" = 1 ] || fail 'S838 — empty filter changed its suite exit code'
grep -q '^  ok    alpha$' "$RUNNER829_DIR/good.out" || fail 'S838 — successful live line changed'
grep -q '^Tests: 1 passed\.$' "$RUNNER829_DIR/good.out" || fail 'S838 — successful summary changed'
grep -q '^  FAIL  bravo$' "$RUNNER829_DIR/bad.out" || fail 'S838 — failing live line changed'
grep -q '^Tests: 0 passed, 1 failed — bravo$' "$RUNNER829_DIR/bad.out" || fail 'S838 — failing summary changed'
grep -q "^Tests: not a single test case ran — that's not green\.$" "$RUNNER829_DIR/empty.out" || fail 'S838 — empty summary changed'
for label in good bad empty; do
  awk '/^Tests:/ {seen=1; next} seen && /[Ss]lowest|wall|[Cc]ases run|[Ss]uite/ {found=1} END {exit !found}' "$RUNNER829_DIR/$label.out" || fail "S838 — $label has no timing report after Tests:"
done
for name in alpha bravo; do
  timing="$RUNNER829_DIR/captured/$name.timing"
  [ -f "$timing" ] || { fail "S838 — $name timing record missing beside log/status"; continue; }
  grep -Eq '^start(_s)?=[0-9]+$' "$timing" || fail "S838 — $name timing start missing"
  grep -Eq '^end(_s)?=[0-9]+$' "$timing" || fail "S838 — $name timing end missing"
  grep -Eq '^wall(_s)?=[0-9]+\.[0-9]+$' "$timing" || fail "S838 — $name fractional wall time missing"
  grep -Eq '^cpu(_s)?=([0-9]+\.[0-9]+|absent)$' "$timing" || fail "S838 — $name CPU value or absent marker missing"
done
# The slowest-cases lines carry the record's own wall, then cpu (a number or
# `absent`), then the actual exit, in that order.
for spec in good:alpha:0 bad:bravo:7; do
  label="${spec%%:*}"; rest="${spec#*:}"; name="${rest%%:*}"; code="${rest#*:}"
  timing="$RUNNER829_DIR/captured/$name.timing"
  [ -f "$timing" ] || continue
  wall="$(sed -n 's/^wall_s=//p' "$timing")"
  cpu="$(sed -n 's/^cpu_s=//p' "$timing")"
  grep -Eq '^([0-9]+\.[0-9]+|absent)$' <<< "$cpu" || fail "S838 — $name record cpu value is neither a number nor absent"
  grep -Fxq "  $name wall_s=$wall cpu_s=$cpu exit_code=$code" "$RUNNER829_DIR/$label.out" \
    || fail "S838 — $label slowest-cases line for $name is not '  $name wall_s=$wall cpu_s=$cpu exit_code=$code'"
done
grep -Eq '^exit(_code)?=0$' "$RUNNER829_DIR/captured/alpha.timing" 2>/dev/null || fail 'S838 — alpha actual exit missing'
grep -Eq '^exit(_code)?=7$' "$RUNNER829_DIR/captured/bravo.timing" 2>/dev/null || fail 'S838 — bravo actual exit 7 missing'
test_done

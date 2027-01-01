#!/usr/bin/env bash
# S841 — before-dispatch guard rejects an omitted or doubled shard member.
# Covers: F1, F43
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/runner829.sh"
sandbox_create
trap sandbox_destroy EXIT
runner829_fixture
for name in aa bb cc; do
  runner829_case "$name" "printf 'EXEC:%s\\n' '$name'"
done
runner829_run control unset
[ "$(cat "$RUNNER829_DIR/control.rc")" = 0 ] || fail 'S841 — unchanged runner failed'
[ "$(grep -c '^EXEC:' "$RUNNER829_DIR/control.out")" = 3 ] || fail 'S841 — unchanged runner did not start all cases'

original="$RUNNER829_DIR/original.run.sh"
cp "$RUNNER829_DIR/test/run.sh" "$original"
for variant in drop double; do
  if [ "$variant" = drop ]; then
    mutation='shard_0=("${shard_0[@]:1}")'
  else
    mutation='shard_0+=("${shard_0[0]}")'
  fi
  awk -v mutation="$mutation" '
    /^verify_shard_union \|\| (exit|end_run) 1$/ { print "  " mutation }
    { print }
  ' "$original" > "$RUNNER829_DIR/test/run.sh"
  runner829_run "$variant" unset
  [ "$(cat "$RUNNER829_DIR/$variant.rc")" = 1 ] || fail "S841 — $variant partition was not rejected"
  grep -q '^TEST_SHARD partition omits or duplicates a test case$' "$RUNNER829_DIR/$variant.out" || fail "S841 — $variant partition has no clear diagnostic"
  if grep -q '^EXEC:' "$RUNNER829_DIR/$variant.out"; then fail "S841 — $variant partition started a case"; fi
done
test_done

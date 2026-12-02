#!/usr/bin/env bash
# S839 — stable three-way selection, filtering and invalid selector.
# Covers: F1, F43
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/runner829.sh"
sandbox_create
trap sandbox_destroy EXIT
runner829_fixture
for name in aa bb cc dd ee ff; do
  runner829_case "$name" "printf 'EXEC:%s\\n' '$name'"
done
runner829_run all unset
runner829_run zero 0
runner829_run one 1
runner829_run two 2
runner829_run filtered 1 bb
runner829_run invalid 3
for label in all zero one two filtered; do
  [ "$(cat "$RUNNER829_DIR/$label.rc")" = 0 ] || fail "S839 — $label unexpectedly failed"
done
[ "$(cat "$RUNNER829_DIR/invalid.rc")" = 1 ] || fail 'S839 — invalid selector did not fail'
if grep -q '^EXEC:' "$RUNNER829_DIR/invalid.out"; then fail 'S839 — invalid selector started a case'; fi
# The observable execution list, not the runner's private partition arrays.
for label in all zero one two filtered; do
  grep '^EXEC:' "$RUNNER829_DIR/$label.out" | cut -d: -f2 | LC_ALL=C sort > "$RUNNER829_DIR/$label.list"
done
printf '%s\n' aa bb cc dd ee ff > "$RUNNER829_DIR/expected.all"
printf '%s\n' aa dd > "$RUNNER829_DIR/expected.zero"
printf '%s\n' bb ee > "$RUNNER829_DIR/expected.one"
printf '%s\n' cc ff > "$RUNNER829_DIR/expected.two"
printf '%s\n' bb > "$RUNNER829_DIR/expected.filtered"
for label in all zero one two filtered; do
  cmp -s "$RUNNER829_DIR/expected.$label" "$RUNNER829_DIR/$label.list" || fail "S839 — $label selected the wrong cases"
done
cat "$RUNNER829_DIR/zero.list" "$RUNNER829_DIR/one.list" "$RUNNER829_DIR/two.list" | LC_ALL=C sort > "$RUNNER829_DIR/union.list"
cmp -s "$RUNNER829_DIR/all.list" "$RUNNER829_DIR/union.list" || fail 'S839 — shard union has an omission or duplicate'
test_done

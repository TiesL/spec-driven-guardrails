#!/usr/bin/env bash
# S839 — CPU-weight shard assignment, unmeasured round robin, selector and timing-file checks.
# Covers: F1, F43
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/runner829.sh"
sandbox_create
trap sandbox_destroy EXIT
runner829_fixture
times="$RUNNER829_DIR/test/macos-case-times.tsv"
for name in aa bb cc dd ee ff gg hh; do
  runner829_case "$name" "printf 'EXEC:%s\\n' '$name'"
done
# Weights are chosen so the greedy result differs from index modulo three:
# Weights are CPU milliseconds (A86 revision). A case listed in a top-25 report
# with cpu_s=absent has no row and takes the unmeasured path.
# dd 1200 > bb 500 = ff 500 (name tie) > aa 300; zz is stale (no case).
# 1200 vs 500 also separates numeric from lexical ordering.
write_valid_times() {
  printf '# fixture: source run 0, commit 0, collected 2026-12-03, unit cpu_ms, three shard top-25 lists\n' > "$times"
  # gg is listed in a top-25 report with cpu_s=absent: no row, so it is unmeasured.
  printf '# gg cpu_s=absent: listed, no row\n' >> "$times"
  printf 'dd\t1200\nbb\t500\nff\t500\naa\t300\nzz\t700\n' >> "$times"
}
write_valid_times

# The observable execution list: EXEC lines appear only in the ordered summary.
exec_list() { grep '^EXEC:' "$RUNNER829_DIR/$1.out" | cut -d: -f2; }
expect_set() {
  local label="$1"; shift
  printf '%s\n' "$@" > "$RUNNER829_DIR/expected.$label"
  exec_list "$label" | LC_ALL=C sort > "$RUNNER829_DIR/$label.list"
  cmp -s "$RUNNER829_DIR/expected.$label" "$RUNNER829_DIR/$label.list" \
    || fail "S839 — $label selected $(tr '\n' ' ' < "$RUNNER829_DIR/$label.list")instead of $*"
}
expect_ok() { [ "$(cat "$RUNNER829_DIR/$1.rc")" = 0 ] || fail "S839 — $1 unexpectedly failed"; }
expect_rejected() {
  local label="$1" what="$2"
  [ "$(cat "$RUNNER829_DIR/$label.rc")" != 0 ] || fail "S839 — $what was accepted (exit 0)"
  if grep -q '^EXEC:' "$RUNNER829_DIR/$label.out"; then fail "S839 — $what started a case"; fi
  if grep -q '^Tests:' "$RUNNER829_DIR/$label.out"; then fail "S839 — $what reached the summary"; fi
  [ -s "$RUNNER829_DIR/$label.out" ] || fail "S839 — $what failed without a diagnostic"
}
expect_union() {
  local all="$1"; shift
  exec_list "$all" | LC_ALL=C sort > "$RUNNER829_DIR/$all.sorted"
  local label
  for label in "$@"; do exec_list "$label"; done | LC_ALL=C sort > "$RUNNER829_DIR/$all.union"
  cmp -s "$RUNNER829_DIR/$all.sorted" "$RUNNER829_DIR/$all.union" \
    || fail "S839 — shard union of $* is not exactly the $all list"
}

runner829_run all unset
runner829_run zero 0
runner829_run one 1
runner829_run two 2
runner829_run filtered 2 g
for label in all zero one two filtered; do expect_ok "$label"; done
# Unsharded order is the stable sorted full list, not a shard concatenation.
exec_list all > "$RUNNER829_DIR/all.order"
printf '%s\n' aa bb cc dd ee ff gg hh > "$RUNNER829_DIR/expected.all.order"
cmp -s "$RUNNER829_DIR/expected.all.order" "$RUNNER829_DIR/all.order" \
  || fail 'S839 — unsharded run did not execute every case once in stable order'
expect_set zero cc dd hh
expect_set one aa bb ee
expect_set two ff gg
expect_set filtered gg
expect_union all zero one two

for spec in invalid_3:3 invalid_empty: invalid_01:01 invalid_x:x; do
  label="${spec%%:*}"
  runner829_run "$label" "${spec#*:}"
  expect_rejected "$label" "TEST_SHARD value '${spec#*:}'"
done

# A new case with no timing row and no runner edit still runs exactly once.
runner829_case ii "printf 'EXEC:%s\\n' 'ii'"
runner829_run added_all unset
runner829_run added_zero 0
runner829_run added_one 1
runner829_run added_two 2
for label in added_all added_zero added_one added_two; do expect_ok "$label"; done
expect_set added_zero cc dd hh
expect_set added_one aa bb ee ii
expect_set added_two ff gg
expect_union added_all added_zero added_one added_two
/bin/rm -f "$RUNNER829_DIR/test/cases/ii.sh"

# Blank lines (between rows and a trailing empty line) are tolerated, not malformed.
write_valid_times
printf '\n' >> "$times"
printf 'cc\t100\n\n' >> "$times"
for selector in unset 0; do runner829_run "blank_$selector" "$selector"; done
expect_ok blank_unset
expect_ok blank_0
expect_set blank_0 dd ee

# Malformed or duplicate timing rows fail before any case starts.
bad_row() {
  local label="$1" row="$2"
  write_valid_times
  printf '%b\n' "$row" >> "$times"
  for selector in unset 0; do
    runner829_run "bad_${label}_$selector" "$selector"
    expect_rejected "bad_${label}_$selector" "timing file with $label row (selector $selector)"
  done
}
bad_row duplicate 'bb\t500'
bad_row duplicate_stale 'zz\t700'
bad_row nonnumeric 'cc\tfast'
bad_row decimal 'cc\t12.5'
bad_row negative 'cc\t-5'
bad_row empty_weight 'cc\t'
bad_row absent_marker 'cc\tabsent'
bad_row no_tab 'cc 500'
bad_row third_field 'cc\t500\t1'
test_done

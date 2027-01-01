#!/usr/bin/env bash
# S1390, S1391 — `docs/measure-ci-timing.sh log` measures each job's cases from that job's lines alone and reports one
# block per job, in byte order of the names; a negative-duration warning names the job it comes from (#842 AC3;
# A154 decision 2).
# Covers: F43
#
# Seam: the helper's stdout, with a stub `gh` serving `run view --log` text of three shard jobs (test/fixtures/
# ci-timing-842/log-7500000001.txt and -2). Two oracles per block: origin/main's own output on that shard's log alone
# (golden/log-shard<N>.rec, recorded at the base) and the figures worked out by hand below from the timestamps.
#
# The three shards, WORKERS 3, cases in byte order, start of case i = completion of the (i-3)th finished case (the
# first three start at the first completion):
#   shard 0: completions s2_y 20, s39_z 40, s400_a 70, s401_b 90, s124_x 100, s402_c 130 (seconds). Durations s124_x 80,
#            s2_y 0, s39_z 20, s400_a 50, s401_b 50, s402_c 60: sum 260, span 110, busy 260/110 = 2.36.
#   shard 1: s121_p 30, s32_q 50, s500_a 60, s501_b 80, s502_c 120, s503_d 140. Durations 0, 20, 30, 50, 70, 80: sum 250,
#            span 110, busy 2.27.
#   shard 2: s5_b 15, s600_d 35, s112_a 45, s602_f 65, s601_e 75, s92_c 100. Durations s112_a 30, s5_b 0, s600_d 20,
#            s601_e 60, s602_f 30, s92_c 55: sum 195, span 85, busy 2.29.
#   shard 1 with s503_d finishing first (log B), at 10: s503_d starts when s32_q ends (50), so it lasts -40; the others
#            are 20, 40, 50, 70, 90: sum 230, span 110, busy 2.09, one negative duration.
# The three logs together hold 18 cases: no block may report that count.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/ci-timing-842/helpers.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/ci-timing-842/helpers.sh"

sandbox_create
ci842_setup "$SANDBOX"
[ -f "$CI842_HELPER" ] || { fail "S1390 — docs/measure-ci-timing.sh is missing"; test_done; }

# The whole-run logs are the shard logs, one job after the other (shard 2, 0, 1): the fixtures must say so, or the
# goldens of the shard logs would not apply to the blocks.
cat "$CI842_FIX/log-7510000002.txt" "$CI842_FIX/log-7510000000.txt" "$CI842_FIX/log-7510000001.txt" > "$SANDBOX/whole-a"
cmp -s "$SANDBOX/whole-a" "$CI842_FIX/log-7500000001.txt" || fail "fixture: log-7500000001.txt is not shards 2, 0, 1 in turn"
cat "$CI842_FIX/log-7510000002.txt" "$CI842_FIX/log-7510000000.txt" "$CI842_FIX/log-7510000011.txt" > "$SANDBOX/whole-b"
cmp -s "$SANDBOX/whole-b" "$CI842_FIX/log-7500000002.txt" || fail "fixture: log-7500000002.txt is not shards 2, 0, 1 with s503_d first in turn"

# block_equals_golden <what> <stdout file> <job name> <golden name>: the job's block, without its header, is what
# the base prints for that shard's own log.
block_equals_golden() {
  local what="$1" out="$2" job="$3" golden="$4"
  ci842_block "$out" "$job" > "$SANDBOX/block.actual"
  ci842_rec_stdout "$CI842_FIX/golden/$golden.rec" | ci842_trim > "$SANDBOX/block.expected"
  if [ ! -s "$SANDBOX/block.actual" ]; then
    fail "$what: there is no block under the header 'job: $job'"
    return
  fi
  ci842_expect_same "$what: the block of '$job'" "$SANDBOX/block.expected" "$SANDBOX/block.actual"
}

echo "S1390.1: the whole log of three shards gives one block per shard, in byte order of the names"
ci842_run wholeA - log 7500000001 "" 3
out="$CI842_OUT/wholeA.out"
ci842_expect_status "S1390.1" 0 wholeA
[ ! -s "$CI842_OUT/wholeA.err" ] || fail "S1390.1: stderr is not empty: $(head -3 "$CI842_OUT/wholeA.err")"

printf '%s\n' 'job: macos (0)' 'job: macos (1)' 'job: macos (2)' > "$SANDBOX/headers.expected"
ci842_headers "$out" > "$SANDBOX/headers.actual"
ci842_expect_same "S1390.1: the block headers" "$SANDBOX/headers.expected" "$SANDBOX/headers.actual"

block_equals_golden "S1390.1" "$out" 'macos (0)' log-shard0
block_equals_golden "S1390.1" "$out" 'macos (1)' log-shard1
block_equals_golden "S1390.1" "$out" 'macos (2)' log-shard2

ci842_block "$out" 'macos (0)' > "$SANDBOX/b0"
ci842_block "$out" 'macos (1)' > "$SANDBOX/b1"
ci842_block "$out" 'macos (2)' > "$SANDBOX/b2"
ci842_expect_line "$SANDBOX/b0" 'cases: 6; sum of per-test time: 260 s; busy workers: 2.36 of 3; negative durations: 0' "S1390.1 shard 0"
ci842_expect_line "$SANDBOX/b1" 'cases: 6; sum of per-test time: 250 s; busy workers: 2.27 of 3; negative durations: 0' "S1390.1 shard 1"
ci842_expect_line "$SANDBOX/b2" 'cases: 6; sum of per-test time: 195 s; busy workers: 2.29 of 3; negative durations: 0' "S1390.1 shard 2"
ci842_expect_line "$SANDBOX/b0" "$(printf '  %-40s %6d s' s124_x 80)" "S1390.1 shard 0 s124_x"
ci842_expect_line "$SANDBOX/b0" "$(printf '  %-40s %6d s' s2_y 0)" "S1390.1 shard 0 s2_y"
ci842_expect_line "$SANDBOX/b0" "$(printf '  %-40s %6d s' s39_z 20)" "S1390.1 shard 0 s39_z"
if grep -q 'cases: 18;' "$out"; then
  fail "S1390.1: a block reports the cases of all three shards together (cases: 18)"
fi

# One `--log` call for the whole run; an empty attempt is no `--attempt` argument.
ci842_expect_calls "S1390.1" wholeA "run view -R $CI842_REPO 7500000001 --log"

echo "S1391.1: negative durations in shard 1 only: the warning is in its block and names it"
ci842_run wholeB - log 7500000002 "" 3
out="$CI842_OUT/wholeB.out"
ci842_expect_status "S1391.1" 0 wholeB
ci842_headers "$out" > "$SANDBOX/headers.actual"
ci842_expect_same "S1391.1: the block headers" "$SANDBOX/headers.expected" "$SANDBOX/headers.actual"

ci842_block "$out" 'macos (0)' > "$SANDBOX/b0"
ci842_block "$out" 'macos (1)' > "$SANDBOX/b1"
ci842_block "$out" 'macos (2)' > "$SANDBOX/b2"
ci842_expect_line "$SANDBOX/b1" 'cases: 6; sum of per-test time: 230 s; busy workers: 2.09 of 3; negative durations: 1' "S1391.1 shard 1"
ci842_expect_line "$SANDBOX/b1" \
  'WARNING: 1 negative durations in job macos (1): the glob-order assumption failed (macOS sorts by locale); per-test values below are NOT reliable, only the sum and busy workers are' \
  "S1391.1 the warning of shard 1"
ci842_expect_line "$SANDBOX/b1" 'other 4 cases: mean 42.5 s, median 60.0 s' "S1391.1 shard 1"
n="$(grep -c '^WARNING' "$out")"
[ "$n" = 1 ] || fail "S1391.1: expected one WARNING line in the whole output, found $n"
block_equals_golden "S1391.1" "$out" 'macos (0)' log-shard0
block_equals_golden "S1391.1" "$out" 'macos (2)' log-shard2

test_done

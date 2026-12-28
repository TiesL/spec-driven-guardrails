#!/usr/bin/env bash
# S1392 — `docs/measure-ci-timing.sh log` on a job whose lines hold no case says so and carries on; a log with no job
# line stops with one message on stderr (#842 AC3 last sentence; A154 decision 2, decision 3).
# Covers: F43
#
# Seam: the helper's stdout, stderr and exit status, with a stub `gh` serving `run view --log` text:
#   - a CI-shaped log: job `secret-scan / gitleaks` (no `ok` line) listed before job `check` (four cases, WORKERS 4);
#   - a one-job log with no `ok` line, with and without the `check: test suite` marker;
#   - a log with no line of the shape job, step, timestamp, text.
# Hand-worked for the `check` job, markers at +0 (bash -n), +10 (shellcheck), +40 (test suite) seconds and four cases
# starting together at +40, completing at +55, +65, +70 and +100: durations 15, 25, 30, 60, sum 130, span 60, busy
# 130/60 = 2.17 of 4. Origin/main's output on the whole CI-shaped log (golden/log-ci-whole.rec) is the oracle for the
# whole block, because the other job's lines hold no marker, Region:, Tests: or FAIL line.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/ci-timing-842/helpers.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/ci-timing-842/helpers.sh"

sandbox_create
ci842_setup "$SANDBOX"
[ -f "$CI842_HELPER" ] || { fail "S1392 — docs/measure-ci-timing.sh is missing"; test_done; }

NO_CASES="no cases: this job's log has no ok line"

echo "S1392.1: a CI-shaped log: the job without cases is named, the other job is measured, exit 0"
ci842_run ci - log 7600000001
out="$CI842_OUT/ci.out"
ci842_expect_status "S1392.1" 0 ci
[ ! -s "$CI842_OUT/ci.err" ] || fail "S1392.1: stderr is not empty: $(head -3 "$CI842_OUT/ci.err")"
printf '%s\n' 'job: check' 'job: secret-scan / gitleaks' > "$SANDBOX/headers.expected"
ci842_headers "$out" > "$SANDBOX/headers.actual"
ci842_expect_same "S1392.1: the block headers, check before secret-scan / gitleaks" "$SANDBOX/headers.expected" "$SANDBOX/headers.actual"

ci842_block "$out" 'secret-scan / gitleaks' > "$SANDBOX/gitleaks.actual"
printf '%s\n' "$NO_CASES" > "$SANDBOX/gitleaks.expected"
ci842_expect_same "S1392.1: the block of 'secret-scan / gitleaks'" "$SANDBOX/gitleaks.expected" "$SANDBOX/gitleaks.actual"

ci842_block "$out" 'check' > "$SANDBOX/check.actual"
ci842_rec_stdout "$CI842_FIX/golden/log-ci-whole.rec" | ci842_trim > "$SANDBOX/check.expected"
if [ ! -s "$SANDBOX/check.actual" ]; then
  fail "S1392.1: there is no block under the header 'job: check'"
else
  ci842_expect_same "S1392.1: the block of 'check'" "$SANDBOX/check.expected" "$SANDBOX/check.actual"
  ci842_expect_line "$SANDBOX/check.actual" 'cases: 4; sum of per-test time: 130 s; busy workers: 2.17 of 4; negative durations: 0' "S1392.1 check"
fi
ci842_expect_calls "S1392.1" ci "run view -R $CI842_REPO 7600000001 --log"

echo "S1392.2: a one-job log with no ok line prints the one line, with no header, and exits 0"
ci842_run nocase-plain - log 7650000001 "" 3
ci842_expect_status "S1392.2 (no marker)" 0 nocase-plain
printf '%s\n' "$NO_CASES" > "$SANDBOX/nocase.expected"
ci842_expect_same "S1392.2 (no marker): stdout" "$SANDBOX/nocase.expected" "$CI842_OUT/nocase-plain.out"
[ ! -s "$CI842_OUT/nocase-plain.err" ] || fail "S1392.2 (no marker): stderr is not empty: $(head -3 "$CI842_OUT/nocase-plain.err")"

ci842_run nocase-marker - log 7650000002
ci842_expect_status "S1392.2 (check: test suite marker)" 0 nocase-marker
ci842_expect_same "S1392.2 (check: test suite marker): stdout" "$SANDBOX/nocase.expected" "$CI842_OUT/nocase-marker.out"
[ ! -s "$CI842_OUT/nocase-marker.err" ] || fail "S1392.2 (check: test suite marker): stderr is not empty: $(head -3 "$CI842_OUT/nocase-marker.err")"

echo "S1392.3: a log with no job line stops with one message on stderr and exit 1"
ci842_run nojobline - log 7660000001
ci842_expect_status "S1392.3" 1 nojobline
printf '%s\n' 'measure-ci-timing: the log has no job lines' > "$SANDBOX/nojobline.err.expected"
ci842_expect_same "S1392.3: stderr" "$SANDBOX/nojobline.err.expected" "$CI842_OUT/nojobline.err"
[ ! -s "$CI842_OUT/nojobline.out" ] || fail "S1392.3: stdout is not empty"

test_done

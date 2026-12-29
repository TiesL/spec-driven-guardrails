#!/usr/bin/env bash
# S1393 — `docs/measure-ci-timing.sh log` on a log with one job that has cases gives what origin/main's helper gives,
# with or without the `check: test suite` marker, with a FAIL line, with a negative duration, and with an attempt
# (#842 AC2; A154 decisions 2, 5, 6).
# Covers: F43
#
# Seam: the helper's stdout, stderr and exit status, byte for byte, against goldens recorded from the helper at the
# base commit (test/fixtures/ci-timing-842/golden/, made by record-goldens.sh). This is preservation: the case is green
# on the base and must stay green. One job means no `job:` header and the one-job text of the negative-duration warning.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/ci-timing-842/helpers.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/ci-timing-842/helpers.sh"

sandbox_create
ci842_setup "$SANDBOX"
[ -f "$CI842_HELPER" ] || { fail "S1393 — docs/measure-ci-timing.sh is missing"; test_done; }

# one_job_log <golden name> <what>
one_job_log() {
  ci842_invoke_golden "$1"
  ci842_expect_same "S1393 $2: stdout, stderr and status" "$CI842_FIX/golden/$1.rec" "$CI842_OUT/$1.rec"
  ci842_expect_status "S1393 $2" 0 "$1"
  if grep -q '^job: ' "$CI842_OUT/$1.out"; then
    fail "S1393 $2: a log with one job has a 'job:' header"
  fi
}

echo "S1393.1: one job, macOS-style (no marker), WORKERS 3, no attempt"
one_job_log log-one-job "no marker"
ci842_expect_calls "S1393.1" log-one-job "run view -R $CI842_REPO 7610000001 --log"

echo "S1393.2: one job with the check: test suite marker, default WORKERS"
one_job_log log-one-job-marker "marker"

echo "S1393.3: one job with a FAIL line: it is printed first, as on the base"
one_job_log log-one-job-fail "FAIL line"
ci842_expect_line "$CI842_OUT/log-one-job-fail.out" 'FAIL line:   FAIL  s303_d' "S1393.3"

echo "S1393.4: one job with a negative duration: the warning has the one-job text"
one_job_log log-one-job-negative "negative duration"
ci842_expect_line "$CI842_OUT/log-one-job-negative.out" \
  'WARNING: 1 negative durations: the glob-order assumption failed (macOS sorts by locale); per-test values below are NOT reliable, only the sum and busy workers are' \
  "S1393.4 the warning"

echo "S1393.5: one job, attempt 2: the same bytes, and the attempt reaches gh"
one_job_log log-one-job-attempt "attempt"
ci842_expect_calls "S1393.5" log-one-job-attempt "run view -R $CI842_REPO 7610000001 --attempt 2 --log"

test_done

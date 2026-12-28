#!/usr/bin/env bash
# S1389 — `docs/measure-ci-timing.sh runs` on a run with one job, and the Usage block on a bad mode, give what
# origin/main's helper gives (#842 AC2, AC2 (d); A154 decisions 1, 3, 5, 6).
# Covers: F43
#
# Seam: the helper's stdout, stderr and exit status, byte for byte, against goldens recorded from the helper at the
# base commit (test/fixtures/ci-timing-842/golden/, made by record-goldens.sh). This is preservation: the case is green
# on the base and must stay green.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/ci-timing-842/helpers.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/ci-timing-842/helpers.sh"

sandbox_create
ci842_setup "$SANDBOX"
[ -f "$CI842_HELPER" ] || { fail "S1389 — docs/measure-ci-timing.sh is missing"; test_done; }

echo "S1389.1: two runs with one job each: the same bytes as the base, no job name, no job wall row"
ci842_invoke_golden runs-one-job
ci842_expect_same "S1389.1: stdout, stderr and status" "$CI842_FIX/golden/runs-one-job.rec" "$CI842_OUT/runs-one-job.rec"
ci842_expect_status "S1389.1" 0 runs-one-job
if [ "$(ci842_pos "$CI842_OUT/runs-one-job.out" 'job wall (longest job total)')" != 0 ]; then
  fail "S1389.1: a one-job run has a 'job wall' row"
fi
labels="$(ci842_labels "$CI842_OUT/runs-one-job.out")"
if grep -q '^check: ' <<< "$labels"; then
  fail "S1389.1: a one-job run has a row that names its job"
fi
ci842_expect_calls "S1389.1" runs-one-job \
  "run list -R $CI842_REPO --workflow CI --status success --limit 20 --json databaseId,createdAt,updatedAt,event,headBranch,headSha" \
  "run view -R $CI842_REPO 7300000002 --json jobs" \
  "run view -R $CI842_REPO 7300000001 --json jobs"

echo "S1389.2: a bad mode prints the Usage block and exits 2, as the base does"
ci842_invoke_golden usage-bad-mode
ci842_expect_same "S1389.2: stdout, stderr and status" "$CI842_FIX/golden/usage-bad-mode.rec" "$CI842_OUT/usage-bad-mode.rec"
ci842_expect_status "S1389.2" 2 usage-bad-mode
[ ! -s "$CI842_OUT/usage-bad-mode.calls" ] || fail "S1389.2: a bad mode called gh"

test_done

#!/usr/bin/env bash
# S1388 — `docs/measure-ci-timing.sh runs` reports every job of a multi-job run in rows that name the job, with the
# longest job total as `job wall (longest job total)` (#842 AC1; A154 decision 1).
# Covers: F43
#
# Seam: the helper's output, with a stub `gh` on PATH serving recorded-shape `run list` and `run view --json jobs`
# JSON (test/fixtures/ci-timing-842/). Every expected figure below is worked out by hand from the fixtures' timestamps,
# never taken from the helper's output. Only the header, the column heading and the `wall` row are compared with
# origin/main's own output (golden/runs-macos.rec, golden/runs-ci.rec), because AC1 says they do not move.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/ci-timing-842/helpers.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/ci-timing-842/helpers.sh"

sandbox_create
ci842_setup "$SANDBOX"
[ -f "$CI842_HELPER" ] || { fail "S1388 — docs/measure-ci-timing.sh is missing"; test_done; }

# Rows that must be unchanged: the run-level ones, compared with the golden of the same fixture.
run_level_rows_unchanged() {
  local what="$1" golden="$2" out="$3" prefix
  ci842_rec_stdout "$golden" > "$SANDBOX/golden.out"
  for prefix in 'runs: ' 'seconds ' 'wall (run created -> updated)'; do
    ci842_prefixed "$SANDBOX/golden.out" "$prefix" > "$SANDBOX/golden.line"
    ci842_prefixed "$out" "$prefix" > "$SANDBOX/actual.line"
    ci842_expect_same "$what: the '$prefix' line" "$SANDBOX/golden.line" "$SANDBOX/actual.line"
  done
}

# No unprefixed per-job row, and no row label that names more than one of the given jobs.
only_prefixed_rows() {
  local what="$1" out="$2" label
  while IFS= read -r label; do
    case "$label" in
      'queue (run created -> job started)' | 'job total' | 'step: '*)
        fail "$what: the unprefixed row '$label' is printed for a run with several jobs" ;;
    esac
  done < <(ci842_labels "$out")
}

echo "S1388.1: a CI macOS run with three shard jobs, two runs, the longest job not listed first"
ci842_run macos runs-macos.json runs "CI macOS" 20
out="$CI842_OUT/macos.out"
ci842_expect_status "S1388.1" 0 macos
[ ! -s "$CI842_OUT/macos.err" ] || fail "S1388.1: stderr is not empty"

# Run 7100000001 lists macos (1), (0), (2) with totals 600, 480, 840; run 7100000002 lists (2), (0), (1) with totals
# 720, 960, 600. The longest job is macos (2) in the first run and macos (0) in the second, and is never listed first.
want="$(printf '%-44s %6d %6d %6d %7d' 'job wall (longest job total)' 840 900 960 120)"
ci842_expect_line "$out" "$want" "S1388.1 job wall row, padded as the table pads"

ci842_expect_row "$out" 'macos (0): queue (run created -> job started)' '10 25 40 30'
ci842_expect_row "$out" 'macos (0): job total' '480 720 960 480'
ci842_expect_row "$out" 'macos (0): step: Set up job' '10 15 20 10'
ci842_expect_row "$out" 'macos (0): step: Run tests' '460 690 920 460'
ci842_expect_row "$out" 'macos (0): step: Complete job' '10 15 20 10'
ci842_expect_row "$out" 'macos (1): queue (run created -> job started)' '30 30 30 0'
ci842_expect_row "$out" 'macos (1): job total' '600 600 600 0'
ci842_expect_row "$out" 'macos (1): step: Set up job' '10 10 10 0'
ci842_expect_row "$out" 'macos (1): step: Run tests' '580 580 580 0'
ci842_expect_row "$out" 'macos (1): step: Complete job' '10 10 10 0'
ci842_expect_row "$out" 'macos (2): queue (run created -> job started)' '20 40 60 40'
ci842_expect_row "$out" 'macos (2): job total' '720 780 840 120'
ci842_expect_row "$out" 'macos (2): step: Set up job' '10 15 20 10'
ci842_expect_row "$out" 'macos (2): step: Run tests' '700 750 800 100'
ci842_expect_row "$out" 'macos (2): step: Complete job' '10 15 20 10'

# The rows are exactly these: the run-level wall row, the job wall row and five rows per job. A row that combines two
# jobs, or one that carries no job name, is not in the list.
{
  printf '%s\n' 'wall (run created -> updated)' 'job wall (longest job total)'
  for job in 'macos (0)' 'macos (1)' 'macos (2)'; do
    printf '%s\n' "$job: queue (run created -> job started)" "$job: job total" "$job: step: Set up job" \
      "$job: step: Run tests" "$job: step: Complete job"
  done
} | LC_ALL=C sort > "$SANDBOX/macos.labels.expected"
ci842_labels "$out" | LC_ALL=C sort > "$SANDBOX/macos.labels.actual"
ci842_expect_same "S1388.1: the set of row labels" "$SANDBOX/macos.labels.expected" "$SANDBOX/macos.labels.actual"
only_prefixed_rows "S1388.1" "$out"

# Jobs follow in byte order of their names, not in the order GitHub lists them.
p0="$(ci842_pos "$out" 'macos (0): job total')"
p1="$(ci842_pos "$out" 'macos (1): job total')"
p2="$(ci842_pos "$out" 'macos (2): job total')"
if [ "$p0" -gt 0 ] && [ "$p0" -lt "$p1" ] && [ "$p1" -lt "$p2" ]; then :; else
  fail "S1388.1: the jobs are not reported in byte order of their names (job total rows at $p0, $p1, $p2)"
fi

run_level_rows_unchanged "S1388.1" "$CI842_FIX/golden/runs-macos.rec" "$out"
ci842_expect_calls "S1388.1" macos \
  "run list -R $CI842_REPO --workflow CI macOS --status success --limit 20 --json databaseId,createdAt,updatedAt,event,headBranch,headSha" \
  "run view -R $CI842_REPO 7100000002 --json jobs" \
  "run view -R $CI842_REPO 7100000001 --json jobs"

echo "S1388.2: a CI run with its two jobs, the shorter one listed first"
ci842_run ci runs-ci.json runs CI 20
out="$CI842_OUT/ci.out"
ci842_expect_status "S1388.2" 0 ci
[ ! -s "$CI842_OUT/ci.err" ] || fail "S1388.2: stderr is not empty"

# check: started 12:00:10, total 240 (12:00:10 to 12:04:10); secret-scan / gitleaks: started 12:00:05, total 40.
ci842_expect_row "$out" 'job wall (longest job total)' '240 240 240 0'
ci842_expect_row "$out" 'check: queue (run created -> job started)' '10 10 10 0'
ci842_expect_row "$out" 'check: job total' '240 240 240 0'
ci842_expect_row "$out" 'check: step: Set up job' '10 10 10 0'
ci842_expect_row "$out" 'check: step: Run ./check' '220 220 220 0'
ci842_expect_row "$out" 'check: step: Complete job' '10 10 10 0'
ci842_expect_row "$out" 'secret-scan / gitleaks: queue (run created -> job started)' '5 5 5 0'
ci842_expect_row "$out" 'secret-scan / gitleaks: job total' '40 40 40 0'
ci842_expect_row "$out" 'secret-scan / gitleaks: step: Set up job' '5 5 5 0'
ci842_expect_row "$out" 'secret-scan / gitleaks: step: Run gitleaks' '30 30 30 0'
ci842_expect_row "$out" 'secret-scan / gitleaks: step: Complete job' '5 5 5 0'
ci842_expect_row "$out" 'wall (run created -> updated)' '270 270 270 0'

{
  printf '%s\n' 'wall (run created -> updated)' 'job wall (longest job total)'
  for job in 'check' 'secret-scan / gitleaks'; do
    printf '%s\n' "$job: queue (run created -> job started)" "$job: job total" "$job: step: Set up job" \
      "$job: step: Complete job"
  done
  printf '%s\n' 'check: step: Run ./check' 'secret-scan / gitleaks: step: Run gitleaks'
} | LC_ALL=C sort > "$SANDBOX/ci.labels.expected"
ci842_labels "$out" | LC_ALL=C sort > "$SANDBOX/ci.labels.actual"
ci842_expect_same "S1388.2: the set of row labels" "$SANDBOX/ci.labels.expected" "$SANDBOX/ci.labels.actual"
only_prefixed_rows "S1388.2" "$out"

pc="$(ci842_pos "$out" 'check: job total')"
ps="$(ci842_pos "$out" 'secret-scan / gitleaks: job total')"
if [ "$pc" -gt 0 ] && [ "$pc" -lt "$ps" ]; then :; else
  fail "S1388.2: check does not come before secret-scan / gitleaks (job total rows at $pc, $ps)"
fi
run_level_rows_unchanged "S1388.2" "$CI842_FIX/golden/runs-ci.rec" "$out"

echo "S1388.3: a run with no job gives its run-level rows and no failure"
ci842_run nojob runs-nojob.json runs CI 20
out="$CI842_OUT/nojob.out"
ci842_expect_status "S1388.3" 0 nojob
[ ! -s "$CI842_OUT/nojob.err" ] || fail "S1388.3: stderr is not empty: $(head -3 "$CI842_OUT/nojob.err")"
ci842_expect_row "$out" 'wall (run created -> updated)' '60 60 60 0'
printf '%s\n' 'wall (run created -> updated)' > "$SANDBOX/nojob.labels.expected"
ci842_labels "$out" > "$SANDBOX/nojob.labels.actual"
ci842_expect_same "S1388.3: the set of row labels" "$SANDBOX/nojob.labels.expected" "$SANDBOX/nojob.labels.actual"

test_done

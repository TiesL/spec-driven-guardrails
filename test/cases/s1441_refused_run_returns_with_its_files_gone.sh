#!/usr/bin/env bash
# S1441 — a run that the runner itself refuses returns with its run directory gone, also when the removal is slow or its rm is lost (#1231 AC2, AC3, AC6; A185 D2)
# Covers: F1, F117
#
# The leak report of test/run.sh looks once, when a case ends, so a case that ends right after a refused nested run must
# find that run's directory gone when the runner returns. A stand-in rm, first on the copied runner's PATH, acts on a run
# directory alone: it removes it slowly (arm slow), or it takes itself away and fails (arm lost). Each run has a copy of
# the harness and a TMPDIR of its own, and the verdict is read as soon as the runner has returned. The case removes no
# run directory itself.
#
# Not asserted: a run that a signal ends, a removal that fails for another reason, and how long a run takes.
#
# Arms, any number, all when none is given: slow lost
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/runner829.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/runner829.sh"
sandbox_create
trap sandbox_destroy EXIT
# A kept run has no watcher, and the other switches would change what a nested run does.
unset TEST_KEEP_SANDBOX MRR_KEEP TEST_SHARD TEST_LEAK_REPORT TEST_TIMINGS_OUT BASH_ENV
runner829_fixture
runner829_case aa "printf 'EXEC:%s\\n' 'aa'"
runner829_case bb "printf 'EXEC:%s\\n' 'bb'"
fixture="$RUNNER829_DIR"
SYS_MKTEMP=/usr/bin/mktemp
[ -x "$SYS_MKTEMP" ] || SYS_MKTEMP=/bin/mktemp

arms="${*:-slow lost}"
for a in $arms; do
  case "$a" in slow | lost) ;; *) fail "S1441 — unknown arm $a" ;; esac
done
want() {
  case " $arms " in *" $1 "*) return 0 ;; esac
  return 1
}

# What the stand-in does with a run directory, $arg. $log is its record.
SLOW='      printf "start %s\n" "$arg" >> "$log"
      sleep 5
      /bin/rm "$@"
      status=$?
      printf "end %s\n" "$arg" >> "$log"
      exit "$status" ;;'
LOST='      printf "lost %s\n" "$arg" >> "$log"
      /bin/rm -f -- "$0"
      exit 1 ;;'

# copy <run> <SLOW|LOST text>: the fixture once more, as $SANDBOX/<run>, with that stand-in rm and a TMPDIR of its own.
copy() {
  local d="$SANDBOX/$1"
  cp -R "$fixture" "$d" && mkdir "$d/tmp" || { fail "S1441/$1 — fixture: no copy of the harness"; return 1; }
  {
    printf '#!/usr/bin/env bash\nlog=%q\n' "$d/rm.log"
    cat <<'SH'
for arg in "$@"; do
  last="${arg%/}"
  case "${last##*/}" in
    sdg-test.*)
SH
    printf '%s\n' "$2"
    cat <<'SH'
  esac
done
exec /bin/rm "$@"
SH
  } > "$d/bin/rm"
}

# omit_a_member <run>: S841's mutation in that copy, so the partition check refuses the run.
omit_a_member() {
  awk -v mutation='shard_0=("${shard_0[@]:1}")' '
    /^verify_shard_union \|\| (exit|end_run) 1$/ { print "  " mutation; n++ }
    { print }
    END { exit (n == 1 ? 0 : 1) }
  ' "$fixture/test/run.sh" > "$SANDBOX/$1/test/run.sh" \
    || fail "S1441/$1 — fixture: the line of the partition check was not found once"
}

run_directories() {
  local entry
  for entry in "$SANDBOX/$1"/tmp/sdg-test.*; do
    [ ! -e "$entry" ] || printf '%s\n' "${entry##*/}"
  done
}

# start <run> <selector>: the copied runner, in the background. at-return lists the run directories in its TMPDIR when
# the runner has returned.
start() {
  (
    RUNNER829_DIR="$SANDBOX/$1"
    export TMPDIR="$RUNNER829_DIR/tmp"
    [ ! -e "$RUNNER829_DIR/bash-env" ] || export BASH_ENV="$RUNNER829_DIR/bash-env"
    runner829_run run "$2"
    run_directories "$1" > "$RUNNER829_DIR/at-return"
  ) &
}

# refused <run> <diagnostic>: the run ended at the refusal that its plant is for.
refused() {
  local d="$SANDBOX/$1" rc
  rc="$(cat "$d/run.rc" 2>/dev/null)"
  [ "$rc" = 1 ] || fail "S1441/$1 — the run was not refused with exit 1 (exit '$rc'): $(head -5 "$d/run.out")"
  grep -qF -- "$2" "$d/run.out" || fail "S1441/$1 — no '$2' diagnostic: $(head -5 "$d/run.out")"
  ! grep -qE '^(EXEC:|Tests:|  ok )' "$d/run.out" \
    || fail "S1441/$1 — the refused run started a case or printed a summary"
}

# gone_at_return <run>: the verdict. A failure also says whether the directory went afterwards; that wait is bounded and
# outlasts the watcher, so nothing of the run outlives this case.
gone_at_return() {
  local left later i=0
  [ -f "$SANDBOX/$1/at-return" ] || { fail "S1441/$1 — fixture: the run was not looked at when it returned"; return; }
  left="$(cat "$SANDBOX/$1/at-return")"
  [ -n "$left" ] || return 0
  while [ -n "$(run_directories "$1")" ] && [ "$i" -lt 100 ]; do
    sleep 0.1
    i=$((i + 1))
  done
  later="it went afterwards"
  [ -z "$(run_directories "$1")" ] || later="it is still there 10 seconds later"
  fail "S1441/$1 — $left was in TMPDIR when the runner returned; $later"
}

# record <run>: the stand-in's record, with this run's directory written as run-directory.
record() {
  sed "s|$SANDBOX/$1/tmp/sdg-test\.[^/]*\$|run-directory|" "$SANDBOX/$1/rm.log" 2>/dev/null | tr '\n' ' '
}

if want slow; then
  refusals='standin name timing union empty'
  for run in control $refusals; do copy "$run" "$SLOW"; done
  printf 'mktemp() { %q "$@"; }\n' "$SYS_MKTEMP" > "$SANDBOX/standin/bash-env"
  : > "$SANDBOX/name/test/cases/bad name.sh"
  printf 'aa\tfast\n' > "$SANDBOX/timing/test/macos-case-times.tsv"
  omit_a_member union
  # Side by side: each run has its own copy, TMPDIR and record.
  for run in control standin name timing union; do start "$run" unset; done
  start empty 2
  wait
  refused standin 'would not reach the recording mktemp stand-in'
  refused name 'Unsafe test case name: bad name'
  refused timing 'Malformed row 1 in '
  refused union 'TEST_SHARD partition omits or duplicates a test case'
  refused empty 'TEST_SHARD 2 selects no cases'
  # The control ends normally, where the runner waits for its watcher: the same look, with the same slow removal.
  [ "$(cat "$SANDBOX/control/run.rc" 2>/dev/null)" = 0 ] && grep -qx 'Tests: 2 passed\.' "$SANDBOX/control/run.out" \
    || fail "S1441/control — the run that is not refused did not pass both cases: $(head -5 "$SANDBOX/control/run.out")"
  for run in control $refusals; do gone_at_return "$run"; done
  # The plant took effect in every run: one removal of that run's directory, started and ended.
  for run in control $refusals; do
    i=0
    while ! grep -q '^end ' "$SANDBOX/$run/rm.log" 2>/dev/null && [ "$i" -lt 300 ]; do
      sleep 0.1
      i=$((i + 1))
    done
    [ "$(record "$run")" = 'start run-directory end run-directory ' ] \
      || fail "S1441/$run — fixture: the stand-in rm did not remove this run's directory once: '$(record "$run")'"
  done
fi

if want lost; then
  copy lost "$LOST"
  omit_a_member lost
  start lost unset
  wait
  refused lost 'TEST_SHARD partition omits or duplicates a test case'
  gone_at_return lost
  [ "$(record lost)" = 'lost run-directory ' ] && [ ! -e "$SANDBOX/lost/bin/rm" ] \
    || fail "S1441/lost — fixture: the stand-in rm was not called once for this run's directory and then gone: '$(record lost)'"
fi

test_done

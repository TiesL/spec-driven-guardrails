#!/usr/bin/env bash
# S1338 — A run leaves alone what it did not make, and names another run's directory.
# Covers: F1, F117
#
# Issue #1160 AC9 and AC8's report (A143 E4). Seam: the real test/run.sh and test/lib.sh copied into the sandbox
# with probe cases (test/fixtures/run1160.sh), three runs that share one TMPDIR: a kept one, one still running
# and, beside it, one that passes. The same TMPDIR holds foreign directories and a foreign file with the shapes a
# run uses, and an old sdg-test.* directory.
#
# Falsifiers: removal by name, shape or age; a second run that removes a live or kept run's directory; a report
# that does not name the older directory.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../fixtures/run1160.sh
. "$TEST_REPO_ROOT/test/fixtures/run1160.sh"

sandbox_create
trap 'r1160_cleanup; sandbox_destroy' EXIT

r1160_setup kept
base="$R1160_BASE"
kept_rec="$R1160_REC"

# Foreign entries: the shapes of a bare mktemp, of a lab, of a case directory and of an older run.
mkdir -p "$base/tmp.ABCDEFGH/sub" "$base/mrr-s1098a-abcdefgh/locked" "$base/c.ABCDEF/tmp" \
  "$base/sdg-test.OLDRUN01/c.aaaaaa/tmp" "$base/sdg-test.OLDRUN01/results"
for f in "tmp.ABCDEFGH/sub/data" "mrr-s1098a-abcdefgh/locked/data" "c.ABCDEF/tmp/data" "tmp.ZYXWVUTS" \
         "sdg-test.OLDRUN01/c.aaaaaa/tmp/data" "sdg-test.OLDRUN01/results/a.log"; do
  echo "foreign $f" > "$base/$f"
done
chmod 400 "$base/tmp.ZYXWVUTS"
chmod 500 "$base/mrr-s1098a-abcdefgh/locked"
find "$base" -mindepth 1 -exec touch -t 202001010000 {} +
foreign=("$base/tmp.ABCDEFGH" "$base/tmp.ZYXWVUTS" "$base/mrr-s1098a-abcdefgh" "$base/c.ABCDEF" "$base/sdg-test.OLDRUN01")
r1160_snapshot "${foreign[@]}" > "$SANDBOX/foreign.before"

# A kept run.
r1160_case k_kept 'probe_make k_kept; trap sandbox_destroy EXIT; exit 0'
r1160_run kept TEST_KEEP_SANDBOX=1
kept_sandbox="$(cat "$kept_rec/k_kept.sandbox" 2>/dev/null)"
[ -n "$kept_sandbox" ] || fail "S1338 — fixture: the kept run made no sandbox"
[ -e "$kept_sandbox/marker" ] || fail "S1338 (kept) — the run with keep did not keep its sandbox"
kept_root="$(r1160_run_dir "$kept_sandbox")" || kept_root=""

# A run that is still going while another starts and ends.
r1160_setup live "$base"
live_rec="$R1160_REC"
r1160_case l_live <<'BODY'
probe_make l_live
trap sandbox_destroy EXIT
: > "$R1160_REC/ready"
i=0
while [ ! -e "$R1160_REC/release" ] && [ "$i" -lt 600 ]; do sleep 0.2; i=$((i + 1)); done
exit 0
BODY
r1160_run live &
live_job=$!
i=0
while [ ! -e "$live_rec/ready" ] && [ "$i" -lt 300 ]; do sleep 0.1; i=$((i + 1)); done
live_sandbox="$(cat "$live_rec/l_live.sandbox" 2>/dev/null)"
[ -e "$live_rec/ready" ] && [ -e "$live_sandbox/marker" ] || fail "S1338 — fixture: the live run never reached its case"
live_root="$(r1160_run_dir "$live_sandbox")" || live_root=""

r1160_setup second "$base"
second_rec="$R1160_REC"
r1160_case s_quick 'probe_make s_quick; trap sandbox_destroy EXIT; exit 0'
ls -A "$base" | LC_ALL=C sort > "$SANDBOX/entries.before"
r1160_run second
ls -A "$base" | LC_ALL=C sort > "$SANDBOX/entries.after"

[ "$(cat "$second_rec/second.rc")" = 0 ] || fail "S1338 — the second run exited $(cat "$second_rec/second.rc")"
[ -s "$second_rec/s_quick.sandbox" ] || fail "S1338 — fixture: the second run made no sandbox"
r1160_snapshot "${foreign[@]}" > "$SANDBOX/foreign.after"
diff "$SANDBOX/foreign.before" "$SANDBOX/foreign.after" > "$SANDBOX/foreign.diff" \
  || fail "S1338 (foreign) — entries the run did not make changed: $(head -5 "$SANDBOX/foreign.diff")"
[ -e "$live_sandbox/marker" ] || fail "S1338 (live) — the running run's sandbox is gone after another run"
kill -0 "$live_job" 2>/dev/null && [ ! -e "$live_rec/live.rc" ] \
  || fail "S1338 — fixture: the live run had ended, so it was not live beside the second one"
[ -e "$kept_sandbox/marker" ] || fail "S1338 (kept) — the kept sandbox is gone after another run"
diff "$SANDBOX/entries.before" "$SANDBOX/entries.after" > "$SANDBOX/entries.diff" \
  || fail "S1338 — the second run left or removed something in the shared TMPDIR: $(grep '^[<>]' "$SANDBOX/entries.diff" | head -5)"

# Named on stderr: every other run's directory.
for pair in "older=$base/sdg-test.OLDRUN01" "live=$live_root" "kept=$kept_root"; do
  what="${pair%%=*}"
  dir="${pair#*=}"
  if [ -z "$dir" ]; then
    fail "S1338 ($what) — that run has no sdg-test.* directory of its own in TMPDIR"
  else
    [ -e "$dir" ] || fail "S1338 ($what) — its directory is gone after another run: $dir"
    grep -qF "$dir" "$second_rec/second.err" \
      || fail "S1338 ($what) — the second run does not name its directory on stderr: $dir"
  fi
done

: > "$live_rec/release"
wait "$live_job"
[ "$(cat "$live_rec/live.rc" 2>/dev/null)" = 0 ] || fail "S1338 — the live run did not pass after the second one ran"
[ -z "$live_root" ] || [ ! -e "$live_root" ] || fail "S1338 (live) — its own directory stays after it ended"
r1160_snapshot "${foreign[@]}" > "$SANDBOX/foreign.end"
diff "$SANDBOX/foreign.before" "$SANDBOX/foreign.end" > /dev/null \
  || fail "S1338 (foreign) — entries changed by the end of the live run"

test_done

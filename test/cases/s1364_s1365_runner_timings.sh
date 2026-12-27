#!/usr/bin/env bash
# S1364, S1365 — test/run.sh writes the case timings on request, and the request changes nothing else (#885 AC1,
# AC2; A150 decisions 1 and 2, amendment 1).
# Covers: F1, F43, F117
#
# Seam: a copy of the runner with fixture cases (test/fixtures/runner829.sh), run with and without
# TEST_TIMINGS_OUT. Every timing file lies below $SANDBOX (#1165).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/runner829.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/runner829.sh"

sandbox_create
T="$SANDBOX/timings"
mkdir -p "$T"

# A stub on the runner can still be running when the runner exits: release it and wait (bounded) for its worker.
release_stub() {
  local worker i=0
  [ -n "${RUNNER829_DIR:-}" ] && [ -d "$RUNNER829_DIR" ] || return 0
  : > "$RUNNER829_DIR/stub.release"
  worker="$(cat "$RUNNER829_DIR/stub.worker" 2>/dev/null)"
  [ -n "$worker" ] || return 0
  while runner829_alive "$worker" && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i + 1)); done
}
trap 'release_stub; sandbox_destroy' EXIT
runner829_fixture
D="$RUNNER829_DIR"

# t_run <label> <shard|unset> <fragment> [VAR=value...]: the copied runner, one worker, none of the outer run's
# variables; stdout in $D/<label>.out, stderr in .err, status in .rc.
t_run() {
  local label="$1" selector="$2" fragment="$3"
  shift 3
  [ "$selector" = unset ] || set -- "TEST_SHARD=$selector" "$@"
  env -u TEST_SHARD -u TEST_TIMINGS_OUT -u GITHUB_RUN_ID -u GITHUB_RUN_ATTEMPT -u GITHUB_SHA \
    PATH="$D/bin:$PATH" RUNNER829_CAPTURE="$D/captured" TEST_JOBS=1 "$@" \
    /bin/bash "$D/test/run.sh" "$fragment" > "$D/$label.out" 2> "$D/$label.err"
  echo "$?" > "$D/$label.rc"
}
cases_only() {
  /bin/rm -f "$D"/test/cases/*.sh "$D"/stub.* "$D"/captured/*.timing
}

# The timing file, read as A150 decision 2 gives it.
#   validate <file> <shard> <filter> <selected> <yes|no> <run> <attempt> <commit> <both|none|wall-only>
#            [name:shard:exit:weighted ...]
# Prints one line per problem.
cat > "$SANDBOX/validate.py" <<'PY'
import os, re, sys
path, shard, filt, selected, complete, run, attempt, commit, measured = sys.argv[1:10]
rows = [a.split(":") for a in sys.argv[10:]]
if not os.path.isfile(path):
    print("no timing file was written at " + path)
    sys.exit(0)
data = open(path, "rb").read()
if not data.endswith(b"\n") or b"\r" in data or any(b > 126 for b in data):
    print("the file is not ASCII with LF line ends")
lines = data.decode("latin-1").split("\n")[:-1]
want = ["sdg.test-timings/1", "shard=" + shard, "filter=" + filt, "selected=" + selected,
        "run=" + run, "attempt=" + attempt, "commit=" + commit]
if lines[:7] != want:
    print("header is %r, expected %r" % (lines[:7], want))
if len(lines) < 8 or not re.match(r"^started_utc=\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$", lines[7]):
    print("no started_utc line in the 8th place: %r" % lines[7:8])
body = lines[8:]
if not body or body[-1] != "complete=" + complete:
    print("the last line is %r, expected complete=%s" % (body[-1:], complete))
body = body[:-1]
if len(body) != len(rows):
    print("%d case rows, expected %d: %r" % (len(body), len(rows), body))
decimal = re.compile(r"^\d+\.\d{3}$")
for line, (name, which, code, weighted) in zip(body, rows):
    fields = line.split("\t")
    if len(fields) != 7 or fields[0] != "case":
        print("not a case row of seven tab fields: %r" % line)
        continue
    _, got_name, got_shard, wall, cpu, got_code, got_weighted = fields
    if (got_name, got_shard, got_code, got_weighted) != (name, which, code, weighted):
        print("row %r, expected name=%s shard=%s exit=%s weighted=%s" % (line, name, which, code, weighted))
    wall_ok = wall == "absent" if measured == "none" else bool(decimal.match(wall))
    cpu_ok = cpu == "absent" if measured != "both" else bool(decimal.match(cpu))
    if not wall_ok or not cpu_ok:
        print("row %r: wall_s/cpu_s do not match '%s' (three decimals or absent, never 0 for unmeasured)"
              % (line, measured))
PY
# check_file <id> <label> <validate arguments...>
check_file() {
  local id="$1" label="$2" line
  shift 2
  while IFS= read -r line; do
    [ -z "$line" ] || fail "$id $label — $line"
  done < <(python3 -I "$SANDBOX/validate.py" "$@")
}
# record_agrees <id> <file> <name>: the row carries the wall and CPU time of the case's own timing record.
record_agrees() {
  local record="$D/captured/$3.timing" wall cpu
  [ -f "$record" ] || { fail "$1 — fixture: no captured timing record for $3"; return; }
  wall="$(sed -n 's/^wall_s=//p' "$record")"
  cpu="$(sed -n 's/^cpu_s=//p' "$record")"
  grep -Eq "^case	$3	[0-9]	$wall	$cpu	" "$2" 2>/dev/null \
    || fail "$1 — the row of $3 does not carry its recorded wall_s=$wall cpu_s=$cpu: $(grep "$3" "$2" 2>/dev/null)"
}
# saw_only_unset <id> <label>: every case printed that it saw no TEST_TIMINGS_OUT.
saw_only_unset() {
  local id="$1" label="$2"
  grep -q '^SEEN:' "$D/$label.out" || { fail "$id $label — fixture: no case printed what it saw"; return; }
  if grep -vq 'SEEN:unset$' <<< "$(grep 'SEEN:' "$D/$label.out")"; then
    fail "$id $label — a case saw TEST_TIMINGS_OUT: $(grep 'SEEN:' "$D/$label.out" | grep -v 'SEEN:unset$' | head -1)"
  fi
}

# ============================================================================= S1364
# Four cases; bravo alone has a weights row, so it goes to shard 0 and alpha, charlie, delta are dealt 0, 1, 2.
cases_only
SEE='echo "SEEN:${TEST_TIMINGS_OUT-unset}"'
runner829_case alpha "$SEE
sleep 0.2
exit 0"
runner829_case bravo "$SEE
exit 7"
runner829_case charlie "$SEE"
runner829_case delta "$SEE"
printf 'bravo\t500\n' > "$D/test/macos-case-times.tsv"

t_run all unset '' TEST_TIMINGS_OUT="$T/all.tsv"
[ "$(cat "$D/all.rc")" = 1 ] || fail "S1364 all — fixture: the run with a failing case exited $(cat "$D/all.rc")"
check_file S1364 unsharded "$T/all.tsv" all '' 4 yes absent absent absent both \
  alpha:0:0:no bravo:0:7:yes charlie:1:0:no delta:2:0:no
record_agrees S1364 "$T/all.tsv" alpha
record_agrees S1364 "$T/all.tsv" bravo
awk -F '\t' '$2 == "alpha" && $4 + 0 >= 0.2 { found = 1 } END { exit !found }' "$T/all.tsv" 2>/dev/null \
  || fail "S1364 unsharded — alpha slept 0.2 s and its wall_s does not say so"
saw_only_unset S1364 all

# The run's identity comes from the environment, in its expected form only.
sha=0123456789abcdef0123456789abcdef01234567
t_run ident unset '' TEST_TIMINGS_OUT="$T/ident.tsv" GITHUB_RUN_ID=4242 GITHUB_RUN_ATTEMPT=2 GITHUB_SHA="$sha"
check_file S1364 identity "$T/ident.tsv" all '' 4 yes 4242 2 "$sha" both \
  alpha:0:0:no bravo:0:7:yes charlie:1:0:no delta:2:0:no
t_run badident unset '' TEST_TIMINGS_OUT="$T/badident.tsv" GITHUB_RUN_ID='4;::error::x' GITHUB_RUN_ATTEMPT=two \
  GITHUB_SHA=nothex
check_file S1364 'identity in a wrong form' "$T/badident.tsv" all '' 4 yes absent absent absent both \
  alpha:0:0:no bravo:0:7:yes charlie:1:0:no delta:2:0:no

# Each shard.
t_run s0 0 '' TEST_TIMINGS_OUT="$T/s0.tsv"
check_file S1364 'shard 0' "$T/s0.tsv" 0 '' 2 yes absent absent absent both alpha:0:0:no bravo:0:7:yes
t_run s1 1 '' TEST_TIMINGS_OUT="$T/s1.tsv"
check_file S1364 'shard 1' "$T/s1.tsv" 1 '' 1 yes absent absent absent both charlie:1:0:no
t_run s2 2 '' TEST_TIMINGS_OUT="$T/s2.tsv"
check_file S1364 'shard 2' "$T/s2.tsv" 2 '' 1 yes absent absent absent both delta:2:0:no

# A fragment, a fragment with a shard, and a fragment with no match and characters outside the alphabet.
t_run frag unset ha TEST_TIMINGS_OUT="$T/frag.tsv"
check_file S1364 'fragment' "$T/frag.tsv" all ha 2 yes absent absent absent both alpha:0:0:no charlie:1:0:no
t_run fragshard 0 bra TEST_TIMINGS_OUT="$T/fragshard.tsv"
check_file S1364 'fragment in shard 0' "$T/fragshard.tsv" 0 bra 1 yes absent absent absent both bravo:0:7:yes
t_run nomatch unset 'no such;x' TEST_TIMINGS_OUT="$T/nomatch.tsv"
[ "$(cat "$D/nomatch.rc")" = 1 ] || fail 'S1364 — fixture: a fragment with no match did not exit 1'
check_file S1364 'fragment with no match' "$T/nomatch.tsv" all 'no?such?x' 0 yes absent absent absent both

# An unmeasured value reads absent. The mutation replaces the time format of the copied runner, so nothing parses.
/bin/cp "$D/test/run.sh" "$D/run.sh.orig"
for variant in none wall-only; do
  if [ "$variant" = none ]; then format='x\nx\nx'; else format='%3R\nx\nx'; fi
  python3 -I - "$D/run.sh.orig" "$D/test/run.sh" "$format" <<'PY'
import sys
source, target, form = sys.argv[1:]
text = open(source).read()
old = "TIMEFORMAT=$'%3R\\n%3U\\n%3S'"
assert text.count(old) == 1, "the time format line was not found once"
open(target, "w").write(text.replace(old, "TIMEFORMAT=$'" + form + "'"))
PY
  [ $? -eq 0 ] || fail 'S1364 — fixture: the runner copy could not be mutated'
  t_run "absent-$variant" unset '' TEST_TIMINGS_OUT="$T/absent-$variant.tsv"
  check_file S1364 "unmeasured ($variant)" "$T/absent-$variant.tsv" all '' 4 yes absent absent absent "$variant" \
    alpha:0:0:no bravo:0:7:yes charlie:1:0:no delta:2:0:no
done
/bin/cp "$D/run.sh.orig" "$D/test/run.sh"
/bin/rm -f "$D/test/macos-case-times.tsv"

# The header-only file is there while the cases run, and replaces an older complete file at that path.
cases_only
printf 'sdg.test-timings/1\nshard=all\ncomplete=yes\n' > "$T/during.tsv"
runner829_case peek "cp '$T/during.tsv' '$D/peek.copy'"
t_run during unset '' TEST_TIMINGS_OUT="$T/during.tsv"
python3 -I - "$D/peek.copy" > "$SANDBOX/peek.problems" <<'PY'
import os, re, sys
path = sys.argv[1]
if not os.path.isfile(path):
    print("fixture: the case could not copy the timing file while it ran"); sys.exit()
lines = open(path).read().split("\n")
if lines and lines[-1] == "":
    lines.pop()
want = ["sdg.test-timings/1", "shard=all", "filter=", "selected=1", "run=absent", "attempt=absent", "commit=absent"]
if lines[:7] != want or len(lines) != 8 or not lines[7].startswith("started_utc="):
    print("the file while the cases ran is not the header alone: %r" % lines)
PY
[ ! -s "$SANDBOX/peek.problems" ] || fail "S1364 header-only — $(cat "$SANDBOX/peek.problems")"

# A worker pipeline that ends early (S1052's setup): the rows of the cases that ran, and complete=no.
cases_only
runner829_case c01 'exit 0'
runner829_case c02 ". '$D/pipeline-stub.sh' term ended"
runner829_case c03 'exit 0'
runner829_case c04 'exit 0'
t_run ended unset '' TEST_TIMINGS_OUT="$T/ended.tsv"
release_stub
if [ ! -e "$D/stub.signalled" ]; then
  fail "S1364 early end — fixture: the stub did not signal the pipeline: $(cat "$D/ended.out")"
else
  [ "$(cat "$D/ended.rc")" != 0 ] || fail 'S1364 early end — fixture: the ended run exited 0'
  check_file S1364 'early end' "$T/ended.tsv" all '' 4 no absent absent absent both c01:0:0:no c02:1:0:no
fi

# ============================================================================= S1365
# The printed output and the verdict are the same with and without the request, times aside.
cases_only
runner829_case ok "$SEE"
runner829_case ko "$SEE
exit 3"
# normalized <file...>: the lines without times, sorted (the slowest list orders by time).
normalized() {
  cat "$@" | grep -v 'the timing file .* could not be written' \
    | sed -E 's/[0-9]+\.[0-9]+/N/g; s/^Suite wall time: [0-9]+s$/Suite wall time: Ns/' | LC_ALL=C sort
}
files_now() {
  find "$SANDBOX" -type f ! -path "$D/captured/*" ! -path "$D/plain.*" | LC_ALL=C sort
}
files_now > "$SANDBOX/files.before"
t_run plain unset ''
files_now > "$SANDBOX/files.after"
[ "$(cat "$D/plain.rc")" = 1 ] || fail 'S1365 — fixture: the plain run did not exit 1'
new_files="$(LC_ALL=C comm -13 "$SANDBOX/files.before" "$SANDBOX/files.after" | grep -v '/files\.')"
[ -z "$new_files" ] || fail "S1365 unset — a run without TEST_TIMINGS_OUT left a file: $new_files"
normalized "$D/plain.out" "$D/plain.err" > "$SANDBOX/plain.norm"

# same_as_plain <id> <label>: verdict and printed output as without the request.
same_as_plain() {
  [ "$(cat "$D/$2.rc")" = "$(cat "$D/plain.rc")" ] \
    || fail "$1 — exit status $(cat "$D/$2.rc"), expected $(cat "$D/plain.rc")"
  normalized "$D/$2.out" "$D/$2.err" > "$SANDBOX/$2.norm"
  cmp -s "$SANDBOX/plain.norm" "$SANDBOX/$2.norm" \
    || fail "$1 — the output differs from the run without the request: $(diff "$SANDBOX/plain.norm" "$SANDBOX/$2.norm" | head -6 | tr '\n' '~')"
}
refused_write() {
  grep -qxF "test/run.sh: the timing file $3 could not be written" "$D/$2.err" \
    || fail "$1 — no line on stderr says that the timing file $3 could not be written: $(head -3 "$D/$2.err" | tr '\n' '~')"
}

t_run asked unset '' TEST_TIMINGS_OUT="$T/asked.tsv"
same_as_plain 'S1365 set' asked
[ -s "$T/asked.tsv" ] || fail 'S1365 set — no timing file was written, so the comparison shows nothing'
if grep -q 'could not be written' "$D/asked.err"; then fail 'S1365 set — a written file was reported as not written'; fi
saw_only_unset S1365 asked

# A directory as the target, and a target whose parent is missing.
mkdir "$T/isdir"
t_run isdir unset '' TEST_TIMINGS_OUT="$T/isdir"
refused_write 'S1365 directory target' isdir "$T/isdir"
same_as_plain 'S1365 directory target' isdir
[ -z "$(ls -A "$T/isdir")" ] || fail "S1365 directory target — a file was put inside it: $(ls -A "$T/isdir")"
t_run noparent unset '' TEST_TIMINGS_OUT="$T/nowhere/deeper/t.tsv"
refused_write 'S1365 missing parent' noparent "$T/nowhere/deeper/t.tsv"
same_as_plain 'S1365 missing parent' noparent
[ ! -e "$T/nowhere" ] || fail 'S1365 missing parent — the runner made the parent directory'

# A move that fails: reported, same verdict, and nothing staged beside the target (amendment 1).
mkdir -p "$SANDBOX/mvbin" "$T/mvdir"
cat > "$SANDBOX/mvbin/mv" <<SH
#!/bin/sh
printf '%s\n' "\$*" >> '$SANDBOX/mv.calls'
exit 1
SH
chmod +x "$SANDBOX/mvbin/mv"
t_run nomv unset '' TEST_TIMINGS_OUT="$T/mvdir/t.tsv" PATH="$SANDBOX/mvbin:$D/bin:$PATH"
[ -s "$SANDBOX/mv.calls" ] || fail 'S1365 failing mv — the runner never called mv, so the arm shows nothing'
refused_write 'S1365 failing mv' nomv "$T/mvdir/t.tsv"
same_as_plain 'S1365 failing mv' nomv
[ -z "$(ls -A "$T/mvdir")" ] || fail "S1365 failing mv — the target's directory is not empty: $(ls -A "$T/mvdir")"

# A kill of the run's process group leaves the header-only file, nothing beside it, and no run directory.
cases_only
mkdir -p "$SANDBOX/killbase" "$T/killdir"
killbase="$(cd "$SANDBOX/killbase" && pwd -P)"
printf 'sdg.test-timings/1\nshard=all\ncomplete=yes\n' > "$T/killdir/t.tsv"
runner829_case k1 ": > '$D/k.ready'
i=0
while [ ! -e '$D/k.release' ] && [ \"\$i\" -lt 300 ]; do sleep 0.1; i=\$((i + 1)); done"
env -u TEST_SHARD -u TEST_TIMINGS_OUT -u GITHUB_RUN_ID -u GITHUB_RUN_ATTEMPT -u GITHUB_SHA \
  -u TEST_KEEP_SANDBOX -u MRR_KEEP TMPDIR="$killbase" TEST_TIMINGS_OUT="$T/killdir/t.tsv" TEST_JOBS=1 \
  python3 -I - "$D/test/run.sh" "$D/k.ready" "$killbase" > "$SANDBOX/kill.problems" <<'PY'
import os, signal, subprocess, sys, time
runner, ready, base = sys.argv[1:]

def defaults():
    for number in (signal.SIGINT, signal.SIGQUIT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(number, signal.SIG_DFL)

def wait_until(check, seconds):
    end = time.monotonic() + seconds
    while not check():
        if time.monotonic() >= end:
            return False
        time.sleep(0.1)
    return True

# The runner leads a group of its own, which this script started and alone signals.
process = subprocess.Popen(["/bin/bash", runner], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                           stderr=subprocess.DEVNULL, start_new_session=True, preexec_fn=defaults)
try:
    if not wait_until(lambda: os.path.exists(ready), 60):
        print("fixture: the case never became ready")
    else:
        os.killpg(process.pid, signal.SIGKILL)
        process.wait(timeout=30)
        if not wait_until(lambda: not os.listdir(base), 60):
            print("the run directory is still there 60 s after the kill: %s" % os.listdir(base))
finally:
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except (ProcessLookupError, PermissionError):
        pass
    process.wait()
PY
: > "$D/k.release"
[ ! -s "$SANDBOX/kill.problems" ] || fail "S1365 killed run — $(cat "$SANDBOX/kill.problems")"
if grep -q '^complete=' "$T/killdir/t.tsv" 2>/dev/null || grep -q '^case	' "$T/killdir/t.tsv" 2>/dev/null \
  || [ "$(head -1 "$T/killdir/t.tsv" 2>/dev/null)" != 'sdg.test-timings/1' ] \
  || ! grep -qx 'selected=1' "$T/killdir/t.tsv" 2>/dev/null; then
  fail "S1365 killed run — the target is not the header-only file of this run: $(tr '\n' '~' < "$T/killdir/t.tsv" 2>/dev/null)"
fi
[ "$(ls -A "$T/killdir")" = t.tsv ] || fail "S1365 killed run — something else lies beside the target: $(ls -A "$T/killdir")"

# A suite inside a case neither writes nor changes the file, and its cases see no request.
cases_only
mkdir -p "$D/nest/test/cases" "$D/nest/lib"
cp "$TEST_REPO_ROOT"/test/*.sh "$D/nest/test/"
cp "$TEST_REPO_ROOT"/lib/*.sh "$D/nest/lib/"
printf '#!/usr/bin/env bash\necho "SEEN:${TEST_TIMINGS_OUT-unset}"\n' > "$D/nest/test/cases/n1.sh"
runner829_case outer "cp '$T/outer.tsv' '$D/nest.before' || echo 'no timing file when the case began'
env -u TEST_SHARD /bin/bash '$D/nest/test/run.sh' > '$D/nest.out' 2>&1 || echo 'nested suite failed'
cp '$T/outer.tsv' '$D/nest.after' || echo 'no timing file after the nested suite'"
t_run nested unset '' TEST_TIMINGS_OUT="$T/outer.tsv"
[ "$(cat "$D/nested.rc")" = 0 ] || fail "S1365 nested — fixture: the outer run failed: $(head -20 "$D/nested.out" | tr '\n' '~')"
grep -q '^Tests: 1 passed\.$' "$D/nest.out" 2>/dev/null || fail 'S1365 nested — fixture: the nested suite did not run its case'
grep -q 'SEEN:unset$' "$D/nest.out" 2>/dev/null \
  || fail "S1365 nested — the nested suite's case saw TEST_TIMINGS_OUT: $(grep 'SEEN:' "$D/nest.out" 2>/dev/null)"
cmp -s "$D/nest.before" "$D/nest.after" 2>/dev/null || fail 'S1365 nested — the nested suite changed the timing file, or there was none'
check_file S1365 'nested' "$T/outer.tsv" all '' 1 yes absent absent absent both outer:0:0:no

test_done

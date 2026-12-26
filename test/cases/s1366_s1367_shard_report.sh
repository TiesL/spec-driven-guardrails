#!/usr/bin/env bash
# S1366, S1367 — test/shard-report.sh reports the shard balance from timing files alone, and builds a weights file
# from them (#885 AC4-AC7, AC9; A150 decision 5).
# Covers: F43
#
# Seam: the script on synthetic timing files. gh, git and curl are stubs on PATH that record a call and fail.
# Every input and output lies below $SANDBOX (#1165).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/runner829.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/runner829.sh"

sandbox_create
trap sandbox_destroy EXIT
# An argument names another script (a mutant); the suite gives none.
SCRIPT="${1:-$TEST_REPO_ROOT/test/shard-report.sh}"
case "$SCRIPT" in /*) ;; *) SCRIPT="$PWD/$SCRIPT" ;; esac
if [ ! -f "$SCRIPT" ]; then
  fail "S1366 — test/shard-report.sh does not exist"
  fail "S1367 — test/shard-report.sh does not exist"
  test_done
fi
[ -x "$SCRIPT" ] || fail "S1366 — test/shard-report.sh is not executable, but the documented commands run it by name"

STUBS="$SANDBOX/stubs"
CALLS="$SANDBOX/stub.calls"
mkdir -p "$STUBS"
for tool in gh git curl; do
  printf '#!/bin/sh\necho "%s $*" >> "%s"\nexit 97\n' "$tool" "$CALLS" > "$STUBS/$tool"
  chmod +x "$STUBS/$tool"
done
for tool in gh git curl; do
  [ "$(PATH="$STUBS:$PATH" command -v "$tool")" = "$STUBS/$tool" ] || fail "S1366 — fixture: the $tool stub is not first on PATH"
done

C1=1111111111111111111111111111111111111111
C2=2222222222222222222222222222222222222222
C3=3333333333333333333333333333333333333333
STAMP=2026-12-20T10:00:00Z

# mk_file <path> <shard> <filter> <selected> <yes|no|none> <run> <commit> <started> [name:wall:cpu:exit:weighted ...]
mk_file() {
  local path="$1" shard="$2" filter="$3" selected="$4" complete="$5" run="$6" commit="$7" started="$8" row n w c e wt
  shift 8
  mkdir -p "$(dirname "$path")"
  {
    printf 'sdg.test-timings/1\nshard=%s\nfilter=%s\nselected=%s\nrun=%s\nattempt=1\ncommit=%s\nstarted_utc=%s\n' \
      "$shard" "$filter" "$selected" "$run" "$commit" "$started"
    for row in "$@"; do
      IFS=: read -r n w c e wt <<< "$row"
      printf 'case\t%s\t%s\t%s\t%s\t%s\t%s\n' "$n" "$shard" "$w" "$c" "$e" "$wt"
    done
    [ "$complete" = none ] || printf 'complete=%s\n' "$complete"
  } > "$path"
}
# art <dir> <shard>: where the downloaded artifact of a shard lies.
art() { printf '%s\n' "$1/macos-timings-shard-$2/macos-timings-shard-$2.tsv"; }
# mk_shard <dir> <shard> <run> <commit> <started> [rows...]: a complete file of that shard.
mk_shard() {
  local dir="$1" shard="$2" run="$3" commit="$4" started="$5"
  shift 5
  mk_file "$(art "$dir" "$shard")" "$shard" '' "$#" yes "$run" "$commit" "$started" "$@"
}

# The balanced set: CPU sums 60.007, 66.030, 58.100 (total 184.137), so ratios to the mean 0.978, 1.076, 0.947.
R0=(a1:31.000:30.001:0:yes a2:21.000:20.002:0:yes a3:11.000:10.004:1:no)
R1=(b1:41.500:40.010:0:yes b2:20.000:19.000:0:no b3:7.250:7.020:0:no)
R2=(c1:26.100:25.000:0:yes c2:26.200:25.000:0:yes c3:9.300:8.100:0:yes c4:1.000:absent:0:yes)
mk_good() {
  mk_shard "$1" 0 777001 "$C1" "$STAMP" "${R0[@]}"
  mk_shard "$1" 1 777001 "$C1" "$STAMP" "${R1[@]}"
  mk_shard "$1" 2 777001 "$C1" "$STAMP" "${R2[@]}"
}

# script <label> <arguments...>: the script with the stubs first on PATH.
script() {
  local label="$1"
  shift
  PATH="$STUBS:$PATH" bash "$SCRIPT" "$@" > "$SANDBOX/$label.out" 2> "$SANDBOX/$label.err"
  echo "$?" > "$SANDBOX/$label.rc"
}
rc() { cat "$SANDBOX/$1.rc"; }
# report <label> <timings dir>: into $SANDBOX/<label>.d, which starts with a stale candidate.
report() {
  mkdir -p "$SANDBOX/$1.d"
  echo stale > "$SANDBOX/$1.d/macos-case-times.tsv"
  script "$1" report "$2" "$SANDBOX/$1.d"
}
summary() { printf '%s\n' "$SANDBOX/$1.d/summary.md"; }
candidate() { printf '%s\n' "$SANDBOX/$1.d/macos-case-times.tsv"; }
commands() { grep -c '^::' "$SANDBOX/$1.out"; }
# both <file> <regex> <regex>: one line matches both (case-insensitive).
both() { grep -Eiq "$3" <<< "$(grep -Ei "$2" "$1" 2>/dev/null)"; }

# ============================================================================= S1366
# shard_line <id> <label> <cpu sum> <numbers...>: one line of the summary holds the CPU sum and all the numbers.
shard_line() {
  local id="$1" label="$2" cpu="$3"
  shift 3
  python3 -I - "$(summary "$label")" "$cpu" "$@" <<'PY' || fail "$id $label — no line holds the figures of the shard with CPU sum $cpu (expected numbers: $*)"
import collections, re, sys
path, cpu, want = sys.argv[1], sys.argv[2], sys.argv[3:]
try:
    lines = open(path, encoding="utf-8").read().split("\n")
except OSError:
    sys.exit(1)
need = collections.Counter(want + [cpu])
for line in lines:
    have = collections.Counter(re.findall(r"\d+(?:\.\d+)?", line))
    if all(have[k] >= n for k, n in need.items()):
        sys.exit(0)
sys.exit(1)
PY
}

G="$SANDBOX/good"
mk_good "$G"
report good "$G"
[ "$(rc good)" = 0 ] || fail "S1366 balanced — exit $(rc good): $(head -3 "$SANDBOX/good.err")"
[ -f "$(summary good)" ] || fail 'S1366 balanced — no summary.md'
[ "$(commands good)" = 0 ] || fail "S1366 balanced — stdout holds a workflow command: $(grep '^::' "$SANDBOX/good.out")"
for needle in 777001 "$C1" 2026-12-20 balanced; do
  grep -q -- "$needle" "$(summary good)" 2>/dev/null || fail "S1366 balanced — the summary does not say '$needle'"
done
if grep -qi 'no verdict' "$(summary good)" 2>/dev/null; then fail 'S1366 balanced — the summary says no verdict'; fi
# Per shard: shard, cases, wall sum, CPU sum over the mean, cases without a CPU time, then the unweighted count and sum.
shard_line S1366 good 60.007 0 3 63.000 0.978 0 1 10.004
shard_line S1366 good 66.030 1 3 68.750 1.076 0 2 26.020
shard_line S1366 good 58.100 2 4 62.600 0.947 1 0 0.000

# The same files lying flat in the directory give the same verdict.
mkdir -p "$SANDBOX/flat"
for n in 0 1 2; do cp "$(art "$G" "$n")" "$SANDBOX/flat/"; done
report flat "$SANDBOX/flat"
grep -q 'balanced' "$(summary flat)" 2>/dev/null || fail 'S1366 flat layout — the three files were not read as a complete run'

# The same input gives the same output, whatever the environment.
(export TZ=Pacific/Kiritimati LC_ALL=C GITHUB_RUN_ID=5 GITHUB_SHA="$C3"; report again "$G")
cmp -s "$(summary good)" "$(summary again)" || fail 'S1366 — the summary changed with the environment'
cmp -s "$(candidate good)" "$(candidate again)" || fail 'S1366 — the candidate changed with the environment'

# The 75 slowest cases by CPU time, ties by name: s001..s074, then tie-a; tie-b and low* are the 76th and later.
S0=() S1=() S2=() SLOW=()
add_row() { eval "S$(($1 % 3))+=(\"\$2\")"; }
i=1
while [ "$i" -le 74 ]; do
  name="$(printf 's%03d' "$i")"
  add_row "$i" "$name:$((1001 - i)).000:$((1000 - i)).000:0:yes"
  SLOW+=("$name")
  i=$((i + 1))
done
add_row 1 tie-b:501.000:500.000:0:yes
add_row 2 tie-a:501.000:500.000:0:yes
SLOW+=(tie-a)
i=1
while [ "$i" -le 14 ]; do
  add_row "$i" "$(printf 'low%02d' "$i"):$((101 - i)).000:$((100 - i)).000:0:yes"
  i=$((i + 1))
done
mk_shard "$SANDBOX/slow" 0 777002 "$C2" "$STAMP" "${S0[@]}"
mk_shard "$SANDBOX/slow" 1 777002 "$C2" "$STAMP" "${S1[@]}"
mk_shard "$SANDBOX/slow" 2 777002 "$C2" "$STAMP" "${S2[@]}"
report slow "$SANDBOX/slow"
python3 -I - "$(summary slow)" "${SLOW[@]}" > "$SANDBOX/slow.problems" <<'PY'
import re, sys
try:
    text = open(sys.argv[1], encoding="utf-8").read()
except OSError:
    print("no summary.md"); sys.exit()
want = sys.argv[2:]
def at(name):
    found = re.search(r"(?<![\w-])%s(?![\w-])" % re.escape(name), text)
    return found.start() if found else None
positions = [at(n) for n in want]
missing = [n for n, p in zip(want, positions) if p is None]
if missing:
    print("%d of the 75 slowest are not listed, first %s" % (len(missing), missing[0]))
elif positions != sorted(positions):
    print("the slowest cases are not listed by CPU time, largest first, ties by name")
extra = [n for n in ["tie-b"] + ["low%02d" % i for i in range(1, 15)] if at(n) is not None]
if extra:
    print("more than the 75 slowest are listed: %s" % extra[:3])
lines = [l for l in text.split("\n") if re.search(r"(?<![\w-])s005(?![\w-])", l)]
numbers = re.findall(r"\d+(?:\.\d+)?", lines[0].replace("s005", "")) if lines else []
if "996.000" not in numbers or "995.000" not in numbers or "2" not in numbers:
    print("the line of s005 does not hold its wall time 996.000, CPU time 995.000 and shard 2: %r" % lines[:1])
PY
while IFS= read -r line; do
  [ -z "$line" ] || fail "S1366 slowest — $line"
done < "$SANDBOX/slow.problems"

# The threshold: exactly 1.25 times the mean is balanced, one millisecond more is drift.
# three <dir> <cpu0> <cpu1> <cpu2>: one case per shard.
three() {
  mk_shard "$1" 0 777003 "$C1" "$STAMP" "x0:$2:$2:0:yes"
  mk_shard "$1" 1 777003 "$C1" "$STAMP" "x1:$3:$3:0:yes"
  mk_shard "$1" 2 777003 "$C1" "$STAMP" "x2:$4:$4:0:yes"
}
# balanced_at <label> <dir> / drift_at <label> <dir> <shard> <ratio>
balanced_at() {
  report "$1" "$2"
  [ "$(rc "$1")" = 0 ] || fail "S1366 $1 — exit $(rc "$1")"
  [ "$(commands "$1")" = 0 ] || fail "S1366 $1 — a warning at or below 1.25: $(grep '^::' "$SANDBOX/$1.out")"
  grep -q 'balanced' "$(summary "$1")" 2>/dev/null || fail "S1366 $1 — the summary does not say balanced"
}
drift_at() {
  local warning="::warning::macOS shard drift: shard $3 CPU sum is $4 times the mean of the three (threshold 1.25)"
  report "$1" "$2"
  [ "$(rc "$1")" = 0 ] || fail "S1366 $1 — a drift warning made the script exit $(rc "$1")"
  grep -qxF "$warning" "$SANDBOX/$1.out" || fail "S1366 $1 — stdout does not hold the line '$warning': $(cat "$SANDBOX/$1.out" | head -5)"
  [ "$(commands "$1")" = 1 ] || fail "S1366 $1 — stdout holds $(commands "$1") workflow commands, expected the one warning"
  both "$(summary "$1")" "shard[^0-9a-z]{0,3}$3([^0-9]|\$)" "$4" \
    || fail "S1366 $1 — no summary line names shard $3 with the ratio $4"
  grep -qi 'drift' "$(summary "$1")" 2>/dev/null || fail "S1366 $1 — the summary does not say drift"
  grep -q '1\.25' "$(summary "$1")" 2>/dev/null || fail "S1366 $1 — the summary does not name the threshold 1.25"
  if grep -qi 'balanced' "$(summary "$1")" 2>/dev/null; then fail "S1366 $1 — the summary says balanced beside drift"; fi
}
three "$SANDBOX/at" 5.000 4.000 3.000
balanced_at at-threshold "$SANDBOX/at"
mk_shard "$SANDBOX/at2" 0 777003 "$C1" "$STAMP" x0:1.459:1.459:0:yes
mk_shard "$SANDBOX/at2" 1 777003 "$C1" "$STAMP" x1:0.085:0.085:0:yes x2:2.000:2.000:0:yes
mk_shard "$SANDBOX/at2" 2 777003 "$C1" "$STAMP" x3:1.460:1.460:0:yes
balanced_at at-threshold-of-sums "$SANDBOX/at2"
three "$SANDBOX/over" 5.001 4.000 3.000
drift_at just-over "$SANDBOX/over" 0 1.251
three "$SANDBOX/over2" 3.000 4.000 5.001
drift_at largest-is-shard-2 "$SANDBOX/over2" 2 1.251
three "$SANDBOX/tie" 5.001 5.001 1.000
drift_at tie-lowest-shard "$SANDBOX/tie" 0 1.364

# No complete data, no verdict: the shard and what is wrong are named, nothing is warned, no candidate is offered.
# no_verdict <label> <dir>
no_verdict() {
  report "$1" "$2"
  [ "$(rc "$1")" = 0 ] || fail "S1366 $1 — exit $(rc "$1"): $(head -3 "$SANDBOX/$1.err")"
  [ "$(commands "$1")" = 0 ] || fail "S1366 $1 — a workflow command without a complete run: $(grep '^::' "$SANDBOX/$1.out")"
  grep -qi 'no verdict' "$(summary "$1")" 2>/dev/null || fail "S1366 $1 — the summary does not say no verdict"
  if grep -qiw 'balanced' "$(summary "$1")" 2>/dev/null; then fail "S1366 $1 — the summary says balanced"; fi
  [ ! -e "$(candidate "$1")" ] || fail "S1366 $1 — a candidate file is offered (or the stale one stayed)"
}
# names <label> <shard> <problem word>
names() {
  both "$(summary "$1")" "shard[^0-9a-z]{0,3}$2([^0-9]|\$)" "$3" \
    || fail "S1366 $1 — no summary line names shard $2 and '$3'"
}
# broken <name>: a fresh copy of the good set; prints its directory.
broken() {
  mk_good "$SANDBOX/broken-$1"
  printf '%s\n' "$SANDBOX/broken-$1"
}

d="$(broken missing)"; rm "$(art "$d" 1)"
no_verdict missing "$d"; names missing 1 missing
grep -qi 'partial' "$(summary missing)" 2>/dev/null || fail 'S1366 missing — the figures of the readable shards are not marked partial'
grep -q '60\.007' "$(summary missing)" 2>/dev/null || fail 'S1366 missing — the figures of a readable shard are not shown'
if grep -q '0\.978' "$(summary missing)" 2>/dev/null; then fail 'S1366 missing — a ratio is shown without a complete run'; fi

mkdir "$SANDBOX/empty-dir"
no_verdict empty-dir "$SANDBOX/empty-dir"
for n in 0 1 2; do names empty-dir "$n" missing; done
no_verdict absent-dir "$SANDBOX/never-downloaded"
for n in 0 1 2; do names absent-dir "$n" missing; done

# unreadable: a wrong version line, header key or field form.
for variant in version key field nofield; do
  d="$(broken "$variant")"
  file="$(art "$d" 2)"
  case "$variant" in
    version) sed -e '1s|.*|sdg.test-timings/2|' "$file" > "$file.new" ;;
    key) sed -e 's|^filter=|fliter=|' "$file" > "$file.new" ;;
    field) sed -e 's|	25\.000	|	abc	|' "$file" > "$file.new" ;;
    nofield) sed -e 's|^started_utc=.*|started_utc=yesterday|' "$file" > "$file.new" ;;
  esac
  mv "$file.new" "$file"
  no_verdict "unreadable-$variant" "$d"
  names "unreadable-$variant" 2 'unreadable|missing'
  grep -qi 'unreadable' "$(summary "unreadable-$variant")" 2>/dev/null || fail "S1366 unreadable-$variant — the file is not called unreadable"
done

# incomplete: complete=no, no complete line (a killed run), and fewer rows than selected.
d="$(broken no)"; mk_file "$(art "$d" 1)" 1 '' 3 no 777001 "$C1" "$STAMP" "${R1[@]}"
no_verdict incomplete-no "$d"; names incomplete-no 1 incomplete
d="$(broken cut)"; mk_file "$(art "$d" 1)" 1 '' 3 none 777001 "$C1" "$STAMP"
no_verdict incomplete-header-only "$d"; names incomplete-header-only 1 incomplete
d="$(broken short)"; mk_file "$(art "$d" 1)" 1 '' 5 yes 777001 "$C1" "$STAMP" "${R1[@]}"
no_verdict incomplete-fewer-rows "$d"; names incomplete-fewer-rows 1 'incomplete|unreadable'

d="$(broken filtered)"; mk_file "$(art "$d" 0)" 0 ha 3 yes 777001 "$C1" "$STAMP" "${R0[@]}"
no_verdict filtered "$d"; names filtered 0 filtered
d="$(broken twice)"; mk_file "$d/second/again.tsv" 0 '' 3 yes 777001 "$C1" "$STAMP" "${R0[@]}"
no_verdict two-files "$d"; names two-files 0 'two files'
d="$(broken run)"; mk_shard "$d" 1 888001 "$C1" "$STAMP" "${R1[@]}"
no_verdict mixed-run-id "$d"
grep -qi 'mixed run' "$(summary mixed-run-id)" 2>/dev/null || fail 'S1366 mixed-run-id — the summary does not say mixed run'
d="$(broken commit)"; mk_shard "$d" 1 777001 "$C2" "$STAMP" "${R1[@]}"
no_verdict mixed-commit "$d"
grep -qi 'mixed run' "$(summary mixed-commit)" 2>/dev/null || fail 'S1366 mixed-commit — the summary does not say mixed run'
d="$(broken dup)"; mk_shard "$d" 1 777001 "$C1" "$STAMP" "${R1[@]}" a1:1.000:1.000:0:yes
no_verdict case-in-two-files "$d"

d="$SANDBOX/zero"; three "$d" 0.000 0.000 0.000
report total-zero "$d"
grep -qi 'no verdict' "$(summary total-zero)" 2>/dev/null || fail 'S1366 total-zero — a total of 0 gave a verdict'
[ "$(commands total-zero)" = 0 ] || fail 'S1366 total-zero — a warning for a total of 0'

# Hostile text in a file, or in a file's name, is never printed.
for variant in run name filter binary; do
  d="$(broken "hostile-$variant")"
  file="$(art "$d" 1)"
  case "$variant" in
    run) sed -e 's|^run=.*|run=::error::PWNED|' "$file" > "$file.new" ;;
    name) sed -e 's|^case	b1	|case	x::warning::PWNED	|' "$file" > "$file.new" ;;
    filter) sed -e 's|^filter=.*|filter=::add-mask::PWNED|' "$file" > "$file.new" ;;
    binary) printf 'sdg.test-timings/1\n\000PWNED\r::error::PWNED\n' > "$file.new" ;;
  esac
  mv "$file.new" "$file"
  printf '::error::PWNED\n' > "$d/::warning::PWNED.tsv"
  no_verdict "hostile-$variant" "$d"
  if grep -q 'PWNED' "$SANDBOX/hostile-$variant.out" "$SANDBOX/hostile-$variant.err" "$(summary "hostile-$variant")" 2>/dev/null; then
    fail "S1366 hostile-$variant — text from a file was printed"
  fi
done

# Usage and internal faults exit 2.
script usage-none
script usage-short report "$G"
script usage-mode bogus "$G" "$SANDBOX/o"
: > "$SANDBOX/not-a-dir"
script usage-outfile report "$G" "$SANDBOX/not-a-dir"
for label in usage-none usage-short usage-mode usage-outfile; do
  [ "$(rc "$label")" = 2 ] || fail "S1366 $label — exit $(rc "$label"), expected 2"
done

# ============================================================================= S1367
# The candidate of a complete run: a row per case with a CPU time, in ms, largest first, ties by name.
printf 'b1\t40010\na1\t30001\nc1\t25000\nc2\t25000\na2\t20002\nb2\t19000\na3\t10004\nc3\t8100\nb3\t7020\n' > "$SANDBOX/candidate.want"
# rows_are <id> <label> <file> <wanted file>
rows_are() {
  [ -f "$3" ] || { fail "$1 $2 — no file $3"; return; }
  grep -v '^#' "$3" | grep -v '^$' > "$SANDBOX/rows.got"
  cmp -s "$4" "$SANDBOX/rows.got" || fail "$1 $2 — the rows differ: $(diff "$4" "$SANDBOX/rows.got" | head -6 | tr '\n' '~')"
}
# header_says <id> <label> <file> <text...>: each text is in a '#' line.
header_says() {
  local id="$1" label="$2" file="$3" needle
  shift 3
  for needle in "$@"; do
    grep -qiF -- "$needle" <<< "$(grep '^#' "$file" 2>/dev/null)" || fail "$id $label — no '#' line says '$needle'"
  done
}
rows_are S1367 candidate "$(candidate good)" "$SANDBOX/candidate.want"
header_says S1367 candidate "$(candidate good)" 777001 "$C1" 2026-12-20 cpu_ms rebalance

# The runner accepts both kinds of weights file unchanged. a1 is the second heaviest, so it goes to shard 1; without
# weights it is the first case and goes to shard 0.
runner829_fixture
for name in a1 a2 a3 b1 b2 b3 c1 c2 c3 c4; do runner829_case "$name" 'exit 0'; done
runner_accepts() {
  cp "$2" "$RUNNER829_DIR/test/macos-case-times.tsv" 2>/dev/null || { fail "S1367 $1 — no file to give the runner"; return; }
  runner829_run "$1-all" unset
  runner829_run "$1-one" 1
  [ "$(cat "$RUNNER829_DIR/$1-all.rc")" = 0 ] && [ "$(cat "$RUNNER829_DIR/$1-one.rc")" = 0 ] \
    || fail "S1367 $1 — the runner refused the file: $(head -3 "$RUNNER829_DIR/$1-all.out")"
  grep -qx '  ok    a1' "$RUNNER829_DIR/$1-one.out" || fail "S1367 $1 — the runner did not use the weights"
}
runner_accepts candidate "$(candidate good)"

# weights: three complete runs, the median of the values present.
W1="$SANDBOX/w1" W2="$SANDBOX/w2" W3="$SANDBOX/w3"
mk_shard "$W1" 0 101 "$C1" 2026-12-21T01:00:00Z m1:1.000:0.100:0:yes m2:1.000:0.101:0:yes
mk_shard "$W1" 1 101 "$C1" 2026-12-21T01:00:00Z m4:1.000:absent:0:yes
mk_shard "$W1" 2 101 "$C1" 2026-12-21T01:00:00Z m6:1.000:0.300:0:yes m5:1.000:0.300:0:yes
mk_shard "$W2" 0 102 "$C2" 2026-12-22T01:00:00Z m1:1.000:0.900:0:yes m2:1.000:0.204:1:yes
mk_shard "$W2" 1 102 "$C2" 2026-12-22T01:00:00Z m3:1.000:0.050:0:yes m4:1.000:absent:0:yes
mk_shard "$W2" 2 102 "$C2" 2026-12-22T01:00:00Z m6:1.000:0.300:0:yes m5:1.000:0.300:0:yes
mk_shard "$W3" 0 103 "$C3" 2026-12-23T01:00:00Z m1:1.000:0.200:0:yes m2:1.000:absent:0:yes
mk_shard "$W3" 1 103 "$C3" 2026-12-23T01:00:00Z m4:1.000:absent:0:yes
mk_shard "$W3" 2 103 "$C3" 2026-12-23T01:00:00Z m6:1.000:0.300:0:yes m5:1.000:0.300:0:yes
printf 'm5\t300\nm6\t300\nm1\t200\nm2\t153\nm3\t50\n' > "$SANDBOX/median.want"
script weights weights "$SANDBOX/weights.tsv" "$W1" "$W2" "$W3"
[ "$(rc weights)" = 0 ] || fail "S1367 weights — exit $(rc weights): $(cat "$SANDBOX/weights.err" | head -3)"
rows_are S1367 median "$SANDBOX/weights.tsv" "$SANDBOX/median.want"
header_says S1367 weights "$SANDBOX/weights.tsv" 101 102 103 "$C1" "$C2" "$C3" 2026-12-21 2026-12-22 2026-12-23 cpu_ms
script weights-reversed weights "$SANDBOX/reversed.tsv" "$W3" "$W2" "$W1"
rows_are S1367 'median, directories in reverse order' "$SANDBOX/reversed.tsv" "$SANDBOX/median.want"

# The weights file of the three runs is one the runner accepts.
for name in m1 m2 m3 m4 m5 m6; do runner829_case "$name" 'exit 0'; done
cp "$SANDBOX/weights.tsv" "$RUNNER829_DIR/test/macos-case-times.tsv" 2>/dev/null
runner829_run weights-all unset
[ "$(cat "$RUNNER829_DIR/weights-all.rc")" = 0 ] || fail "S1367 — the runner refused the weights file: $(head -3 "$RUNNER829_DIR/weights-all.out")"

# Refusals: exit 1, the run or directory and the reason named, the output file left as it was.
# refused <label> <reason regex> <name regex> <dir1> <dir2> <dir3>
refused() {
  local label="$1" reason="$2" who="$3"
  shift 3
  echo KEEP > "$SANDBOX/$label.tsv"
  script "$label" weights "$SANDBOX/$label.tsv" "$@"
  [ "$(rc "$label")" = 1 ] || fail "S1367 $label — exit $(rc "$label"), expected 1"
  [ "$(cat "$SANDBOX/$label.tsv")" = KEEP ] || fail "S1367 $label — the output file was changed by a refusal"
  cat "$SANDBOX/$label.out" "$SANDBOX/$label.err" > "$SANDBOX/$label.said"
  grep -Eiq "$reason" "$SANDBOX/$label.said" || fail "S1367 $label — the refusal does not give the reason ($reason): $(head -3 "$SANDBOX/$label.said")"
  grep -Eq "$who" "$SANDBOX/$label.said" || fail "S1367 $label — the refusal does not name the run or directory ($who)"
}
cp -R "$W1" "$SANDBOX/r-missing"; rm "$(art "$SANDBOX/r-missing" 1)"
refused weights-missing missing 'r-missing|101' "$SANDBOX/r-missing" "$W2" "$W3"
cp -R "$W2" "$SANDBOX/r-incomplete"; mk_file "$(art "$SANDBOX/r-incomplete" 0)" 0 '' 2 no 102 "$C2" "$STAMP" m1:1.000:0.900:0:yes
refused weights-incomplete incomplete 'r-incomplete|102' "$W1" "$SANDBOX/r-incomplete" "$W3"
refused weights-same-run 'same|twice|differ|duplicate' '101|w1' "$W1" "$W1" "$W3"
cp -R "$W3" "$SANDBOX/r-absent"
for n in 0 1 2; do
  sed -e 's|^run=.*|run=absent|' "$(art "$SANDBOX/r-absent" "$n")" > "$SANDBOX/abs.tmp"
  cp "$SANDBOX/abs.tmp" "$(art "$SANDBOX/r-absent" "$n")"
done
refused weights-absent-run 'absent|run' 'r-absent' "$W1" "$W2" "$SANDBOX/r-absent"
cp -R "$W3" "$SANDBOX/r-mixed"; mk_shard "$SANDBOX/r-mixed" 1 999 "$C3" "$STAMP" m4:1.000:absent:0:yes
refused weights-mixed mixed 'r-mixed|103|999' "$W1" "$W2" "$SANDBOX/r-mixed"
script weights-new weights "$SANDBOX/never.tsv" "$SANDBOX/r-missing" "$W2" "$W3"
[ "$(rc weights-new)" = 1 ] && [ ! -e "$SANDBOX/never.tsv" ] || fail 'S1367 — a refusal created the output file'
script weights-two weights "$SANDBOX/two.tsv" "$W1" "$W2"
[ "$(rc weights-two)" = 2 ] || fail "S1367 — two directories exited $(rc weights-two), expected 2 (usage)"

[ ! -s "$CALLS" ] || fail "S1366 — the script called a network or repository tool: $(head -3 "$CALLS")"
test_done

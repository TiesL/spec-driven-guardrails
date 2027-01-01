#!/usr/bin/env bash
# S1109 — the leak witness is the runner's own report: a case that leaves something in its TMPDIR, or a path it made through mktemp, turns red, and so does the run (#1065 AC8, AC9; #1165 AC5; A108 addendum 1 D6; A143 amendment 8)
# Covers: F1, F90, F117
#
# The scenarios of #1065 run once each as their own cases; this case does not run them again. It plants leaks in a copy
# of the real harness and asks the copied runner to judge them, so that the report under test is the report that judges
# the suite: a bare mktemp -d, a bare mktemp, Python's tempfile, a sandbox of test/lib.sh left behind, a leak in a case
# that also fails, a template outside the run directory, a relative template, a mktemp reached through a link with a
# cleared environment, and a "$f.err" file beside a bare mktemp path $f that the case removes. A clean case stays green. A bare mktemp -d and a failing call answer as the real mktemp does. A
# kept run and a run with TEST_LEAK_REPORT=off pass and say that the report is not judging. Two cases that run side by
# side are judged each on its own. A run whose cases would not reach the stand-in, because BASH_ENV defines a shell
# function mktemp, starts no case, exits non-zero and names mktemp. On macOS a bare mktemp writes outside TMPDIR, so
# every planted leak records its path, and this case removes the ones outside its sandbox.
#
# Not asserted: a leak through /usr/bin/mktemp by path, a PATH that no longer reaches the stand-in, another tool that
# writes outside TMPDIR, a record that cannot be written, a late write (what a process that a case leaves running
# writes, or makes through mktemp, after the report's one look is not seen), a file beside a recorded path under a name
# that does not begin with that path's name, and any wording beyond the FAIL line, "not judging" and "mktemp" in the
# refusal.
#
# Arms, any number, all when none is given: count leaks kept off side blind
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
R="$TEST_REPO_ROOT"
H="$SANDBOX/h"       # the copy of the harness
REC="$SANDBOX/rec"   # what the planted cases record
OUT="$SANDBOX/out"   # a directory outside the nested run directory
REAL="$SANDBOX/real" # holds only the real mktemp, whatever mktemp the outer run or the machine has on PATH

# The planted leaks outside the sandbox (a bare mktemp on macOS): only paths that the planted cases recorded, and only
# names that mktemp gives.
remove_outside_leaks() {
  local list path
  for list in "$REC"/*.path; do
    [ -f "$list" ] || continue
    while IFS= read -r path; do
      case "$path" in
        "$SANDBOX"/*) ;; # goes with the sandbox
        /*/tmp.*) rm -rf "$path" ;;
      esac
    done < "$list"
  done
}
trap 'remove_outside_leaks; sandbox_destroy' EXIT

mkdir -p "$H/test/cases" "$H/lib" "$SANDBOX/base" "$SANDBOX/base-kept" "$REC" "$OUT" "$REAL"
cp "$R"/test/*.sh "$H/test/"
cp "$R"/lib/*.sh "$H/lib/"
BASE="$(cd "$SANDBOX/base" && pwd -P)"
SYS_MKTEMP=/usr/bin/mktemp
[ -x "$SYS_MKTEMP" ] || SYS_MKTEMP=/bin/mktemp
ln -s "$SYS_MKTEMP" "$REAL/mktemp"

arms="${*:-count leaks kept off side blind}"
for a in $arms; do
  case "$a" in count | leaks | kept | off | side | blind) ;; *) fail "S1109 — unknown arm $a" ;; esac
done
want() {
  case " $arms " in *" $1 "*) return 0 ;; esac
  return 1
}

# planted <name>: a case of the copied harness, with its body from stdin. note <path> records what the case made.
planted() {
  {
    printf '#!/usr/bin/env bash\n'
    printf 'REC=%q\nOUT=%q\nSYS_MKTEMP=%q\nID=%q\n' "$REC" "$OUT" "$SYS_MKTEMP" "${1%%_*}"
    cat <<'HEAD'
note() { printf '%s\n' "$1" >> "$REC/$ID.path"; }
HEAD
    cat
  } > "$H/test/cases/$1.sh"
}

# nested <label> <filter> [VAR=value...]: the copied runner, one worker, TMPDIR the base, the real mktemp first on PATH
# and none of the outer run's switches. Output in <label>.out and <label>.err, status in <label>.rc.
nested() {
  local label="$1" filter="$2"
  shift 2
  env -u TEST_KEEP_SANDBOX -u MRR_KEEP -u TEST_SHARD -u TEST_LEAK_REPORT -u TEST_TIMINGS_OUT -u BASH_ENV \
    PATH="$REAL:$PATH" TMPDIR="$BASE" TEST_JOBS=1 "$@" /bin/bash "$H/test/run.sh" "$filter" \
    > "$SANDBOX/$label.out" 2> "$SANDBOX/$label.err"
  echo "$?" > "$SANDBOX/$label.rc"
}
is_ok() { grep -qxF "  ok    $2" "$SANDBOX/$1.out"; }
is_red() { grep -qxF "  FAIL  $2" "$SANDBOX/$1.out"; }
leftover_lines() { grep -cF "FAIL: $2 left in its TMPDIR:" "$SANDBOX/$1.out"; }
exit_code_is() { grep -qE "^  $2 wall_s=[^ ]+ cpu_s=[^ ]+ exit_code=$3\$" "$SANDBOX/$1.out"; }
log_of() {
  awk -v head="  $2" '$0 == head { on = 1; next } on && ($0 == "" || $0 ~ /^  [A-Za-z0-9._-]+$/) { exit } on' \
    "$SANDBOX/$1.out" | tail -n 6 | tr '\n' ' '
}
says_not_judging() { grep -qi 'not judg' "$SANDBOX/$1.err"; }

planted s1150_leak_bare_mktemp_d <<'SH'
printf '%s\n' "${TEST_LEAK_REPORT-<unset>}" >> "$REC/switch-seen"
d="$(mktemp -d)" || exit 9
note "$d"
SH

# --- the set stays: the scenarios of #1065 keep their case files, and the suite runs each once, under the report ----
if want count; then
  set_files=0
  for f in "$R"/test/cases/s110[0-8]_*.sh "$R"/test/cases/s111[0-4]_*.sh "$R"/test/cases/s113[0-5]_*.sh; do
    if [ -f "$f" ]; then set_files=$((set_files + 1)); fi
  done
  [ "$set_files" -ge 14 ] || fail "S1109 — only $set_files case files of #1065 were found (S1100-S1108, S1113, S1114, S1130, S1132 and S1134 expected: fourteen; S1110, S1111, S1112, S1131, S1133 and S1135 are retired)"
fi

# --- planted leaks and the clean cases, filtered as `test/run.sh s11` judges the set -------------------------------
# judged <case> <exit code> [needle]: the case is red with that exit code, its one leftover line names what it left (an
# entry of its TMPDIR by name, anything else by path), and what lies outside the run directory is still there.
judged() {
  local name="$1" code="$2" needle="${3:-}" path line n
  path="$(tail -n 1 "$REC/${name%%_*}.path" 2>/dev/null)"
  [ -n "$path" ] || { fail "S1109/$name — fixture: the planted case recorded no leak: $(log_of leaks "$name")"; return; }
  is_red leaks "$name" || { fail "S1109/$name — not red, though it left $path"; return; }
  n="$(leftover_lines leaks "$name")"
  [ "$n" = 1 ] || { fail "S1109/$name — expected one 'FAIL: $name left in its TMPDIR:' line, found $n"; return; }
  line="$(grep -F "FAIL: $name left in its TMPDIR:" "$SANDBOX/leaks.out")"
  if [ -z "$needle" ]; then
    case "$path" in "$BASE"/*) needle="${path##*/}" ;; *) needle="$path" ;; esac
  fi
  case "$line" in *"$needle"*) ;; *) fail "S1109/$name — the leftover line does not name $needle: $line" ;; esac
  exit_code_is leaks "$name" "$code" || fail "S1109/$name — the case's exit code is not $code: $(grep -F " $name wall_s=" "$SANDBOX/leaks.out")"
  case "$path" in
    "$BASE"/*) ;;
    *) [ -e "$path" ] || fail "S1109/$name — $path, outside the run directory, was removed; the runner only names it" ;;
  esac
}

if want leaks; then
  planted s1151_leak_bare_mktemp <<'SH'
f="$(mktemp)" || exit 9
note "$f"
SH
  planted s1152_leak_tempfile <<'SH'
d="$(python3 -I -c 'import tempfile; print(tempfile.mkdtemp(prefix="leak-"))')" || exit 9
note "$d"
SH
  # A planted case sources the copied lib.sh on an indented line: at column 0 it reads as a second source by this file
  # (S828.3).
  planted s1153_leak_sandbox <<'SH'
  . "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
note "$SANDBOX"
trap - EXIT
SH
  planted s1154_leak_then_fail <<'SH'
d="$(mktemp -d)" || exit 9
note "$d"
exit 3
SH
  planted s1155_leak_template_outside <<'SH'
d="$(mktemp -d "$OUT/t1109.XXXXXX")" || exit 9
note "$d"
SH
  planted s1156_leak_relative_path <<'SH'
cd "$OUT" || exit 9
d="$(mktemp -d t1109rel.XXXXXX)" || exit 9
note "$OUT/$d"
SH
  # Cases link tools into directories of their own, restrict PATH and clear their environment.
  planted s1157_leak_linked_cleared_env <<'SH'
mkdir -p "$OUT/link" || exit 9
ln -sf "$(command -v mktemp)" "$OUT/link/mktemp" || exit 9
d="$(env -i PATH="$OUT/link" "$OUT/link/mktemp" -d "$OUT/t1109link.XXXXXX")" \
  || { echo "mktemp failed through a link, with a cleared environment"; exit 9; }
note "$d"
SH
  planted s1158_clean <<'SH'
a="$(mktemp -d)" || exit 9
f="$(mktemp)" || exit 9
b="$(mktemp -d "$OUT/t1109clean.XXXXXX")" || exit 9
rm -rf "$a" "$f" "$b"
python3 -I -c 'import tempfile; d = tempfile.TemporaryDirectory(); d.cleanup()' || exit 9
command -v mktemp > "$REC/which-clean"
  . "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
SH
  planted s1159_answers_as_real <<'SH'
command -v mktemp > "$REC/which"
printf '%s\n%s\n' "$TMPDIR" "$HOME" > "$REC/case-dirs"
a="$(mktemp -d)" || exit 9
b="$("$SYS_MKTEMP" -d)" || exit 9
printf '%s\n%s\n' "${a%/*}" "${b%/*}" > "$REC/parents"
rmdir "$a" "$b"
# A call that fails: the same status and the same message, from "mktemp: " on.
e="$(mktemp -Z 2>&1 >/dev/null)"; rc=$?
e="${e%%$'\n'*}"
r="$("$SYS_MKTEMP" -Z 2>&1 >/dev/null)"; real_rc=$?
r="${r%%$'\n'*}"
printf '%s|%s\n%s|%s\n' "$rc" "${e##*mktemp: }" "$real_rc" "${r##*mktemp: }" > "$REC/failing-call"
SH
  # A file beside a recorded path, under a name that begins with it, after the recorded path itself is gone. On macOS a
  # bare mktemp lies outside TMPDIR, so only the record leads to it (#1225 AC5, AC6; A185 D6).
  planted s1160_leak_sibling <<'SH'
f="$(mktemp)" || exit 9
echo err > "$f.err" || exit 9
note "$f.err"
rm "$f" || exit 9
SH
  nested leaks s11
  [ "$(cat "$SANDBOX/leaks.rc")" != 0 ] || fail "S1109 — the run over planted leaks exited 0"
  grep -qxF "Cases run: 11" "$SANDBOX/leaks.out" || fail "S1109 — the run filtered s11 did not run the eleven planted cases: $(grep -F 'Cases run' "$SANDBOX/leaks.out")"
  judged s1150_leak_bare_mktemp_d 1
  judged s1151_leak_bare_mktemp 1
  judged s1152_leak_tempfile 1
  judged s1153_leak_sandbox 1
  judged s1154_leak_then_fail 3
  judged s1155_leak_template_outside 1
  judged s1156_leak_relative_path 1 "out/$(basename "$(tail -n 1 "$REC/s1156.path" 2>/dev/null)")"
  judged s1157_leak_linked_cleared_env 1
  # The plant: the file beside the recorded path is there, and that path itself is not. A file in the run directory went
  # with the run.
  sibling="$(tail -n 1 "$REC/s1160.path" 2>/dev/null)"
  case "$sibling" in
    "$BASE"/*) ;;
    *) [ -e "$sibling" ] && [ ! -e "${sibling%.err}" ] \
      || fail "S1109/s1160_leak_sibling — fixture: '$sibling' is not a file beside a removed path" ;;
  esac
  judged s1160_leak_sibling 1
  for d in "$BASE"/sdg-test.*; do
    [ ! -e "$d" ] || fail "S1109 — the run directory $d is still there after the run"
  done

  is_ok leaks s1158_clean && exit_code_is leaks s1158_clean 0 && [ "$(leftover_lines leaks s1158_clean)" = 0 ] \
    || fail "S1109 — the case that cleans up everything it made is not green without a leftover line: $(log_of leaks s1158_clean)"

  is_ok leaks s1159_answers_as_real || fail "S1109 — the comparing case is not green: $(log_of leaks s1159_answers_as_real)"
  which="$(cat "$REC/which" 2>/dev/null)"
  case_tmp="" case_home=""
  if [ -f "$REC/case-dirs" ]; then { IFS= read -r case_tmp; IFS= read -r case_home; } < "$REC/case-dirs"; fi
  case "$which" in
    "$case_tmp"/* | "$case_home"/*) fail "S1109 — the case's mktemp lies in its TMPDIR or HOME: $which" ;;
    "$BASE"/sdg-test.*)
      [ "$which" != "$(cat "$REC/which-clean" 2>/dev/null)" ] || fail "S1109 — two cases share one mktemp stand-in: $which"
      ;;
    *) fail "S1109 — under the runner, mktemp is not a stand-in of the case's own in the run directory: $which" ;;
  esac
  parent_case="" parent_real=""
  if [ -f "$REC/parents" ]; then { IFS= read -r parent_case; IFS= read -r parent_real; } < "$REC/parents"; fi
  [ -n "$parent_case" ] && [ "$parent_case" = "$parent_real" ] \
    || fail "S1109 — under the runner a bare mktemp -d answers in '$parent_case', the real mktemp in '$parent_real'"
  answer="" real_answer=""
  if [ -f "$REC/failing-call" ]; then { IFS= read -r answer; IFS= read -r real_answer; } < "$REC/failing-call"; fi
  [ -n "$answer" ] && [ "$answer" = "$real_answer" ] \
    || fail "S1109 — a failing call answers '$answer' under the runner, '$real_answer' from the real mktemp"
fi

# --- kept runs and the switch: the report is not judging, and the runner says so -----------------------------------
if want kept; then
  for keep in TEST_KEEP_SANDBOX MRR_KEEP; do
    nested "kept-$keep" s1150 TMPDIR="$SANDBOX/base-kept" "$keep=1"
    [ "$(cat "$SANDBOX/kept-$keep.rc")" = 0 ] && is_ok "kept-$keep" s1150_leak_bare_mktemp_d \
      && [ "$(leftover_lines "kept-$keep" s1150_leak_bare_mktemp_d)" = 0 ] \
      || fail "S1109 — a run with $keep=1 judged a leaking case: $(log_of "kept-$keep" s1150_leak_bare_mktemp_d)"
    says_not_judging "kept-$keep" \
      || fail "S1109 — a run with $keep=1 does not say on stderr that the leak report is not judging: $(tr '\n' ' ' < "$SANDBOX/kept-$keep.err")"
  done
fi

if want off; then
  : > "$REC/switch-seen"
  nested off s1150 TEST_LEAK_REPORT=off
  [ "$(cat "$SANDBOX/off.rc")" = 0 ] && is_ok off s1150_leak_bare_mktemp_d \
    && [ "$(leftover_lines off s1150_leak_bare_mktemp_d)" = 0 ] \
    || fail "S1109 — a run with TEST_LEAK_REPORT=off judged a leaking case: $(log_of off s1150_leak_bare_mktemp_d)"
  says_not_judging off \
    || fail "S1109 — a run with TEST_LEAK_REPORT=off does not say on stderr that the leak report is not judging: $(tr '\n' ' ' < "$SANDBOX/off.err")"
  [ "$(cat "$REC/switch-seen")" = "<unset>" ] \
    || fail "S1109 — a case of a run with TEST_LEAK_REPORT=off still sees the switch: '$(cat "$REC/switch-seen")'"
fi

# --- side by side, at the runner's default worker count: each case is judged on its own -----------------------------
if want side; then
  cores="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"
  case "$cores" in '' | *[!0-9]*) cores=4 ;; esac
  if [ "$cores" -lt 2 ]; then
    echo "    S1109 — side arm not run: the runner's default is one worker on this machine"
  else
    # Each waits, at most a minute, for the other to have made its path.
    # The leak lies outside the run directory, so it outlives its case whichever of the two ends first.
    planted side_leaks <<'SH'
d="$(mktemp -d "$OUT/t1109side.XXXXXX")" || exit 9
note "$d"
: > "$OUT/leaks.here"
i=0
until [ -e "$OUT/clean.here" ]; do i=$((i + 1)); [ "$i" -le 600 ] || exit 7; sleep 0.1; done
SH
    planted side_clean <<'SH'
d="$(mktemp -d)" || exit 9
: > "$OUT/clean.here"
i=0
until [ -e "$OUT/leaks.here" ]; do i=$((i + 1)); [ "$i" -le 600 ] || exit 7; sleep 0.1; done
rmdir "$d"
SH
    nested side side_ TEST_JOBS=
    is_ok side side_clean && [ "$(leftover_lines side side_clean)" = 0 ] \
      || fail "S1109 — side by side: the case that cleans up is not green (exit code 7: it did not run beside the other): $(grep -F ' side_clean wall_s=' "$SANDBOX/side.out") $(log_of side side_clean)"
    is_red side side_leaks && exit_code_is side side_leaks 1 && [ "$(leftover_lines side side_leaks)" = 1 ] \
      || fail "S1109 — side by side: the leaking case is not red with its own leftover line: $(grep -F ' side_leaks wall_s=' "$SANDBOX/side.out") $(log_of side side_leaks)"
  fi
fi

# --- a run whose cases would not reach the stand-in starts no case ---------------------------------------------------
# BASH_ENV defines a shell function mktemp in every bash of the run. Bash finds a function before anything on PATH, so
# the runner can still make its files, but no case can reach a stand-in.
run_dirs_left() {
  local d
  for d in "$SANDBOX"/base-blind/sdg-test.*; do
    [ ! -e "$d" ] || return 0
  done
  return 1
}
if want blind; then
  printf 'mktemp() { %q "$@"; }\n' "$SYS_MKTEMP" > "$SANDBOX/blind-env"
  [ "$(BASH_ENV="$SANDBOX/blind-env" PATH="$REAL:$PATH" /bin/bash -c 'type -t mktemp')" = function ] \
    || fail "S1109 — fixture: BASH_ENV does not put a function mktemp in front of PATH"
  mkdir "$SANDBOX/base-blind"
  : > "$REC/switch-seen"
  nested blind s1150 TMPDIR="$SANDBOX/base-blind" BASH_ENV="$SANDBOX/blind-env"
  [ "$(cat "$SANDBOX/blind.rc")" != 0 ] \
    || fail "S1109 — a run whose cases cannot reach the stand-in exited 0: $(grep -F 'Cases run' "$SANDBOX/blind.out")"
  [ ! -s "$REC/switch-seen" ] || fail "S1109 — a run whose cases cannot reach the stand-in started a case"
  grep -qF mktemp "$SANDBOX/blind.err" \
    || fail "S1109 — a run whose cases cannot reach the stand-in does not name mktemp on stderr: '$(tr '\n' ' ' < "$SANDBOX/blind.err")'"
  # This arm does not assert when a refused run's directory goes (S1441 does), so wait here, at most 30 seconds, until
  # it is gone.
  i=0
  while run_dirs_left && [ "$i" -lt 300 ]; do
    i=$((i + 1))
    sleep 0.1
  done
  ! run_dirs_left || fail "S1109 — the run directory of the refused run is still there after 30 seconds"
fi

test_done

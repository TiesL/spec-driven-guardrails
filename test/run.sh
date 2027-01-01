#!/usr/bin/env bash
# test/run.sh — Runs all test cases in test/cases/, in parallel.
#
# Each test case is a standalone script that sources test/lib.sh and exits
# with status 0 on success. They each run in their own process, with their
# own sandbox (test/lib.sh's sandbox_create — a fresh mktemp -d, its own
# HOME/SPEC_DRIVEN_GUARDRAILS_DIR/git identity), so nothing about a test
# itself depends on running alone. The only thing that used to force serial
# execution was this script's own bookkeeping: a single, reused HOME-leak
# sentinel directory. That's now one sentinel per test (AC2, issue #216).
#
# Usage: ./test/run.sh [name fragment]
# Every file a run makes lies in one directory, sdg-test.*, below TMPDIR, except the timing file that
# TEST_TIMINGS_OUT names (below). A case's part of it goes when the case ends,
# and a watcher removes the rest when the run ends, however it ends (#1160, A143). TEST_KEEP_SANDBOX=1 or MRR_KEEP
# keeps everything, and the run names the directory. When TMPDIR lies in a git repository, the run works below the
# user's temporary directory or /tmp instead, and names it.
# A case that leaves something in its TMPDIR, or a path it made through mktemp that still exists when it ends, or a file
# beside such a path whose name begins with that path's name, turns red, and so does the run (#1165, A143 amendment 8;
# A185). Each case finds a mktemp of its own first on PATH, which runs the real one unchanged and records what it made.
# Not seen: /usr/bin/mktemp by path, a case that resets PATH, a record that cannot be written, other tools that write
# outside TMPDIR, a late write (what a process that a case leaves running writes, or makes through mktemp, after the
# report's one look) and a file beside a recorded path under a name that does not begin with that path's name. A kept
# run is not judged, nor is one with TEST_LEAK_REPORT=off (for probe cases that leave files on purpose), and the run
# says so.
# TEST_JOBS overrides the worker count (default: min(cores, 4), see below).
# Set TEST_JOBS=1 to force serial execution, e.g. while chasing a flaky test.
# TEST_SHARD=0, 1 or 2 selects one of three cost-balanced parts of the complete
# case list. Measured cases (test/macos-case-times.tsv, CPU ms) are assigned heaviest
# first to the least-loaded shard; all other cases are dealt out round robin.
# The weights file is only a cost hint: a case without a row still runs.
# TEST_TIMINGS_OUT names a file that receives each case's shard, wall time, CPU time and exit code (A150;
# test/shard-report.sh reads it). It holds a header alone while the cases run and ends in complete=yes or no after
# them. It is the caller's file: the run never removes it, and a write that fails is reported and changes nothing else.
# If the worker pipeline (xargs) ends before every selected case ran, for
# example because another process signalled it, the run waits for every worker
# it forked (it looks up no process by name or pid and signals none), prints one
# message naming the pipeline, its signal or status and how many cases never
# started, and exits non-zero (#983, #985; A100).

set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# remove_tree and tmp_outside_repos, the rules for temporary files (#1160, A143): sourced before the runner makes any
# file.
if [ ! -r "$here/remove-tree.sh" ]; then
  echo "test/run.sh: $here/remove-tree.sh is missing, so the run's files could not be removed safely" >&2
  exit 1
fi
# shellcheck source=test/remove-tree.sh
. "$here/remove-tree.sh"
filter="${1:-}"
suite_start="$(date +%s 2>/dev/null || echo absent)"
shard="${TEST_SHARD:-}"
# Taken and unset before anything starts, and never exported, so no case and no suite inside a case sees it (A150).
timings_out="${TEST_TIMINGS_OUT:-}"
unset TEST_TIMINGS_OUT
# The same for the leak report's switch (A143 amendment 8): a nested run judges its own cases.
leak_report="${TEST_LEAK_REPORT:-}"
unset TEST_LEAK_REPORT
if [ "${TEST_SHARD+x}" ]; then
  case "$shard" in
    0|1|2) ;;
    *) echo "Invalid TEST_SHARD: expected 0, 1 or 2" >&2; exit 1 ;;
  esac
fi

# nproc (GNU coreutils, present on GitHub's ubuntu-latest) or sysctl (macOS)
# — whichever this machine has, capped at 4. Not "one worker per core": the
# cap is a conservative local default. Earlier, higher parallelism turned a
# latent `printf ... | grep -q` SIGPIPE/pipefail pattern into intermittent
# flakes; that cleanup (#218) is closed, and #226 verified TEST_JOBS=8. The cap
# is assumed not to bind on CI: assumed 4 vCPU (Linux) and 3 (macOS). Set
# TEST_JOBS to override it.
cores="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"
# A non-numeric result (an unexpected nproc/sysctl output shape, not just
# "neither is installed" — that case is already the `|| echo 4` above) falls
# back to 4 here too, not just for TEST_JOBS below: otherwise `[ "$cores"
# -gt 4 ]` silently no-ops on bad input (stderr suppressed) and the garbage
# value flows through unchanged.
case "$cores" in
  ''|*[!0-9]*) cores=4 ;;
esac
if [ "$cores" -gt 4 ]; then
  cores=4
fi
jobs="${TEST_JOBS:-$cores}"

# xargs -P treats 0 as *unlimited* concurrency (both GNU and BSD xargs), not
# "serial" — a bare TEST_JOBS=0 would bypass the cap above entirely. A
# non-numeric or non-positive TEST_JOBS falls back to the computed default
# rather than being handed to xargs unchecked.
case "$jobs" in
  ''|*[!0-9]*|0) jobs="$cores" ;;
esac

real_home="$HOME"

# Every file this run makes lies in one directory (#1160, A143 E1): the results, and one directory per case for its
# HOME sentinel and its TMPDIR. Keep removes nothing (E7).
run_keep=""
if [ "${TEST_KEEP_SANDBOX:-}" = 1 ] || [ -n "${MRR_KEEP:-}" ]; then run_keep=1; fi
# Never inside a git repository (A143 amendment 5): TMPDIR moves out of one before the runner makes anything.
given_tmp="${TMPDIR:-}"
tmp_outside_repos || exit 1
base="${TMPDIR%/}"
if [ -n "$given_tmp" ] && [ "$TMPDIR" != "$given_tmp" ]; then
  echo "test/run.sh: TMPDIR lies in a git repository, so this run works below $base" >&2
fi
# Another run's directory is named and never removed: a name proves nothing about whose files they are (E4).
for other in "$base"/sdg-test.*; do
  [ ! -d "$other" ] || echo "test/run.sh: $other: another run's directory, live or left by a reboot; not removed" >&2
done
run_root="$(mktemp -d "$base/sdg-test.XXXXXX")" \
  || { echo "test/run.sh: no run directory could be made in $base" >&2; exit 1; }
if [ -n "$run_keep" ]; then
  echo "test/run.sh: keep is set, so this run's files stay in $run_root and the leak report is not judging" >&2
else
  # The watcher removes the run directory when the run has ended, however it ended (E3). It has its own process group,
  # so a signal to the run's group does not reach it. Its `cat` ends when the last holder of descriptor 8 is gone: the
  # runner, xargs and the workers. Cases run with that descriptor closed.
  if ! mkfifo "$run_root/alive" || ! exec 8<>"$run_root/alive"; then
    remove_tree "$run_root"
    echo "test/run.sh: no watcher pipe could be made in $run_root" >&2
    exit 1
  fi
  set -m
  {
    trap '' INT TERM HUP
    cat
    remove_tree "$run_root"
    # A process that a case put in its own session may still write there: try again, three times at most.
    for _ in 1 2 3; do
      [ -e "$run_root" ] || break
      sleep 1
      # Looks rm up on PATH again: bash remembers where it found it, and that may be gone (#1231).
      hash -r
      remove_tree "$run_root"
    done
  } <"$run_root/alive" 8>&- >/dev/null 2>&1 &
  watcher=$!
  set +m
fi

# end_run <status>: how the runner ends by its own choice once the watcher has started, at a refusal as at the last line
# (A185 D3). Without keep it closes its descriptor and waits for the watcher (#1160, A143 E3), so the run directory is
# gone when the runner returns; one that stays is named, and the status is unchanged. Nothing is trapped: a signal to
# the runner alone still ends it at once, without waiting, also during this wait.
end_run() {
  if [ -z "$run_keep" ]; then
    exec 8>&-
    wait "$watcher"
    [ ! -e "$run_root" ] || echo "test/run.sh: $run_root could not be removed; remove it by hand" >&2
  fi
  exit "$1"
}

results_dir="$run_root/results"
mkdir "$results_dir"

# make_stand_in <directory>: the mktemp of one case, <directory>/shim/mktemp (A143 amendment 8). It runs the real one
# with the same arguments, passes on its output and status, and adds each path it printed to <directory>/made. It
# changes nothing a script can see, with one exception (#1225): in a removed working directory its interpreter adds the
# line "shell-init: error retrieving current directory: ..." on stderr as it starts, so a case that asserts on stderr
# can be red only under the runner. Both paths are written into it and beyond the real mktemp it uses shell builtins
# only, because cases link tools elsewhere, clear their environment and restrict PATH. -p keeps a case's BASH_ENV,
# exported functions and shell options out of it.
make_stand_in() {
  mkdir "$1/shim" &&
    { printf '#!/bin/bash -p\nreal=%q\nrecord=%q\n' "$real_mktemp" "$1/made" && cat "$run_root/stand-in"; } \
      > "$1/shim/mktemp" &&
    chmod +x "$1/shim/mktemp"
}

# Whether a case would reach the stand-in: one is made as for a case, and mktemp is looked up as a case finds it, by
# bash's own lookup, functions included, not by a search of PATH. A directory made through it must be recorded.
stand_in_reached() {
  local dir
  dir="$(cd "$run_root" && pwd -P)/check"
  mkdir "$dir" "$dir/home" "$dir/tmp" && make_stand_in "$dir" || return 1
  TEST_REAL_HOME="$real_home" HOME="$dir/home" TMPDIR="$dir/tmp" PATH="$dir/shim:$PATH" bash -c '
    [ "$(command -v mktemp)" = "$1" ] || exit 1
    made="$(mktemp -d "$TMPDIR/check.XXXXXX")" || exit 1
    while IFS= read -r line; do
      if [ "$line" = "$made" ]; then rmdir "$made"; exit; fi
    done < "$2"
    exit 1
  ' _ "$dir/shim/mktemp" "$dir/made" </dev/null >/dev/null 2>&1 8>&-
}

# The leak report judges every run but a kept one, which leaves every sandbox in place, and one with the switch off.
# A run whose cases would not reach the stand-in would be green without a witness, so it starts no case.
leak_judge="" real_mktemp=""
if [ -z "$run_keep" ] && [ "$leak_report" = off ]; then
  echo "test/run.sh: TEST_LEAK_REPORT=off, so the leak report is not judging" >&2
elif [ -z "$run_keep" ]; then
  leak_judge=1
  real_mktemp="$(type -P mktemp)"
  case "$real_mktemp" in ''|/*) ;; *) real_mktemp="$PWD/$real_mktemp" ;; esac
  # The stand-in below its two paths. The record is written first, so that a caller who stops reading hides nothing.
  cat > "$run_root/stand-in" <<'SH'
out="$(exec -a mktemp "$real" "$@")"
status=$?
if [ -n "$out" ]; then
  set -f
  IFS=$'\n'
  for line in $out; do
    case "$line" in /*) ;; *) line="$PWD/$line" ;; esac
    { printf '%s\n' "$line" >> "$record"; } 2>/dev/null
  done
  printf '%s\n' "$out"
fi
exit "$status"
SH
  if [ -z "$real_mktemp" ] || ! stand_in_reached; then
    echo "test/run.sh: a case would not reach the recording mktemp stand-in, so the leak report cannot judge; no case is started" >&2
    end_run 1
  fi
fi

# Collected up front, in the same glob order test/run.sh always used, so
# the final summary prints in a stable, predictable order regardless of
# which worker happens to finish first.
all_names=()
shard_0=()
shard_1=()
shard_2=()
for case_file in "$here"/cases/*.sh; do
  [ -e "$case_file" ] || continue
  name="$(basename "$case_file" .sh)"
  # xargs consumes one name per line and interprets whitespace; refuse names
  # that cannot safely cross that existing interface.
  case "$name" in
    *[!a-zA-Z0-9._-]*) echo "Unsafe test case name: $name" >&2; end_run 1 ;;
  esac
  all_names+=("$name")
done

# Shard assignment (A86). The weights file holds `case_name<TAB>cpu_ms` rows
# after '#' comment lines; a missing file means no case is measured. Malformed
# rows and duplicate names are refused before any case starts. Rows for cases
# that no longer exist are ignored.
times_file="$here/macos-case-times.tsv"
assignment="$results_dir/assignment.tsv"
full_list="$results_dir/full.order"
: > "$full_list"
if [ "${#all_names[@]}" -gt 0 ]; then printf '%s\n' "${all_names[@]}" > "$full_list"; fi
if [ -e "$times_file" ]; then
  if ! awk -F '\t' '
    /^#/ || NF == 0 { next }
    {
      if (NF != 2 || $1 !~ /^[a-zA-Z0-9._-]+$/ || $2 !~ /^[0-9]+$/) {
        printf "Malformed row %d in %s\n", NR, FILENAME > "/dev/stderr"; bad = 1; next
      }
      if ($1 in seen) {
        printf "Duplicate case %s in %s\n", $1, FILENAME > "/dev/stderr"; bad = 1
      }
      seen[$1] = 1
    }
    END { exit bad }
  ' "$times_file"; then
    end_run 1
  fi
  known="$results_dir/known.tsv"
  awk -F '\t' '
    FILENAME == ARGV[1] { present[$1] = 1; next }
    /^#/ { next }
    ($1 in present) { print $2 "\t" $1 }
  ' "$full_list" "$times_file" | LC_ALL=C sort -t "$(printf '\t')" -k1,1nr -k2,2 > "$known"
else
  known=/dev/null
fi
# Least-loaded known shard first (ties to the lowest index), then unknown cases
# cyclically in full-list order.
awk -F '\t' '
  BEGIN { load[0] = load[1] = load[2] = 0 }
  FILENAME == ARGV[1] {
    best = 0
    if (load[1] < load[best]) best = 1
    if (load[2] < load[best]) best = 2
    load[best] += $1; shard[$2] = best; next
  }
  {
    if ($1 in shard) print $1 "\t" shard[$1]
    else { print $1 "\t" (unknown % 3); unknown++ }
  }
' "$known" "$full_list" > "$assignment"
while IFS="$(printf '\t')" read -r name which; do
  case "$which" in
    0) shard_0+=("$name") ;;
    1) shard_1+=("$name") ;;
    2) shard_2+=("$name") ;;
  esac
done < "$assignment"

# Compare multisets, not unique names: sorting preserves a duplicate and
# catches both a dropped case and a case dispatched by two shards.
verify_shard_union() {
  local full="$results_dir/full.list" union="$results_dir/union.list"
  : > "$full"
  : > "$union"
  if [ "${#all_names[@]}" -gt 0 ]; then printf '%s\n' "${all_names[@]}" > "$full"; fi
  if [ "${#shard_0[@]}" -gt 0 ]; then printf '%s\n' "${shard_0[@]}" >> "$union"; fi
  if [ "${#shard_1[@]}" -gt 0 ]; then printf '%s\n' "${shard_1[@]}" >> "$union"; fi
  if [ "${#shard_2[@]}" -gt 0 ]; then printf '%s\n' "${shard_2[@]}" >> "$union"; fi
  LC_ALL=C sort "$full" -o "$full"
  LC_ALL=C sort "$union" -o "$union"
  if ! cmp -s "$full" "$union"; then
    echo "TEST_SHARD partition omits or duplicates a test case" >&2
    return 1
  fi
}
verify_shard_union || end_run 1

selected=()
case "$shard" in
  0) selected=("${shard_0[@]+"${shard_0[@]}"}") ;;
  1) selected=("${shard_1[@]+"${shard_1[@]}"}") ;;
  2) selected=("${shard_2[@]+"${shard_2[@]}"}") ;;
  *) selected=("${all_names[@]+"${all_names[@]}"}") ;;
esac
if [ -n "$shard" ] && [ -z "$filter" ] && [ "${#selected[@]}" -eq 0 ]; then
  echo "TEST_SHARD $shard selects no cases" >&2
  end_run 1
fi
names=()
for name in "${selected[@]+"${selected[@]}"}"; do
  if [ -n "$filter" ]; then
    case "$name" in
      *"$filter"*) ;;
      *) continue ;;
    esac
  fi
  names+=("$name")
done
unset TEST_SHARD
# A case that runs `check` on a copy of the tree needs no shellcheck: the step
# only warns. Set here, unconditionally, so every caller of the suite gets it
# (#1130, A123).
export CHECK_SKIP_SHELLCHECK=1

# write_timings <header|final>: the timing file (A150 decision 2). Each write is staged in the run directory and
# moved onto the target, so a kill in between leaves nothing beside the target. The runner sets no trap for it: a
# run that is stopped leaves the header alone, which reads as incomplete.
write_timings() {
  local staged="$results_dir/timings.staged" rows="$results_dir/timings.rows"
  local name line wall cpu code complete=no count=0
  : > "$rows"
  if [ "$1" = final ]; then
    for name in "${names[@]+"${names[@]}"}"; do
      if [ ! -e "$results_dir/$name.timing" ] || [ ! -e "$results_dir/$name.status" ]; then continue; fi
      wall=absent cpu=absent code=""
      while IFS= read -r line; do
        case "$line" in
          wall_s=*) wall="${line#wall_s=}" ;;
          cpu_s=*) cpu="${line#cpu_s=}" ;;
        esac
      done < "$results_dir/$name.timing"
      IFS= read -r code < "$results_dir/$name.status" || :
      [ -n "$code" ] || continue
      printf '%s\t%s\t%s\t%s\n' "$name" "${wall:-absent}" "${cpu:-absent}" "$code" >> "$rows"
      count=$((count + 1))
    done
    if [ "$count" -eq "${#names[@]}" ]; then complete=yes; fi
  fi
  # A directory as the target is a failure: mv would put the file inside it.
  if ! {
    {
      printf 'sdg.test-timings/1\nshard=%s\nfilter=%s\nselected=%s\n' \
        "${shard:-all}" "$(printf '%s' "$filter" | LC_ALL=C tr -c 'a-zA-Z0-9._-' '?')" "${#names[@]}" &&
      printf 'run=%s\nattempt=%s\ncommit=%s\nstarted_utc=%s\n' \
        "$timings_run" "$timings_attempt" "$timings_commit" "$timings_started" &&
      if [ "$1" = final ]; then
        awk -F '\t' -v OFS='\t' '
          FILENAME == ARGV[1] { assigned[$1] = $2; next }
          FILENAME == ARGV[2] { weighted[$2] = 1; next }
          { print "case", $1, assigned[$1], $2, $3, $4, (($1 in weighted) ? "yes" : "no") }
        ' "$assignment" "$known" "$rows" &&
        printf 'complete=%s\n' "$complete"
      fi
    } > "$staged" && [ ! -d "$timings_out" ] && mv -f -- "$staged" "$timings_out" 2>/dev/null
  }; then
    echo "test/run.sh: the timing file $timings_out could not be written" >&2
  fi
}

# The header is written once the selection is known, before any case starts, so an older complete file at that path
# cannot pass for this run. The run's identity comes from the environment, in its expected form only.
if [ -n "$timings_out" ]; then
  timings_run="${GITHUB_RUN_ID:-}"
  timings_attempt="${GITHUB_RUN_ATTEMPT:-}"
  timings_commit="${GITHUB_SHA:-}"
  case "$timings_run" in ''|*[!0123456789]*) timings_run=absent ;; esac
  case "$timings_attempt" in ''|*[!0123456789]*) timings_attempt=absent ;; esac
  case "$timings_commit" in *[!0123456789abcdef]*) timings_commit=absent ;; esac
  [ "${#timings_commit}" -eq 40 ] || timings_commit=absent
  timings_started="$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null)"
  case "$timings_started" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9]Z) ;;
    *) timings_started=absent ;;
  esac
  write_timings header
fi

# judge_leftovers <name> <case directory> <its TMPDIR, resolved>: what the case left behind (A143 amendment 8): every
# entry of its TMPDIR, and, for a path it made through mktemp elsewhere, every entry beside that path whose name begins
# with its name, the path itself included (A185 D6). One look, before anything is removed; nothing outside the run
# directory is removed at all. Returns 1, with one FAIL line in the case's log, when something is left.
judge_leftovers() {
  local name="$1" tmp="$2/tmp" made="$2/made" tmp_real="$3" log="$results_dir/$1.log"
  local listing entry path dir last=$'\n' parent="" base shown="" i IFS=$'\n'
  # For the i-th parent: its resolved path, its spelling in the record, the recorded names in it, each with a newline,
  # and those of them that exist.
  local left=() parents=() spellings=() names=() there=()
  # A TMPDIR that the case removed is clean; one that cannot be listed is not.
  if [ -e "$tmp" ] || [ -L "$tmp" ]; then
    listing="$(ls -A "$tmp" 2>/dev/null)" || left+=("(it could not be listed)")
    set -f
    for entry in $listing; do left+=("$entry"); done
    set +f
  fi
  if [ -e "$made" ]; then
    # A recorded path need not exist any more: a file beside it may (#1225).
    while IFS= read -r path; do
      dir="${path%/*}"
      if [ "$dir" != "$last" ]; then
        last="$dir"
        parent="$(cd -P -- "$dir/" 2>/dev/null && pwd -P)"
      fi
      # What lies in the TMPDIR is in the listing above.
      case "$parent/" in "$tmp_real"/*) continue ;; esac
      base="${path##*/}"
      # Without a parent or a name there is nothing to look beside; the path itself still counts.
      if [ -z "$parent" ] || [ -z "$base" ]; then
        [ ! -e "$path" ] && [ ! -L "$path" ] || left+=("$path")
        continue
      fi
      for ((i = 0; i < ${#parents[@]}; i++)); do
        [ "${parents[i]}" != "$parent" ] || break
      done
      parents[i]="$parent"
      spellings[i]="${spellings[i]-$dir}"
      names[i]="${names[i]-}$base"$'\n'
      # Noted on its own, so that it counts also when its parent cannot be listed.
      if [ -e "$path" ] || [ -L "$path" ]; then there[i]="${there[i]-}$base"$'\n'; fi
    done < "$made"
    # Each parent is listed once. The names come first, up to the line "/", which no entry can be; then each entry that
    # begins with one of them is printed, once.
    set -f
    for ((i = 0; i < ${#parents[@]}; i++)); do
      for entry in $({ printf '%s/\n' "${names[i]}"; ls -A "${parents[i]}" 2>/dev/null; printf '%s' "${there[i]-}"; } |
        LC_ALL=C awk '
          $0 == "/" { listed = 1; next }
          !listed { recorded[$0] = 1; next }
          !seen[$0]++ { for (n = length($0); n > 0; n--) if (substr($0, 1, n) in recorded) { print; next } }
        '); do
        left+=("${spellings[i]}/$entry")
      done
    done
    set +f
  fi
  [ "${#left[@]}" -gt 0 ] || return 0
  for ((i = 0; i < ${#left[@]} && i < 5; i++)); do
    shown="$shown${shown:+, }${left[i]//[[:cntrl:]]/?}"
  done
  [ "${#left[@]}" -le 5 ] || shown="$shown and $((${#left[@]} - 5)) others"
  # On a line of its own, also when the case's output did not end in a newline.
  [ -z "$(tail -c 1 "$log" 2>/dev/null)" ] || echo >> "$log"
  echo "    FAIL: $name left in its TMPDIR: $shown" >> "$log"
  return 1
}

# Runs one test case into $results_dir/<name>.log (its full stdout/stderr,
# AC3) and $results_dir/<name>.status (its exit code). Each case gets its own
# part of the run directory, with its HOME-leak sentinel (AC2) and its TMPDIR
# (#1160, A143 E2) — safe to run many of these at once. That part is removed
# when the case ends, before this worker's process ends and xargs starts the
# next case, and by the EXIT trap on any other end of the worker.
run_one() {
  local name="$1" case_file="$here/cases/$1.sh" status start end wall user system cpu tmp_real case_path
  # Start marker. The runner reads it after the pipeline to tell a never-started
  # case from a started one. It does not wait on it: the pipeline below returns
  # only after every forked worker has exited, so a missing marker there means
  # that no worker ran this case.
  : > "$results_dir/$name.started"
  # Not local, so that the trap still sees it.
  case_dir="$(mktemp -d "$run_root/c.XXXXXX")" || return 1
  trap '[ -n "$run_keep" ] || remove_tree "$case_dir"' EXIT
  mkdir "$case_dir/home" "$case_dir/tmp" || return 1
  # The stand-in goes first on the case's PATH alone, not on the runner's, xargs's or the watcher's.
  case_path="$PATH"
  if [ -n "$leak_judge" ]; then
    tmp_real="$(cd "$case_dir/tmp" && pwd -P)" || return 1
    make_stand_in "${tmp_real%/tmp}" || return 1
    case_path="${tmp_real%/tmp}/shim:$PATH"
  fi
  start="$(date +%s 2>/dev/null || echo absent)"
  # The keyword's stderr goes to a private file; the case's streams retain
  # their old log destination. Bash 3.2 supplies fractional R/U/S values. The
  # case runs with fd 9 (see the pipeline below) and fd 8 (the watcher) closed,
  # so a process it leaves running is not waited for.
  if { TIMEFORMAT=$'%3R\n%3U\n%3S'; time TEST_REAL_HOME="$real_home" HOME="$case_dir/home" TMPDIR="$case_dir/tmp" PATH="$case_path" bash "$case_file" >"$results_dir/$name.log" 2>&1 8>&- 9>&-; } 2>"$results_dir/$name.time-raw"; then
    status=0
  else
    status=$?
  fi
  end="$(date +%s 2>/dev/null || echo absent)"
  wall=absent cpu=absent
  { IFS= read -r wall || :; IFS= read -r user || :; IFS= read -r system || :; } < "$results_dir/$name.time-raw"
  case "$wall" in ''|*[!0-9.]*) wall=absent ;; esac
  if [[ "$wall" != absent && ! "$wall" =~ ^[0-9]+\.[0-9]+$ ]]; then wall=absent; fi
  if [[ "$user" =~ ^[0-9]+\.[0-9]+$ && "$system" =~ ^[0-9]+\.[0-9]+$ ]]; then
    cpu="$(awk -v u="$user" -v s="$system" 'BEGIN { printf "%.3f", u+s }')"
  fi
  # The verdict on what the case left, before timing and status are written. A failing status stays as it is.
  if [ -n "$leak_judge" ] && ! judge_leftovers "$name" "$case_dir" "$tmp_real"; then
    [ "$status" != 0 ] || status=1
  fi
  printf 'start_s=%s\nend_s=%s\nexit_code=%s\nwall_s=%s\ncpu_s=%s\n' \
    "$start" "$end" "$status" "$wall" "$cpu" > "$results_dir/$name.timing"
  if [ -n "$(ls -A "$case_dir/home" 2>/dev/null)" ]; then
    echo "    warning: $name wrote into HOME without sandbox_create" >>"$results_dir/$name.log"
  fi
  echo "$status" >"$results_dir/$name.status"
  # Live progress, printed to this process's own inherited stdout (not the
  # redirected log above) as each test finishes — so a hang shows up as
  # "nothing new for a while" instead of dead silence until the whole batch
  # completes. The ordered, full-output summary below still runs afterward;
  # this line is only the early signal.
  if [ "$status" = 0 ]; then
    echo "  ok    $name"
  else
    echo "  FAIL  $name"
  fi
  # A removal that fails leaves the worker's status as it was; the runner names what is left at its end.
  [ -n "$run_keep" ] || remove_tree "$case_dir" || :
}
export -f run_one remove_tree make_stand_in judge_leftovers
export here results_dir real_home run_root run_keep leak_judge real_mktemp

# The runner knows its workers by a descriptor they inherit, not by a marker or
# a name (A100). xargs gets the write end of the pipe to the last stage as fd 9;
# the kernel copies it into every worker at the fork, so there is no instant at
# which a worker exists without it. The last stage reads to end of file, which
# comes only after xargs and every worker have exited, even when a signal ended
# xargs first. Nothing writes to the pipe, so nothing can block on it. Progress
# lines keep the runner's own stdout (fd 3); fd 3 is closed again for xargs.
# A hung case is bounded by the caller.
xargs_status=0
if [ "${#names[@]}" -gt 0 ]; then
  {
    printf '%s\n' "${names[@]}" |
      xargs -P "$jobs" -I{} bash -c 'run_one "$@"' _ {} 9>&1 1>&3 3>&- |
      cat >/dev/null
    xargs_status="${PIPESTATUS[1]}"
  } 3>&1
fi

# Every worker that was forked has exited by now. A case without a marker was
# never given to a worker; a case with a marker and no status was started and
# ended without one (its worker was killed).
never_started=0
unfinished=0
unfinished_names=""
if [ "${#names[@]}" -gt 0 ]; then
  for name in "${names[@]}"; do
    if [ ! -e "$results_dir/$name.started" ]; then
      never_started=$((never_started + 1))
      continue
    fi
    if [ ! -e "$results_dir/$name.status" ]; then
      unfinished=$((unfinished + 1))
      unfinished_names="$unfinished_names $name"
    fi
  done
fi
ended_message=""
if [ "$never_started" -gt 0 ] || [ "$unfinished" -gt 0 ]; then
  ended_how="ended with status $xargs_status"
  if [ "$xargs_status" -gt 128 ]; then
    ended_signal="$(kill -l "$((xargs_status - 128))" 2>/dev/null)" || ended_signal=""
    if [ -n "$ended_signal" ]; then ended_how="ended by signal $ended_signal (status $xargs_status)"; fi
  fi
  ended_message="test/run.sh: the worker pipeline (xargs) $ended_how before all selected cases ran: $never_started of ${#names[@]} selected cases never started"
  if [ "$unfinished" -gt 0 ]; then
    ended_message="$ended_message; started cases that ended without a status ($unfinished):$unfinished_names"
  fi
fi

passed=0
failed=0
failed_names=""

# "${names[@]}" on a zero-element array trips `set -u` on bash 3.2 (macOS's
# stock /bin/bash) — the "${#names[@]}" guard sidesteps that instead of
# relying on a newer bash's fixed behavior.
if [ "${#names[@]}" -gt 0 ]; then
  for name in "${names[@]}"; do
    # A case that never started has no files to read and is not counted.
    if [ ! -e "$results_dir/$name.started" ]; then continue; fi
    echo "  $name"
    if [ -e "$results_dir/$name.log" ]; then cat "$results_dir/$name.log"; fi
    if [ "$(cat "$results_dir/$name.status" 2>/dev/null)" = "0" ]; then
      passed=$((passed + 1))
    else
      failed=$((failed + 1))
      failed_names="$failed_names $name"
    fi
  done
fi

echo
if [ -n "$ended_message" ]; then echo "$ended_message." >&2; fi
if [ "$failed" -gt 0 ]; then
  echo "Tests: $passed passed, $failed failed —$failed_names" >&2
elif [ "$passed" -eq 0 ]; then
  echo "Tests: not a single test case ran — that's not green." >&2
elif [ "$never_started" -gt 0 ]; then
  echo "Tests: $passed passed, but the run is incomplete; see the message above." >&2
else
  echo "Tests: $passed passed."
fi

suite_end="$(date +%s 2>/dev/null || echo absent)"
timing_rows="$results_dir/timing-rows"
: > "$timing_rows"
if [ "${#names[@]}" -gt 0 ]; then
  for name in "${names[@]}"; do
    # Only a case that wrote its timing and status has a row.
    if [ ! -e "$results_dir/$name.timing" ] || [ ! -e "$results_dir/$name.status" ]; then continue; fi
    wall="$(sed -n 's/^wall_s=//p' "$results_dir/$name.timing")"
    cpu="$(sed -n 's/^cpu_s=//p' "$results_dir/$name.timing")"
    status="$(cat "$results_dir/$name.status")"
    if [ "$wall" != absent ]; then
      printf '%s\t%s\t%s\t%s\n' "$name" "$wall" "$status" "${cpu:-absent}" >> "$timing_rows"
    fi
  done
fi
echo "Slowest cases (up to 25):"
if [ -s "$timing_rows" ]; then
  LC_ALL=C sort -t "$(printf '\t')" -k2,2nr -k1,1 "$timing_rows" | head -25 | \
    awk -F '\t' '{ printf "  %s wall_s=%s cpu_s=%s exit_code=%s\n", $1, $2, $4, $3 }'
fi
case_wall_sum="$(awk -F '\t' '{ total += $2 } END { printf "%.3f", total }' "$timing_rows")"
suite_wall=absent
if [[ "$suite_start" =~ ^[0-9]+$ && "$suite_end" =~ ^[0-9]+$ ]]; then
  suite_wall="$((suite_end - suite_start))"
fi
echo "Cases run: $((passed + failed))"
echo "Sum of case wall time: ${case_wall_sum}s"
echo "Suite wall time: ${suite_wall}s"
# Before the watcher is released: the rows come from the run directory (A150 amendment 1).
if [ -n "$timings_out" ]; then write_timings final; fi
status=0
if [ "$failed" -gt 0 ] || [ "$passed" -eq 0 ] || [ "$never_started" -gt 0 ]; then status=1; fi
end_run "$status"

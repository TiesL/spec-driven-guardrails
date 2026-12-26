#!/usr/bin/env bash
# Small, disposable case-directory fixture for S838-S841 and S1052-S1055.
runner829_fixture() {
  RUNNER829_DIR="$SANDBOX/runner829"
  mkdir -p "$RUNNER829_DIR/test/cases" "$RUNNER829_DIR/lib" "$RUNNER829_DIR/bin" "$RUNNER829_DIR/captured"
  # Every shell file beside the runner, and the libraries, so a file the runner comes to source is there too
  # (#1160, A143 E5).
  cp "$TEST_REPO_ROOT"/test/*.sh "$RUNNER829_DIR/test/"
  cp "$TEST_REPO_ROOT"/lib/*.sh "$RUNNER829_DIR/lib/"
  cat > "$RUNNER829_DIR/bin/rm" <<'SH'
#!/usr/bin/env bash
# Preserve only timing artifacts just before the runner's cleanup trap.
for arg in "$@"; do
  if [ -d "$arg" ] && [ -n "${RUNNER829_CAPTURE:-}" ]; then
    find "$arg" -name '*.timing' -type f -exec cp {} "$RUNNER829_CAPTURE"/ \;
  fi
done
/bin/rm "$@"
SH
  chmod +x "$RUNNER829_DIR/bin/rm"
  runner829_pipeline_stub
}
# S1052-S1055: a stub case sources pipeline-stub.sh, so $PPID is its own
# run_one worker and the worker's parent is the copied runner's xargs. The
# stub refuses (exit 3) unless that parent is an xargs whose own parent runs
# this fixture's test/run.sh: under an outer ./test/run.sh another xargs sits
# one level higher, and it must never be signalled. It signals by pid only.
#   . pipeline-stub.sh term <label>  TERM the xargs, then watch <label>.out:
#       if the runner prints its summary while this case still runs, mark
#       stub.saw-summary and hold until the test creates stub.release.
#   . pipeline-stub.sh kill <label>  KILL its own worker, then exit 0.
#   . pipeline-stub.sh watch <label> (S1068, S1069; finding started-marker-fork-window)
#       leave a watcher and exit 0. The watcher TERMs the xargs by pid only while
#       the held `_ c03` worker is inside its hold (runner829_hold_env), so the
#       signal lands between that worker's fork and its start marker with no
#       timing luck. It records why it did not signal otherwise (stub.setup-failure).
runner829_pipeline_stub() {
  cat > "$RUNNER829_DIR/pipeline-stub.sh" <<SH
d='$RUNNER829_DIR'
SH
  cat >> "$RUNNER829_DIR/pipeline-stub.sh" <<'SH'
worker=$PPID
stage="$(ps -o ppid= -p "$worker" | tr -d ' ')"
runner="$(ps -o ppid= -p "$stage" | tr -d ' ')"
case "$(ps -o comm= -p "$stage")" in
  *xargs) ;;
  *) echo "refused: parent $stage of worker $worker is not xargs"; exit 3 ;;
esac
case "$(ps -o command= -p "$runner")" in
  *"$d/test/run.sh"*) ;;
  *) echo "refused: $runner does not run $d/test/run.sh"; exit 3 ;;
esac
echo "$worker" > "$d/stub.worker"
case "$1" in
  term)
    kill -TERM "$stage"
    : > "$d/stub.signalled"
    i=0
    while [ "$i" -lt 30 ]; do
      if grep -q '^Tests:' "$d/$2.out" 2>/dev/null; then
        : > "$d/stub.saw-summary"
        j=0
        while [ ! -e "$d/stub.release" ] && [ "$j" -lt 300 ]; do sleep 0.1; j=$((j + 1)); done
        break
      fi
      sleep 0.1
      i=$((i + 1))
    done
    : > "$d/stub.finished"
    exit 0 ;;
  kill)
    : > "$d/stub.signalled"
    kill -KILL "$worker"
    exit 0 ;;
  watch)
    (
      i=0
      while [ ! -e "$d/hold.begin" ] && [ "$i" -lt 400 ]; do sleep 0.05; i=$((i + 1)); done
      if [ ! -e "$d/hold.begin" ]; then echo "no held worker appeared" > "$d/stub.setup-failure"; exit 0; fi
      read -r held held_parent < "$d/hold.begin"
      echo "$held" > "$d/stub.held-worker"
      if [ -e "$d/hold.end" ]; then echo "the hold had ended before the signal" > "$d/stub.setup-failure"; exit 0; fi
      if [ "$held_parent" != "$stage" ]; then echo "the held worker's parent $held_parent is not the stage $stage" > "$d/stub.setup-failure"; exit 0; fi
      kill -TERM "$stage"
      : > "$d/stub.signalled"
    ) > "$d/watcher.log" 2>&1 &
    echo "$!" > "$d/stub.watcher"
    exit 0 ;;
esac
echo "pipeline-stub: unknown mode $1"
exit 3
SH
}
# True while pid is a live process (a zombie or a missing pid is not).
runner829_alive() {
  local stat
  stat="$(ps -o stat= -p "$1" 2>/dev/null | tr -d ' ')"
  case "$stat" in ''|Z*) return 1 ;; esac
}
runner829_case() {
  local name="$1" body="$2"
  printf '#!/usr/bin/env bash\n%s\n' "$body" > "$RUNNER829_DIR/test/cases/$name.sh"
}
runner829_run() {
  local label="$1" selector="$2" fragment="${3:-}" status
  if [ "$selector" = unset ]; then
    env -u TEST_SHARD PATH="$RUNNER829_DIR/bin:$PATH" RUNNER829_CAPTURE="$RUNNER829_DIR/captured" TEST_JOBS="${RUNNER829_JOBS:-2}" \
      /bin/bash "$RUNNER829_DIR/test/run.sh" "$fragment" > "$RUNNER829_DIR/$label.out" 2>&1
    status=$?
  else
    TEST_SHARD="$selector" PATH="$RUNNER829_DIR/bin:$PATH" RUNNER829_CAPTURE="$RUNNER829_DIR/captured" TEST_JOBS="${RUNNER829_JOBS:-2}" \
      /bin/bash "$RUNNER829_DIR/test/run.sh" "$fragment" > "$RUNNER829_DIR/$label.out" 2>&1
    status=$?
  fi
  echo "$status" > "$RUNNER829_DIR/$label.rc"
}

# --- S1068, S1069: the fork window of finding started-marker-fork-window (#985).
# runner829_hold_env <seconds>: writes hold.env, a BASH_ENV file that holds only
# the `bash -c run_one ... _ c03` worker. It finds that worker by its command
# line, which ends in ` _ c03` (a case process ends in its script path), and not
# by `$0` and `$1`: bash 3.2, the bash that the hosted macOS leg puts first on
# PATH (macos.yml, test/platform-identity.sh), reads BASH_ENV before it sets
# either, so there they are the shell's own name and empty (bash 5 has set them).
# The hold comes before run_one runs, so before that worker can write its start
# marker. hold.begin (pid, parent pid) is written atomically; hold.end follows
# the hold.
runner829_hold_env() {
  cat > "$RUNNER829_DIR/hold.env" <<SH
case "\$(ps -o command= -p "\$\$" 2>/dev/null)" in
  *' _ c03')
    printf '%s %s\n' "\$\$" "\$PPID" > '$RUNNER829_DIR/hold.begin.tmp'
    mv '$RUNNER829_DIR/hold.begin.tmp' '$RUNNER829_DIR/hold.begin'
    sleep $1
    : > '$RUNNER829_DIR/hold.end'
    ;;
esac
SH
}
# runner829_wait_gone <pid> <seconds> <command-line suffix>: waits (bounded) until
# the pid is not a live process; if it still is, ends that pid, and only if its
# command line still ends in the suffix. Never signals by name or pattern.
runner829_wait_gone() {
  local pid="$1" limit="$(($2 * 10))" suffix="$3" i=0
  [ -n "$pid" ] || return 0
  while runner829_alive "$pid" && [ "$i" -lt "$limit" ]; do sleep 0.1; i=$((i + 1)); done
  if runner829_alive "$pid"; then
    case "$(ps -o command= -p "$pid" 2>/dev/null)" in
      *"$suffix") kill -TERM "$pid" 2>/dev/null; sleep 0.3 ;;
    esac
  fi
}
# runner829_window_cases <label> <hold seconds>: S1068's setup. c01 passes; c02
# leaves the watcher; c03 passes and, while it runs, watches <label>.out for the
# runner's `Tests:` summary (marking stub.saw-summary if it appears); c04 passes.
runner829_window_cases() {
  local label="$1" d="$RUNNER829_DIR"
  /bin/rm -f "$d"/test/cases/*.sh "$d"/stub.* "$d"/hold.* "$d"/c03.* "$d"/watcher.log
  runner829_hold_env "$2"
  runner829_case c01 'exit 0'
  runner829_case c02 ". '$d/pipeline-stub.sh' watch $label"
  runner829_case c03 "echo 'c03-output-$label'
: > '$d/c03.ran'
i=0
while [ \"\$i\" -lt 20 ]; do
  if grep -q '^Tests:' '$d/$label.out' 2>/dev/null; then : > '$d/stub.saw-summary'; break; fi
  sleep 0.1
  i=\$((i + 1))
done
: > '$d/c03.done'
exit 0"
  runner829_case c04 'exit 0'
}
# runner829_window_run <label>: runs the window setup (TEST_JOBS=1, BASH_ENV=hold.env),
# then reads what was true at the runner's exit, before anything is waited for:
# WIN_ELAPSED (seconds), WIN_HELD (the held worker's pid), WIN_HELD_ALIVE and
# WIN_C03_DONE (yes|no). $label.snapshot is the output at that moment. It then waits
# (bounded) for the held worker and the watcher, so nothing outlives the case.
# shellcheck disable=SC2034  # the WIN_* variables are read by the cases that call this
runner829_window_run() {
  local label="$1" d="$RUNNER829_DIR" start="$SECONDS"
  ( export BASH_ENV="$d/hold.env"; RUNNER829_JOBS=1 runner829_run "$label" unset )
  WIN_ELAPSED=$((SECONDS - start))
  cp "$d/$label.out" "$d/$label.snapshot"
  WIN_HELD="$(cat "$d/stub.held-worker" 2>/dev/null)"
  WIN_HELD_ALIVE=no
  if [ -n "$WIN_HELD" ] && runner829_alive "$WIN_HELD"; then WIN_HELD_ALIVE=yes; fi
  WIN_C03_DONE=no
  [ -e "$d/c03.done" ] && WIN_C03_DONE=yes
  runner829_wait_gone "$WIN_HELD" 30 ' _ c03'
  runner829_wait_gone "$(cat "$d/stub.watcher" 2>/dev/null)" 20 "$d/test/cases/c02.sh"
}
# runner829_window_setup_ok <id> <label>: false (and a failure) when the watcher did not
# signal the xargs inside the hold; no assertion about the runner means anything then.
# A hold that never began is named first, whatever the watcher got to record: its own
# give-up note races with the wait in runner829_window_run.
runner829_window_setup_ok() {
  local id="$1" label="$2" d="$RUNNER829_DIR" note=""
  [ ! -e "$d/stub.setup-failure" ] || note="; the watcher recorded: $(cat "$d/stub.setup-failure")"
  if [ ! -e "$d/hold.begin" ]; then
    fail "$id — fixture: the hold never began, so no worker of c03 was held (hold.env did not recognise it)$note"; return 1
  fi
  if [ -e "$d/stub.setup-failure" ]; then
    fail "$id — fixture: the watcher did not signal inside the hold: $(cat "$d/stub.setup-failure")"; return 1
  fi
  if [ ! -e "$d/stub.signalled" ] || [ ! -e "$d/hold.end" ] || [ -z "$WIN_HELD" ]; then
    fail "$id — fixture: the xargs was not signalled while c03's worker was held (signalled: $([ -e "$d/stub.signalled" ] && echo yes || echo no), hold ended: $([ -e "$d/hold.end" ] && echo yes || echo no), held worker: '${WIN_HELD}'); output: $(cat "$d/$label.snapshot" 2>/dev/null | head -5)"; return 1
  fi
}
# runner829_never_started_line <id> <file> <count>: exactly one line says how many
# selected cases never started; it names the worker pipeline, the signal TERM or
# status 143, and the count.
runner829_never_started_line() {
  local id="$1" file="$2" want="$3" count line
  count="$(grep -c 'never started' "$file")"
  [ "$count" = 1 ] || { fail "$id — expected exactly one line saying how many selected cases never started, found $count"; return 1; }
  line="$(grep 'never started' "$file")"
  grep -Eiq 'pipeline|xargs' <<< "$line" || fail "$id — the never-started line does not name the worker pipeline: $line"
  grep -Eq '(^|[^A-Za-z])(SIG)?TERM([^A-Za-z]|$)|status[^0-9]{0,3}143([^0-9]|$)' <<< "$line" \
    || fail "$id — the never-started line names neither signal TERM nor status 143: $line"
  grep -Eq "(^|[^0-9])$want( of [0-9]+)?( selected)?( cases?)? never started|never started[: ]+$want([^0-9]|\$)" <<< "$line" \
    || fail "$id — the never-started line does not give $want never-started case(s): $line"
}

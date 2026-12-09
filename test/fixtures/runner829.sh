#!/usr/bin/env bash
# Small, disposable case-directory fixture for S838-S841 and S1052-S1055.
runner829_fixture() {
  RUNNER829_DIR="$SANDBOX/runner829"
  mkdir -p "$RUNNER829_DIR/test/cases" "$RUNNER829_DIR/bin" "$RUNNER829_DIR/captured"
  cp "$TEST_REPO_ROOT/test/run.sh" "$RUNNER829_DIR/test/run.sh"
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

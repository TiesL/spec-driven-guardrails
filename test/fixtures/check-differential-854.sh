# shellcheck shell=bash
# test/fixtures/check-differential-854.sh — shared helpers for S895/S896
# (#854, A85): run the pre-#854 `check`/`check-commit` and the candidate on two
# identical isolated tracked trees and compare their verdicts.
# Needs: test/lib.sh sourced, sandbox_create done. Not a test.
#
# The reference is `check` and `check-commit` at the #854 artifact base. The
# input is everything else: both trees are tracked copies of this checkout and
# differ only in those two files, and every fixture edit goes to both trees.
# A verdict is the exit status plus the multiset of stdout lines and the
# multiset of stderr lines, with each tree's own path replaced by <tree>.
#
# Bash 3.2-compatible: no declare -A, no mapfile, no ${var,,}.

CHECK_DIFF_BASE=871c8758ebf51392ec4d7fc0e2114b96bdf18a55

# Creates $SANDBOX/base (reference check) and $SANDBOX/cand (this checkout).
# Returns nonzero, after a fail, when the reference cannot be read.
diff_setup() {
  local side file
  for file in check check-commit; do
    if ! git -C "$TEST_REPO_ROOT" cat-file -e "$CHECK_DIFF_BASE:$file" 2>/dev/null; then
      fail "reference $CHECK_DIFF_BASE:$file is not readable (a shallow clone needs fetch-depth: 0)"
      return 1
    fi
  done
  for side in base cand; do
    sandbox_copy_tracked "$side" >/dev/null || { fail "tracked copy '$side' failed"; return 1; }
    # Inert suite: a candidate that wrongly runs tests must not start the real
    # suite recursively; it shows up as a verdict difference instead.
    printf '%s\n' '#!/usr/bin/env bash' "echo 'S895: test suite stub reached'" > "$SANDBOX/$side/test/run.sh"
  done
  for file in check check-commit; do
    git -C "$TEST_REPO_ROOT" show "$CHECK_DIFF_BASE:$file" > "$SANDBOX/base/$file" || { fail "reading reference $file failed"; return 1; }
    chmod 755 "$SANDBOX/base/$file"
  done
  return 0
}

# A stand-in shellcheck at $SANDBOX/stub-bin, for the 'shellcheck' mode: the
# step's scheduling and reporting are under test, not shellcheck's rules, and
# the real linter is slow and not on every runner. It passes every script
# except two scratch-895-sc-* triggers: the slow one finishes 2 s late, so a
# result read before completion differs; both fail with path-bearing output.
diff_stub_shellcheck() {
  mkdir -p "$SANDBOX/stub-bin"
  cat > "$SANDBOX/stub-bin/shellcheck" <<'SH'
#!/usr/bin/env bash
script="${!#}"
case "$script" in
  */scratch-895-sc-slow.sh) sleep 2; echo "stub-sc: $script: slow trigger"; exit 1 ;;
  */scratch-895-sc-fast.sh) echo "stub-sc: $script: fast trigger"; echo "stub-sc: second line"; exit 1 ;;
esac
exit 0
SH
  chmod 755 "$SANDBOX/stub-bin/shellcheck"
}

# Applies one fixture edit to both trees: diff_edit <function> [args...].
# The function receives the tree path as its first argument.
diff_edit() {
  local edit="$1"; shift
  "$edit" "$SANDBOX/base" "$@" && "$edit" "$SANDBOX/cand" "$@" || fail "fixture edit $edit failed"
}

# One side's run. Mode is the exact command shape a caller uses:
#   strict     check --no-tests <tree>, CI and TRACEABILITY_ALLOW_PENDING unset
#   inherited  the same with TRACEABILITY_ALLOW_PENDING=1 inherited
#   commit     check-commit with CI unset
#   commit_ci  check-commit with CI=true
#   alone      check --allow-pending (no --no-tests)
#   (mode 'shellcheck') as strict, but the shellcheck step is on and the
#              stub from diff_stub_shellcheck is first on PATH
# Writes $SANDBOX/run-<side>.{out,err,rc}; right after the command returns it
# copies both outputs to *.at-exit and lists $SANDBOX/state-<side> to
# *.state, so a validator still running after check exited is visible.
_diff_side() {
  local mode="$1" side="$2" tree="$SANDBOX/$2" rc
  local stem="$SANDBOX/run-$side"
  rm -rf "$SANDBOX/state-$side"; mkdir -p "$SANDBOX/state-$side"
  case "$mode" in
    strict) env -u CI -u TRACEABILITY_ALLOW_PENDING CHECK_SKIP_SHELLCHECK=1 CHECK_DIFF_STATE="$SANDBOX/state-$side" "$tree/check" --no-tests "$tree" >"$stem.out" 2>"$stem.err" ;;
    inherited) env -u CI TRACEABILITY_ALLOW_PENDING=1 CHECK_SKIP_SHELLCHECK=1 CHECK_DIFF_STATE="$SANDBOX/state-$side" "$tree/check" --no-tests "$tree" >"$stem.out" 2>"$stem.err" ;;
    commit) env -u CI -u TRACEABILITY_ALLOW_PENDING CHECK_DIFF_STATE="$SANDBOX/state-$side" "$tree/check-commit" >"$stem.out" 2>"$stem.err" ;;
    commit_ci) env -u TRACEABILITY_ALLOW_PENDING CI=true CHECK_DIFF_STATE="$SANDBOX/state-$side" "$tree/check-commit" >"$stem.out" 2>"$stem.err" ;;
    alone) env -u CI -u TRACEABILITY_ALLOW_PENDING CHECK_SKIP_SHELLCHECK=1 CHECK_DIFF_STATE="$SANDBOX/state-$side" "$tree/check" --allow-pending >"$stem.out" 2>"$stem.err" ;;
    shellcheck) env -u CI -u TRACEABILITY_ALLOW_PENDING -u CHECK_SKIP_SHELLCHECK PATH="$SANDBOX/stub-bin:$PATH" CHECK_DIFF_STATE="$SANDBOX/state-$side" "$tree/check" --no-tests "$tree" >"$stem.out" 2>"$stem.err" ;;
    *) echo "unknown mode $mode" >"$stem.err"; false ;;
  esac
  rc=$?
  cp "$stem.out" "$stem.out.at-exit"; cp "$stem.err" "$stem.err.at-exit"
  (cd "$SANDBOX/state-$side" && ls | LC_ALL=C sort) > "$stem.state"
  echo "$rc" > "$stem.rc"
}

# Both trees' paths, logical and physical, become <tree>; lines are sorted.
_diff_norm() {
  python3 - "$1" "$SANDBOX" <<'PY'
import os, sys
path, sandbox = sys.argv[1], sys.argv[2]
text = open(path, encoding='utf-8', errors='replace').read()
for side in ('base', 'cand'):
    for root in {sandbox, os.path.realpath(sandbox)}:
        text = text.replace(os.path.join(root, side), '<tree>')
sys.stdout.write(''.join(sorted(text.splitlines(True))))
PY
}

# diff_run <label> <mode> <expected reference status> [needle...]
# Runs reference and candidate at the same time, then requires: the reference
# exits with the expected status and prints every needle (so the fixture edit
# reached it); the candidate has the same status, the same normalized stdout
# and stderr as it had when it exited, and the same validator state at exit.
diff_run() {
  local label="$1" mode="$2" expected="$3" base_pid cand_pid base_rc cand_rc needle stream
  shift 3
  _diff_side "$mode" base & base_pid=$!
  _diff_side "$mode" cand & cand_pid=$!
  wait "$base_pid"; wait "$cand_pid"
  base_rc="$(cat "$SANDBOX/run-base.rc" 2>/dev/null)"
  cand_rc="$(cat "$SANDBOX/run-cand.rc" 2>/dev/null)"
  [ "$base_rc" = "$expected" ] || fail "$label — fixture: reference exited '$base_rc', expected $expected: $(tail -5 "$SANDBOX/run-base.err")"
  { _diff_norm "$SANDBOX/run-base.out"; _diff_norm "$SANDBOX/run-base.err"; } > "$SANDBOX/run-base.norm"
  for needle in "$@"; do
    grep -qF -- "$needle" "$SANDBOX/run-base.norm" \
      || fail "$label — fixture: reference output lacks '$needle'"
  done
  [ "$cand_rc" = "$base_rc" ] || fail "$label — verdict differs: reference exit $base_rc, candidate exit $cand_rc: $(tail -5 "$SANDBOX/run-cand.err")"
  for stream in out err; do
    if [ "$(_diff_norm "$SANDBOX/run-base.$stream.at-exit")" != "$(_diff_norm "$SANDBOX/run-cand.$stream.at-exit")" ]; then
      fail "$label — std$stream differs (reference <, candidate >): $(diff <(_diff_norm "$SANDBOX/run-base.$stream.at-exit") <(_diff_norm "$SANDBOX/run-cand.$stream.at-exit") | head -10)"
    fi
  done
  cmp -s "$SANDBOX/run-base.state" "$SANDBOX/run-cand.state" \
    || fail "$label — validator state at exit differs: reference [$(tr '\n' ' ' < "$SANDBOX/run-base.state")], candidate [$(tr '\n' ' ' < "$SANDBOX/run-cand.state")]"
}

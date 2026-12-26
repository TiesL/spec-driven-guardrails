#!/usr/bin/env bash
# S1339 — A tree with directories of mode 0 is removed, and nothing its links point to changes.
# Covers: F1, F117
#
# Issue #1160 AC9 (A143 D4, E5). Seams: remove_tree and sandbox_destroy of test/lib.sh, the real test/run.sh with
# probe cases (test/fixtures/run1160.sh), and matrix.py's cleanup(), Lab and safety_1148.py's scratch() and
# Snapshot.remove() (test/fixtures/run1160_labs.py).
#
# Arms: direct destroy run labs failed (all without an argument).
#
# Falsifiers: a removal that gives up on a mode-0 directory; a mode change through a link (the outside directory
# is 0500, its files 0400, so any change shows) or on a hard-linked file; a root that is a link being opened, or
# reported as removed while it stays; a failed removal that goes unnamed or changes a verdict.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../fixtures/run1160.sh
. "$TEST_REPO_ROOT/test/fixtures/run1160.sh"

sandbox_create
trap 'r1160_cleanup; sandbox_destroy' EXIT

fixture="$TEST_REPO_ROOT/test/fixtures/run1160.sh"

# outside_same <label> <outside>: the targets are as <outside>.before recorded them.
outside_same() {
  r1160_snapshot "$2" > "$2.after"
  diff "$2.before" "$2.after" > "$2.diff" || fail "S1339 ($1) — outside the tree changed: $(grep '^[<>]' "$2.diff" | head -4)"
}

# new_outside <name>: fresh targets and their record; the path on stdout.
new_outside() {
  local dir="$SANDBOX/outside-$1"
  r1160_outside "$dir"
  r1160_snapshot "$dir" > "$dir.before"
  printf '%s\n' "$dir"
}

arm_direct() {
  local outside root parent status
  if ! type remove_tree > /dev/null 2>&1; then
    fail "S1339 (direct) — test/lib.sh defines no remove_tree (A143 E5)"
    return
  fi
  outside="$(new_outside direct)"
  root="$SANDBOX/direct-root"
  r1160_tree "$root" "$outside"
  chmod 000 "$root"
  remove_tree "$root"
  [ ! -e "$root" ] || fail "S1339 (direct) — remove_tree left the tree"
  outside_same direct "$outside"

  # A root that is a link and cannot be removed: it is never opened. It points at the outside directory of mode
  # 0500, so a chmod that follows it shows. Its parent is 0500 too: the link can be followed but not unlinked.
  outside="$(new_outside direct-link)"
  parent="$SANDBOX/direct-parent"
  mkdir -p "$parent"
  ln -s "$outside/dir" "$parent/root"
  chmod 500 "$parent"
  [ ! -w "$parent" ] && [ -f "$parent/root/inside" ] && [ ! -w "$outside/dir" ] \
    || fail "S1339 (direct, link) — fixture: the parent is writable, or the link does not reach the outside directory"
  remove_tree "$parent/root" 2> /dev/null
  status=$?
  [ "$status" -ne 0 ] || fail "S1339 (direct, link) — remove_tree returned 0 for a link it cannot remove"
  [ -L "$parent/root" ] || fail "S1339 (direct, link) — the link is gone"
  outside_same direct-link "$outside"
  chmod 700 "$parent"
}

arm_destroy() {
  local outside sandbox
  outside="$(new_outside destroy)"
  r1160_setup destroy
  r1160_case a_tree <<'BODY'
. "$R1160_FIXTURE"
probe_make a_tree
r1160_tree "$SANDBOX/t" "$R1160_OUTSIDE"
trap sandbox_destroy EXIT
chmod 000 "$SANDBOX"
exit 0
BODY
  r1160_by_hand a_tree R1160_FIXTURE="$fixture" R1160_OUTSIDE="$outside"
  [ "$(cat "$R1160_REC/a_tree.rc")" = 0 ] || fail "S1339 (destroy) — the case exited $(cat "$R1160_REC/a_tree.rc")"
  sandbox="$(cat "$R1160_REC/a_tree.sandbox" 2>/dev/null)"
  [ -n "$sandbox" ] || fail "S1339 (destroy) — fixture: the probe made no sandbox"
  [ ! -e "$sandbox" ] || fail "S1339 (destroy) — sandbox_destroy left a sandbox with directories of mode 0"
  outside_same destroy "$outside"
}

arm_run() {
  local outside left
  outside="$(new_outside run)"
  r1160_setup run
  r1160_case a_tree <<'BODY'
. "$R1160_FIXTURE"
probe_make a_tree
r1160_tree "$SANDBOX/t" "$R1160_OUTSIDE"
r1160_tree "$TMPDIR/tree" "$R1160_OUTSIDE"
chmod 000 "$TMPDIR/tree"
probe_note a_tree "$TMPDIR/tree"
BODY
  r1160_run run R1160_FIXTURE="$fixture" R1160_OUTSIDE="$outside"
  [ "$(cat "$R1160_REC/run.rc")" = 0 ] || fail "S1339 (run) — the runner exited $(cat "$R1160_REC/run.rc")"
  [ -s "$R1160_REC/a_tree.sandbox" ] || fail "S1339 (run) — fixture: the probe made no sandbox"
  left="$(r1160_left)"
  [ -z "$left" ] || fail "S1339 (run) — still there after the run: $(head -3 <<< "$left")"
  outside_same run "$outside"
}

arm_labs() {
  local outside problems status line
  outside="$(new_outside labs)"
  problems="$(python3 -I "$TEST_REPO_ROOT/test/fixtures/run1160_labs.py" modes "$SANDBOX/modes" "$outside")"
  status=$?
  [ "$status" -eq 0 ] || fail "S1339 (labs) — the driver exited $status"
  while IFS= read -r line; do
    [ -z "$line" ] || fail "S1339 (labs) — $line"
  done <<< "$problems"
}

# A removal that cannot succeed: an rm that refuses any tree holding the file unremovable-1160. It says nothing,
# as the watcher's output goes nowhere, unless R1160_RM_SAYS asks it to speak as rm would.
refusing_rm() {
  mkdir -p "$SANDBOX/refuse"
  cat > "$SANDBOX/refuse/rm" <<'SH'
#!/bin/sh
for a in "$@"; do
  case "$a" in -*) continue ;; esac
  if [ -d "$a" ] && [ -n "$(find "$a" -name unremovable-1160 -print 2>/dev/null)" ]; then
    printf '%s\n' "$a" >> "$R1160_REC/refused"
    [ -z "${R1160_RM_SAYS:-}" ] || echo "rm: $a: Operation not permitted" >&2
    exit 1
  fi
done
exec /bin/rm "$@"
SH
  chmod +x "$SANDBOX/refuse/rm"
}

stubborn_cases() {
  r1160_case a_pass 'probe_make a_pass; : > "$SANDBOX/unremovable-1160"; trap sandbox_destroy EXIT; exit 0'
  r1160_case b_fail 'probe_make b_fail; : > "$SANDBOX/unremovable-1160"; trap sandbox_destroy EXIT; exit 1'
}

arm_failed() {
  local name want sandbox root problems status line
  refusing_rm

  # In a run: the verdicts stay, and the run names what is left.
  r1160_setup failed
  stubborn_cases
  r1160_run failed PATH="$SANDBOX/refuse:$R1160_BIN:$PATH"
  [ "$(cat "$R1160_REC/failed.rc")" = 1 ] || fail "S1339 (failed, run) — the runner exited $(cat "$R1160_REC/failed.rc"), not 1"
  assert_contains "S1339 (failed, run) — the verdicts" "Tests: 1 passed, 1 failed — b_fail" "$(cat "$R1160_REC/failed.err")"
  [ -s "$R1160_REC/refused" ] || fail "S1339 (failed, run) — fixture: no removal was tried and refused"
  for name in a_pass b_fail; do
    sandbox="$(cat "$R1160_REC/$name.sandbox" 2>/dev/null)"
    [ -n "$sandbox" ] && [ -e "$sandbox" ] || { fail "S1339 (failed, run) — fixture: the sandbox of $name is gone"; continue; }
    root="$(r1160_run_dir "$sandbox")" || root="$sandbox"
    grep -qF -e "$sandbox" -e "$root" "$R1160_REC/failed.out" "$R1160_REC/failed.err" \
      || fail "S1339 (failed, run) — the sandbox of $name could not be removed and nothing names it"
  done

  # By hand: the exit status stays, and rm's own message is not swallowed.
  r1160_setup failed-hand
  stubborn_cases
  for name in a_pass b_fail; do
    r1160_by_hand "$name" PATH="$SANDBOX/refuse:$R1160_BIN:$PATH" R1160_RM_SAYS=yes
    want=0
    [ "$name" = a_pass ] || want=1
    [ "$(cat "$R1160_REC/$name.rc")" = "$want" ] \
      || fail "S1339 (failed, by hand) — $name exited $(cat "$R1160_REC/$name.rc"), not $want"
    sandbox="$(cat "$R1160_REC/$name.sandbox" 2>/dev/null)"
    [ -n "$sandbox" ] && [ -e "$sandbox" ] || { fail "S1339 (failed, by hand) — fixture: the sandbox of $name is gone"; continue; }
    grep -qF "$sandbox" "$R1160_REC/$name.err" \
      || fail "S1339 (failed, by hand) — $name: the sandbox that could not be removed is not named on stderr"
  done

  # In the matrix.
  problems="$(python3 -I "$TEST_REPO_ROOT/test/fixtures/run1160_labs.py" refused "$SANDBOX/refused")"
  status=$?
  [ "$status" -eq 0 ] || fail "S1339 (failed, labs) — the driver exited $status"
  while IFS= read -r line; do
    [ -z "$line" ] || fail "S1339 (failed, labs) — $line"
  done <<< "$problems"
}

[ "$#" -gt 0 ] || set -- direct destroy run labs failed
for arm in "$@"; do
  "arm_$arm"
done

test_done

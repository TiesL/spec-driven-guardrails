#!/usr/bin/env bash
# S1334 — A case's files are gone when it ends, before its worker starts the next one.
# Covers: F1, F117
#
# Issue #1160 AC5 (A143 E1, E2, E7). Seam: the real test/run.sh and test/lib.sh copied into the sandbox with probe
# cases (test/fixtures/run1160.sh), run with one worker, and probe cases run by hand.
#
# Arms: run nested hand keep (all without an argument).
#
# Falsifiers: removal only at the end of the run (run: left at the next start); only cases with their own trap
# cleaned up (run, hand); a nested case that removes its parent's sandbox (nested); keep ignored by the case's own
# trap or by the runner (keep).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../fixtures/run1160.sh
. "$TEST_REPO_ROOT/test/fixtures/run1160.sh"

sandbox_create
trap 'r1160_cleanup; sandbox_destroy' EXIT

arm_run() {
  local label left
  r1160_setup run
  r1160_case a_pass 'probe_check_earlier a_pass; probe_make a_pass; exit 0'
  r1160_case b_fail 'probe_check_earlier b_fail; probe_make b_fail; exit 1'
  r1160_case c_owntrap 'probe_check_earlier c_owntrap; probe_make c_owntrap; trap sandbox_destroy EXIT; exit 0'
  r1160_case d_last 'probe_check_earlier d_last; probe_make d_last; exit 0'
  r1160_run run
  [ "$(cat "$R1160_REC/run.rc")" = 1 ] \
    || fail "S1334 (run) — the runner exited $(cat "$R1160_REC/run.rc"), not 1, with one failing case"
  assert_contains "S1334 (run) — the verdicts" "Tests: 3 passed, 1 failed — b_fail" "$(cat "$R1160_REC/run.err")"
  for label in a_pass b_fail c_owntrap d_last; do
    [ -e "$R1160_REC/$label.ran" ] && [ -s "$R1160_REC/$label.sandbox" ] \
      || fail "S1334 (run) — fixture: $label did not run or made no sandbox"
  done
  [ ! -s "$R1160_REC/left-at-next-start" ] \
    || fail "S1334 (run) — files of an earlier case were still there when the next one started ($(wc -l < "$R1160_REC/left-at-next-start" | tr -d ' ') paths): $(head -3 "$R1160_REC/left-at-next-start")"
  left="$(r1160_left)"
  [ -z "$left" ] || fail "S1334 (run) — still there after the run: $(head -3 <<< "$left")"
  [ -z "$(ls -A "$R1160_BASE")" ] || fail "S1334 (run) — the run left in its TMPDIR: $(ls -A "$R1160_BASE" | head -5)"
}

arm_nested() {
  r1160_setup nested
  r1160_case e_nested <<'BODY'
probe_make e_nested
for kind in bare destroy; do
  printf '%s\n' '. "$R1160_H/test/lib.sh"' > "$SANDBOX/$kind.sh"
  [ "$kind" = bare ] || printf '%s\n' 'trap sandbox_destroy EXIT' >> "$SANDBOX/$kind.sh"
  bash "$SANDBOX/$kind.sh"
  if [ ! -e "$SANDBOX/marker" ]; then
    echo "$kind" >> "$R1160_REC/parent-removed"
    break
  fi
done
: > "$R1160_REC/e_nested.checked"
BODY
  r1160_run nested
  [ -e "$R1160_REC/e_nested.checked" ] || fail "S1334 (nested) — fixture: the probe did not reach its check"
  [ ! -s "$R1160_REC/parent-removed" ] \
    || fail "S1334 (nested) — a case without a sandbox of its own removed its parent's sandbox (nested script: $(cat "$R1160_REC/parent-removed"))"
}

arm_hand() {
  local name want sandbox
  r1160_setup hand
  r1160_case a_pass 'probe_make a_pass; exit 0'
  r1160_case b_fail 'probe_make b_fail; exit 1'
  for name in a_pass b_fail; do
    r1160_by_hand "$name"
    want=0
    [ "$name" = a_pass ] || want=1
    [ "$(cat "$R1160_REC/$name.rc")" = "$want" ] \
      || fail "S1334 (hand) — $name exited $(cat "$R1160_REC/$name.rc"), not $want"
    sandbox="$(cat "$R1160_REC/$name.sandbox" 2>/dev/null)"
    [ -n "$sandbox" ] || { fail "S1334 (hand) — fixture: $name made no sandbox"; continue; }
    [ ! -e "$sandbox" ] || fail "S1334 (hand) — $name left its sandbox when its process ended: $sandbox"
  done
}

arm_keep() {
  local var key name sandbox root
  for var in TEST_KEEP_SANDBOX=1 MRR_KEEP=1; do
    key="${var%%=*}"
    r1160_setup "keep-hand-$key"
    r1160_case a_own 'probe_make a_own; trap sandbox_destroy EXIT; exit 0'
    r1160_case b_plain 'probe_make b_plain; exit 0'
    for name in a_own b_plain; do
      r1160_by_hand "$name" "$var"
      sandbox="$(cat "$R1160_REC/$name.sandbox" 2>/dev/null)"
      [ -n "$sandbox" ] && [ -e "$sandbox/marker" ] \
        || fail "S1334 (keep, by hand, $var) — the sandbox of $name was not kept"
    done

    r1160_setup "keep-run-$key"
    r1160_case a_own 'probe_make a_own; trap sandbox_destroy EXIT; exit 0'
    r1160_case b_plain 'probe_make b_plain; exit 0'
    r1160_run keep "$var"
    [ "$(cat "$R1160_REC/keep.rc")" = 0 ] || fail "S1334 (keep, run, $var) — the runner exited $(cat "$R1160_REC/keep.rc")"
    for name in a_own b_plain; do
      sandbox="$(cat "$R1160_REC/$name.sandbox" 2>/dev/null)"
      [ -n "$sandbox" ] && [ -e "$sandbox/marker" ] \
        || { fail "S1334 (keep, run, $var) — the sandbox of $name was not kept"; continue; }
      grep "/$name\.file\$" "$R1160_REC/$name.paths" | while IFS= read -r root; do
        [ -e "$root" ] || echo "$root"
      done > "$R1160_REC/$name.gone"
      [ ! -s "$R1160_REC/$name.gone" ] \
        || fail "S1334 (keep, run, $var) — the file $name made in its temp directory was not kept: $(cat "$R1160_REC/$name.gone")"
    done
    sandbox="$(cat "$R1160_REC/b_plain.sandbox" 2>/dev/null)"
    if root="$(r1160_run_dir "$sandbox")"; then
      grep -qF "$root" "$R1160_REC/keep.out" "$R1160_REC/keep.err" \
        || fail "S1334 (keep, run, $var) — the run does not name the directory it kept: $root"
    else
      fail "S1334 (keep, run, $var) — no sdg-test.* directory of TMPDIR holds the kept sandbox ($sandbox), so none is named"
    fi
  done
}

[ "$#" -gt 0 ] || set -- run nested hand keep
for arm in "$@"; do
  "arm_$arm"
done

test_done

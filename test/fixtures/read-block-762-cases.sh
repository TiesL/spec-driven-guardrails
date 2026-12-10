#!/usr/bin/env bash
# Shared helpers for the #762 case files (S1010-S1019). Source after test/lib.sh and
# sandbox_create. Each helper runs the text seam test/fixtures/read-block-762.py.
# rb_mut puts the Architect's proposed text into a scratch copy of FILE (positive
# control), mutates it, and requires the named problem: a check that stays silent
# after the mutation is vacuous.

RB_PY="$TEST_REPO_ROOT/test/fixtures/read-block-762.py"
rb() { python3 -I "$RB_PY" "$@"; }

# rb_real GROUP SCEN FILE: the real file has no problem (red until the text exists).
rb_real() {
  local out
  out="$(rb check "$1" "$3" 2>&1)"
  if [ -n "$out" ]; then
    fail "$2/real $1 — $(printf '%s' "$out" | head -3 | tr '\n' '|')"
  fi
}

# rb_pos GROUP SCEN FILE: the proposed text in a scratch copy passes (the check is satisfiable).
rb_pos() {
  local out
  rb put "$1" "$3" "$SANDBOX/pos.$1" || { fail "$2/pos $1 — put failed"; return; }
  out="$(rb check "$1" "$SANDBOX/pos.$1" 2>&1)"
  [ -z "$out" ] || fail "$2/pos $1 — the proposed text is reported: $(printf '%s' "$out" | head -3 | tr '\n' '|')"
}

# rb_mut GROUP SCEN FILE kill|plant NAME [EXPECT]: mutation named EXPECT (default NAME) is reported.
rb_mut() {
  local g="$1" s="$2" f="$3" mode="$4" n="$5" want="${6:-$5}" out
  rb put "$g" "$f" "$SANDBOX/m1.$g" || { fail "$s/$n — put failed"; return; }
  rb mutate "$g" "$SANDBOX/m1.$g" "$SANDBOX/m2.$g" "--$mode" "$n" || { fail "$s/$n — mutate failed"; return; }
  out="$(rb check "$g" "$SANDBOX/m2.$g" 2>&1)"
  if grep -q "^$want" <<<"$out"; then :; else
    fail "$s/$mode-$n — the mutation was not reported as '$want' (got: $(printf '%s' "$out" | head -2 | tr '\n' '|'))"
  fi
}

# shellcheck shell=bash disable=SC2034
# Shared by test/cases/s1044-s1047 (#981): source after test/lib.sh.
# Seam: the D6 static-check clause of policy/WORKFLOW.md, the Shared D6 sentence and the
# OR46(e) D6 sentence, and the OR48(2) limit sentence, through test/fixtures/d6-texts-981.py.

D981="$TEST_REPO_ROOT/test/fixtures/d6-texts-981.py"
d981() { python3 -I "$D981" "$@"; }

# The three sentences of release head 0ff5ba2, put back by the "old text" controls.
D981_OLD_SHARED="D6 requires a clean exact committed head, \`./check --no-tests\`, every affected case named in the brief, and current OR48(1) behavior evidence."
D981_OLD_OR46="D6: clean exact committed head; \`./check --no-tests\` and every affected check in brief exit 0; OR48(1) behavior evidence current for that commit; log full SHA, exact commands/results."
D981_OLD_OR48="Full \`./check\` at most once before PR opens, never per commit (CI runs it)."

# d981_real GROUP ID: the group's problems in the real tree, one failure per problem.
d981_real() {
  local p line
  p="$(d981 check "$1" "$TEST_REPO_ROOT" 2>&1)" || { fail "$2 — the scan could not read the tree: $p"; return; }
  [ -z "$p" ] && return
  while IFS= read -r line; do fail "$2 — $line"; done <<<"$p"
}

# d981_good ID: builds $SANDBOX/good, the real tree with the three proposed sentences.
d981_good() {
  d981 sample "$TEST_REPO_ROOT" "$SANDBOX/good" || fail "$1 — the control tree could not be built"
}

# d981_positive GROUP ID: the sample passes the group (the check is satisfiable).
d981_positive() {
  local p
  p="$(d981 check "$1" "$SANDBOX/good")"
  [ -z "$p" ] || fail "$2/control — the sample does not pass $1: $(printf '%s' "$p" | tr '\n' ';')"
}

# d981_fresh: $SANDBOX/bad is a new copy of the sample.
d981_fresh() {
  rm -rf "$SANDBOX/bad"
  cp -R "$SANDBOX/good" "$SANDBOX/bad"
}

# d981_caught ID GROUP EXPECT LABEL: the group reports EXPECT for $SANDBOX/bad. The control
# names the plant it caught, on success and on failure.
d981_caught() {
  local out line
  out="$(d981 check "$2" "$SANDBOX/bad" 2>&1)"
  line="$(grep -F -- "$3" <<<"$out" | head -n 1)"
  if [ -n "$line" ]; then
    echo "CAUGHT: $1 [$2] $4 -> $(printf '%s' "$line" | cut -c1-120)"
  else
    fail "$1/neg — $4 was not reported as '$3' by group $2: $(printf '%s' "$out" | head -n 2 | tr '\n' '|')"
  fi
}

# d981_plant ID GROUP EXPECT LABEL OP ARGS...: a fresh sample, one fixture op, EXPECT reported.
d981_plant() {
  local id="$1" group="$2" expect="$3" label="$4" op="$5"
  shift 5
  d981_fresh
  d981 "$op" "$SANDBOX/bad" "$@" || { fail "$id — the plant failed: $label"; return; }
  d981_caught "$id" "$group" "$expect" "$label"
}

# d981_plant2 ID GROUP EXPECT LABEL OP1 ARGS1 -- OP2 ARGS2: two ops on one fresh sample.
d981_plant2() {
  local id="$1" group="$2" expect="$3" label="$4"
  shift 4
  local first=() second=() seen=0 a
  for a in "$@"; do
    if [ "$a" = "--" ]; then seen=1; continue; fi
    if [ "$seen" = 0 ]; then first+=("$a"); else second+=("$a"); fi
  done
  d981_fresh
  d981 "${first[0]}" "$SANDBOX/bad" "${first[@]:1}" || { fail "$id — the first plant failed: $label"; return; }
  d981 "${second[0]}" "$SANDBOX/bad" "${second[@]:1}" || { fail "$id — the second plant failed: $label"; return; }
  d981_caught "$id" "$group" "$expect" "$label"
}

# d981_variant ID GROUP LABEL OP ARGS...: the same, but the group must report nothing: a
# reworded text with the same facts passes, so the scan pins no one wording.
d981_variant() {
  local id="$1" group="$2" label="$3" op="$4" p
  shift 4
  d981_fresh
  d981 "$op" "$SANDBOX/bad" "$@" || { fail "$id — the variant could not be built: $label"; return; }
  p="$(d981 check "$group" "$SANDBOX/bad" 2>&1)"
  if [ -z "$p" ]; then
    echo "PASSED: $id [$group] $label"
  else
    fail "$id/variant — $label was reported by group $group: $(printf '%s' "$p" | head -n 2 | tr '\n' '|')"
  fi
}

# Shared by test/cases/s996-s1001 (#763): source after test/lib.sh.
# Seam: the clause in step 4 of "Wrapping up", through test/fixtures/wf763.py.

WF763="$TEST_REPO_ROOT/test/fixtures/wf763.py"
WF763_SRC="$TEST_REPO_ROOT/policy/WORKFLOW.md"
WF763_FILES="policy/WORKFLOW.md WORKFLOW.md adapters/codex/AGENTS.md AGENTS.md"
# A clause that states the facts, used only as the positive control for the
# checks and as the base of the planted negative controls; it is not the wording
# the policy must carry.
WF763_SAMPLE='A PR that reports no CI checks, as in a project with no CI yet, has nothing to wait for, so "CI is green" holds for it. The merge guard prints a warning and allows the merge; no automated check stands in for CI. The approval then rests on Review approving and on the pre-merge checks that apply to the project passing, such as the review marker and the issue link.'

wf763() { python3 -I "$WF763" "$@"; }

# wf763_real GROUP ID: the group's problems in each of the four real files.
wf763_real() {
  local f p
  for f in $WF763_FILES; do
    [ -f "$TEST_REPO_ROOT/$f" ] || { fail "$2 — $f is missing"; continue; }
    p="$(wf763 check "$1" "$TEST_REPO_ROOT/$f" 2>&1)" || { fail "$2 — $f: $p"; continue; }
    [ -z "$p" ] || fail "$2 — $f: $(printf '%s' "$p" | tr '\n' ';')"
  done
}

# wf763_good ID: writes $SANDBOX/good.md (policy with SAMPLE as its clause).
wf763_good() {
  wf763 plant "$WF763_SRC" "$WF763_SAMPLE" > "$SANDBOX/good.md" || fail "$1 — control file could not be built"
}

# wf763_positive GROUP ID: the sample passes the group (the check is satisfiable).
wf763_positive() {
  local p
  p="$(wf763 check "$1" "$SANDBOX/good.md")"
  [ -z "$p" ] || fail "$2/control — the sample clause does not pass: $(printf '%s' "$p" | tr '\n' ';')"
}

# wf763_kill GROUP ID NAME: killing one fact must be reported by name.
wf763_kill() {
  grep -qF -- "$3" <<<"$(wf763 check "$1" "$SANDBOX/good.md" --kill "$3")" || fail "$2/neg-$3 — the fact removed was not reported"
}

# wf763_plant GROUP ID TEXT EXPECT: the sample plus TEXT in the clause must report EXPECT.
wf763_plant() {
  wf763 plant "$WF763_SRC" "$WF763_SAMPLE $3" > "$SANDBOX/bad.md"
  grep -qF -- "$4" <<<"$(wf763 check "$1" "$SANDBOX/bad.md")" || fail "$2/neg — planted '$3' did not report '$4'"
}

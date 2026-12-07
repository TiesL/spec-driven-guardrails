# Shared by test/cases/s1002-s1007 (#903): source after test/lib.sh.
# Seam: the D6 paragraph and every other sentence that uses D6, through test/fixtures/wf903.py.

WF903="$TEST_REPO_ROOT/test/fixtures/wf903.py"
WF903_SRC="$TEST_REPO_ROOT/policy/WORKFLOW.md"
WF903_FILES="policy/WORKFLOW.md WORKFLOW.md adapters/codex/AGENTS.md AGENTS.md"
# The D6 places the scan covers, as indexes into the file's lines that use D6
# (policy/WORKFLOW.md at 7efb1bb: :9, :24, :25 the paragraph, :26, :27).
WF903_PLACES="0:9 1:24 2:25 3:26 4:27"

wf903() { python3 -I "$WF903" "$@"; }

# wf903_real GROUP ID: the group's problems in each of the four real files.
wf903_real() {
  local f p
  for f in $WF903_FILES; do
    [ -f "$TEST_REPO_ROOT/$f" ] || { fail "$2 — $f is missing"; continue; }
    p="$(wf903 check "$1" "$TEST_REPO_ROOT/$f" 2>&1)" || { fail "$2 — $f: $p"; continue; }
    [ -z "$p" ] || fail "$2 — $f: $(printf '%s' "$p" | tr '\n' ';')"
  done
}

# wf903_good ID: writes $SANDBOX/good.md (policy with the A93 sample as D6 text).
wf903_good() {
  wf903 good "$WF903_SRC" > "$SANDBOX/good.md" || fail "$1 — control file could not be built"
}

# wf903_positive GROUP ID: the sample passes the group (the check is satisfiable).
wf903_positive() {
  local p
  p="$(wf903 check "$1" "$SANDBOX/good.md")"
  [ -z "$p" ] || fail "$2/control — the sample does not pass: $(printf '%s' "$p" | tr '\n' ';')"
}

# wf903_expect ID LABEL EXPECT FILE GROUP: the group reports EXPECT for FILE.
wf903_expect() {
  grep -qF -- "$3" <<<"$(wf903 check "$5" "$4")" || fail "$1/neg — $2 did not report '$3'"
}

# wf903_plant GROUP ID PLACE TEXT EXPECT: TEXT planted at one D6 place of the sample.
wf903_plant() {
  wf903 plant "$SANDBOX/good.md" "${3%%:*}" "$4" > "$SANDBOX/bad.md" || { fail "$2 — plant failed at :${3##*:}"; return; }
  wf903_expect "$2" "'$4' planted at :${3##*:}" "$5" "$SANDBOX/bad.md" "$1"
}

# wf903_plant_all GROUP ID TEXT EXPECT: the plant at each of the five D6 places.
wf903_plant_all() {
  local pl
  for pl in $WF903_PLACES; do wf903_plant "$1" "$2" "$pl" "$3" "$4"; done
}

# wf903_replace GROUP ID KEY TEXT EXPECT: the sentence with KEY replaced by TEXT.
wf903_replace() {
  wf903 replace "$SANDBOX/good.md" "$3" "$4" > "$SANDBOX/bad.md" || { fail "$2 — replace '$3' failed"; return; }
  wf903_expect "$2" "'$3' replaced by '$4'" "$5" "$SANDBOX/bad.md" "$1"
}

#!/usr/bin/env bash
# S1298 — the shared rule check: 39 table rows hold the meaning of the rules that no other test guards, each row fails on its own reversal, and no row passes vacuously (#1022 AC1, AC3, AC11; A134 D7b)
# Covers: F32
#
# Seam: test/fixtures/critical-rules.py check | controls | list (exit status, stdout, stderr) on the real
# tree and, with --root and --table, on scratch roots and scratch tables built here. Each refusal arm
# is paired with its accepting twin (the unchanged base table), so a checker that refuses everything
# fails too. The mutant arms copy the checker, change one line (asserted to occur exactly once) and
# require that the arm which targets that line stops holding on the copy.
#
# At QA's committed head the 32 rows of the replaced rules hold, and the seven rows rule.1-rule.5,
# ptr-qa.1 and ptr-rev.1 do not: their text (the rule section of write-spec and the two pointers of
# role-contracts, AC10) is the Developer's. The live arms are red for exactly those seven rows; the
# simulated end state below (the live files plus the AC10 text, in a scratch root) is green with all 39.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

CR="$TEST_REPO_ROOT/test/fixtures/critical-rules.py"
TABLE="$TEST_REPO_ROOT/test/fixtures/critical-rules.tsv"
[ -f "$CR" ] && [ -f "$TABLE" ] || { fail "S1298 — critical-rules.py or critical-rules.tsv is missing"; test_done; }

sandbox_create
trap sandbox_destroy EXIT

# cr <script> <args...>: runs the checker; sets out, err, status.
cr() {
  local script="$1"
  shift
  out="$(python3 -I "$script" "$@" 2>"$SANDBOX/err")"
  status=$?
  err="$(cat "$SANDBOX/err")"
}
has() { case "$1" in *"$2"*) return 0 ;; *) return 1 ;; esac; }

# once <old> <new>: stdin to stdout with the first <old> replaced by <new>. Exit 0 when <old> occurs
# exactly once, 1 when it occurs any other number of times (stdout then holds the text with its first
# <old>, if any, replaced). Every edit of a text here goes through it and none through bash's
# ${t/old/new}: macOS bash 3.2 keeps the double quotes of a quoted replacement ("${t/"$old"/"$new"}"
# yields "new" with its quotes, not new), and its substitution is quadratic in the length of the text
# (the 70 KB role-contracts SKILL.md ran for minutes).
ONCE="$SANDBOX/once.py"
cat > "$ONCE" <<'ONCE_PY'
import os
import sys

old, new = os.fsencode(sys.argv[1]), os.fsencode(sys.argv[2])
text = sys.stdin.buffer.read()
sys.stdout.buffer.write(text.replace(old, new, 1))
sys.exit(0 if old and text.count(old) == 1 else 1)
ONCE_PY
once() { python3 -I "$ONCE" "$@"; }

# --- Live arms: the real table on the real tree ---------------------------------------------------

EXPECTED_ROWS=39
cr "$CR" check
[ "$status" -eq 0 ] || fail "S1298/live-check — exit $status, expected 0: $err"
[ "$out" = "critical-rules: $EXPECTED_ROWS rows hold" ] || fail "S1298/live-check — stdout is '$out', expected 'critical-rules: $EXPECTED_ROWS rows hold'"

cr "$CR" controls
[ "$status" -eq 0 ] || fail "S1298/live-controls — exit $status, expected 0: $err"

cr "$CR" list
[ "$status" -eq 0 ] || fail "S1298/live-list — exit $status, expected 0: $err"
list_out="$out"
list_rows="$(printf '%s\n' "$list_out" | grep -c .)"
[ "$list_rows" -eq "$EXPECTED_ROWS" ] || fail "S1298/live-list — $list_rows rows listed, expected $EXPECTED_ROWS"
table_ids="$(tail -n +2 "$TABLE" | cut -f1)"
[ "$(printf '%s\n' "$table_ids" | grep -c .)" -eq "$EXPECTED_ROWS" ] || fail "S1298/table — the table holds $(printf '%s\n' "$table_ids" | grep -c .) rows, expected $EXPECTED_ROWS"
[ -z "$(printf '%s\n' "$table_ids" | sort | uniq -d)" ] || fail "S1298/table — duplicate row ids: $(printf '%s\n' "$table_ids" | sort | uniq -d | tr '\n' ' ')"
[ "$(printf '%s\n' "$list_out" | cut -f1)" = "$table_ids" ] || fail "S1298/live-list — the listed ids are not the table's ids, in order"
[ "$(printf '%s\n' "$list_out" | cut -f2)" = "$(tail -n +2 "$TABLE" | cut -f2)" ] || fail "S1298/live-list — the listed files are not the table's files, in order"
unmatched="$(printf '%s\n' "$list_out" | awk -F'\t' '$3 == "NO MATCH" { printf "%s ", $1 }')"
[ -z "$unmatched" ] || fail "S1298/live-list — rows with NO MATCH: $unmatched"

# --- The simulated end state: the live files plus the AC10 text, in a scratch root ----------------

SCR="$SANDBOX/end"
while IFS= read -r f; do
  mkdir -p "$SCR/$(dirname "$f")"
  cp "$TEST_REPO_ROOT/$f" "$SCR/$f"
done < <(tail -n +2 "$TABLE" | cut -f2 | sort -u)
if ! grep -q '^## Which criteria get a test$' "$SCR/skills/write-spec/SKILL.md"; then
  {
    printf '\n'
    cat <<'RULE'
## Which criteria get a test

- **Behavior or structure:** what a script, hook or gate does, or a rule about the whole tree that holds across releases. Test it; in a mixed scenario, test only this part.
- **Text only:** everything else.
  - **Instruction:** text any agent acts on, an adopter's included. **Information:** any other text, and steps only a person applies.
  - **Effect:** what an agent would do differently if this sentence alone were lost or reversed. An extra question or a harder read is no effect.
  - **High effect:** an effect that Review would not see, on the scenario artifact, test provenance, the test oracle, or a review-only scenario's group and guard.
  - **Guard:** a script, hook or gate that refuses or reports the action before the merge, or an existing test of that sentence, its meaning or behavior. Copy parity alone is no guard. A whole-file freeze is a guard only for an effect that is not high.
  - In doubt about the effect, whether it is high, or whether a guard covers it, treat the sentence as important: count an effect, count it high, count it unguarded.
- **A**, information, an instruction without effect, or a test of another wording test: no test.
- **B**, an effect and a guard: no test; name the guard.
- **C**, an effect and no guard: prefer a script or gate that enforces it, and test that. Otherwise test the meaning, not the exact words, so that it fails on the reversed sentence: a row in the shared rule check (here S1298) or, with none, one test.

QA proposes the group. Where the sync check accepts a marker, the line after the scenario's heading is `**Review-only:** no test case (#<issue>)` for A, and `**Review-only:** no test case; guarded by <ID>[, <ID>]... (#<issue>)` for B, and for C with a shared-check row; elsewhere QA records the group and guard in its Test report. Each `<ID>` is a scenario with a test case; the sync check refuses one without. The Reviewer checks the group, that the guard covers the effect, and the text against the accepted words.
RULE
  } >> "$SCR/skills/write-spec/SKILL.md"
fi
if ! grep -q '^\*\*Which criteria get a test\.\*\*' "$SCR/skills/role-contracts/SKILL.md"; then
  {
    printf '\n'
    cat <<'POINTER'
**Which criteria get a test.** Before writing a case, sort each acceptance criterion by `write-spec`, "Which criteria get a test": behavior and structure rules get tests; a text-only criterion is group A, B or C there. Record the group and the guard in the scenario, as that section says. For C, add the rule-check row, or the test of the enforcing gate, in your own commit.
POINTER
  } >> "$SCR/skills/role-contracts/SKILL.md"
fi
if ! grep -q '^\*\*Checks each review-only scenario\*\*' "$SCR/skills/role-contracts/SKILL.md"; then
  {
    printf '\n'
    cat <<'POINTER'
**Checks each review-only scenario** by `write-spec`, "Which criteria get a test": a wrong group, or a guard that does not cover the effect, is a `test` finding; then checks the text against the scenario's accepted words.
POINTER
  } >> "$SCR/skills/role-contracts/SKILL.md"
fi
cr "$CR" check --root "$SCR"
[ "$status" -eq 0 ] || fail "S1298/end-state-check — exit $status, expected 0: $err"
[ "$out" = "critical-rules: $EXPECTED_ROWS rows hold" ] || fail "S1298/end-state-check — stdout is '$out'"
cr "$CR" controls --root "$SCR"
[ "$status" -eq 0 ] || fail "S1298/end-state-controls — exit $status, expected 0: $err"
cr "$CR" list --root "$SCR"
[ -z "$(printf '%s\n' "$out" | awk -F'\t' '$3 == "NO MATCH" { print $1 }')" ] || fail "S1298/end-state-list — a row has NO MATCH: $out"

# --- Reworded copies: a pattern holds the meaning of its rule, not the exact words (AC11; A134 D7b.4) ---

# One reworded copy per row, in the table's order: <row id> ==> <old> ==> <new>. <old> is a span of the
# row's file that occurs exactly once in that file, lies inside the row's sentence and outside its anchor;
# <new> changes one word that is no key term, or one punctuation mark, and leaves the row's flip_from as
# it was. All the copies are made in one scratch root. check must accept that root (every pattern still
# finds its key terms, in order), and controls must still fail every deletion, anchor removal and reversal
# on it: a pattern that only passes by keeping the exact words fails here, one that no longer fails on
# its reversal fails control (c).
cat > "$SANDBOX/rewordings.txt" <<'REWORDINGS'
s10.1 ==> still says ==> still reads
s450.1 ==> from the project checkout. Surface ==> from your project checkout. Surface
s450.2 ==> remains the sole owner of ==> stays the sole owner of
s462.1 ==> Implementation divergence requires owning-role reconciliation, never ==> Implementation divergence requires owning-role reconciliation; never
s462.2 ==> unchanged-behavior clause needs ==> unchanged-behavior clause also needs
s462.3 ==> observed main SHA and the PR ==> observed main SHA as well as the PR
s462.4 ==> Preservation assertions run on that ==> Preservation assertions are run on that
s463.1 ==> recorded main merge base; ==> recorded main merge base,
s741.1 ==> temporary-resource check of the `role-contracts` skill ==> temporary-resource check from the `role-contracts` skill
s741.2 ==> explicitly delete the remote WIP ref with ==> explicitly delete the remote WIP ref using
s723.1 ==> recorded checkpoint/promoted head ==> recorded checkpoint or promoted head
s575.1 ==> these fields and the ==> these fields as well as the
s575.2 ==> yes or a complete ledger. ==> yes or the complete ledger.
s68.1 ==> implementation step. Agree on ==> implementation step. Agree upon
s68.2 ==> comes first, and is demonstrably ==> comes first, and it is demonstrably
s68.3 ==> slices.** Tests per layer ==> slices:** Tests per layer
s69.1 ==> deterministic, self-executable ==> deterministic and self-executable
s69.2 ==> hypotheses about the cause, and show them ==> hypotheses about the cause, then show them
s69.3 ==> Write the test that captures the ==> Write the test which captures the
s464.1 ==> in your own work-item issue report comment ==> in your own work item issue report comment
s464.2 ==> `result_sha256`; include deletions and ==> `result_sha256`, and include deletions and
s464.3 ==> publish the same diff as an ordered ==> publish that same diff as an ordered
s465.1 ==> gets a new linked report explicitly ==> gets a new, linked report, explicitly
s465.2 ==> holds, outside the diff fence, exactly one ==> holds, outside of the diff fence, exactly one
s465.3 ==> QA artifact, comparison log ==> QA artifact, the comparison log
s806.1 ==> stop the affected change, keep QA ==> stop the affected change and keep QA
s806.2 ==> stop affected change pending owner resolution ==> stop the affected change pending owner resolution
s213.1 ==> its class and a falsifying check, and never gives ==> its class, and a falsifying check, and never gives
s213.2 ==> not fixes: a finding names the defect ==> not fixes: each finding names the defect
s546.1 ==> including retained-work, escalated and superseded ==> including retained-work, escalated, and superseded
s592.1 ==> from work-item issue comments labelled temporary, panel ==> from work item issue comments labelled temporary, panel
s592.2 ==> unanimity, release-branch merge ==> unanimity, a release-branch merge
rule.1 ==> or a test of another wording test ==> or any test of another wording test
rule.2 ==> - **B**, an effect and a guard ==> - **B**: an effect and a guard
rule.3 ==> and test that. Otherwise ==> and test that. If not, then
rule.4 ==> or whether a guard covers it, treat ==> or whether a guard covers it, then treat
rule.5 ==> freeze is a guard only ==> freeze counts as a guard only
ptr-qa.1 ==> by `write-spec`, "Which criteria get a test": behavior ==> by `write-spec`: "Which criteria get a test": behavior
ptr-rev.1 ==> a wrong group, or a guard that does not cover the effect, ==> a wrong group, or any guard that does not cover the effect,
REWORDINGS

RWD="$SANDBOX/reworded"
while IFS= read -r f; do
  mkdir -p "$RWD/$(dirname "$f")"
  cp "$TEST_REPO_ROOT/$f" "$RWD/$f"
done < <(tail -n +2 "$TABLE" | cut -f2 | sort -u)
reworded_ids=""
while IFS= read -r line; do
  [ -n "$line" ] || continue
  rid="${line%% ==> *}"
  spans="${line#* ==> }"
  old="${spans%% ==> *}"
  new="${spans#* ==> }"
  reworded_ids="$reworded_ids$rid"$'\n'
  rfile="$(awk -F'\t' -v id="$rid" '$1 == id { print $2 }' "$TABLE")"
  if [ -z "$rfile" ] || [ -z "$old" ] || [ "$old" = "$new" ]; then
    fail "S1298/reworded-$rid — no such row, or the rewording is empty or changes nothing"
    continue
  fi
  if once "$old" "$new" < "$RWD/$rfile" > "$RWD/$rfile.once"; then
    mv "$RWD/$rfile.once" "$RWD/$rfile"
  else
    rm -f "$RWD/$rfile.once"
    fail "S1298/reworded-$rid — '$old' does not occur exactly once in $rfile"
  fi
done < "$SANDBOX/rewordings.txt"
[ "$(printf '%s' "$reworded_ids")" = "$table_ids" ] || fail "S1298/reworded — the rewordings are not one per table row, in the table's order"

cr "$CR" check --root "$RWD"
if [ "$status" -ne 0 ]; then
  fail "S1298/reworded-check — $(printf '%s\n' "$err" | grep -c '^critical-rules: ') of $EXPECTED_ROWS rows refuse their reworded copy (exit $status): $err"
else
  [ "$out" = "critical-rules: $EXPECTED_ROWS rows hold" ] || fail "S1298/reworded-check — stdout is '$out'"
fi
cr "$CR" controls --root "$RWD"
[ "$status" -eq 0 ] || fail "S1298/reworded-controls — a control fails on the reworded copies (exit $status): $err"

# --- Scratch arms: a small root and tables with one defect each, each with its accepting twin ------

SC="$SANDBOX/scratch"
mkdir -p "$SC"
FENCE='```'
# shellcheck disable=SC2016 # literal backticks and asterisks of the scratch document
printf '%s\n' \
  '# Title' '' \
  '## Alpha' '' \
  'Assertions must be green on main; red there is a finding.' \
  'Never merge without review.' '' \
  'Wrapped text that' \
  'breaks across two lines.' '' \
  'Twin line one.' '' \
  'Twin line two.' '' \
  '## Beta' '' \
  'The beta text says: always run the check.' \
  'Run `adopt.sh` and **never** repair.' '' \
  '### Beta detail' '' \
  'Beta detail text: keep the tree clean.' '' \
  '## Gamma' '' \
  "$FENCE"bash \
  '## not a heading' \
  "$FENCE" \
  'gamma tail: after the fence.' '' \
  '## Delta' '' \
  'Always check first. Always check again.' > "$SC/doc.md"
printf '%s\n' '## Alpha' '' 'same text' '' '## Alpha' '' 'same text' > "$SC/dup.md"

HEADER=$'id\tfile\tanchor\tpattern\tflip_from\tflip_to\teffect'
EFF='scratch effect'
trow() { printf '%s\t%s\t%s\t%s\t%s\t%s\t%s' "$@"; }
BASE="$HEADER
$(trow a.1 doc.md 'h:## Alpha' 'assertions must be green on main; red there is a finding' 'must be green' 'may be red' "$EFF")
$(trow a.2 doc.md 'p:Never merge' 'never merge without review' 'Never merge' 'Always merge' a2effect)
$(trow a.3 doc.md 'p:Wrapped text' 'wrapped text that breaks across two lines' 'two lines' 'one line' "$EFF")
$(trow b.1 doc.md 'h:## Beta' 'keep the tree clean' 'keep the tree clean' 'leave the tree dirty' "$EFF")
$(trow b.2 doc.md 'h:## Beta' 'run adopt\.sh and never repair' 'never repair' 'always repair' "$EFF")
$(trow g.1 doc.md 'h:## Gamma' 'gamma tail: after the fence' 'after the fence' 'before the fence' "$EFF")
$(trow d.1 doc.md 'h:## Delta' 'always check first' 'check first' 'check never' "$EFF")"
BASE_ROWS=7

# swap <text> <old> <new>: the text with <old> replaced by <new>; <old> must occur exactly once.
swap() {
  local res
  if ! res="$(printf '%s' "$1" | once "$2" "$3")"; then
    fail "S1298/harness — '$2' does not occur exactly once in the text it edits"
  fi
  printf '%s\n' "$res"
}
# put <name> <table text>: writes a table; sets T.
put() { T="$SANDBOX/$1.tsv"; printf '%s\n' "$2" > "$T"; }
# crs <script> <command>: runs it on the scratch root and table T.
crs() { cr "$1" "$2" --root "$SC" --table "$T"; }

# twin: the base table is accepted by check and by controls, and listed with its spans.
twin() {
  put "base-$1" "$BASE"
  crs "$CR" check
  [ "$status" -eq 0 ] || fail "S1298/$1-twin-check — the accepting twin is refused (exit $status): $err"
  [ "$out" = "critical-rules: $BASE_ROWS rows hold" ] || fail "S1298/$1-twin-check — stdout is '$out'"
  crs "$CR" controls
  [ "$status" -eq 0 ] || fail "S1298/$1-twin-controls — the accepting twin fails its controls (exit $status): $err"
}
# refused <arm> <command> <row id> <needle>: the table T is refused, naming the row and the reason.
refused() {
  local arm="$1" cmd="$2" rid="$3" needle="$4"
  crs "$CR" "$cmd"
  if [ "$status" -eq 0 ]; then fail "S1298/$arm — not refused (exit 0): $out"; return; fi
  has "$err" "critical-rules: $rid: " || fail "S1298/$arm — stderr does not name row $rid: $err"
  has "$err" "$needle" || fail "S1298/$arm — stderr lacks '$needle': $err"
}

twin base
crs "$CR" list
[ "$(printf '%s\n' "$out" | grep -c .)" -eq "$BASE_ROWS" ] || fail "S1298/base-list — expected $BASE_ROWS lines: $out"
first="$(printf '%s\n' "$out" | head -n 1)"
want="$(printf 'a.1\tdoc.md\tassertions must be green on main; red there is a finding\tassertions may be red on main; red there is a finding')"
[ "$first" = "$want" ] || fail "S1298/base-list — first line is '$first', expected '$want'"

# check: a row whose pattern, anchor, flip or file is wrong is named by its id.
put r1 "$(swap "$BASE" 'assertions must be green on main; red there is a finding' 'assertions must be red on main')"
refused 1-pattern-matches-nothing check a.1 'pattern does not match the section'
crs "$CR" list
has "$out" "$(printf 'a.1\tdoc.md\tNO MATCH\tNO MATCH')" || fail "S1298/1-list-shows-NO-MATCH — a row that matches nothing is not listed as NO MATCH: $out"
twin 1-pattern-matches-nothing
put r2 "$(swap "$BASE" 'h:## Alpha' 'h:## Alfa')"
refused 2-heading-renamed check a.1 'section not found'
twin 2-heading-renamed
put r3 "$(swap "$BASE" $'a.1\tdoc.md' $'a.1\tdup.md')"
refused 3-two-headings-with-the-same-text check a.1 'ambiguous anchor'
twin 3-two-headings-with-the-same-text
put r3b "$(swap "$BASE" 'p:Never merge' 'p:Twin line')"
refused 3b-two-lines-with-the-same-prefix check a.2 'ambiguous anchor'
twin 3b-two-lines-with-the-same-prefix
put r4 "$(swap "$BASE" 'assertions must be green on main; red there is a finding' 'the beta text says: always run the check')"
refused 4a-text-of-the-next-section check a.1 'pattern does not match the section'
twin 4a-text-of-the-next-section
put r4b "$(swap "$BASE" 'never merge without review' 'twin line one')"
refused 4b-text-of-the-next-paragraph check a.2 'pattern does not match the section'
twin 4b-text-of-the-next-paragraph
put r5 "$BASE
$(trow a.1 doc.md 'h:## Alpha' 'assertions must be green on main; red there is a finding' 'must be green' 'may be red' "$EFF")"
refused 5-duplicate-row-id check a.1 'duplicate row id'
twin 5-duplicate-row-id
put r6 "$(swap "$BASE" 'assertions must be green on main; red there is a finding' 'x*')"
refused 6-pattern-matches-the-empty-string check a.1 'pattern matches the empty string'
twin 6-pattern-matches-the-empty-string
put r7 "$(swap "$BASE" $'\tmust be green\tmay be red\t' $'\t\tmay be red\t')"
refused 7-empty-flip-from check a.1 'empty flip_from'
twin 7-empty-flip-from
put r8 "$(swap "$BASE" $'\tmust be green\tmay be red\t' $'\tmust be red\tmay be green\t')"
refused 8-flip-from-absent check a.1 'flip_from occurs 0 times'
twin 8-flip-from-absent
put r9 "$(swap "$BASE" $'\tmust be green\tmay be red\t' $'\te\tmay be red\t')"
refused 9-flip-from-occurs-twice check a.1 'expected exactly once'
twin 9-flip-from-occurs-twice
put r9b "$(swap "$BASE" $'\tmust be green\tmay be red\t' $'\tmust be green\tmust be green\t')"
refused 9b-flip-to-equals-flip-from check a.1 'flip_to equals flip_from'
twin 9b-flip-to-equals-flip-from
put r12 "$(swap "$BASE" $'a.1\tdoc.md' $'a.1\tnofile.md')"
refused 12-file-missing check a.1 'file not readable'
twin 12-file-missing
put r13 "$(swap "$BASE" $'\ta2effect' $'\t')"
refused 13-empty-effect check a.2 'empty effect'
twin 13-empty-effect

# The table itself: a row with six columns, a wrong header, no rows.
put r10 "$(swap "$BASE" $'\tNever merge\tAlways merge\ta2effect' $'\tNever merge\ta2effect')"
crs "$CR" check
{ [ "$status" -eq 2 ] && has "$err" 'expected 7 tab-separated columns, found 6'; } || fail "S1298/10-six-columns — exit $status, stderr: $err"
twin 10-six-columns
put r11 "$(swap "$BASE" $'id\tfile' $'name\tfile')"
crs "$CR" check
{ [ "$status" -eq 2 ] && has "$err" 'the header line must be the seven columns'; } || fail "S1298/11-wrong-header — exit $status, stderr: $err"
twin 11-wrong-header
put r14 "$HEADER"
refused 14-no-rows check table 'the table has no rows'
twin 14-no-rows

# controls: each control fails by row id, on a table that check accepts.
# (a) a pattern that matches in two places survives the deletion of one of them.
put c1 "$(swap "$BASE" 'always check first' 'always check (first|again)')"
crs "$CR" check
[ "$status" -eq 0 ] || fail "S1298/c1-check — check should accept a pattern that matches twice (control (a) refuses it): $err"
refused c1-pattern-matches-in-two-places controls d.1 'control (a) deletion'
twin c1-pattern-matches-in-two-places
# (c) a pattern that the reversed sentence still satisfies.
put c2 "$(swap "$BASE" 'assertions must be green on main; red there is a finding' 'assertions .{0,20}(green|red) on main')"
crs "$CR" check
[ "$status" -eq 0 ] || fail "S1298/c2-check — check should accept a loose pattern (control (c) refuses it): $err"
refused c2-reversal-still-satisfies-the-pattern controls a.1 'control (c) reversal'
twin c2-reversal-still-satisfies-the-pattern
# (d) the refusals are shown on the table's own first row, each by its message.
put c4 "$BASE"
crs "$CR" controls
has "$out" '(d) refusals shown' || fail "S1298/c4-controls — the (d) refusals are not reported as shown: $out"

# --- Mutants of the checker: one changed line each, and the arm that must catch it ------------------

# mutant <name> <old> <new>: writes $SANDBOX/mut-<name>.py with <old> replaced once; sets M.
mutant() {
  local name="$1" old="$2" new="$3"
  M="$SANDBOX/mut-$name.py"
  once "$old" "$new" < "$CR" > "$M" || fail "S1298/mutant-$name — the line to change does not occur exactly once in critical-rules.py"
}
# survives_refused <name> <command> <needle> <table>: the original refuses the table with the needle (the
# arm above); the mutant must not, else it survives.
survives_refused() {
  put "m-$1" "$4"
  crs "$M" "$2"
  if [ "$status" -ne 0 ] && has "$err" "$3"; then fail "S1298/mutant-$1 — survives: the arm no longer fails on the mutant"; fi
}
# survives_accepted <name> <command> <needle> <table>: the original accepts the table; the mutant must
# refuse it with the needle (a crashed mutant does not count as caught).
survives_accepted() {
  put "m-$1" "$4"
  crs "$M" "$2"
  if [ "$status" -eq 0 ] || ! has "$err" "$3"; then fail "S1298/mutant-$1 — survives: the mutant still accepts the table, or fails for another reason (exit $status): $err"; fi
}
# runs <name>: the mutant is a working checker, it accepts the base table.
runs() { put "m-$1-base" "$BASE"; crs "$M" check; [ "$status" -eq 0 ] || fail "S1298/mutant-$1 — the mutant does not run on the base table (exit $status): $err"; }

# control (a) disabled: only the arm with a pattern matching twice catches it.
mutant a '    if pattern.search(cut):' '    if False:'
runs a
survives_refused a controls 'control (a) deletion' "$(cat "$SANDBOX/c1.tsv")"
# control (c) disabled: only the arm with a loose pattern catches it.
mutant c '        if pattern.search(flipped):' '        if False:'
runs c
survives_refused c controls 'control (c) reversal' "$(cat "$SANDBOX/c2.tsv")"
# control (b) broken, a silent re-anchor on the first line: controls on the base table catch it.
mutant b '    if not hits:' '    if not hits and hits.append(0):'
survives_accepted b controls 'control (b) anchor removal' "$BASE"
# a heading section that runs to the end of the file: the text of the next section matches.
mutant scope $'        while end < len(lines) and not (end in levels and levels[end] <= levels[start]):' $'        while end < len(lines):'
runs scope
survives_refused scope check 'pattern does not match the section' "$(cat "$SANDBOX/r4.tsv")"
# a paragraph that runs over a blank line: the text of the next paragraph matches.
mutant paragraph 'lines[end].strip() and not HEADING' 'True and not HEADING'
runs paragraph
survives_refused paragraph check 'pattern does not match the section' "$(cat "$SANDBOX/r4b.tsv")"
# a fenced "## ..." line read as a heading: the section of "## Gamma" ends early.
mutant fence $'        if fence is None:\n            found = HEADING.match(line)' $'        if True:\n            found = HEADING.match(line)'
survives_accepted fence check 'g.1: pattern does not match the section' "$BASE"

test_done

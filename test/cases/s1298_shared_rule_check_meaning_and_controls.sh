#!/usr/bin/env bash
# S1298 — the shared rule check: 39 table rows hold the meaning of the rules that no other test guards, each row fails on its own reversal, and no row passes vacuously (#1022 AC1, AC3, AC11; A134 D7b, D14)
# Covers: F32
#
# Seam: test/fixtures/critical-rules.py check | controls | list (exit status, stdout, stderr) on the real
# tree and, with --root and --table, on scratch roots and scratch tables built here. Each refusal arm
# is paired with its accepting twin (the unchanged base table), so a checker that refuses everything
# fails too. The mutant arms copy the checker, change one line (asserted to occur exactly once) and
# require that the arm which targets that line stops holding on the copy.
#
# The live arms assert only the checker's exit status and output on the real tree: no line here finds
# or replaces a span of a live file (A134 D14 item 6). That the rows tolerate a rewording of their free
# text is control (e), which the checker generates from each live match at run time.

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
# yields "new" with its quotes, not new), and its substitution is quadratic in the length of the text.
# It edits only the scratch tables and the checker copies of this case, never a live file.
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
HEADER=$'id\tfile\tanchor\tpattern\tflip_term\tflip_to\teffect'
[ "$(head -n 1 "$TABLE")" = "$HEADER" ] || fail "S1298/table — the header line is not: id, file, anchor, pattern, flip_term, flip_to, effect (tab-separated)"
cr "$CR" check
[ "$status" -eq 0 ] || fail "S1298/live-check — exit $status, expected 0: $err"
[ "$out" = "critical-rules: $EXPECTED_ROWS rows hold" ] || fail "S1298/live-check — stdout is '$out', expected 'critical-rules: $EXPECTED_ROWS rows hold'"

cr "$CR" controls
[ "$status" -eq 0 ] || fail "S1298/live-controls — exit $status, expected 0: $err"
has "$out" '(a) (b) (c) (e) each' || fail "S1298/live-controls — the success line does not name controls (a) (b) (c) (e): $out"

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
# Each listed span shows at least two key terms in brackets, and the span after the flip differs from it.
unbracketed="$(printf '%s\n' "$list_out" | awk -F'\t' '{ span = $3; n = gsub(/\[/, "", span); if (n < 2 || $4 == $3 || $4 ~ /^NO /) printf "%s ", $1 }')"
[ -z "$unbracketed" ] || fail "S1298/live-list — rows without two bracketed key terms or without a flipped span: $unbracketed"

# --- Scratch arms: a small root and tables with one defect each, each with its accepting twin ------

SC="$SANDBOX/scratch"
mkdir -p "$SC"
FENCE='```'
CURLY=$'\xe2\x80\x99' # U+2019, the curly apostrophe, as UTF-8 bytes (bash 3.2 has no \u)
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
  'Always check first. Always check again.' '' \
  '## Epsilon' '' \
  "Agents don${CURLY}t skip the gate." > "$SC/doc.md"
printf '%s\n' '## Alpha' '' 'same text' '' '## Alpha' '' 'same text' > "$SC/dup.md"

EFF='scratch effect'
trow() { printf '%s\t%s\t%s\t%s\t%s\t%s\t%s' "$@"; }
BASE="$HEADER
$(trow a.1 doc.md 'h:## Alpha' '(assertions)\W{1,3}(must be green).{0,6}(main)' 2 'may be red' "$EFF")
$(trow a.2 doc.md 'p:Never merge' '(never merge)\W{1,3}(without review)' 1 'always merge' a2effect)
$(trow a.3 doc.md 'p:Wrapped text' '(wrapped text).{0,8}(breaks across)\W{1,3}(two lines)' 3 'one line' "$EFF")
$(trow b.1 doc.md 'h:## Beta' '(keep)\W{1,3}(the tree clean)' 1 'leave' "$EFF")
$(trow b.2 doc.md 'h:## Beta' '(run adopt\.sh).{0,5}(never repair)' 2 'always repair' "$EFF")
$(trow g.1 doc.md 'h:## Gamma' '(gamma tail)\W{1,3}(after the fence)' 2 'before the fence' "$EFF")
$(trow d.1 doc.md 'h:## Delta' '(always check)\W{1,3}(first)' 2 'never' "$EFF")
$(trow e.1 doc.md 'h:## Epsilon' '(agents don.t skip)\W{1,3}(the gate)' 1 'agents may skip' "$EFF")"
BASE_ROWS=8
A1_PATTERN='(assertions)\W{1,3}(must be green).{0,6}(main)'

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
# accepted_by_check <arm>: check accepts the table T (so only a control can refuse it).
accepted_by_check() {
  crs "$CR" check
  [ "$status" -eq 0 ] || fail "S1298/$1-check — check should accept this table (only a control refuses it): $err"
}

twin base
crs "$CR" list
[ "$(printf '%s\n' "$out" | grep -c .)" -eq "$BASE_ROWS" ] || fail "S1298/base-list — expected $BASE_ROWS lines: $out"
first="$(printf '%s\n' "$out" | head -n 1)"
want="$(printf 'a.1\tdoc.md\t[assertions] [must be green] on [main]\t[assertions] [may be red] on [main]')"
[ "$first" = "$want" ] || fail "S1298/base-list — first line is '$first', expected '$want'"

# check: a row whose pattern, anchor, flip or file is wrong is named by its id.
put r1 "$(swap "$BASE" "$A1_PATTERN" '(assertions)\W{1,3}(must be red)')"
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
put r4 "$(swap "$BASE" "$A1_PATTERN" '(the beta text says)\W{1,3}(always run the check)')"
refused 4a-text-of-the-next-section check a.1 'pattern does not match the section'
twin 4a-text-of-the-next-section
put r4b "$(swap "$BASE" '(never merge)\W{1,3}(without review)' '(twin line)\W{1,3}(one)')"
refused 4b-text-of-the-next-paragraph check a.2 'pattern does not match the section'
twin 4b-text-of-the-next-paragraph
put r5 "$BASE
$(trow a.1 doc.md 'h:## Alpha' "$A1_PATTERN" 2 'may be red' "$EFF")"
refused 5-duplicate-row-id check a.1 'duplicate row id'
twin 5-duplicate-row-id
put r6 "$(swap "$BASE" "$A1_PATTERN" 'x*')"
refused 6-pattern-matches-the-empty-string check a.1 'pattern matches the empty string'
twin 6-pattern-matches-the-empty-string
put r12 "$(swap "$BASE" $'a.1\tdoc.md' $'a.1\tnofile.md')"
refused 12-file-missing check a.1 'file not readable'
twin 12-file-missing
put r13 "$(swap "$BASE" $'\ta2effect' $'\t')"
refused 13-empty-effect check a.2 'empty effect'
twin 13-empty-effect

# Key terms (A134 D14 items 1 and 3): at least two capturing groups; the flip names one of them and
# changes what it matched.
put k1 "$(swap "$BASE" "$A1_PATTERN" '(assertions must be green on main)')"
refused k1-one-key-term check a.1 'fewer than two key terms'
twin k1-one-key-term
put k1b "$(swap "$BASE" "$A1_PATTERN" '(assertions)\W{1,3}(?:must be green).{0,6}main')"
refused k1b-one-capturing-group-beside-a-non-capturing-one check a.1 'fewer than two key terms'
twin k1b-one-capturing-group-beside-a-non-capturing-one
put k1c "$(swap "$BASE" "$A1_PATTERN" 'assertions\W{1,3}must be green.{0,6}main')"
refused k1c-no-key-term check a.1 'fewer than two key terms'
twin k1c-no-key-term
put k2 "$(swap "$BASE" $'\t2\tmay be red\t' $'\t4\tmay be red\t')"
refused k2-flip-term-past-the-last-group check a.1 'flip_term names no key term'
twin k2-flip-term-past-the-last-group
put k2b "$(swap "$BASE" $'\t2\tmay be red\t' $'\t0\tmay be red\t')"
refused k2b-flip-term-zero check a.1 'flip_term names no key term'
twin k2b-flip-term-zero
put k2c "$(swap "$BASE" $'\t2\tmay be red\t' $'\ttwo\tmay be red\t')"
refused k2c-flip-term-not-a-number check a.1 'flip_term names no key term'
twin k2c-flip-term-not-a-number
put k3 "$(swap "$BASE" $'\t2\tmay be red\t' $'\t2\tMust Be  Green\t')"
refused k3-flip-to-equals-the-key-term check a.1 'flip_to equals the key term'
twin k3-flip-to-equals-the-key-term

# The negation rule (A134 D14 item 2): a negation word in the free text is refused by check; the same
# word inside a key term (the base rows a.2 and e.1, the twins) is accepted.
put n1 "$(swap "$BASE" '(never merge)\W{1,3}(without review)' '(never)\W{1,3}(merge).{0,10}(review)')"
refused n1-without-in-the-free-text check a.2 "negation word 'without' outside the key terms"
twin n1-without-in-the-free-text
put n2 "$(swap "$BASE" '(agents don.t skip)\W{1,3}(the gate)' '(agents).{0,8}(skip the gate)')"
refused n2-curly-nt-in-the-free-text check e.1 "negation word 'don${CURLY}t' outside the key terms"
twin n2-curly-nt-in-the-free-text
put n3 "$(swap "$BASE" '(run adopt\.sh).{0,5}(never repair)' '(run adopt\.sh).{0,11}(repair)')"
refused n3-never-in-the-free-text check b.2 "negation word 'never' outside the key terms"
twin n3-never-in-the-free-text

# The table itself: a row with six columns, a wrong header, no rows.
put r10 "$(swap "$BASE" $'\t1\talways merge\ta2effect' $'\t1\ta2effect')"
crs "$CR" check
{ [ "$status" -eq 2 ] && has "$err" 'expected 7 tab-separated columns, found 6'; } || fail "S1298/10-six-columns — exit $status, stderr: $err"
twin 10-six-columns
put r11 "$(swap "$BASE" $'id\tfile' $'name\tfile')"
crs "$CR" check
{ [ "$status" -eq 2 ] && has "$err" 'the header line must be the seven columns'; } || fail "S1298/11-wrong-header — exit $status, stderr: $err"
twin 11-wrong-header
put r11b "$(swap "$BASE" $'\tflip_term\t' $'\tflip_from\t')"
crs "$CR" check
{ [ "$status" -eq 2 ] && has "$err" 'the header line must be the seven columns'; } || fail "S1298/11b-old-flip-from-header — exit $status, stderr: $err"
twin 11b-old-flip-from-header
put r14 "$HEADER"
refused 14-no-rows check table 'the table has no rows'
twin 14-no-rows

# controls: each control fails by row id, on a table that check accepts.
# (a) a pattern that matches in two places survives the deletion of one of them.
put c1 "$(swap "$BASE" '(always check)\W{1,3}(first)' '(always check)\W{1,3}(first|again)')"
accepted_by_check c1
refused c1-pattern-matches-in-two-places controls d.1 'control (a) deletion'
twin c1-pattern-matches-in-two-places
# (c) a key term that the reversed text still satisfies.
put c2 "$(swap "$BASE" "$A1_PATTERN" '(assertions)\W{1,3}((?:must|may) be (?:green|red)).{0,6}(main)')"
accepted_by_check c2
refused c2-reversal-still-satisfies-the-pattern controls a.1 'control (c) reversal'
twin c2-reversal-still-satisfies-the-pattern
# (e) a word of the free text that the pattern pins outside its key terms.
put c5 "$(swap "$BASE" "$A1_PATTERN" '(assertions)\W{1,3}(must be green) on (main)')"
accepted_by_check c5
refused c5-literal-free-word controls a.1 "control (e) rewording: free word 'on'"
twin c5-literal-free-word
# (e) a punctuation mark of the free text that the pattern pins outside its key terms.
put c6 "$(swap "$BASE" '(gamma tail)\W{1,3}(after the fence)' '(gamma tail): (after the fence)')"
accepted_by_check c6
refused c6-literal-free-mark controls g.1 "control (e) rewording: free mark ':'"
twin c6-literal-free-mark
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
# control (c) disabled: only the arm with a loose key term catches it.
mutant c '        if not section_problems(row, pattern, flipped, reversed_text=True):' '        if False:'
runs c
survives_refused c controls 'control (c) reversal' "$(cat "$SANDBOX/c2.tsv")"
# control (e) disabled: only the arms with a pinned free word or mark catch it.
mutant e '        if failed:' '        if False:'
runs e
survives_refused e controls "control (e) rewording: free word 'on'" "$(cat "$SANDBOX/c5.tsv")"
survives_refused e-mark controls "control (e) rewording: free mark ':'" "$(cat "$SANDBOX/c6.tsv")"
# the negation rule disabled: only the arms with a negation word in the free text catch it.
mutant negation '        if is_negation(word):' '        if False:'
runs negation
survives_refused negation check 'outside the key terms' "$(cat "$SANDBOX/n1.tsv")"
survives_refused negation-nt check 'outside the key terms' "$(cat "$SANDBOX/n2.tsv")"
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

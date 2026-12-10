#!/usr/bin/env bash
# S991 — the refresh text of check-traceability.sh says the same in its three places, and its validation step is the text a reader approved: ./check-traceability.sh . always and ./check only where the project has one (#902 AC2; #977 AC3-AC5)
# Covers: F13
#
# Seam: the text of skills/write-spec/SKILL.md (whitespace-normalized,
# test/fixtures/pending-902-facts.py), Decision 7 and A91 addendum 1 of
# ARCHITECTURE.md, the ## v0.13.0 section of CHANGELOG.md and the header of
# templates/check-traceability.sh. The validation step that ends the refresh is
# not read for its meaning (A91 addendum 2): its truth turns on a condition, and a
# regex cannot tell a condition from its look-alikes. Each of its four units (the
# skill bullet, the two lines of the addendum, the ## v0.13.0 text from the cp
# command to the sentence that holds commit) is pinned as A41 pins the core rules:
# one SHA-256 of its whitespace-normalized text per row of
# test/fixtures/prose-pins-977.tsv, checked by test/fixtures/prose-pins-977.py.
# Each row stands for V1-V4 of A91 addendum 1 (D3) as the approving reader
# confirmed them in that text: V1 ./check-traceability.sh . with no condition,
# V2 ./check only under a condition that the project has a check, V3 fix what they
# name and commit, V4 no other command. Any other text is pin-mismatch (it prints
# the current text), a unit with no row or no locator hit is pin-missing, a row
# without a unit is pin-extra. A true edit is red until its row moves: the text and
# the row change in one commit and the Reviewer reads both diffs.
# Falsifiers: a unit differs from its row (an unconditional ./check, no
# ./check-traceability.sh ., a third command, any other wording); a ./ span other
# than ./check-traceability.sh . anywhere else in the refresh text (the skill's
# refresh bullet with its sub-bullets, the CHANGELOG paragraph), where the sweep
# refutes it lexically; the skill lacks the diff, the cp-and-chmod step, the pointer
# to the script's own header, the loss of local edits, what <guardrails> is, or the
# warning that a green project can be red after the refresh, and so does the
# CHANGELOG paragraph (where it never named the header); a command line of the skill
# is not the line in Decision 7 or in the ## v0.13.0 text; or the template header
# stops naming diff, cp, chmod +x and the loss of local edits. The CHANGELOG half
# reads ## v0.13.0 and is never skipped. Controls: each fact that holds is killed in
# a scratch text and must turn red; the pin check runs on copies (a whitespace
# rewrap passes; a one-character edit, a locator that finds nothing, a deleted row
# and an edited hash alone each fail by their own error name; an unconditional
# ./check added to each unit fails); an unconditional ./check or a third command
# added outside the unit turns the sweep red.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

facts="$TEST_REPO_ROOT/test/fixtures/pending-902-facts.py"
ws="$TEST_REPO_ROOT/skills/write-spec/SKILL.md"
arch="$TEST_REPO_ROOT/ARCHITECTURE.md"
chlog="$TEST_REPO_ROOT/CHANGELOG.md"
tpl="$TEST_REPO_ROOT/templates/check-traceability.sh"

# The clauses the refresh text already tells the adopter (#902 AC2, #977 AC5).
section_ok=1
missing="$(python3 -I "$facts" "$ws" ac2)" || { fail "S991 — the pending-marker section of write-spec was not found"; section_ok=0; }
[ -z "$missing" ] || fail "S991 — write-spec does not state: $(printf '%s' "$missing" | tr '\n' ' ')"
paragraph_ok=1
cmissing="$(python3 -I "$facts" "$chlog" ac5-changelog)" || { fail "S991 — the refresh paragraph of the v0.13.0 section of CHANGELOG.md was not found"; paragraph_ok=0; }
[ -z "$cmissing" ] || fail "S991 — the CHANGELOG refresh paragraph does not state: $(printf '%s' "$cmissing" | tr '\n' ' ')"

# Drift pin: each command line the skill states is the line in Decision 7 and,
# whitespace-normalized, in the ## v0.13.0 text, which wraps its cp line. The
# CHANGELOG half is never optional.
cmds="$(python3 -I "$facts" "$ws" commands 2>/dev/null)" || cmds=''
d7="$(awk '/^\*\*Decision 7: refreshing an adopter/ { on = 1 } on && /^\*\*Effect on this repository/ { exit } on' "$arch")"
[ -n "$d7" ] || fail "S991 — Decision 7 of ARCHITECTURE.md was not found"
v013="$(changelog_section "$chlog" '## v0.13.0' | tr '\n' ' ' | tr -s '[:space:]' ' ')"
[ -n "$v013" ] || fail "S991 — the ## v0.13.0 section of CHANGELOG.md was not found"
if [ -z "$cmds" ]; then
  fail "S991 — write-spec states neither the diff nor the cp command line, so no drift check is possible"
else
  while IFS= read -r line; do
    case "$d7" in
      *"$line"*) ;;
      *) fail "S991 — the skill's command line is not in Decision 7: $line" ;;
    esac
    case "$v013" in
      *"$line"*) ;;
      *) fail "S991 — the skill's command line is not in the CHANGELOG v0.13.0 section: $line" ;;
    esac
  done <<< "$cmds"
fi

# The validation step that ends the refresh, in each of the three places (four
# units: the addendum has two lines): each is the approved text, its row. The
# pin check names the unit and prints the current text when it is not.
pins="$TEST_REPO_ROOT/test/fixtures/prose-pins-977.py"
pinfiles=(--skill "$ws" --arch "$arch" --changelog "$chlog" --pins "$TEST_REPO_ROOT/test/fixtures/prose-pins-977.tsv")
errors="$(python3 -I "$pins" check --units validation "${pinfiles[@]}" 2>&1)"; rc=$?
case "$rc" in
  0) ;;
  1) while IFS= read -r line; do fail "S991 — $line"; done <<< "$errors" ;;
  *) fail "S991 — the pin check could not run (exit $rc): $errors" ;;
esac
controls="$(python3 -I "$pins" controls validation "${pinfiles[@]}" 2>&1)" || fail "S991 — the pin controls went the wrong way: $controls"

# AC3 for the whole refresh text, not only its validation step: outside the pinned
# unit no code span starts with ./ except ./check-traceability.sh . (an
# unconditional ./check or a third command elsewhere in the refresh bullet of the
# skill or in the CHANGELOG paragraph). A hit refutes; its controls add each.
sweep_text() { # <file> <refresh text> <label>
  local file="$1" place="$2" label="$3" out rc add
  out="$(python3 -I "$facts" "$file" sweep "$place" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ]; then
    fail "S991 — the refresh text of $label was not found: $out"
    return
  fi
  [ -z "$out" ] || fail "S991 — the refresh text of $label has a ./ command outside its validation step: $(printf '%s' "$out" | tr '\n' ' ')"
  for add in restore-check third-command; do
    [ -n "$(python3 -I "$facts" "$file" sweep "$place" --add "$add")" ] \
      || fail "S991 — adding '$add' to the refresh text of $label did not turn the sweep red"
  done
}
sweep_text "$ws" skill-refresh "write-spec"
sweep_text "$chlog" changelog-refresh "the CHANGELOG v0.13.0 refresh paragraph"

# The template header travels with the copy and still names the three actions.
header="$(sed -n '1,25p' "$tpl" | tr '\n' ' ' | tr -s '[:space:]' ' ' | tr '[:upper:]' '[:lower:]')"
for need in 'diff' 'cp that file' 'chmod +x' 'discards local edits'; do
  case "$header" in *"$need"*) ;; *) fail "S991 — the template header no longer says: $need" ;; esac
done

# Mutation controls on the clauses that hold: the skill's section, then the
# CHANGELOG paragraph (which never pointed to the header).
if [ "$section_ok" -eq 1 ]; then
  for name in r-diff-step r-cp-step r-diff-shows-local-edits r-cp-replaces r-header-pointer \
    r-discards-local-edits r-can-turn-red r-reads-stricter r-guardrails-defined; do
    case " $(printf '%s' "$missing" | tr '\n' ' ') " in *" $name "*) continue ;; esac
    killed="$(python3 -I "$facts" "$ws" ac2 --kill "$name")"
    case "$killed" in *"$name"*) ;; *) fail "S991 — killing '$name' in write-spec did not turn the check red" ;; esac
  done
fi
if [ "$paragraph_ok" -eq 1 ]; then
  for name in r-diff-step r-cp-step r-diff-shows-local-edits r-cp-replaces \
    r-discards-local-edits r-can-turn-red r-reads-stricter r-guardrails-defined; do
    case " $(printf '%s' "$cmissing" | tr '\n' ' ') " in *" $name "*) continue ;; esac
    killed="$(python3 -I "$facts" "$chlog" ac5-changelog --kill "$name")"
    case "$killed" in *"$name"*) ;; *) fail "S991 — killing '$name' in the CHANGELOG paragraph did not turn the check red" ;; esac
  done
fi

test_done

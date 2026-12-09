#!/usr/bin/env bash
# S991 — the refresh text of check-traceability.sh says the same in its three places, and its validation step runs ./check-traceability.sh . always and ./check only where the project has one (#902 AC2; #977 AC3-AC5)
# Covers: F13
#
# Seam: the text of skills/write-spec/SKILL.md (whitespace-normalized,
# test/fixtures/pending-902-facts.py), Decision 7 and A91 addendum 1 of
# ARCHITECTURE.md, the ## v0.13.0 section of CHANGELOG.md and the header of
# templates/check-traceability.sh. One classifier in the facts fixture decides
# which command of a validation step is given always and which only where the
# project has a check; it is conservative, so an unclear wording is red. The
# three places are judged by the facts V1-V4 of A91 addendum 1 (D3), never by
# the bytes of one wording: V1 ./check-traceability.sh . with no condition, V2
# ./check only under a condition that the project has a check, V3 fix what they
# name and commit, V4 no other code span. Falsifiers: a place lacks one of V1-V4
# (an unconditional ./check, no ./check-traceability.sh ., a third command); an
# unconditional ./check or a third ./ command anywhere else in the refresh bullet
# or the CHANGELOG paragraph (AC3 reads all the commands of those texts); the
# skill lacks the diff, the cp-and-chmod step, the pointer to the script's own
# header, the loss of local edits, what <guardrails> is, or the warning that a
# green project can be red after the refresh, and so does the CHANGELOG
# paragraph (where it never named the header); a command line of the skill is
# not the line in Decision 7 or in the ## v0.13.0 text; or the template header
# stops naming diff, cp, chmod +x and the loss of local edits. The CHANGELOG
# half reads ## v0.13.0 and is never skipped. Controls: each fact that holds is
# killed in a scratch text and must turn red, an unconditional ./check put back
# into each place must turn it red, and the classifier is run on wordings that
# keep V1-V4 and wordings that do not.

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
# units: the addendum has two lines): V1-V4, then the mutation controls.
step_ok=0
check_step() { # <place> <file> <label>; sets step_ok to 1 when V1-V4 all hold
  local place="$1" file="$2" label="$3" out rc gives vmiss pair kill expect killed
  step_ok=0
  out="$(python3 -I "$facts" "$file" vfacts "$place" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ]; then
    fail "S991 — the validation step of $label was not found: $out"
    return
  fi
  vmiss=" $(printf '%s' "$out" | tr '\n' ' ') "
  if [ -n "$out" ]; then
    gives="$(python3 -I "$facts" "$file" validation "$place" | tr '\t\n' '= ')"
    fail "S991 — the validation step in $label does not state: $(printf '%s' "$out" | tr '\n' ' ') (it gives: ${gives% })"
  else
    step_ok=1
  fi
  for pair in v1-script-always:v1-script-always v2-check-has-check:v2-check-has-check \
    v3-fix-and-commit:v3-fix-and-commit v4-no-other-command:v4-no-other-command \
    restore-check:v2-check-has-check; do
    kill="${pair%%:*}"
    expect="${pair#*:}"
    case "$vmiss" in *" $expect "*) continue ;; esac
    killed="$(python3 -I "$facts" "$file" vfacts "$place" --kill "$kill")"
    case " $(printf '%s' "$killed" | tr '\n' ' ') " in
      *" $expect "*) ;;
      *) fail "S991 — breaking '$kill' in the validation step of $label did not turn $expect red" ;;
    esac
  done
}
# AC3 for the whole refresh text, not only its validation step: once the step is
# right, no other code span that starts with ./ names a command a project may
# lack (an unconditional ./check or a third command elsewhere in the refresh
# bullet of the skill or in the CHANGELOG paragraph). Its controls add each.
sweep_text() { # <place> <file> <label>
  local place="$1" file="$2" label="$3" out rc kill
  out="$(python3 -I "$facts" "$file" sweep "$place" 2>&1)"; rc=$?
  if [ "$rc" -ne 0 ]; then
    fail "S991 — the refresh text of $label was not found: $out"
    return
  fi
  if [ -n "$out" ]; then
    fail "S991 — the refresh text of $label names a command a project may lack, with no condition: $(printf '%s' "$out" | tr '\t\n' '= ')"
    return
  fi
  for kill in restore-check v4-no-other-command; do
    [ -n "$(python3 -I "$facts" "$file" sweep "$place" --kill "$kill")" ] \
      || fail "S991 — breaking '$kill' in the refresh text of $label did not turn the sweep red"
  done
}
check_step skill "$ws" "write-spec"
[ "$step_ok" -eq 1 ] && sweep_text skill-refresh "$ws" "write-spec"
check_step step4 "$arch" "A91 addendum 1, step 4"
check_step note3 "$arch" "A91 addendum 1, release-note step (3)"
check_step changelog "$chlog" "the CHANGELOG v0.13.0 refresh text"
[ "$step_ok" -eq 1 ] && sweep_text changelog-refresh "$chlog" "the CHANGELOG v0.13.0 refresh paragraph"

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

# The classifier on wordings (the facts fixture, place "text"): five that keep
# V1-V4 in different shapes, then six that do not, each with the facts it must
# report as missing (name|facts missing|wording). An unclear wording is red,
# never green.
while IFS='|' read -r name lacks text; do
  got="$(python3 -I "$facts" - vfacts text <<< "$text" | tr '\n' ' ')"
  got="${got% }"
  [ "$got" = "$lacks" ] || fail "S991 — the classifier reads the wording '$name' as lacking [$got], expected [$lacks]"
done <<'WORDINGS'
draft||run `./check-traceability.sh .` from the project root, and `./check` as well if your project has one; fix what they name, and commit. A project that was green can be red after the refresh, because the current script reads stricter.
own-check||run `./check-traceability.sh .`. If your project has its own `./check`, run that too. Fix what they name, and commit.
too-when||run `./check-traceability.sh .`, and `./check` too, when the project has one; fix what they name, and commit.
parenthesis||Run `./check-traceability.sh .` (and `./check` if your project has one), fix what they name and commit.
midway||run `./check-traceability.sh .` and, if your project has one, `./check`; fix what they name and commit.
release-head|v1-script-always v2-check-has-check v4-no-other-command|run `./check`, fix what it names, and commit. A project that was green can be red after the refresh, because the current script reads stricter.
unconditional-beside|v2-check-has-check|run `./check-traceability.sh .` and `./check`, fix what they name, and commit.
other-condition|v2-check-has-check|run `./check-traceability.sh .`, and `./check` if the script fails; fix what they name, and commit.
script-conditional|v1-script-always|if your project has a check, run `./check-traceability.sh .` and `./check`, fix what they name, and commit.
third-command|v4-no-other-command|run `./check-traceability.sh .`, and `./check` as well if your project has one; run `./check-commit`; fix what they name, and commit.
no-commit|v3-fix-and-commit|run `./check-traceability.sh .`, and `./check` as well if your project has one; fix what they name.
WORDINGS
test_done

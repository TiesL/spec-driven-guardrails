#!/usr/bin/env bash
# S991 — write-spec states the refresh of check-traceability.sh, in the same command lines as the other copies (#902 AC2)
# Covers: F13
#
# Seam: the installed skills/write-spec/SKILL.md (whitespace-normalized text,
# test/fixtures/pending-902-facts.py), the Decision 7 text of ARCHITECTURE.md
# and the header of templates/check-traceability.sh. Falsifiers: the skill lacks
# the diff, the cp-and-chmod and the ./check steps, the pointer to the script's
# own header, the loss of local edits, or the warning that a green project can
# be red after the refresh; or a command line of the skill is not the line in
# Decision 7; or the header of the template stops naming diff, cp, chmod +x and
# the loss of local edits. The CHANGELOG line is added later by the
# orchestrator: it is compared only when an Unreleased entry carries it.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

facts="$TEST_REPO_ROOT/test/fixtures/pending-902-facts.py"
ws="$TEST_REPO_ROOT/skills/write-spec/SKILL.md"
arch="$TEST_REPO_ROOT/ARCHITECTURE.md"
tpl="$TEST_REPO_ROOT/templates/check-traceability.sh"

missing="$(python3 -I "$facts" "$ws" ac2)" || fail "S991 — the pending-marker section of write-spec was not found"
[ -z "$missing" ] || fail "S991 — write-spec does not state: $(printf '%s' "$missing" | tr '\n' ' ')"

# Drift pin: each command line the skill states is the line in Decision 7 and
# the header names the same three actions.
cmds="$(python3 -I "$facts" "$ws" commands 2>/dev/null)" || cmds=''
d7="$(awk '/^\*\*Decision 7: refreshing an adopter/ { on = 1 } on && /^\*\*Effect on this repository/ { exit } on' "$arch")"
[ -n "$d7" ] || fail "S991 — Decision 7 of ARCHITECTURE.md was not found"
if [ -z "$cmds" ]; then
  fail "S991 — write-spec states neither the diff nor the cp command line, so no drift check is possible"
else
  while IFS= read -r line; do
    case "$d7" in
      *"$line"*) ;;
      *) fail "S991 — the skill's command line is not in Decision 7: $line" ;;
    esac
  done <<< "$cmds"
  uncl="$(awk '/^## Unreleased/ { on = 1; next } on && /^## / { exit } on' "$TEST_REPO_ROOT/CHANGELOG.md")"
  case "$uncl" in
    *'cp <guardrails>/templates/check-traceability.sh'*)
      while IFS= read -r line; do
        case "$uncl" in
          *"$line"*) ;;
          *) fail "S991 — the skill's command line is not in the CHANGELOG Unreleased entry: $line" ;;
        esac
      done <<< "$cmds" ;;
  esac
fi
header="$(sed -n '1,25p' "$tpl" | tr '\n' ' ' | tr -s '[:space:]' ' ' | tr '[:upper:]' '[:lower:]')"
for need in 'diff' 'cp that file' 'chmod +x' 'discards local edits'; do
  case "$header" in *"$need"*) ;; *) fail "S991 — the template header no longer says: $need" ;; esac
done

# Mutation controls on the facts that hold.
for name in r-diff-step r-cp-step r-discards-local-edits r-can-turn-red; do
  case " $missing " in *"$name"*) continue ;; esac
  killed="$(python3 -I "$facts" "$ws" ac2 --kill "$name")"
  case "$killed" in *"$name"*) ;; *) fail "S991 — killing '$name' did not turn the check red" ;; esac
done
test_done

#!/usr/bin/env bash
# S1040 — the refresh steps the skill states run to their end in a project with no check (#977 AC1)
# Covers: F13
#
# Seam: the command line of an adopted scratch project (HOME redirected by the
# sandbox) that has no check, no check-commit and no workflow: the situation of
# the first adoption PR. The old copy is the last template before #760 (git
# show 871c875, byte-identical to the template at 870cb88, which a squash merge
# of the release would drop from main) written over the scaffold at mode 644.
# Only the commands the skill states run, in the stated order, with <guardrails>
# set to this clone: the diff line, the cp-and-chmod line (both read through
# test/fixtures/pending-902-facts.py), then the validation command that the
# approval of the skill's validation step declares (A91 addendum 2, D3): the
# script, ./check-traceability.sh ., which is given with no condition. ./check is
# given only under a condition that the project has one, and this project has
# none, so it is not run here (S1041 runs both). The declared command is not read
# out of the prose: the run counts only while the skill's validation unit is the
# text its row of test/fixtures/prose-pins-977.tsv pins, and only if the unit
# states both commands as code spans. Falsifiers: the unit differs from its row
# (pin-mismatch, pin-missing, pin-extra); the unit does not state a command; a
# command does not exist (exit 126 or 127); after the steps the copy differs
# from the template or is not executable; the script does not exit 0 with the
# no-Covers warning on the scaffold files, or does not exit 1 with the F2 line on
# the gap fixture of #760 AC1. Control: the old copy passes that gap fixture, so
# the fixture is the gap #760 closed.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

facts="$TEST_REPO_ROOT/test/fixtures/pending-902-facts.py"
pins="$TEST_REPO_ROOT/test/fixtures/prose-pins-977.py"
ws="$TEST_REPO_ROOT/skills/write-spec/SKILL.md"
tpl="$TEST_REPO_ROOT/templates/check-traceability.sh"
old_sha=871c875
script='./check-traceability.sh .'

sandbox_create
trap sandbox_destroy EXIT

# The gap fixture of #760 AC1: F2 is uncovered under a punctuated heading.
gap() {
  printf '### F1 — a\n### F2: b\n' > "$1/PRD.md"
  printf '### S1 — x\n**Covers:** F1\n' > "$1/TEST-SCENARIOS.md"
}

stale_project() {
  local p; p="$(fresh_project "$1")"
  adopt "$p"
  git -C "$TEST_REPO_ROOT" show "$old_sha:templates/check-traceability.sh" > "$p/check-traceability.sh" 2>/dev/null \
    || { fail "S1040 — the old template ($old_sha) cannot be read from this clone"; test_done; }
  chmod 644 "$p/check-traceability.sh"
  echo "$p"
}

cmds="$(python3 -I "$facts" "$ws" commands 2>&1)" || { fail "S1040 — write-spec states no refresh commands: $cmds"; test_done; }
# The declared validation command runs only while the skill's unit is its approved
# row, and only if the unit gives both commands as code spans.
errors="$(python3 -I "$pins" check --units refresh-validation/skill --skill "$ws" 2>&1)" \
  || { fail "S1040 — the validation step of write-spec is not the approved text, so the run below would prove nothing about it: $errors"; test_done; }
unit="$(python3 -I "$pins" unit refresh-validation/skill --skill "$ws" 2>&1)" \
  || { fail "S1040 — write-spec states no validation step: $unit"; test_done; }
tick='`'
for cmd in "$script" './check'; do
  case "$unit" in
    *"$tick$cmd$tick"*) ;;
    *) fail "S1040 — the validation step of write-spec does not give $tick$cmd$tick as a command: $unit" ;;
  esac
done
diff_cmd="$(printf '%s\n' "$cmds" | sed -n 1p)"
cp_cmd="$(printf '%s\n' "$cmds" | sed -n 2p)"
diff_cmd="${diff_cmd//<guardrails>/$TEST_REPO_ROOT}"
cp_cmd="${cp_cmd//<guardrails>/$TEST_REPO_ROOT}"

# Given: the project has the old copy, the scaffold files and no check, no
# check-commit and no workflow (adopt.sh scaffolds none of them without a check).
p="$(stale_project nocheck)"
for absent in check check-commit .github; do
  [ ! -e "$p/$absent" ] || fail "S1040 — the project has $absent, so it is not a project with no check"
done
[ -f "$p/PRD.md" ] && [ -f "$p/TEST-SCENARIOS.md" ] || fail "S1040 — adopt.sh left no PRD.md or TEST-SCENARIOS.md"
[ ! -x "$p/check-traceability.sh" ] || fail "S1040 — the old copy is executable before the steps"
cmp -s "$tpl" "$p/check-traceability.sh" && fail "S1040 — the old copy already equals the template"

# Control: the old copy passes the gap fixture. This holds before the change and
# is what #760 closed.
q="$(stale_project control)"
gap "$q"
chmod +x "$q/check-traceability.sh"
out="$(cd "$q" && ./check-traceability.sh . 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S1040 — the old copy no longer passes the gap fixture (exit $rc): $out"
assert_contains "S1040 — the old copy on the gap fixture" 'traceability: ok' "$out"

# The steps, in the stated order.
(cd "$p" && bash -c "$diff_cmd") >/dev/null 2>&1; rc=$?
[ "$rc" -eq 1 ] || fail "S1040 — the diff step exited $rc, expected 1 for a stale copy"
(cd "$p" && bash -c "$cp_cmd") >/dev/null 2>&1; rc=$?
[ "$rc" -eq 0 ] || fail "S1040 — the cp and chmod step exited $rc, expected 0"
cmp -s "$tpl" "$p/check-traceability.sh" || fail "S1040 — after the steps the copy differs from the template"
[ -x "$p/check-traceability.sh" ] || fail "S1040 — after the steps the copy is not executable"

# The validation command a project with no check can run: the script, always.
# $broken stops the later state once the command does not exist, so one cause is
# one failure.
broken=0
validate() { # <state> <expected exit> <expected text>
  local state="$1" want="$2" text="$3" out rc
  out="$(cd "$p" && bash -c "$script" 2>&1)"; rc=$?
  case "$rc" in
    126|127)
      fail "S1040 — the validation command '$script' exited $rc on the $state files of a project with no check: $out"
      broken=1
      return ;;
  esac
  [ "$rc" -eq "$want" ] || fail "S1040 — '$script' exited $rc on the $state files, expected $want: $out"
  assert_contains "S1040 — '$script' on the $state files" "$text" "$out"
}
validate scaffold 0 "doesn't carry any Covers: fields yet"
if [ "$broken" -eq 0 ]; then
  gap "$p"
  validate gap 1 'traceability: F2 has no scenario covering it'
fi
test_done

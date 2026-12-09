#!/usr/bin/env bash
# S1041 — the same refresh steps run to their end in a project that has a check, and report the same findings (#977 AC2)
# Covers: F13
#
# Seam: the command line of an adopted scratch project (HOME redirected by the
# sandbox), as in S1040, plus an executable check that runs
# ./check-traceability.sh ., created after adopt.sh so that no CI companion is
# scaffolded. The old copy is the last template before #760 (git show 871c875,
# byte-identical to the template at 870cb88) at mode 644. Every command the
# skill gives for a project with a check runs, in the stated order: the diff
# line, the cp-and-chmod line (test/fixtures/pending-902-facts.py), then both
# validation commands that the approval of the skill's validation step declares
# (A91 addendum 2, D3): the script, ./check-traceability.sh ., and ./check, which
# the step gives only where the project has one. They are not read out of the
# prose: the run counts only while the skill's validation unit is the text its row
# of test/fixtures/prose-pins-977.tsv pins, and only if the unit states both
# commands as code spans. Falsifiers: the unit differs from its row (pin-mismatch,
# pin-missing, pin-extra), or does not state the script command or ./check as a
# command; a command does not exist or exits another status than the finding
# needs: 0 with the no-Covers warning on the scaffold files, 0 with traceability:
# ok on a clean fixture, 1 with the F2 line on the gap fixture of #760 AC1. At the
# release head every assertion but the first holds, because check calls the
# script: the case is red only because the skill names no direct script command.
# Control: the old copy passes the gap fixture.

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

# The gap fixture of #760 AC1 (F2 uncovered under a punctuated heading) and a
# clean one (both IDs covered).
gap() {
  printf '### F1 — a\n### F2: b\n' > "$1/PRD.md"
  printf '### S1 — x\n**Covers:** F1\n' > "$1/TEST-SCENARIOS.md"
}
clean() {
  printf '### F1 — a\n### F2: b\n' > "$1/PRD.md"
  printf '### S1 — x\n**Covers:** F1, F2\n' > "$1/TEST-SCENARIOS.md"
}

stale_project() {
  local p; p="$(fresh_project "$1")"
  adopt "$p"
  git -C "$TEST_REPO_ROOT" show "$old_sha:templates/check-traceability.sh" > "$p/check-traceability.sh" 2>/dev/null \
    || { fail "S1041 — the old template ($old_sha) cannot be read from this clone"; test_done; }
  chmod 644 "$p/check-traceability.sh"
  echo "$p"
}

cmds="$(python3 -I "$facts" "$ws" commands 2>&1)" || { fail "S1041 — write-spec states no refresh commands: $cmds"; test_done; }
# The declared validation commands run only while the skill's unit is its approved
# row, and only if the unit gives both commands as code spans: the script, and
# ./check for a project that has one.
errors="$(python3 -I "$pins" check --units refresh-validation/skill --skill "$ws" 2>&1)" \
  || { fail "S1041 — the validation step of write-spec is not the approved text, so the run below would prove nothing about it: $errors"; test_done; }
unit="$(python3 -I "$pins" unit refresh-validation/skill --skill "$ws" 2>&1)" \
  || { fail "S1041 — write-spec states no validation step: $unit"; test_done; }
tick='`'
for cmd in "$script" './check'; do
  case "$unit" in
    *"$tick$cmd$tick"*) ;;
    *) fail "S1041 — the validation step of write-spec does not give $tick$cmd$tick as a command, so a project reads what the stricter script reports only through its own check: $unit" ;;
  esac
done
diff_cmd="$(printf '%s\n' "$cmds" | sed -n 1p)"
cp_cmd="$(printf '%s\n' "$cmds" | sed -n 2p)"
diff_cmd="${diff_cmd//<guardrails>/$TEST_REPO_ROOT}"
cp_cmd="${cp_cmd//<guardrails>/$TEST_REPO_ROOT}"

# Given: the AC1 project plus an executable check that calls the script. It
# comes after adopt.sh, so adopt.sh scaffolded no CI workflow and no companion.
p="$(stale_project withcheck)"
printf '#!/usr/bin/env bash\n./check-traceability.sh .\n' > "$p/check"
chmod +x "$p/check"
for absent in check-commit .github wait-for-ci.sh; do
  [ ! -e "$p/$absent" ] || fail "S1041 — the project has $absent, which adopt.sh scaffolds only around a check"
done
[ -f "$p/PRD.md" ] && [ -f "$p/TEST-SCENARIOS.md" ] || fail "S1041 — adopt.sh left no PRD.md or TEST-SCENARIOS.md"
cmp -s "$tpl" "$p/check-traceability.sh" && fail "S1041 — the old copy already equals the template"

# Control: the old copy passes the gap fixture, so the fixture is the gap #760 closed.
q="$(stale_project control)"
gap "$q"
chmod +x "$q/check-traceability.sh"
out="$(cd "$q" && ./check-traceability.sh . 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S1041 — the old copy no longer passes the gap fixture (exit $rc): $out"
assert_contains "S1041 — the old copy on the gap fixture" 'traceability: ok' "$out"

# The steps, in the stated order.
(cd "$p" && bash -c "$diff_cmd") >/dev/null 2>&1; rc=$?
[ "$rc" -eq 1 ] || fail "S1041 — the diff step exited $rc, expected 1 for a stale copy"
(cd "$p" && bash -c "$cp_cmd") >/dev/null 2>&1; rc=$?
[ "$rc" -eq 0 ] || fail "S1041 — the cp and chmod step exited $rc, expected 0"
cmp -s "$tpl" "$p/check-traceability.sh" || fail "S1041 — after the steps the copy differs from the template"
[ -x "$p/check-traceability.sh" ] || fail "S1041 — after the steps the copy is not executable"

# Both validation commands, on each state of the spec files.
validate() { # <state> <expected exit> <expected text>
  local state="$1" want="$2" text="$3" cmd out rc
  for cmd in "$script" './check'; do
    out="$(cd "$p" && bash -c "$cmd" 2>&1)"; rc=$?
    case "$rc" in
      126|127) fail "S1041 — the validation command '$cmd' exited $rc on the $state files: $out"; continue ;;
    esac
    [ "$rc" -eq "$want" ] || fail "S1041 — '$cmd' exited $rc on the $state files, expected $want: $out"
    assert_contains "S1041 — '$cmd' on the $state files" "$text" "$out"
  done
}
validate scaffold 0 "doesn't carry any Covers: fields yet"
clean "$p"
validate clean 0 'traceability: ok'
gap "$p"
validate gap 1 'traceability: F2 has no scenario covering it'
test_done

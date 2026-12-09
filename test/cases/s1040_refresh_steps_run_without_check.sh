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
# set to this clone: the diff line, the cp-and-chmod line, then each command of
# the validation step that test/fixtures/pending-902-facts.py classifies as
# always. A command it classifies as has-check is skipped: the project has no
# check. Falsifiers: a command does not exist (exit 126 or 127), for example an
# unconditional ./check; the step gives no command a project without check can
# run; after the steps the copy differs from the template or is not executable;
# the validation step does not exit 0 with the no-Covers warning on the scaffold
# files, or does not exit 1 with the F2 line on the gap fixture of #760 AC1.
# Control: the old copy passes that gap fixture, so the fixture is the gap #760
# closed.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

facts="$TEST_REPO_ROOT/test/fixtures/pending-902-facts.py"
ws="$TEST_REPO_ROOT/skills/write-spec/SKILL.md"
tpl="$TEST_REPO_ROOT/templates/check-traceability.sh"
old_sha=871c875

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
vcmds="$(python3 -I "$facts" "$ws" validation skill 2>&1)" || { fail "S1040 — write-spec states no validation step: $vcmds"; test_done; }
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

# The validation step: what a project with no check can run. $broken stops the
# later states once a command does not exist, so one cause is one failure.
broken=0
ran=0
validate() { # <state> <expected exit> <expected text>
  local state="$1" want="$2" text="$3" cmd status out rc
  while IFS=$'\t' read -r cmd status; do
    [ "$status" = always ] || continue
    ran=$((ran + 1))
    out="$(cd "$p" && bash -c "$cmd" 2>&1)"; rc=$?
    case "$rc" in
      126|127)
        fail "S1040 — the validation command '$cmd' exited $rc on the $state files of a project with no check: $out"
        broken=1
        continue ;;
    esac
    [ "$rc" -eq "$want" ] || fail "S1040 — '$cmd' exited $rc on the $state files, expected $want: $out"
    assert_contains "S1040 — '$cmd' on the $state files" "$text" "$out"
  done <<< "$vcmds"
}
validate scaffold 0 "doesn't carry any Covers: fields yet"
if [ "$broken" -eq 0 ]; then
  [ "$ran" -gt 0 ] || fail "S1040 — the validation step gives no command that a project with no check can run"
  gap "$p"
  validate gap 1 'traceability: F2 has no scenario covering it'
fi
test_done

#!/usr/bin/env bash
# S994 — with the project change the skill states, a commit with a valid marker passes the hook and strict ./check rejects it (#902 AC3; #1018 AC1)
# Covers: F13
#
# Seam: the real hooks/pre-commit installed by adopt.sh into an adopted scratch
# project (HOME redirected), driven by git commit; and the project's own
# check and check-commit. Before the change (check-commit runs ./check without
# arguments) the marker is rejected at commit time. After the change the skill
# states (check-commit execs ./check --no-tests --allow-pending; check accepts
# that order and forwards --allow-pending as the first argument) the commit
# passes with the marker warning, a non-empty CI still rejects it (an unset or
# an empty CI does not: the script tests -z "${CI:-}"), and strict
# ./check fails with the marker finding. Mutation controls, each must not be
# accepted: flag before --no-tests, flag forwarded after the path, check-commit
# not executable, and no check-commit at all (the hook has nothing to run, so
# the marker is not reported either: only a note until QA covers the heading).
# Falsifier for the text: the skill must state each of those clauses (S993).
# #1018 AC1: on this fixture the script, run directly with --allow-pending,
# accepts with CI unset, accepts with CI= and rejects with CI=true; the skill
# must state those three results (non-empty CI keeps it rejected, an empty CI
# counts as unset). The skill is read through the same facts as S990.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

facts="$TEST_REPO_ROOT/test/fixtures/pending-902-facts.py"
ws="$TEST_REPO_ROOT/skills/write-spec/SKILL.md"

# build <name> <check-commit body or -> <check body>: adopted project on a WIP
# branch with a valid marker staged.
build() {
  local name="$1" cc="$2" ck="$3" p
  p="$(fresh_project "$name")"
  adopt "$p"
  printf '### F1 — pending\n### F2 — other\n' > "$p/PRD.md"
  printf '### S1 — covers F2\n**Covers:** F2\n' > "$p/TEST-SCENARIOS.md"
  printf '#!/usr/bin/env bash\n%s\n' "$ck" > "$p/check"
  chmod +x "$p/check"
  if [ "$cc" != - ]; then
    printf '#!/usr/bin/env bash\n%s\n' "$cc" > "$p/check-commit"
    chmod +x "$p/check-commit"
  fi
  git -C "$p" add -A
  git -C "$p" -c core.hooksPath=/dev/null commit -q -m baseline || fail "S994/$name — baseline commit failed"
  git -C "$p" switch -q -c wip/902-scratch || fail "S994/$name — WIP branch"
  printf '### F1 — pending\n**Covered by:** pending (#902)\n### F2 — other\n' > "$p/PRD.md"
  git -C "$p" add PRD.md
  echo "$p"
}
try_commit() { # <project> [env assignment]: sets OUT and RC
  OUT="$(cd "$1" && env -u CI ${2:+"$2"} git commit -m pending 2>&1)"; RC=$?
}
strict='./check-traceability.sh .'
good_check='flag=""
if [ "${1:-}" = "--no-tests" ]; then
  shift
  if [ "${1:-}" = "--allow-pending" ]; then flag="--allow-pending"; shift; fi
fi
[ -d "${1:-.}" ] || { echo "check: directory does not exist: ${1:-}" >&2; exit 1; }
if [ -n "$flag" ]; then exec ./check-traceability.sh "$flag" "${1:-.}"; fi
exec ./check-traceability.sh "${1:-.}"'
after_path_check="${good_check//exec .\/check-traceability.sh \"\$flag\" \"\${1:-.}\"/exec ./check-traceability.sh \"\${1:-.}\" \"\$flag\"}"

# Before: own check-commit that runs ./check without arguments stays strict.
p="$(build before 'exec ./check' "$strict")"
try_commit "$p"
[ "$RC" -ne 0 ] || fail "S994/before — the marker was accepted by a check-commit that runs ./check without arguments: $OUT"
assert_contains "S994/before names the marker" '#902' "$OUT"

# After: the change the skill states.
p="$(build after 'exec ./check --no-tests --allow-pending' "$good_check")"
try_commit "$p" CI=
[ "$RC" -eq 0 ] || fail "S994/after — a commit with a valid marker was refused: $OUT"
assert_contains "S994/after warns about the marker" 'traceability: warning' "$OUT"
assert_contains "S994/after names the issue" '#902' "$OUT"
out="$(cd "$p" && env -u CI ./check 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail "S994/after — strict ./check accepted the marker: $out"
assert_contains "S994/after strict finding" '#902' "$out"
git -C "$p" reset -q --hard 2>/dev/null
p="$(build ci 'exec ./check --no-tests --allow-pending' "$good_check")"
try_commit "$p" CI=true
[ "$RC" -ne 0 ] || fail "S994/CI — a set CI accepted the marker at commit time: $OUT"

# #1018 AC1: the three states of CI on this fixture. Unset commits; the script
# run directly gives accepted (unset), accepted (empty), rejected (non-empty).
p="$(build unsetci 'exec ./check --no-tests --allow-pending' "$good_check")"
try_commit "$p"
[ "$RC" -eq 0 ] || fail "S994/unset CI — a commit with a valid marker was refused with CI unset: $OUT"
p="$(build states 'exec ./check --no-tests --allow-pending' "$good_check")"
ci_run() { OUT="$(cd "$p" && env -u CI "$@" ./check-traceability.sh --allow-pending . 2>&1)"; RC=$?; }
ci_run
[ "$RC" -eq 0 ] || fail "S994/states — --allow-pending refused the marker with CI unset: $OUT"
assert_contains "S994/states unset warns about the marker" 'traceability: warning' "$OUT"
ci_run CI=
[ "$RC" -eq 0 ] || fail "S994/states — --allow-pending refused the marker with CI= (an empty CI counts as unset): $OUT"
assert_contains "S994/states empty warns about the marker" 'traceability: warning' "$OUT"
ci_run CI=true
[ "$RC" -ne 0 ] || fail "S994/states — --allow-pending accepted the marker with CI=true: $OUT"
assert_contains "S994/states non-empty names the marker" '#902' "$OUT"
# The text states those results; each of the two CI clauses killed on its own is reported.
stated="$(python3 -I "$facts" "$ws" ci)" || fail "S994/text — the pending-marker section of write-spec was not found"
[ -z "$stated" ] || fail "S994/text — write-spec does not state the results the script gives for an unset, an empty and a non-empty CI: $(printf '%s' "$stated" | tr '\n' ' ')"
for name in a-ci-nonempty a-empty-ci-unset; do
  case " $stated " in *"$name"*) continue ;; esac
  killed="$(python3 -I "$facts" "$ws" ci --kill "$name")"
  case "$killed" in
    *"$name"*) ;;
    *) fail "S994/text — killing '$name' did not turn the check red" ;;
  esac
done

# Mutation controls.
p="$(build order 'exec ./check --allow-pending --no-tests' "$good_check")"
try_commit "$p"
[ "$RC" -ne 0 ] || fail "S994/order — --allow-pending before --no-tests was accepted: $OUT"
p="$(build afterpath 'exec ./check --no-tests --allow-pending' "$after_path_check")"
try_commit "$p"
[ "$RC" -ne 0 ] || fail "S994/afterpath — a flag forwarded after the path was accepted: $OUT"
p="$(build notexec 'exec ./check --no-tests --allow-pending' "$good_check")"
chmod -x "$p/check-commit"
try_commit "$p"
case "$OUT" in *'traceability: warning'*) fail "S994/notexec — a non-executable check-commit ran: $OUT" ;; esac
# No check-commit at all: the commit goes through and the marker is not reported.
p="$(build none - "$good_check")"
try_commit "$p"
[ "$RC" -eq 0 ] || fail "S994/none — a project without check-commit refused the commit: $OUT"
case "$OUT" in *'traceability:'*) fail "S994/none — the hook reported on the marker without a check-commit: $OUT" ;; esac
test_done

#!/usr/bin/env bash
# S994 — with the project change the skill states, a commit with a valid marker passes the hook and strict ./check rejects it (#902 AC3)
# Covers: F13
#
# Seam: the real hooks/pre-commit installed by adopt.sh into an adopted scratch
# project (HOME redirected), driven by git commit; and the project's own
# check and check-commit. Before the change (check-commit runs ./check without
# arguments) the marker is rejected at commit time. After the change the skill
# states (check-commit execs ./check --no-tests --allow-pending; check accepts
# that order and forwards --allow-pending as the first argument) the commit
# passes with the marker warning, a set CI still rejects it, and strict
# ./check fails with the marker finding. Mutation controls, each must not be
# accepted: flag before --no-tests, flag forwarded after the path, check-commit
# not executable, and no check-commit at all (the hook has nothing to run, so
# the marker is not reported either: only a note until QA covers the heading).
# Falsifier for the text: the skill must state each of those clauses (S993).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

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

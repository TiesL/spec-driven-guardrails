#!/usr/bin/env bash
# S995 — the pending-marker text change touches only the skill and the spec tails, and the repository stays green (#902 AC4)
# Covers: F13
#
# Seam: git diff --name-only against 530f1bd on the #902 branches, and the
# command lines ./check --no-tests . and ./check-traceability.sh . on this
# repository. Pin of behaviour that already holds before the skill edit: it
# stays green while the Developer edits the skill. The diff half applies only
# on a branch named for #902 (wip/902-..., feature/902-..., fix/902-...), so a
# later merge into the release branch does not turn it red.
# Falsifiers: another tracked file changed (PRD.md, a .sh outside test/cases,
# adopt.sh, check-commit, templates/); ./check --no-tests . is non-zero;
# check-traceability.sh does not print traceability: ok.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

base=530f1bd644f0c9a6a9bd12b8d158d2c25c78da3f
branch="$(git -C "$TEST_REPO_ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null)"
case "$branch" in
  wip/902-*|feature/902-*|fix/902-*)
    if git -C "$TEST_REPO_ROOT" cat-file -e "$base^{commit}" 2>/dev/null; then
      while IFS= read -r f; do
        case "$f" in
          skills/write-spec/SKILL.md|TEST-SCENARIOS.md) ;;
          test/cases/s99[0-5]_*.sh|test/fixtures/pending-902-*) ;;
          *) fail "S995 — the #902 diff touches a file outside the allowed set: $f" ;;
        esac
      done < <(git -C "$TEST_REPO_ROOT" diff --name-only "$base" HEAD)
    else
      fail "S995 — the base commit $base is not in this clone"
    fi ;;
esac

out="$(cd "$TEST_REPO_ROOT" && env -u CI CHECK_SKIP_SHELLCHECK=1 ./check --no-tests . 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S995 — ./check --no-tests . exited $rc: $(printf '%s' "$out" | tail -5)"
out="$(cd "$TEST_REPO_ROOT" && env -u CI ./check-traceability.sh . 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S995 — ./check-traceability.sh . exited $rc: $out"
assert_contains "S995 — traceability result" 'traceability: ok' "$out"
test_done

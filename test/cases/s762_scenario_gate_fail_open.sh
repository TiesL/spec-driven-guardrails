#!/usr/bin/env bash
# S762 — In yes mode the gate fails open: `link2-unchecked:` plus a warning, never `link2-new:`
# Covers: F13
#
# #767, AC8, A71 Module 3. Seam: scenario-gate.sh <project_dir> [<pr>]
# (Gate Interface).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

gate="$TEST_REPO_ROOT/skills/pre-merge-review/scenario-gate.sh"
[ -x "$gate" ] || { fail "scenario-gate.sh is missing"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
project="$(link2_project yes yes)"
printf '### S1 — one\n\n### S2 — new and uncovered\n' > "$project/TEST-SCENARIOS.md"
setup() {
  link2_state
  link2_pr 12 main
  printf '### S1 — one\n' > "$FAKE_LINK2/ts-main.md"
  printf '### S1 — one\n\n### S2 — new and uncovered\n' > "$FAKE_LINK2/ts-$LINK2_HEAD_SHA.md"
  link2_issues 1 '**Covers:** S1'
}
check_open() { # label path args...
  local label="$1" p="$2"
  shift 2
  out="$(PATH="$p" "$gate" "$project" "$@" 2>"$SANDBOX/err")"; status=$?
  err="$(cat "$SANDBOX/err")"
  [ "$status" -eq 0 ] || fail "S762/$label — exit $status, expected 0"
  assert_contains "S762/$label — link2-unchecked line" "link2-unchecked: " "$out"
  assert_contains "S762/$label — a warning on stderr" "warning" "$err"
  case "$out" in *link2-new:*) fail "S762/$label — a link2-new line despite the failure: [$out]" ;; esac
}

setup; check_open a "$(path_without_gh)" 12
setup; : > "$FAKE_LINK2/fail-issue-list"; check_open b "$fakebin:$PATH" 12
setup; : > "$FAKE_LINK2/fail-pr"; check_open c "$fakebin:$PATH" 12
setup; : > "$FAKE_LINK2/fail-ts-$LINK2_HEAD_SHA"; check_open d "$fakebin:$PATH" 12

# (e) no PR number: the no-PR line, then today's unsplit lines from the local file.
setup
out="$(PATH="$fakebin:$PATH" "$gate" "$project" 2>/dev/null)"; status=$?
[ "$status" -eq 0 ] || fail "S762/e — exit $status"
[ "$out" = 'link2-unchecked: no PR number, so PR-added IDs are unknown
S2 is covered by no issue (link 2)' ] || fail "S762/e — not the no-PR line then the unsplit lines: [$out]"

test_done

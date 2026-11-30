#!/usr/bin/env bash
# S763 — The merge guard refuses `gh pr merge` on `link2-new:`, warns and passes on `link2-unchecked:`, in a yes project
# Covers: F13
#
# #767, AC5, AC8, A71 Module 5. Seam: hooks/git-guardrails fed a Bash
# PreToolUse `gh pr merge 12` call (Guard Interface), with the real
# installed scenario-gate.sh behind it and a fake gh that carries a review
# marker for HEAD, so only the link-2 step decides.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

command -v jq >/dev/null 2>&1 || { fail "S763 — jq is needed by the fake gh"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
yes_p="$(link2_project yes yes)"
qr_no="$(link2_project qrno yes)"
write_adoption "$qr_no/WORKFLOW-ADOPTION.md" traceability-link-2 yes quality-review-before-merge no

setup() {
  link2_state
  link2_pr 12 main
  printf '### S1 — one\n\n### S2 — two\n' > "$FAKE_LINK2/ts-main.md"
  printf '### S1 — one\n\n### S2 — two\n\n### S753 — added by the PR\n' > "$FAKE_LINK2/ts-$LINK2_HEAD_SHA.md"
  link2_issues 1 '**Covers:** S1, S2'
}

merge() { # project [path] [command] -> $out, $status
  local input path="${2:-$fakebin:$PATH}" cmd="${3:-gh pr merge 12}"
  input='{"tool_name":"Bash","cwd":"'"$1"'","tool_input":{"command":"'"$cmd"'"}}'
  out="$(printf '%s' "$input" | PATH="$path" "$TEST_REPO_ROOT/hooks/git-guardrails" 2>&1)"
  status=$?
}

# (a) one PR-added uncovered ID: refused, naming the ID and the remedy.
setup
merge "$yes_p"
[ "$status" -eq 2 ] || fail "S763/a — expected a block (exit 2), got $status: $out"
assert_contains "S763/a — names the ID" "S753" "$out"
assert_contains "S763/a — names the apply script" "covers-apply.sh" "$out"
assert_contains "S763/a — names QA's report" "QA's" "$out"

# (b) only a pre-existing gap: through.
setup
printf '### S1 — one\n\n### S2 — two\n\n### S753 — at the base too\n' > "$FAKE_LINK2/ts-main.md"
merge "$yes_p"
[ "$status" -eq 0 ] || fail "S763/b — a pre-existing gap blocked (exit $status): $out"

# (c) the issue read fails: through, with the link-2 warning.
setup
: > "$FAKE_LINK2/fail-issue-list"
merge "$yes_p"
[ "$status" -eq 0 ] || fail "S763/c — a failed issue read blocked (exit $status): $out"
assert_contains "S763/c — link-2 warning" "link-2 check was unchecked" "$out"

# (d) no gh at all: through, with a warning.
setup
merge "$yes_p" "$(path_without_gh)"
[ "$status" -eq 0 ] || fail "S763/d — no gh blocked (exit $status): $out"
assert_contains "S763/d — a warning" "warning" "$out"

# (e) case (a) with the escape hatch: through.
setup
merge "$yes_p" "$fakebin:$PATH" "CLAUDE_WORKFLOW_MERGE_GUARD_OFF=1 gh pr merge 12"
[ "$status" -eq 0 ] || fail "S763/e — the escape hatch no longer passes (exit $status): $out"

# (f) case (a) in a project answering quality-review-before-merge no: through.
setup
merge "$qr_no"
[ "$status" -eq 0 ] || fail "S763/f — quality-review-before-merge no still blocked (exit $status): $out"

# (g) case (a) after an issue's Covers line names the ID: through.
setup
link2_issues 1 '**Covers:** S1, S2' 767 '## Related
**Covers:** F13, S753'
merge "$yes_p"
[ "$status" -eq 0 ] || fail "S763/g — a covered ID still blocked (exit $status): $out"

# A missing review marker still blocks as before.
setup
link2_issues 1 '**Covers:** S1, S2, S753'
: > "$FAKE_LINK2/no-review-marker"
merge "$yes_p"
[ "$status" -eq 2 ] || fail "S763 — a missing review marker no longer blocks (exit $status): $out"
assert_contains "S763 — still the review-marker message" "pre-merge-review" "$out"

test_done

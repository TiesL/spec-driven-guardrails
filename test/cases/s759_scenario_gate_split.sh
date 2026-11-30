#!/usr/bin/env bash
# S759 — With a PR number, the gate splits gaps into PR-added (`link2-new:`) and pre-existing (`link2-pre-existing:`) from the PR's head and base, not the local file
# Covers: F13
#
# #767, AC5, AC6, A71 Module 3. Seam: scenario-gate.sh <project_dir> <pr>
# (Gate Interface): exact stdout lines; the fake gh's call log.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

gate="$TEST_REPO_ROOT/skills/pre-merge-review/scenario-gate.sh"
[ -x "$gate" ] || { fail "S759 — scenario-gate.sh is missing"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
project="$(link2_project yes yes)"
printf '### S1 — one\n\n### S99 — only in the local checkout\n' > "$project/TEST-SCENARIOS.md"

setup() {
  link2_state
  link2_pr 12 main
  printf '# Scenarios\n\n### S1 — one\n\n### S2 — two\n\n### S3 — three\n\n### S6 — six\n' \
    > "$FAKE_LINK2/ts-main.md"
  printf '# Scenarios\n\n### S1 — one\n\n### S2 — two, re-worded\n\n### S4 — four\n\n### S5 — five\n\n### S3 — three, moved\n\n### S7 — six, renumbered\n' \
    > "$FAKE_LINK2/ts-$LINK2_HEAD_SHA.md"
  link2_issues \
    1 '## Related
**Covers:** F13, S1' \
    2 '## Related
**Covers:** S5' \
    3 '## Related
**Dekt:** S3' \
    4 'This mentions S4 only in running text.'
}

run_gate() {
  out="$(PATH="$fakebin:$PATH" "$gate" "$project" 12 2>"$SANDBOX/err")"
  status=$?
}

# 1. The split.
setup
run_gate
[ "$status" -eq 0 ] || fail "S759/1 — exit $status, expected 0"
expected='link2-new: S4 is added by PR #12 and covered by no issue (link 2)
link2-new: S7 is added by PR #12 and covered by no issue (link 2)
link2-pre-existing: S2 is covered by no issue (link 2)'
[ "$(printf '%s\n' "$out" | sort)" = "$(printf '%s\n' "$expected" | sort)" ] \
  || fail "S759/1 — stdout is not exactly the three expected lines: [$out]"
grep -q 'pulls/12' "$FAKE_LINK2/calls.log" || fail "S759/1 — no REST read of the PR"
grep -q "contents/TEST-SCENARIOS.md?ref=$LINK2_HEAD_SHA" "$FAKE_LINK2/calls.log" || fail "S759/1 — no read at the head SHA"
grep -q 'contents/TEST-SCENARIOS.md?ref=main' "$FAKE_LINK2/calls.log" || fail "S759/1 — no read at the base ref"
[ "$(grep -c '^issue list' "$FAKE_LINK2/calls.log")" -eq 1 ] || fail "S759/1 — not exactly one issue read"

# 2. Once an issue's Covers line names S4 and S7: no link2-new line.
link2_issues \
  1 '**Covers:** F13, S1' 2 '**Covers:** S5' 3 '**Dekt:** S3' 4 'This mentions S4 only in running text.' \
  5 '## Related
**Covers:** F13, S4, S7'
run_gate
case "$out" in *link2-new:*) fail "S759/2 — a covered ID is still reported as new: [$out]" ;; esac
assert_contains "S759/2 — S2 is still pre-existing" "link2-pre-existing: S2 " "$out"

# 3. A 404 at the base: every uncovered head ID is new.
setup
rm -f "$FAKE_LINK2/ts-main.md"
run_gate
[ "$status" -eq 0 ] || fail "S759/3 — exit $status, expected 0"
expected='link2-new: S2 is added by PR #12 and covered by no issue (link 2)
link2-new: S4 is added by PR #12 and covered by no issue (link 2)
link2-new: S7 is added by PR #12 and covered by no issue (link 2)'
[ "$(printf '%s\n' "$out" | sort)" = "$(printf '%s\n' "$expected" | sort)" ] \
  || fail "S759/3 — base 404: stdout is not every uncovered head ID as new: [$out]"

test_done

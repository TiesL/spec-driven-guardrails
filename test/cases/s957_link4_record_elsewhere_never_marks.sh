#!/usr/bin/env bash
# S957 — a not-a-work-item record anywhere but the closing issue's own comments never marks it (#759 AC2)
# Covers: F29
#
# Seam: issue-structure-gate.sh <pr> with the recording fake gh. The fake
# answers every place a record could sit (PR description, PR comments, PR
# review, an unrelated issue's comments, the closing issue's own body, a
# sibling issue's comments) so a gate that read one of them would be misled;
# the call log proves which reads the gate made.
# Falsifiers: marking from the PR, from the issue body, or from another issue.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/issue-structure-759-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/issue-structure-759-helpers.sh"

script="$TEST_REPO_ROOT/skills/pre-merge-review/issue-structure-gate.sh"
[ -x "$script" ] || { fail "S957 — issue-structure-gate.sh is missing or not executable"; test_done; }
command -v jq >/dev/null 2>&1 || { fail "S957 — jq is needed by the fake gh"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
export ISG_DATA="$SANDBOX/isg"
ISG_BIN="$(isg_fake_gh "$ISG_DATA")"
rec="$(isg_record not-a-work-item)"
posted="$(isg_posted not-a-work-item)"

# still_reported <label> <issue>: both link-4 findings for the issue, no skip line.
still_reported() {
  local label="$1" n="$2"
  [ "$isg_rc" -eq 0 ] || fail "S957/$label — exit $isg_rc, expected 0"
  case "$isg_out" in *"$(isg_no_ac "$n")"*) : ;; *) fail "S957/$label — AC-heading finding for #$n is missing: $isg_out" ;; esac
  case "$isg_out" in *"$(isg_no_covers "$n")"*) : ;; *) fail "S957/$label — Covers finding for #$n is missing: $isg_out" ;; esac
  case "$isg_out" in *"$(isg_skip_line "$n")"*) fail "S957/$label — #$n was marked from outside its own comments: $isg_out" ;; esac
}
world() { # PR 246 closes #100 (bare); the caller adds the misplaced record
  rm -f "${ISG_DATA:?}"/*.txt "${ISG_DATA:?}"/*.json
  isg_pr 246 "Adopt. Closes #100" "${1:-}"
  isg_issue 100 "" "${2:-No structure here.}"
  isg_comments 100 "just a comment"
  isg_comments 246 "a PR comment"
  isg_reviews 246 "a PR review"
  isg_comments 555 "an unrelated issue"
}

# 1. The record in the PR description.
world "Closes #100

$rec"
isg_run "$script" 246
still_reported pr-description 100

# 2. In a PR comment (the PR's number is an issue number for comments).
world
isg_comments 246 "$posted"
isg_run "$script" 246
still_reported pr-comment 100

# 3. In a PR review.
world
isg_reviews 246 "$posted"
isg_run "$script" 246
still_reported pr-review 100

# 4. In the comments of another issue the PR does not close.
world
isg_comments 555 "$posted"
isg_run "$script" 246
still_reported other-issue 100

# 5. In the closing issue's own body (agent-editable text, not a comment).
world "" "No structure here.

$rec"
isg_run "$script" 246
still_reported issue-body 100

# The gate never asks for a place a record could be misread from.
for bad in 'issues/246/comments' 'pulls/246/reviews' 'issues/555/comments'; do
  world
  isg_comments 555 "$posted"
  isg_run "$script" 246
  if grep -qE "^api repos/\{owner\}/\{repo\}/$bad( |$)" "$ISG_DATA/calls"; then
    fail "S957/calls — the gate requested $bad, which is not the closing issue's own comments"
  fi
done

# 6. Two closing issues: #100 carries the record in its own comments, #101 does not.
# Each issue is judged alone: #100 skipped, #101 still reported.
world "Closes #101"
isg_issue 101 "" "Also no structure."
isg_comments 100 "$posted"
isg_comments 101 "nothing"
isg_run "$script" 246
case "$isg_out" in *"$(isg_skip_line 100)"*) : ;; *) fail "S957/6 — #100 (marked) has no skip line: $isg_out" ;; esac
case "$isg_out" in *"$(isg_no_ac 100)"*|*"$(isg_no_covers 100)"*) fail "S957/6 — a finding is printed for the marked #100: $isg_out" ;; esac
case "$isg_out" in *"$(isg_no_ac 101)"*) : ;; *) fail "S957/6 — #101's AC-heading finding is missing: $isg_out" ;; esac
case "$isg_out" in *"$(isg_no_covers 101)"*) : ;; *) fail "S957/6 — #101's Covers finding is missing: $isg_out" ;; esac
case "$isg_out" in *"$(isg_skip_line 101)"*) fail "S957/6 — #101 inherited #100's record: $isg_out" ;; esac

test_done

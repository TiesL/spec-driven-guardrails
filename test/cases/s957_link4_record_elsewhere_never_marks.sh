#!/usr/bin/env bash
# S957 — a not-a-work-item record anywhere but the closing issue's own comments never marks it (#759 AC2)
# Covers: F29
#
# Seam: issue-structure-gate.sh <pr> with the recording fake gh. The fake
# answers every place a record could sit (PR description, PR comments, PR
# review, an unrelated issue's comments, the closing issue's own body, a
# sibling issue's comments) so a gate that read one of them would be misled;
# the call log proves which reads the gate made.
# Falsifiers: marking from the PR, from the issue body, or from another issue,
# or from a pull request's comments when the closing reference is a pull request
# (#759 A90 addendum 3, D1/D2: the issues/<n> fake runs the gate's own --jq with
# real jq over JSON, so only a gate that reads the kind from that read passes).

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

# --- A90 addendum 3: only an issue can be marked; a closing reference to a pull request never is.
d2="warning: issue-structure-gate: #300 is not an issue (pull request or unknown type), so a not-a-work-item record can't apply; link 4 is still reported."
world300() { # PR 246 closes only #300; the caller serves #300
  rm -f "${ISG_DATA:?}"/*.txt "${ISG_DATA:?}"/*.json
  isg_pr 246 "Adopt. Closes #300" ""
}
no_comments_call() { # <label> <n>
  if grep -qE "^api repos/\{owner\}/\{repo\}/issues/$2/comments( |\$)" "$ISG_DATA/calls"; then
    fail "S957/$1 — the gate read issues/$2/comments although #$2 is not an issue"
  fi
}
pr_ref_reported() { # <label> <kind>: PR 246 closes #300, a pull request holding a valid record in its comments
  local label="$1" kind="$2"
  world300
  isg_issue 300 "" "No structure here." "$kind"
  isg_comments 300 "$posted"
  isg_run "$script" 246
  still_reported "$label" 300
  [ "$isg_rc" -eq 0 ] || fail "S957/$label — exit $isg_rc"
  [ "$isg_err" = "$d2" ] || fail "S957/$label — stderr is not exactly the one D2 line; got: $isg_err"
  no_comments_call "$label" 300
}
# (a) the closing reference is a pull request (pull_request is an object).
pr_ref_reported 7a-pull-request pr
# (b) the pull_request key is present but null: still a pull request.
pr_ref_reported 7b-null-pull-request null-pr
# (c) control: an issue (no pull_request key) with the record in its own comments is still skipped.
world300
isg_issue 300 "" "No structure here."
isg_comments 300 "$posted"
isg_run "$script" 246
[ "$isg_out" = "$(isg_skip_line 300)" ] || fail "S957/7c — an issue with the record is not skipped; got: $isg_out"
[ -z "$isg_err" ] || fail "S957/7c — stderr is not empty: $isg_err"
# (d) a pull request whose body has an AC heading and Covers: no output, no comments call, no D2 line.
world300
isg_issue 300 "" "### AC1: does the thing

**Covers:** S1" pr
isg_comments 300 "$posted"
isg_run "$script" 246
[ "$isg_rc" -eq 0 ] || fail "S957/7d — exit $isg_rc"
[ -z "$isg_out" ] || fail "S957/7d — a well-formed pull-request reference printed: $isg_out"
[ -z "$isg_err" ] || fail "S957/7d — the D2 line is printed without a link-4 gap: $isg_err"
no_comments_call 7d 300
# (e) mutation: the kind test made constant false. The mutant must differ from the gate,
# and case (a) must go red on it (the record on the pull request then marks it).
mut="$SANDBOX/mut/skills/pre-merge-review"
mkdir -p "$mut" "$SANDBOX/mut/lib"
cp "$TEST_REPO_ROOT"/lib/*.sh "$SANDBOX/mut/lib/"
sed 's/has("pull_request")/false/' "$script" > "$mut/issue-structure-gate.sh"
chmod +x "$mut/issue-structure-gate.sh"
cmp -s "$script" "$mut/issue-structure-gate.sh" \
  && fail "S957/7e — the mutation changed nothing: the gate does not test has(\"pull_request\")"
world300
isg_issue 300 "" "No structure here." pr
isg_comments 300 "$posted"
isg_run "$mut/issue-structure-gate.sh" 246
case "$isg_out" in *"$(isg_skip_line 300)"*) : ;; *) fail "S957/7e — the mutant (kind test always false) did not mark the pull request, so case (a) would not detect it: $isg_out" ;; esac

test_done

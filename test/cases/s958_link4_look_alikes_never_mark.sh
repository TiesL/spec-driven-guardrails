#!/usr/bin/env bash
# S958 — only a live, valid not-a-work-item record marks an issue: a quoted record, another scope, a near-miss or a blank value does not, and an epic or a well-formed issue is unaffected (#759 AC1, AC2; A90 decision 4)
# Covers: F29, F38
#
# Seam: issue-structure-gate.sh <pr> with the recording fake gh, closing
# issue #100 with no AC heading and no Covers field, whose own comments hold
# one kind of look-alike at a time. Every look-alike leaves both findings and
# prints no skip line. Then an epic issue and a well-formed work item, each
# with a valid record, and the call log.
# Falsifiers: reading a fence, span or blockquote as live; marking on
# single-session or skip=Test (a work item run in one session keeps link 4);
# accepting a scope spelled differently, a blank decided-by or reason, or text
# after the closing -->; reading comments for a well-formed issue; an epic
# exempted by the record.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/issue-structure-759-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/issue-structure-759-helpers.sh"

script="$TEST_REPO_ROOT/skills/pre-merge-review/issue-structure-gate.sh"
[ -x "$script" ] || { fail "S958 — issue-structure-gate.sh is missing or not executable"; test_done; }
command -v jq >/dev/null 2>&1 || { fail "S958 — jq is needed by the fake gh"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
export ISG_DATA="$SANDBOX/isg"
ISG_BIN="$(isg_fake_gh "$ISG_DATA")"
rec="$(isg_record not-a-work-item)"

isg_pr 246 "Closes #100" ""
isg_issue 100 "" "No structure."

# look_alike <label> <comment-body>: both findings stay, no skip line.
look_alike() {
  local label="$1"
  isg_comments 100 "$2"
  isg_run "$script" 246
  [ "$isg_rc" -eq 0 ] || fail "S958/$label — exit $isg_rc, expected 0"
  case "$isg_out" in *"$(isg_no_ac 100)"*) : ;; *) fail "S958/$label — AC-heading finding is missing: $isg_out" ;; esac
  case "$isg_out" in *"$(isg_no_covers 100)"*) : ;; *) fail "S958/$label — Covers finding is missing: $isg_out" ;; esac
  case "$isg_out" in *"marked not-a-work-item"*) fail "S958/$label — the issue was marked by a look-alike: $isg_out" ;; esac
}

look_alike fenced "Example of the record:
\`\`\`
$rec
\`\`\`"
look_alike tilde-fenced "Example:
~~~
$rec
~~~"
look_alike blockquote "> $rec"
look_alike indented-code "Example:

    $rec"
look_alike code-span "write \`$rec\` to mark it"
look_alike text-before "note: $rec"
look_alike text-after "$rec and more"
look_alike single-session "$(isg_record single-session human 'one session did everything')"
look_alike skip-test "$(isg_record skip=Test human 'only specs')"
look_alike skip-empty "$(isg_record 'skip=')"
look_alike wrong-case "$(isg_record Not-a-work-item)"
look_alike plural "$(isg_record not-a-work-items)"
look_alike empty-scope "$(isg_record '')"
look_alike blank-decided-by "$(isg_record not-a-work-item ' ')"
look_alike blank-reason "$(isg_record not-a-work-item human ' ')"
look_alike quotes-in-reason '<!-- pipeline-override: decided-by="human" scope="not-a-work-item" reason="he said "not a work item"" -->'
look_alike no-scope '<!-- pipeline-override: decided-by="human" reason="adoption setup" -->'
look_alike wrong-kind "<!-- model-record: stage=Test model=\"sonnet\" -->"

# A live record beside a look-alike still marks (the look-alike does not poison the read).
isg_comments 100 "\`\`\`
$rec
\`\`\`" "$(isg_posted not-a-work-item)"
isg_run "$script" 246
[ "$isg_out" = "$(isg_skip_line 100)" ] || fail "S958/live-after-quoted — expected the skip line, got: $isg_out"

# An epic with no linked work items is still reported, and the record does not exempt it.
isg_issue 100 "epic" "## Work items
- [ ] #"
isg_comments 100 "$(isg_posted not-a-work-item)"
isg_run "$script" 246
case "$isg_out" in *"issue-structure: #100 is an epic with no linked work items (link 4)"*) : ;; *) fail "S958/epic — the epic finding is missing: $isg_out" ;; esac
case "$isg_out" in *"marked not-a-work-item"*) fail "S958/epic — an epic was marked: $isg_out" ;; esac
if grep -qE '^api repos/\{owner\}/\{repo\}/issues/100/comments( |$)' "$ISG_DATA/calls"; then
  fail "S958/epic — the gate read an epic's comments"
fi

# A well-formed work item makes no comments call and prints nothing, record or not.
isg_issue 100 "" "### AC1: does the thing
- Given x
- When y
- Then z

**Covers:** S1"
isg_comments 100 "$(isg_posted not-a-work-item)"
isg_run "$script" 246
[ -z "$isg_out" ] || fail "S958/well-formed — expected no output for a well-formed issue, got: $isg_out"
if grep -qE '/comments( |$)' "$ISG_DATA/calls"; then
  fail "S958/well-formed — the gate read comments for an issue with no link-4 gap: $(tr '\n' '|' < "$ISG_DATA/calls")"
fi

test_done

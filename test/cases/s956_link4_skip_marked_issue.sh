#!/usr/bin/env bash
# S956 — a closing issue marked not-a-work-item in its own comments skips link 4 with one line, and removing the record brings the findings back (#759 AC1, AC3)
# Covers: F29, F38
#
# Seam: skills/pre-merge-review/issue-structure-gate.sh <pr>, run with a
# recording fake `gh` on PATH (fixtures/issue-structure-759-helpers.sh; the
# S132 REST shapes plus the issue's own comments). No network.
# Falsifiers: a gate that never reads comments (finding stays), a gate that
# prints the skip line and the finding, a skip line that differs by a byte,
# a record that outlives its deletion.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/issue-structure-759-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/issue-structure-759-helpers.sh"

script="$TEST_REPO_ROOT/skills/pre-merge-review/issue-structure-gate.sh"
[ -x "$script" ] || { fail "S956 — issue-structure-gate.sh is missing or not executable"; test_done; }
command -v jq >/dev/null 2>&1 || { fail "S956 — jq is needed by the fake gh"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
export ISG_DATA="$SANDBOX/isg"
ISG_BIN="$(isg_fake_gh "$ISG_DATA")"

# An adoption PR: closes #100, whose body has no AC heading and no Covers field.
isg_pr 246 "Adopt the workflow. Closes #100" ""
isg_issue 100 "" "## Description
Adoption setup. Not a work item."

# 1. AC1: the record is in #100's own comments (among other comments).
isg_comments 100 "Starting the adoption." "$(isg_posted not-a-work-item)" "Thanks."
isg_run "$script" 246
[ "$isg_rc" -eq 0 ] || fail "S956/1 — exit $isg_rc, expected 0 (stderr: $isg_err)"
[ "$isg_out" = "$(isg_skip_line 100)" ] \
  || fail "S956/1 — stdout is not exactly the one skip line; got: $isg_out"
[ -z "$isg_err" ] || fail "S956/1 — a marked issue printed on stderr: $isg_err"
grep -qE '^api repos/\{owner\}/\{repo\}/issues/100/comments( |$)' "$ISG_DATA/calls" \
  || fail "S956/1 — the gate never read #100's own comments; calls: $(tr '\n' '|' < "$ISG_DATA/calls")"

# 2. AC3: the record is deleted; both findings return and the skip line is gone.
isg_comments 100 "Starting the adoption." "Thanks."
isg_run "$script" 246
[ "$isg_rc" -eq 0 ] || fail "S956/2 — exit $isg_rc, expected 0"
case "$isg_out" in *"$(isg_no_ac 100)"*) : ;; *) fail "S956/2 — the AC-heading finding is missing after the record was removed: $isg_out" ;; esac
case "$isg_out" in *"$(isg_no_covers 100)"*) : ;; *) fail "S956/2 — the Covers finding is missing after the record was removed: $isg_out" ;; esac
case "$isg_out" in *"marked not-a-work-item"*) fail "S956/2 — the skip line survived the record's removal: $isg_out" ;; esac

# 3. The record comes back: the skip line again, no finding (the state, not a cache, decides).
isg_comments 100 "$(isg_posted not-a-work-item)"
isg_run "$script" 246
[ "$isg_out" = "$(isg_skip_line 100)" ] || fail "S956/3 — re-posting the record did not give the skip line again; got: $isg_out"

test_done

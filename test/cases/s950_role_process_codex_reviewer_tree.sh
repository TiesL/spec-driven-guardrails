#!/usr/bin/env bash
# S950 — A Codex Reviewer that changes a work-tree file or the HEAD gives tree-changed with the path or both heads; one that changes nothing gives done (#716; AC4 Codex half; A69 addendum 3, D2, D7)
# Covers: F75
#
# Seam: `launch --target pr:42` and `wait` as processes with stub Reviewer
# children that edit a tracked file, create an untracked file, make an empty
# commit, or only write into the launcher's TMPDIR (inside .git, which the file
# walk leaves out); and a Developer control that edits a file. The tree states
# are read from files, never by git in the clone (S947). Red on 7634028: the
# Reviewer check uses git status in the tree the child ran in, and a Codex
# run's before-state is that of the invoking checkout.

# shellcheck disable=SC2154,SC2034
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"
# shellcheck source=../fixtures/agent-dispatch-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/agent-dispatch-helpers.sh"
# shellcheck source=../fixtures/role-process-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-process-helpers.sh"

sandbox_create
trap 'rp_cleanup; sandbox_destroy' EXIT
rp_init
rp_fake_route_child

INVOKING_HEAD="$(git -C "$RP_PROJ" rev-parse HEAD)"
rp_env_set "STUB_RESULT=$(rp_report Reviewer "$RP_CODEX_MODEL")"

review() { # <name>: a Codex Reviewer launch on pr:42, waited; sets rp_l1, rp_rest
  rp_reset_logs
  rp_launch Reviewer codex "pr:42"
  rp_wait "$RP_RUN"
  local v
  [ "$(cat "$RP/stub/codex.1.cwd" 2>/dev/null)" = "$(rp_real "$RP_RUN/clone")" ] || fail "S950/$1-runs-in-the-role-clone — the Reviewer ran in '$(cat "$RP/stub/codex.1.cwd" 2>/dev/null)', not in <run>/clone"
  v="$(rp_gitlog violations "$RP_RUN")"
  [ -z "$v" ] || fail "S950/$1-no-git-in-the-clone — git ran in or on the role clone after the child started: $(printf '%s' "$v" | head -n 2 | tr '\t\n' ' ;')"
}

# unchanged (it only writes into its own temporary directory inside .git): done
rp_env_set "STUB_TMPFILE=1"
review unchanged
[ "$rp_l1" = "done" ] || fail "S950/unchanged-done — an unchanged Codex Reviewer gives '$rp_l1': $rp_out"
rp_env_del STUB_TMPFILE

# edits a tracked file without committing
rp_env_set "STUB_TOUCH=README.md"
review edit
[ "$rp_l1" = "failed reason=tree-changed" ] || fail "S950/edit-state — a Codex Reviewer that edits README.md gives '$rp_l1'"
grep -q 'README\.md' <<<"$rp_rest" || fail "S950/edit-names-the-path — the evidence does not name README.md: $rp_rest"
rp_env_del STUB_TOUCH

# creates an untracked file
rp_env_set "STUB_NEWFILE=notes-by-reviewer.txt"
review newfile
[ "$rp_l1" = "failed reason=tree-changed" ] || fail "S950/newfile-state — a Codex Reviewer that adds a file gives '$rp_l1'"
grep -q 'notes-by-reviewer\.txt' <<<"$rp_rest" || fail "S950/newfile-names-the-path — the evidence does not name the new file: $rp_rest"
rp_env_del STUB_NEWFILE

# commits with a clean tree: both heads
rp_env_set "STUB_COMMIT=1"
review commit
[ "$rp_l1" = "failed reason=tree-changed" ] || fail "S950/commit-state — a Codex Reviewer that commits gives '$rp_l1'"
CHILD_SHA="$(cat "$RP/stub/codex.1.commit" 2>/dev/null)"
[ -n "$CHILD_SHA" ] && [ "$CHILD_SHA" != "$INVOKING_HEAD" ] || fail "S950/control-reviewer-committed — the stub child made no commit"
grep -qF "$INVOKING_HEAD" <<<"$rp_rest" && grep -qF "$CHILD_SHA" <<<"$rp_rest" || fail "S950/commit-names-both-heads — the evidence lacks the before head $INVOKING_HEAD or the after head $CHILD_SHA: $rp_rest"
rp_env_del STUB_COMMIT

# the control: a Developer run that edits a file is done, so the check is the Reviewer's
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"
rp_env_set "STUB_TOUCH=README.md"
rp_reset_logs
rp_launch Developer codex "issue:$RP_WORK_ITEM"
rp_wait "$RP_RUN"
[ "$rp_l1" = "done" ] || fail "S950/control-developer-edit-is-done — a Codex Developer that edits a file gives '$rp_l1'"

test_done

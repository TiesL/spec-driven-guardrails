#!/usr/bin/env bash
# S947 — After a Codex launch no git runs in the role clone; the Module fetches the role's commit from the invoking clone and never pushes, checks out or deletes (#716; AC4 Codex half; A69 addendum 3, A87 F1-A, D9)
# Covers: F75
#
# Seam: the PATH git shim's log (every git call with its working directory),
# the stub codex's CHILD-START marker in that log, `launch` and `wait` as
# processes, and the refs of the invoking clone. A clean stub child that
# commits gives `done` and a fetched ref equal to its commit; one that commits
# nothing gives a ref equal to the invoking HEAD; one that removes its branch
# gives `failed reason=fetch`. Red on 7634028: the supervisor runs git status
# and rev-parse in the tree the child ran in.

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

BRANCH="wip/$RP_WORK_ITEM-fixture"
INVOKING_HEAD="$(git -C "$RP_PROJ" rev-parse HEAD)"
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"

# after_clean <name> <run>: no git ran in or on the role clone after the child started.
after_clean() {
  local name="$1" run="$2" v
  v="$(rp_gitlog violations "$run")"
  [ -z "$v" ] || fail "S947/$name-no-git-in-the-clone — git ran in or on the role clone after the child started: $(printf '%s' "$v" | head -n 3 | tr '\t\n' ' ;')"
}

# --- a child that commits: done, and the fetched ref is its commit ------------------------------------
rp_reset_logs
rp_env_set "STUB_COMMIT_FILE=made-by-child.txt"
refs_before="$(git -C "$RP_PROJ" for-each-ref --format='%(objectname) %(refname)' | sort)"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
RUN="$RP_RUN"
rp_wait "$RUN"
[ "$rp_l1" = "done" ] || fail "S947/commit-done — a clean committing Codex child gives '$rp_l1', not done: $rp_out"
CHILD_SHA="$(cat "$RP/stub/codex.1.commit" 2>/dev/null)"
[ -n "$CHILD_SHA" ] && [ "$CHILD_SHA" != "$INVOKING_HEAD" ] || fail "S947/control-child-committed — the stub child did not commit"
REF="$(rp_codex_ref "$RUN")"
[ "$(git -C "$RP_PROJ" rev-parse -q --verify "$REF" 2>/dev/null)" = "$CHILD_SHA" ] || fail "S947/fetched-ref-is-the-commit — $REF is '$(git -C "$RP_PROJ" rev-parse -q --verify "$REF" 2>/dev/null)', not the child's commit $CHILD_SHA"
grep -q "clone=" <<<"$rp_rest" || fail "S947/wait-names-the-clone — wait prints no clone= evidence line: $rp_rest"
[ "$(printf '%s\n' "$rp_rest" | sed -n 's/^clone=//p' | head -n 1 | while IFS= read -r p; do rp_real "$p"; done)" = "$(rp_real "$RUN/clone")" ] || fail "S947/wait-clone-path — clone= is not <run>/clone: $rp_rest"
grep -qF "$CHILD_SHA" <<<"$rp_rest" && grep -qF "refs/remotes/codex-role/$RP_WORK_ITEM/$(rp_run_name "$RUN")" <<<"$rp_rest" || fail "S947/wait-names-ref-and-sha — the done evidence lacks the fetched ref and SHA: $rp_rest"
after_clean commit "$RUN"
f="$(rp_gitlog fetches "$RUN")"
[ "$(printf '%s\n' "$f" | grep -c .)" = 1 ] || fail "S947/exactly-one-fetch — $(printf '%s\n' "$f" | grep -c .) fetch calls from the invoking clone, not one"
grep -qF "refs/heads/$BRANCH:$REF" <<<"$f" || fail "S947/fetch-refspec — the fetch is not refs/heads/$BRANCH:$REF: $f"
# the Module never checks out, merges, pushes, commits or deletes
bad="$(rp_gitlog verbs "$RUN" | grep -E '^(checkout|switch|merge|rebase|reset|push|commit|add|pull|worktree|restore|clean|cherry-pick|stash|clone)$')"
[ -z "$bad" ] || fail "S947/no-history-writing-after-the-child — git verbs after the child started: $(printf '%s' "$bad" | tr '\n' ' ')"
grep -Eq '^push(	|$)' "$RP/log/git.log" && fail "S947/never-pushes — the launcher ran git push (D9)"
[ "$(git -C "$RP_PROJ" rev-parse HEAD)" = "$INVOKING_HEAD" ] && [ "$(git -C "$RP_PROJ" rev-parse --abbrev-ref HEAD)" = "$BRANCH" ] || fail "S947/fetched-commit-never-checked-out — the invoking HEAD or branch moved"
[ -z "$(git -C "$RP_PROJ" status --porcelain)" ] || fail "S947/invoking-tree-clean — the invoking work tree is dirty after the fetch"
refs_after="$(git -C "$RP_PROJ" for-each-ref --format='%(objectname) %(refname)' | sort)"
[ "$(comm -3 <(printf '%s\n' "$refs_before") <(printf '%s\n' "$refs_after") | tr '\t' '>')" = ">$CHILD_SHA $REF" ] || fail "S947/only-the-one-ref-is-new — the invoking refs changed by more than $REF"
[ -d "$RUN/clone/.git" ] || fail "S947/module-never-deletes-the-clone — <run>/clone is gone after wait"
rp_wait "$RUN"
[ "$rp_l1" = "done" ] || fail "S947/wait-is-repeatable — a second wait gives '$rp_l1'"

# --- a child that commits nothing: the fetched ref is the invoking HEAD ----------------------------------------
rp_reset_logs
rp_env_del STUB_COMMIT_FILE
rp_launch Developer codex "issue:$RP_WORK_ITEM"
RUN="$RP_RUN"
rp_wait "$RUN"
[ "$rp_l1" = "done" ] || fail "S947/nochange-done — a Codex child that changes nothing gives '$rp_l1': $rp_out"
REF="$(rp_codex_ref "$RUN")"
[ "$(git -C "$RP_PROJ" rev-parse -q --verify "$REF" 2>/dev/null)" = "$INVOKING_HEAD" ] || fail "S947/nochange-ref-is-the-head — $REF is not the invoking HEAD"
after_clean nochange "$RUN"

# --- a failed fetch is reported as such --------------------------------------------------------------------------------
rp_reset_logs
rp_env_set "STUB_DELETE_BRANCH=1"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
RUN="$RP_RUN"
rp_wait "$RUN"
[ "$rp_l1" = "failed reason=fetch" ] || fail "S947/fetch-failure-state — a child that removed its branch gives '$rp_l1', not 'failed reason=fetch'"
[ -z "$(git -C "$RP_PROJ" rev-parse -q --verify "$(rp_codex_ref "$RUN")" 2>/dev/null)" ] || fail "S947/fetch-failure-no-ref — a ref exists for a run whose fetch failed"
after_clean fetch-failure "$RUN"
[ "$(rp_codex_calls)" = 1 ] || fail "S947/fetch-failure-one-child — the stub ran again after the failure"
rp_env_del STUB_DELETE_BRANCH

test_done

#!/usr/bin/env bash
# S948 — A role that changes its clone's executable Git metadata, or ends with exit 97, is drift: nothing is fetched, nothing runs in the clone, nothing is postable (#716; AC4 Codex half; A69 addendum 3, A87 F1-B, D860-3)
# Covers: F75
#
# Seam: `launch` and `wait` as processes with the real codex-role-launch.sh
# (which compares .git/config, config.worktree, commondir, worktrees and the
# hooks before and after, and exits 97 on a difference) and a stub codex that
# plants core.fsmonitor (a probe that touches a file when git runs a status
# in the clone), plants a hook, or exits 97 alone. The fsmonitor probe file,
# the refs of the invoking clone and the git call log are the witnesses.
# Red on 7634028: the supervisor runs git status in the tree after the child.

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

PROBE="$RP/fsmon-fired"
INVOKING_HEAD="$(git -C "$RP_PROJ" rev-parse HEAD)"
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"

# drift_case <name> <expected-evidence-regex|-> : the launch just made (RP_RUN) must be drift.
drift_case() {
  local name="$1" re="$2" run="$RP_RUN" v verbs
  rp_wait "$run"
  [ "$rp_l1" = "failed reason=drift" ] || fail "S948/$name-state — the run gives '$rp_l1', not 'failed reason=drift': $rp_out"
  [ "$re" = - ] || grep -Eq -- "$re" <<<"$rp_out" || fail "S948/$name-evidence — wait shows no /$re/: $rp_rest"
  [ -z "$(git -C "$RP_PROJ" for-each-ref 'refs/remotes/codex-role/')" ] || fail "S948/$name-no-ref — a codex-role ref exists for a drifted run: $(git -C "$RP_PROJ" for-each-ref 'refs/remotes/codex-role/')"
  verbs="$(rp_gitlog verbs "$run")"
  [ -z "$(rp_gitlog fetches "$run")" ] && ! grep -qx fetch <<<"$verbs" || fail "S948/$name-no-fetch — a fetch followed launcher exit 97"
  v="$(rp_gitlog violations "$run")"
  [ -z "$v" ] || fail "S948/$name-no-git-in-the-clone — git ran in or on the drifted clone: $(printf '%s' "$v" | head -n 2 | tr '\t\n' ' ;')"
  [ ! -e "$PROBE" ] || fail "S948/$name-probe-never-fired — the planted core.fsmonitor ran (git ran a status in the clone)"
  rp_wait "$run"
  [ "$rp_l1" = "failed reason=drift" ] && [ ! -e "$PROBE" ] || fail "S948/$name-wait-repeatable — a second wait gives '$rp_l1' or fired the probe"
  [ -d "$run/clone" ] || fail "S948/$name-clone-kept — the Module removed the drifted clone (removal is the orchestrator's)"
}

# --- a planted core.fsmonitor in .git/config --------------------------------------------------------------------
rp_env_set "STUB_CONFIG_PLANT=touch $PROBE"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
drift_case config 'codex-role-launch: drift: .*\.git/config'
# the control: the same plant does fire when git runs a status in that clone, so the absence above means something
git -C "$RP_RUN/clone" status >/dev/null 2>&1
[ -e "$PROBE" ] || fail "S948/control-plant-fires — the planted core.fsmonitor does not fire on a git status in the clone (the probe proves nothing here)"
rm -f "$PROBE"
rp_env_del STUB_CONFIG_PLANT

# --- a planted hook ---------------------------------------------------------------------------------------------------
rp_reset_logs
rp_env_set "STUB_HOOK_PLANT=post-checkout"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
drift_case hook 'codex-role-launch: drift: .*hooks/post-checkout'
rp_env_del STUB_HOOK_PLANT

# --- a child that exits 97 by itself, with no drift line anywhere -----------------------------------------------------
rp_reset_logs
rp_env_set "STUB_EXIT=97"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
drift_case exit-97-alone -
rp_env_del STUB_EXIT

# --- controls: other failures and a clean run are not drift ----------------------------------------------------------
rp_reset_logs
rp_env_set "STUB_EXIT=1"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
rp_wait "$RP_RUN"
case "$rp_l1" in failed*) ;; *) fail "S948/control-exit-1-fails — a child that exits 1 gives '$rp_l1'" ;; esac
[ "$rp_l1" != "failed reason=drift" ] || fail "S948/control-exit-1-not-drift — a child that exits 1 is classified as drift"
rp_env_del STUB_EXIT
rp_reset_logs
rp_launch Developer codex "issue:$RP_WORK_ITEM"
rp_wait "$RP_RUN"
[ "$rp_l1" = "done" ] || fail "S948/control-clean-is-done — a clean child gives '$rp_l1', not done"
[ -n "$(git -C "$RP_PROJ" for-each-ref 'refs/remotes/codex-role/')" ] || fail "S948/control-clean-has-a-ref — the clean run fetched nothing, so the no-ref assertions above prove nothing"

test_done

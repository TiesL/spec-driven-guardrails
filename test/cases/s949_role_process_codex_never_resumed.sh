#!/usr/bin/env bash
# S949 — `resume` refuses every Codex run first, naming A87 and D860-3, and creates nothing; a Claude run still resumes (#716; AC5; A69 addendum 3, A87, D860-3)
# Covers: F75
#
# Seam: `role-process.sh resume <run> <prompt-file>` on Codex runs made by
# `launch` with the stub codex: a finished Developer run within every limit, a
# finished Reviewer run, a held (running) run, a halted run, a drifted run and
# a run seen from another work item's branch. Each refusal is exit 1 with a
# reason naming A87 and D860-3 (not the OR12, size, state or work-item reason
# the run would also fail), no run= line, no child, no new run directory and
# no new clone. The control: a finished Claude run within limits still resumes.
# Red on 7634028: a finished Codex run is refused for tokens=n/a, a Reviewer
# for OR12, a running one for its state, and none names A87 or D860-3.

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

printf 'Please continue: add the missing case.\n' >"$RP/prompts/cont.md"
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"

clones() { find "$RP_PROJ/.git/sdg-runs" -type d -name clone 2>/dev/null | wc -l | tr -d ' '; }

# refused <name> <run>: refused first, naming A87 and D860-3, creating nothing.
refused() {
  local name="$1" run="$2" calls dirs cl clone_calls
  calls="$(( $(rp_claude_calls) + $(rp_codex_calls) ))"
  dirs="$(rp_run_dirs)"
  cl="$(clones)"
  clone_calls="$(grep -c 'clone' "$RP/log/git.log")"
  rp_run resume "$run" "$RP/prompts/cont.md"
  [ "$rp_st" = 1 ] || fail "S949/$name-exit — resume must be refused with exit 1, got $rp_st ($rp_all)"
  grep -q 'A87' <<<"$rp_all" && grep -q 'D860-3' <<<"$rp_all" || fail "S949/$name-reason — the refusal does not name A87 and D860-3: $rp_all"
  grep -q '^run=' <<<"$rp_out" && fail "S949/$name-no-run-line — a refused resume printed a run= line"
  [ "$(( $(rp_claude_calls) + $(rp_codex_calls) ))" = "$calls" ] || fail "S949/$name-nothing-started — a child started on a refused resume"
  [ "$(rp_run_dirs)" = "$dirs" ] || fail "S949/$name-no-new-run-dir — a refused resume made a run directory"
  [ "$(clones)" = "$cl" ] && [ "$(grep -c 'clone' "$RP/log/git.log")" = "$clone_calls" ] || fail "S949/$name-no-new-clone — a refused resume made a role clone"
}

# a finished Developer run within every limit
rp_env_set "STUB_TOOLS=2"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
DONE_RUN="$RP_RUN"
rp_wait "$DONE_RUN"
[ "$rp_l1" = "done" ] || fail "S949/control-finished-run — the finished Codex run is '$rp_l1', not done"
refused finished-within-limits "$DONE_RUN"
rp_env_del STUB_TOOLS

# a Reviewer run: the Codex reason comes first, not OR12
rp_env_set "STUB_RESULT=$(rp_report Reviewer "$RP_CODEX_MODEL")"
rp_launch Reviewer codex "pr:42"
rp_until 20 test -e "$RP_RUN/exit"
refused reviewer "$RP_RUN"
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"

# a run that is still running
rm -f "$RP/hold-release"
rp_env_set "STUB_HOLD=$RP/hold-release"
held_n="$(( $(rp_codex_calls) + 1 ))"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
rp_until 10 rp_have_codex_call "$held_n" || fail "S949/control-held-child-started — the held Codex child never started"
HELD_RUN="$RP_RUN"
refused running "$HELD_RUN"
: >"$RP/hold-release"
rp_until 20 test -e "$HELD_RUN/exit"
rp_env_del STUB_HOLD

# a drifted run
rp_env_set "STUB_CONFIG_PLANT=true"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
refused drifted "$RP_RUN"
rp_env_del STUB_CONFIG_PLANT

# a halted run: the wrapper refuses (exit 3), no child
rp_env_set "FAKE_RC_EXIT=3"
rp_env_set "FAKE_RC_MSG=probe failed"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
rp_wait "$RP_RUN"
case "$rp_l1" in halt*) ;; *) fail "S949/control-halted-run — the run is '$rp_l1', not a halt" ;; esac
refused halted "$RP_RUN"
rp_env_del FAKE_RC_EXIT
rp_env_del FAKE_RC_MSG

# another work item: the finished run seen from a branch of issue 999
git -C "$RP_PROJ" checkout -q -b wip/999-other
refused other-work-item "$DONE_RUN"
git -C "$RP_PROJ" checkout -q "wip/$RP_WORK_ITEM-fixture"

# --- the control: a Claude run within limits still resumes ------------------------------------------------------------
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CLAUDE_MODEL")"
rp_launch Developer claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
n="$(rp_claude_calls)"
rp_run resume "$RP_RUN" "$RP/prompts/cont.md"
[ "$rp_st" = 0 ] || fail "S949/control-claude-resumes — a finished Claude run is not resumed (exit $rp_st): $rp_all"
rp_until 10 rp_have_claude_call "$((n + 1))" || fail "S949/control-claude-child-started — no resumed Claude child started"
grep -qx -- '--resume' "$RP/stub/claude.$((n + 1)).argv" 2>/dev/null || fail "S949/control-claude-resume-flag — the resumed Claude child has no --resume"

# --- the source: no Codex resume line, no probe constant (comments excluded) ----------------------------------------------
if rp_src_code >"$RP/src.txt"; then
  grep -Eq 'CODEX_RESUME_PROBED|exec resume' "$RP/src.txt" && fail "S949/source-no-codex-resume — the source still holds CODEX_RESUME_PROBED or a codex exec resume line"
else
  fail "S949/source-exists — role-process.sh does not exist"
fi

test_done

#!/usr/bin/env bash
# S746 — `resume` continues a run's own session only inside OR12 and OR13, and refuses everything else with the reason (#716; AC5)
# Covers: F75, F91
#
# Seam: `role-process.sh resume <run> <prompt-file>` on runs made by `launch`
# with stub children whose reported size is set through the stub's usage and
# tool counts. Limits are tested at the boundary (100k tokens and 60 tool uses
# are allowed, one more is not). A refusal is exit 1 with a reason, no child
# started and no new run directory. #735 (N1; A97 addendum 3): a resume copies the run's
# `effort` as it copies `model`: the resumed Claude child's argv carries the old run's
# `--effort <label>` (resume takes no --effort of its own), and `effort` is in the sealed
# digest. Red on this head: role-process.sh does not exist.
# Amendment #1069 (F91; A69 addendum 5; Decision 86): every allowed resume's Claude child
# holds `--setting-sources project` exactly once, before the profile flags, no attached form.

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

RESUMED_RUN=""
printf 'Please continue: add the missing case.\n' >"$RP/prompts/cont.md"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"

# mkrun <role> <runtime> <target> : launch and wait for the exit sentinel.
mkrun() {
  rp_launch "$1" "$2" "$3"
  rp_until 20 test -e "$RP_RUN/exit"
}

# refused <name> <run> <regex> : resume must refuse with a reason matching the regex.
refused() {
  local name="$1" run="$2" re="$3" calls dirs
  calls="$(( $(rp_claude_calls) + $(rp_codex_calls) ))"
  dirs="$(rp_run_dirs)"
  rp_run resume "$run" "$RP/prompts/cont.md"
  [ "$rp_st" = 1 ] || fail "S746/$name-exit — resume must be refused with exit 1, got $rp_st ($rp_all)"
  grep -qiE -- "$re" <<<"$rp_all" || fail "S746/$name-reason — the refusal does not name the reason /$re/: $rp_all"
  grep -q '^run=' <<<"$rp_out" && fail "S746/$name-no-run-line — a refused resume printed a run= line"
  [ "$(( $(rp_claude_calls) + $(rp_codex_calls) ))" = "$calls" ] || fail "S746/$name-nothing-started — a child started on a refused resume"
  [ "$(rp_run_dirs)" = "$dirs" ] || fail "S746/$name-no-new-run-dir — a refused resume made a run directory"
}

# allowed <name> <run> : resume starts a new routed process on the run's own session.
allowed() {
  local name="$1" run="$2" n new d a eff
  RESUMED_RUN=""
  n="$(rp_claude_calls)"
  rp_run resume "$run" "$RP/prompts/cont.md"
  [ "$rp_st" = 0 ] || { fail "S746/$name-exit — resume exited $rp_st: $rp_all"; return; }
  new="$(printf '%s\n' "$rp_out" | sed -n 's/^run=//p' | head -n 1)"
  [ -d "$new" ] && [ "$new" != "$run" ] || fail "S746/$name-new-run — no new run directory: '$new'"
  rp_until 10 rp_have_claude_call "$((n + 1))" || { fail "S746/$name-child-started — no new child started"; return; }
  a="$RP/stub/claude.$((n + 1)).argv"
  grep -qx -- '--resume' "$a" && grep -qx -- "$RP_SESSION" "$a" || fail "S746/$name-resumes-own-session — the child was not started with --resume <the run's session>"
  eff="$(sed -n 's/^effort=//p' "$run/meta" | head -n 1)"
  [ -n "$eff" ] && [ "$(awk '$0 == "--effort" { getline; print; exit }' "$a")" = "$eff" ] && [ "$(grep -cx -- '--effort' "$a")" = 1 ] \
    || fail "S746/$name-resumes-with-the-runs-effort — the resumed child's argv must hold the old run's '--effort $eff' once: $(tr '\n' ' ' <"$a")"
  for bad in --continue --fork-session --last fork; do
    grep -qx -- "$bad" "$a" && fail "S746/$name-never-$bad — resume passed $bad"
  done
  # #1069 (F91, A69 addendum 5): a resumed Claude child also loads only the project's settings
  d="$(rp_setting_sources_problem "$a")"
  [ -z "$d" ] || fail "S746/$name-setting-sources-project — the resumed child's argv must hold '--setting-sources project' once, before the profile flags: $d"
  # #735 (N1): the block's command ends in the run's own effort ($eff, read from the old run's meta), never the case's RP_EFFORT of the moment.
  d="$(RP_EFFORT="$eff" rp_stdin_eq "$(sed -n 's/^role=//p' "$run/meta" | head -n 1)" "$RP/prompts/cont.md" "$RP/stub/claude.$((n + 1)).stdin" "S746/$name-stdin-is-the-continuation-then-block")"
  [ -z "$d" ] || fail "$d (the resumed child's stdin is the continuation prompt then the marker block, D11)"
  RESUMED_RUN="$new"
}

# --- allowed: a non-Reviewer run inside both limits ------------------------------------------------
mkrun QA claude "issue:$RP_WORK_ITEM"
base_run="$RP_RUN"
allowed within-limits "$base_run"
rp_until 20 test -e "$RESUMED_RUN/exit"
rp_wait "$RESUMED_RUN"
[ "$rp_l1" = "done" ] || fail "S746/resumed-run-done — the resumed run is '$rp_l1'"
[ "$(rp_field "$rp_l2" continued)" = yes ] || fail "S746/resumed-run-continued-yes — line 2 has no continued=yes: '$rp_l2'"
[ "$(rp_field "$rp_l2" rule)" = OR13 ] || fail "S746/resumed-run-rule — line 2 has no rule=OR13: '$rp_l2'"

# boundaries that are still allowed: exactly 100k tokens, exactly 60 tool uses
rp_env_set "STUB_USAGE=10,99990,0,0"
mkrun QA claude "issue:$RP_WORK_ITEM"
allowed exactly-100k-tokens "$RP_RUN"
rp_env_del STUB_USAGE
rp_env_set "STUB_TOOLS=60"
mkrun QA claude "issue:$RP_WORK_ITEM"
allowed exactly-60-tool-uses "$RP_RUN"
rp_env_del STUB_TOOLS

# the effort is the run's own: launched at low, resumed (no --effort exists on resume) at low, whatever the case's RP_EFFORT says now
RP_EFFORT=low
mkrun QA claude "issue:$RP_WORK_ITEM"
RP_EFFORT=max
allowed effort-is-the-runs-own "$RP_RUN"
[ "$(awk '$0 == "--effort" { getline; print; exit }' "$RP/stub/claude.$(rp_claude_calls).argv")" = low ] || fail "S746/effort-copied-from-the-old-run — the resumed child must run at the old run's low"
[ "$(sed -n 's/^effort=//p' "$RESUMED_RUN/meta" | head -n 1)" = low ] || fail "S746/effort-in-the-new-meta — the new run's meta must hold effort=low"
grep -q -- ' --launch-effort low$' "$RP/stub/claude.$(rp_claude_calls).stdin" && ! grep -q -- ' --launch-effort max$' "$RP/stub/claude.$(rp_claude_calls).stdin" || fail "S746/effort-in-the-resumed-block — the resumed child's marker block must end in --launch-effort low (the run's own), not max"
# resume takes no --effort: one is refused, nothing starts
calls="$(rp_claude_calls)"; dirs="$(rp_run_dirs)"
rp_run resume --effort max "$RP_RUN" "$RP/prompts/cont.md"
{ [ "$rp_st" = 1 ] || [ "$rp_st" = 2 ]; } || fail "S746/resume-takes-no-effort — resume --effort max must be refused (exit 1 or 2), got $rp_st: $rp_all"
[ "$(rp_claude_calls)" = "$calls" ] && [ "$(rp_run_dirs)" = "$dirs" ] || fail "S746/resume-no-effort-nothing-started — a refused resume --effort started a child or made a run directory"
RP_EFFORT=high

# --- refused ------------------------------------------------------------------------------------------------------
rp_env_set "STUB_USAGE=10,99991,0,0"
mkrun QA claude "issue:$RP_WORK_ITEM"
refused over-100k-tokens "$RP_RUN" '100k|token|OR13'
rp_env_del STUB_USAGE
rp_env_set "STUB_TOOLS=61"
mkrun QA claude "issue:$RP_WORK_ITEM"
refused over-60-tool-uses "$RP_RUN" '60|tool|OR13'
rp_env_del STUB_TOOLS

rp_env_set "STUB_RESULT=$(rp_report Reviewer "$RP_CLAUDE_MODEL")"
mkrun Reviewer claude "pr:42"
refused reviewer "$RP_RUN" 'Reviewer|OR12'
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"

# another work item: the same run, resumed from a branch of issue 999
git -C "$RP_PROJ" checkout -q -b wip/999-other
refused other-work-item "$base_run" 'work item|OR13|issue|branch'
git -C "$RP_PROJ" checkout -q "wip/$RP_WORK_ITEM-fixture"

# a Codex run is never resumed (A87, D860-3): refused first, with that reason and not the size one (S949 holds the other Codex runs)
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"
mkrun Developer codex "issue:$RP_WORK_ITEM"
rp_wait "$RP_RUN"
[ "$(rp_field "$rp_l2" tokens)" = "n/a" ] || fail "S746/codex-run-tokens-na — the Codex run does not report tokens=n/a: '$rp_l2'"
refused codex-never-resumed "$RP_RUN" 'A87'
grep -q 'D860-3' <<<"$rp_all" || fail "S746/codex-never-resumed-names-D860-3 — the Codex refusal does not name D860-3: $rp_all"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"

# --- a run's meta is the child's to reach, so resume re-checks it (A69 "Violated when: a child writes into its run directory") ---
# tamper <run> <key> <value>: rewrite one meta line, as a child with Write could.
tamper() {
  python3 -I - "$1/meta" "$2" "$3" <<'PY2'
import sys
path, key, val = sys.argv[1], sys.argv[2], sys.argv[3]
lines = [l for l in open(path).read().split("\n") if l and not l.startswith(key + "=")]
lines.append(key + "=" + val)
open(path, "w").write("\n".join(lines) + "\n")
PY2
}
TAMPER_RE='meta|target|tamper|integrity|modified|mismatch|malformed|invalid|role|stage'
for t in 'repo:1' 'issue:12x' 'issue:' 'issue:1 --web' 'pr'; do
  mkrun QA claude "issue:$RP_WORK_ITEM"
  tamper "$RP_RUN" target "$t"
  refused "meta-target-$(printf '%s' "$t" | tr -c 'A-Za-z0-9\n' _)" "$RP_RUN" "$TAMPER_RE"
done
mkrun QA claude "issue:$RP_WORK_ITEM"
tamper "$RP_RUN" effort low
refused meta-effort-edited-after-the-seal "$RP_RUN" "$TAMPER_RE|effort"
mkrun QA claude "issue:$RP_WORK_ITEM"
tamper "$RP_RUN" effort max
refused meta-effort-raised-after-the-seal "$RP_RUN" "$TAMPER_RE|effort"
mkrun QA claude "issue:$RP_WORK_ITEM"
tamper "$RP_RUN" role Developer
refused meta-role-not-of-stage "$RP_RUN" "$TAMPER_RE"
rp_env_set "STUB_RESULT=$(rp_report Reviewer "$RP_CLAUDE_MODEL")"
mkrun Reviewer claude "pr:42"
tamper "$RP_RUN" role QA
refused meta-reviewer-run-relabelled "$RP_RUN" "$TAMPER_RE|Reviewer|OR12"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
# control: an untouched run with target pr:42 and a restored target still resume
mkrun QA claude "pr:42"
allowed control-pr-target-resumes "$RP_RUN"
mkrun QA claude "issue:$RP_WORK_ITEM"
tamper "$RP_RUN" target 'repo:1'
tamper "$RP_RUN" target "issue:$RP_WORK_ITEM"
allowed control-restored-meta-resumes "$RP_RUN"

# a run that is still running, and one that halted
rp_env_set "STUB_HOLD=$RP/hold-release"
pre="$(rp_claude_calls)"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 10 rp_have_claude_call "$((pre + 1))"
refused still-running "$RP_RUN" 'running|still'
: >"$RP/hold-release"
rp_until 20 test -e "$RP_RUN/exit"
rp_env_del STUB_HOLD
rp_fake_route_child
rp_env_set "FAKE_RC_EXIT=3"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
refused halted-run "$RP_RUN" 'halt'

test_done

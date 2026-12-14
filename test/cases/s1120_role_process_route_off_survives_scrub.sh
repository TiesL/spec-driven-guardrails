#!/usr/bin/env bash
# S1120 — An explicit `--route-off` launch of a Claude role child still runs direct, and its metadata still says so, when a dropped settings source names `SDG_MODEL_ROUTE` under `env`; the same plants never switch routing off for a launch without `--route-off` or for a resume, and an inherited `SDG_MODEL_ROUTE` alone never decides the route (#1069; AC3, F91 item 1; A69 addendum 6, Review round 2 finding `route-off-scrubbed`)
# Covers: F91
#
# Seam: `role-process.sh launch --route-off` and `resume` as processes through `rp_run`
# (`env -i "${RP_ENV[@]}"`), the guardrails clone's real route-child.sh with the adoption
# answer `yes` (the wrapper routes through a proxy unless told otherwise), the PATH stub
# `claude` (records its own environment) and the SDG_ROUTE_PROBE stub (logs every call to
# $RP/log/probe.log). The launching environment holds `SDG_MODEL_ROUTE=off` and `K_USER`/
# `K_LOCAL`, each as a Claude orchestrator's Bash tool would hold what its settings put
# there. The dropped sources (the user `settings.json`, `.claude/settings.local.json` at the
# git top level, and the one in the supervisor's starting directory when that differs from
# the top) name `SDG_MODEL_ROUTE` and `K_USER`/`K_LOCAL` under `env`. What a role child sees
# is read from the stub's `claude.<n>.env`; whether the wrapper routed is read from the probe
# log and the child's `ANTHROPIC_BASE_URL`; what the run records is read from `<run>/meta`.
# Cases (the Architect's seams, issue #1069 comment 7690687090):
#   1 user file names the key, `--route-off`: direct, probe never called, meta route=off + words
#   2 the same with the key only in the local file, at the top and in a starting subdirectory
#   3 control: same plants, no `--route-off`: routes, the ordinary plant is still removed
#   4 control: inherited `SDG_MODEL_ROUTE=off` only, no file, no `--route-off`: still routes
#   5 control: resume with the user-file plant: routes per the answer, the ordinary plant removed
# The Codex assertion is S1118's and is unchanged. Nothing starts a real model.
# Red on QA's head (928f0c8 plus this commit): cmd_supervise exports SDG_MODEL_ROUTE=off from
# meta and then `env -u SDG_MODEL_ROUTE` (from the dropped source) removes it again, so cases
# 1 and 2 reach the wrapper without the off switch: the probe is called, the child gets
# ANTHROPIC_BASE_URL, and meta still says route=off. Cases 3-5 pass there.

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

[ -x "$RP_SCRIPT" ] || fail "S1120/exists — role-process.sh is missing or not executable in the clone"
cmp -s "$TEST_REPO_ROOT/route-child.sh" "$RP_SDG/route-child.sh" || fail "S1120/real-wrapper — the clone's route-child.sh is not the repository's (fixture)"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
printf 'Please continue: add the missing case.\n' >"$RP/prompts/cont.md"

WORDS='Ties asked for a direct run today'
USER_FILE="$RC/cfg/settings.json"
LOCAL_TOP="$RP_PROJ/.claude/settings.local.json"
LOCAL_SUB="$RP_PROJ/sub/dir/.claude/settings.local.json"
PROBE_LOG="$RP/log/probe.log"

# the project answers yes, so the wrapper routes unless SDG_MODEL_ROUTE=off reaches it
rc_answer yes
mkdir -p "$RP_PROJ/.claude" "$RP_PROJ/sub/dir/.claude"
printf '**/.claude/settings.local.json\n' >"$RP_PROJ/.gitignore"
git -C "$RP_PROJ" add -A
git -C "$RP_PROJ" commit -q -m "answer yes, ignore local settings"

# plants: the launching environment, and which dropped source names which keys
rp_env_set "SDG_MODEL_ROUTE=off"
rp_env_set "K_USER=parent"
rp_env_set "K_LOCAL=parent"
plant_clear() { rm -f "$USER_FILE" "$LOCAL_TOP" "$LOCAL_SUB"; }
plant_user_route() { printf '{"env": {"SDG_MODEL_ROUTE": "off", "K_USER": "user-file"}}\n' >"$USER_FILE"; }
plant_user_plain() { printf '{"env": {"K_USER": "user-file"}}\n' >"$USER_FILE"; }
plant_local_top() { printf '{"env": {"SDG_MODEL_ROUTE": "off", "K_LOCAL": "local-file"}}\n' >"$LOCAL_TOP"; }
plant_local_sub() { printf '{"env": {"SDG_MODEL_ROUTE": "off", "K_LOCAL": "local-file"}}\n' >"$LOCAL_SUB"; }

child_value() {
  local v
  v="$(grep -m1 "^$2=" "$1" 2>/dev/null)" || { printf '<unset>'; return 0; }
  printf '%s' "${v#*=}"
}
probe_calls() { if [ -f "$PROBE_LOG" ]; then wc -l <"$PROBE_LOG" | tr -d ' '; else echo 0; fi; }

# launched <tag> [launch args]: one conforming Claude launch that ends; sets E (the child's
# environment file) and PROBED (probe calls this launch made).
launched() {
  local tag="$1" n p
  shift
  n="$(rp_claude_calls)"
  p="$(probe_calls)"
  rp_launch QA claude "issue:$RP_WORK_ITEM" "$@"
  [ "$rp_st" = 0 ] || fail "S1120/$tag-launch-exit — launch exited $rp_st: $rp_err"
  rp_until 30 test -e "$RP_RUN/exit" || fail "S1120/$tag-run-ends — no exit sentinel: $(tail -n 3 "$RP_RUN/stderr.log" 2>/dev/null | tr '\n' ' ')"
  E="$RP/stub/claude.$((n + 1)).env"
  PROBED=$(( $(probe_calls) - p ))
  [ "$(rp_claude_calls)" = "$((n + 1))" ] || fail "S1120/$tag-one-child — the child ran $(( $(rp_claude_calls) - n )) time(s), expected once"
}

# expect_direct <tag> <env-file> <probed>: the run went direct and meta says so.
expect_direct() {
  local tag="$1" f="$2" probed="$3"
  [ "$probed" = 0 ] || fail "S1120/$tag-probe-never-called — the wrapper probed the proxy $probed time(s) although --route-off was given: the off switch did not reach it"
  [ -f "$f" ] || { fail "S1120/$tag-child-started — no child environment recorded: $(tail -n 3 "$RP_RUN/stderr.log" 2>/dev/null | tr '\n' ' ')"; return 0; }
  [ "$(child_value "$f" ANTHROPIC_BASE_URL)" = "<unset>" ] \
    || fail "S1120/$tag-child-direct — the child holds ANTHROPIC_BASE_URL=$(child_value "$f" ANTHROPIC_BASE_URL): a --route-off run was routed through the proxy"
  grep -qx 'route=off' "$RP_RUN/meta" 2>/dev/null || fail "S1120/$tag-meta-route-off — meta has no route=off line"
  grep -qF -- "route_off=$WORDS" "$RP_RUN/meta" 2>/dev/null || fail "S1120/$tag-meta-words — meta does not record the human's words"
}

# expect_routed <tag> <env-file> <probed>: the wrapper probed and routed the child.
expect_routed() {
  local tag="$1" f="$2" probed="$3"
  [ "$probed" -ge 1 ] || fail "S1120/$tag-probed — the wrapper never probed the proxy, so it did not route"
  [ -f "$f" ] || { fail "S1120/$tag-child-started — no child environment recorded: $(tail -n 3 "$RP_RUN/stderr.log" 2>/dev/null | tr '\n' ' ')"; return 0; }
  [ "$(child_value "$f" ANTHROPIC_BASE_URL)" != "<unset>" ] \
    || fail "S1120/$tag-child-routed — the child has no ANTHROPIC_BASE_URL (a plant switched routing off)"
}

# expect_removed <tag> <env-file> <key>...: the ordinary plants are still removed.
expect_removed() {
  local tag="$1" f="$2" k
  shift 2
  for k in "$@"; do
    [ "$(child_value "$f" "$k")" = "<unset>" ] \
      || fail "S1120/$tag-$k-removed — the Claude child holds $k=$(child_value "$f" "$k") from its launching environment, although a dropped settings source names $k under env"
  done
}

[ -z "$(git -C "$RP_PROJ" status --porcelain)" ] || fail "S1120/fixture-clean — the fixture project is not clean: $(git -C "$RP_PROJ" status --porcelain | tr '\n' ' ')"

# --- case 1: the user file names SDG_MODEL_ROUTE, --route-off --------------------------------------
plant_clear
plant_user_route
launched user-route-off --route-off "$WORDS"
expect_direct user-route-off "$E" "$PROBED"
expect_removed user-route-off "$E" K_USER

# --- case 2: the local file names it, at the top and in a starting subdirectory ---------------------
plant_clear
plant_user_plain
plant_local_top
launched local-top-route-off --route-off "$WORDS"
expect_direct local-top-route-off "$E" "$PROBED"
expect_removed local-top-route-off "$E" K_USER K_LOCAL

plant_clear
plant_user_plain
plant_local_sub
RP_CWD="$RP_PROJ/sub/dir"
launched local-sub-route-off --route-off "$WORDS"
RP_CWD="$RP_PROJ"
expect_direct local-sub-route-off "$E" "$PROBED"
expect_removed local-sub-route-off "$E" K_USER K_LOCAL

# --- case 3: routed control, the same plants, no --route-off -----------------------------------------
plant_clear
plant_user_route
plant_local_top
launched routed-control
expect_routed routed-control "$E" "$PROBED"
expect_removed routed-control "$E" K_USER K_LOCAL
grep -qx 'route=routed' "$RP_RUN/meta" 2>/dev/null || fail "S1120/routed-control-meta-routed — meta has no route=routed line"

# --- case 4: an inherited SDG_MODEL_ROUTE=off alone never decides ------------------------------------
plant_clear
launched inherited-only
expect_routed inherited-only "$E" "$PROBED"
grep -qx 'route=routed' "$RP_RUN/meta" 2>/dev/null || fail "S1120/inherited-only-meta-routed — meta has no route=routed line"

# --- case 5: a resume with the user-file plant routes per the project's answer -----------------------
plant_clear
plant_user_route
launched resume-base
expect_routed resume-base "$E" "$PROBED"
rp_wait "$RP_RUN"
[ "$rp_l1" = "done" ] || fail "S1120/resume-base-done — the run is '$rp_l1', expected done"
n="$(rp_claude_calls)"
p="$(probe_calls)"
rp_run resume "$RP_RUN" "$RP/prompts/cont.md"
[ "$rp_st" = 0 ] || fail "S1120/resume-exit — resume exited $rp_st: $rp_all"
new="$(printf '%s\n' "$rp_out" | sed -n 's/^run=//p' | head -n 1)"
rp_until 30 test -e "$new/exit" || fail "S1120/resume-run-ends — the resumed run has no exit sentinel"
grep -qx -- '--resume' "$RP/stub/claude.$((n + 1)).argv" 2>/dev/null || fail "S1120/resume-is-a-resume — the resumed child has no --resume (fixture)"
RP_RUN="$new"
expect_routed resume "$RP/stub/claude.$((n + 1)).env" "$(( $(probe_calls) - p ))"
expect_removed resume "$RP/stub/claude.$((n + 1)).env" K_USER

test_done

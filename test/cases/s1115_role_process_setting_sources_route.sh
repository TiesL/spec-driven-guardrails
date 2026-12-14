#!/usr/bin/env bash
# S1115 — Through the real route-child.sh, a Claude role child carries `--setting-sources project` once in a project that links SDG's settings and in one that does not, and the wrapper's kill hook is added exactly as before, only where nothing is linked (#1069; AC4 argv half, AC1)
# Covers: F91
#
# Seam: `role-process.sh launch` as a process with the PATH stub `claude` of
# test/fixtures/role-process-helpers.sh and the guardrails clone's real
# route-child.sh (not the recorder), in the fixture project twice: first with no
# `.claude/settings.json`, then with a committed `.claude/settings.json` link to the
# clone's `settings/session-hooks.json` (the test route-child.sh makes, A61 addendum 1).
# The oracle for "the kill hook exactly as before" is the wrapper itself: the same
# wrapper called directly as `route-child.sh claude -- claude -p probe` in the same
# directory, whose inserted arguments (everything before `-p`) the launched child's argv
# must start with in the unlinked project, and which inserts nothing in the linked one.
# That direct call also shows the wrapper adds no `--setting-sources` of its own (A61,
# A69 addendum 5: unchanged). Nothing starts a real model.
# Red on the base head: role-process.sh passes no `--setting-sources`, so both launched
# argvs lack the pair.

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

[ -x "$RP_SCRIPT" ] || fail "S1115/exists — role-process.sh is missing or not executable in the clone"
cmp -s "$TEST_REPO_ROOT/route-child.sh" "$RP_SDG/route-child.sh" || fail "S1115/real-wrapper — the clone's route-child.sh is not the repository's (fixture)"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"

# direct_inserted <tag>: runs the clone's route-child.sh directly in the project, as
# `claude -- claude -p probe`; prints the arguments the wrapper put before `-p`, one per
# line, into $RP/direct.<tag>.inserted, and checks it added no --setting-sources itself.
direct_inserted() {
  local tag="$1" n
  n="$(rp_claude_calls)"
  (cd "$RP_PROJ" && exec env -i "${RP_ENV[@]}" "$RP_SDG/route-child.sh" claude -- claude -p probe) </dev/null >"$RP/direct.$tag.out" 2>"$RP/direct.$tag.err"
  rp_have_claude_call "$((n + 1))" || { fail "S1115/$tag-direct-started — the wrapper called directly started no child: $(cat "$RP/direct.$tag.err")"; return; }
  awk '$0 == "-p" { exit } { print }' "$RP/stub/claude.$((n + 1)).argv" >"$RP/direct.$tag.inserted"
  grep -q -- '^--setting-sources' "$RP/stub/claude.$((n + 1)).argv" \
    && fail "S1115/$tag-wrapper-adds-no-setting-sources — route-child.sh called directly added a --setting-sources (A61: it never does)"
  return 0
}

# launched <tag>: one conforming Claude launch; sets A to the child's argv file.
launched() {
  local tag="$1" n
  n="$(rp_claude_calls)"
  rp_launch QA claude "issue:$RP_WORK_ITEM"
  [ "$rp_st" = 0 ] || fail "S1115/$tag-launch-exit — launch exited $rp_st: $rp_err"
  rp_until 20 test -e "$RP_RUN/exit" || fail "S1115/$tag-run-ends — no exit sentinel"
  A="$RP/stub/claude.$((n + 1)).argv"
  [ -f "$A" ] || fail "S1115/$tag-child-started — no Claude child argv recorded"
}

# --- a project that does not link SDG's settings: the kill hook, then the flag --------------------
[ ! -e "$RP_PROJ/.claude/settings.json" ] || fail "S1115/unlinked-fixture — the fixture project already has .claude/settings.json"
direct_inserted unlinked
[ -s "$RP/direct.unlinked.inserted" ] && [ "$(sed -n 1p "$RP/direct.unlinked.inserted")" = --settings ] \
  || fail "S1115/unlinked-control-kill-hook — the wrapper called directly in an unlinked project inserted no --settings kill hook (fixture): $(tr '\n' ' ' <"$RP/direct.unlinked.inserted")"
grep -q -- '--kills-only' "$RP/direct.unlinked.inserted" || fail "S1115/unlinked-control-kills-only — the direct kill hook does not run git-guardrails --kills-only"
launched unlinked
d="$(rp_setting_sources_problem "$A")"
[ -z "$d" ] || fail "S1115/unlinked-setting-sources-project — the launched child's argv must hold '--setting-sources project' once, before the profile flags: $d"
k="$(wc -l <"$RP/direct.unlinked.inserted" | tr -d ' ')"
head -n "$k" "$A" | cmp -s - "$RP/direct.unlinked.inserted" \
  || fail "S1115/unlinked-kill-hook-as-before — the launched child's argv does not start with the wrapper's own kill-hook arguments: $(head -n "$k" "$A" | cut -c1-80 | tr '\n' ' ')"
[ "$(grep -cx -- '--settings' "$A")" = 1 ] || fail "S1115/unlinked-one-settings — the launched child holds $(grep -cx -- '--settings' "$A") --settings, expected the one kill hook"
grep -q -- '^--settings=' "$A" && fail "S1115/unlinked-no-attached-settings — the launched child holds an attached --settings"

# --- a project whose .claude/settings.json links SDG's settings: no kill hook, the flag all the same ---
mkdir -p "$RP_PROJ/.claude"
ln -s "$RP_SDG/settings/session-hooks.json" "$RP_PROJ/.claude/settings.json"
git -C "$RP_PROJ" add .claude/settings.json
git -C "$RP_PROJ" commit -q -m "link SDG's settings"
direct_inserted linked
[ ! -s "$RP/direct.linked.inserted" ] || fail "S1115/linked-control-nothing-inserted — the wrapper called directly in a linked project inserted arguments (fixture): $(tr '\n' ' ' <"$RP/direct.linked.inserted")"
launched linked
d="$(rp_setting_sources_problem "$A")"
[ -z "$d" ] || fail "S1115/linked-setting-sources-project — the launched child's argv must hold '--setting-sources project' once, before the profile flags: $d"
grep -q -- '^--settings' "$A" && fail "S1115/linked-no-kill-hook — the launched child in a linked project holds a --settings (the project hook loads; the wrapper adds nothing)"

test_done

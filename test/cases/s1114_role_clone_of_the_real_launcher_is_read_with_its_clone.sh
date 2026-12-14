#!/usr/bin/env bash
# S1114 — a role clone made by the real Codex launcher is read by the reporter as part of the clone that holds it, without running its configuration (#1065; A108 addendum 2 N2-N5, N9)
# Covers: F89, F90
#
# Seam: the real `role-process.sh launch --runtime codex` (the stub codex, the real codex-role-launch.sh and a recording
# route-child.sh of test/fixtures/role-process-helpers.sh) writes a role clone at <git dir>/sdg-runs/<issue>/<seq>-<Stage>-<16 hex>/clone
# of the fixture project; the real role-resources.sh (with the fake gh, lsof, git, find, awk and grep of
# test/fixtures/role-resources-726.sh) reads it. The child leaves an untracked file and makes one commit that nothing else
# holds, which the supervisor fetches into refs/remotes/codex-role/<issue>/<run>. The reporter must name both; after the file is
# gone and the commit is merged into the WIP branch and pushed, it must name neither. Then every git setting that runs a
# program (core.fsmonitor, core.hooksPath, core.pager, diff.external, core.sshCommand, remote.origin.uploadpack, a clean
# filter that an untracked .gitattributes selects) is planted in the role clone as a script that writes a marker file: no
# marker may exist after the reporter ran, the reasons are those of the unplanted clone, and no file under the role clone
# changed. A control runs unprotected git on a copy and must fire the markers the reporter is held to (fsmonitor, filter,
# uploadpack), so that the empty result proves something. Last, role clones that the fixture makes in the launcher's shape
# and then breaks (.git a gitfile; refs, objects or HEAD a link) read unverifiable:role-clone and end the run incomplete, while
# a link at clone or at sdg-runs/<issue> to a directory outside the clone, and a clean role clone, give no reason.
# (A108 addendum 3, rules T and R) The reporter runs from a second checkout of the project's origin, with the fake hosting service
# answering that origin's URL (the clone it reads must share the repository of the checkout and of the service). After section 3 the
# same settings are planted in the recorded clone's own .git/config, with the clone dirty so that they would have work to do: none may
# run, the reasons and every byte of the clone stay as they were, and an unprotected git on a copy runs three of them (the control).
# Not asserted: the order of reasons beyond the tokens, the number of git calls the reader makes, the wording of notes.
set -uo pipefail
# shellcheck disable=SC2154,SC2034
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"
# shellcheck source=../fixtures/agent-dispatch-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/agent-dispatch-helpers.sh"
# shellcheck source=../fixtures/role-process-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-process-helpers.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"

sandbox_create
trap 'rp_cleanup; sandbox_destroy' EXIT
rp_init
rp_fake_route_child
rr_init
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1114 — role-resources.sh is missing or not executable at the repository root"
[ -x "$RP_SCRIPT" ] || { fail "S1114 — role-process.sh is missing or not executable"; test_done; }

shape_ok() { # role-clone pipeline-clone desc -> a failure unless the role clone lies where the launcher puts one
  local rel; rel="${1#"$(rp_real "$2/.git")"/}"
  grep -Eq '^sdg-runs/[0-9]+/[0-9]+-[A-Za-z]+-[0-9a-f]{16}/clone$' <<<"$rel" \
    || fail "S1114 — $3: the role clone is at '$rel', not at sdg-runs/<issue>/<seq>-<Stage>-<16 hex>/clone"
}
reasons_of() { rr_verdict "$1" | sed -n 's/.* reason=\([^ ]*\).*/\1/p'; }
fired_markers() { local f out=""; for f in "$MARK"/fired-*; do [ -e "$f" ] && out="$out${f##*/} "; done; printf '%s' "$out"; }   # the marker files the planted scripts wrote

# (#1065, A108 addendum 3, rules T and R) The reporter runs in its own repository, and the repository that the hosting service answers for must
# be the one its checkout and the clone it reads share. The project of this case has its own origin (the bare remote of the launcher's fixture),
# so the reporter runs from a second checkout of that origin, with the fake service answering that origin's URL, not from the main checkout of
# the other fixture world; the runs over the clones of the other world (section 4) keep that checkout and the default answer.
REPCO="$W/reporter-co"
PURL="$RP/remote.git"
"$G" clone -q --branch main "$PURL" "$REPCO" 2>/dev/null || { fail "S1114 — the fixture could not clone the project's origin for the reporter"; test_done; }
rr_run_p() { RR_CLONE_URL="$PURL" rr_run --cwd "$REPCO" "$@"; }   # the reporter, run from a checkout of the project's origin

# --- the launcher makes a role clone; the child leaves a file and one commit --------------------------------------------
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"
rp_env_set "STUB_TOUCH=leftover.txt"    # an untracked file: the role clone is dirty
rp_env_set "STUB_COMMIT=1"              # one commit, with no git add: the file stays untracked
rp_launch Developer codex "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || { fail "S1114 — launch exited $rp_st: $rp_err"; test_done; }
RUN1="$RP_RUN"
rp_until 20 test -e "$RUN1/exit" || { fail "S1114 — the run has no exit sentinel"; test_done; }
RCL="$(rp_real "$RUN1/clone")"
PROJ="$(rp_real "$RP_PROJ")"
[ -d "$RCL/.git" ] && [ -e "$RCL/leftover.txt" ] || { fail "S1114 — the launcher's role clone is missing or the child left no file"; test_done; }
ref="$(rp_codex_ref "$RUN1")"
"$G" -C "$PROJ" rev-parse -q --verify "$ref^{commit}" >/dev/null || fail "S1114 — the supervisor did not fetch the child's commit into $ref"
shape_ok "$RCL" "$PROJ" "the real launcher's role clone"

# --- 1. the report reads the role clone of the real launcher ---------------------------------------------------------------
rr_issue 716 open; rr_pr 71 closed yes feature/716-x main
rr_record 716 clone "$PROJ" item
SCAN="$(rp_real "$RC")"
rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
expect_rc 0 "S1114 first report"
expect_result complete "S1114 first report"
expect_no_unsupported "S1114 first report"
expect_keep "$PROJ" role-clone:dirty "S1114 the child's untracked file, in a role clone the real launcher made"
expect_keep "$PROJ" role-clone:local-commits "S1114 the child's commit, fetched into refs/remotes/codex-role/* and merged nowhere"
base_reasons="$(reasons_of "$PROJ")"

# --- 2. planted configuration is never run ----------------------------------------------------------------------------------
MARK="$W/markers"; mkdir -p "$MARK/hooks"
mkscript() { # name body path -> an executable script that writes $MARK/fired-<name> and then runs body
  printf '#!/bin/sh\n: > "%s/fired-%s"\n%s\n' "$MARK" "$1" "$2" > "$3"; chmod +x "$3"
}
mkscript fsmonitor 'exit 0' "$MARK/fsmonitor.sh"
mkscript pager 'cat' "$MARK/pager.sh"
mkscript diffext 'exit 0' "$MARK/diffext.sh"
mkscript ssh 'exit 1' "$MARK/ssh.sh"
mkscript uploadpack 'exec git upload-pack "$@"' "$MARK/uploadpack.sh"
mkscript filter 'cat' "$MARK/clean.sh"
for h in post-index-change reference-transaction post-checkout pre-commit; do mkscript "hook-$h" 'exit 0' "$MARK/hooks/$h"; done
"$G" -C "$RCL" config core.fsmonitor "$MARK/fsmonitor.sh"
"$G" -C "$RCL" config core.hooksPath "$MARK/hooks"
"$G" -C "$RCL" config core.pager "$MARK/pager.sh"
"$G" -C "$RCL" config diff.external "$MARK/diffext.sh"
"$G" -C "$RCL" config core.sshCommand "$MARK/ssh.sh"
"$G" -C "$RCL" config remote.origin.uploadpack "$MARK/uploadpack.sh"
"$G" -C "$RCL" config filter.x.clean "$MARK/clean.sh"
printf 'README.md filter=x\n' > "$RCL/.gitattributes"     # selects the clean filter for a tracked file ...
touch -t 200001010000 "$RCL/README.md"                    # ... whose cached stat data no longer matches, so git must hash it
rm -f "$MARK"/fired-*                                     # (writing the configuration above ran nothing; this is only a precaution)
tree_before="$(rr_tree_sum "$RCL")"
: > "$FIX/git-calls.txt"
rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
expect_rc 0 "S1114 planted configuration"
expect_result complete "S1114 planted configuration"
expect_keep "$PROJ" role-clone:dirty "S1114 planted configuration: the role clone is still read (the checks below are not vacuous)"
expect_keep "$PROJ" role-clone:local-commits "S1114 planted configuration: the commit is still named"
[ "$(reasons_of "$PROJ")" = "$base_reasons" ] || fail "S1114 — the planted configuration changed the reasons: '$base_reasons' became '$(reasons_of "$PROJ")'"
fired="$(fired_markers)"
[ -z "$fired" ] || fail "S1114 — the reporter ran configuration of a role clone (a marker was written: $fired)"
[ "$(rr_tree_sum "$RCL")" = "$tree_before" ] || fail "S1114 — the reporter changed a file under the role clone: $(diff <(printf '%s\n' "$tree_before") <(rr_tree_sum "$RCL") | head -n 4 | tr '\n' '|')"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1114 — the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1114 planted configuration"
# control: unprotected git on a copy of the planted role clone does run what the reporter must not
rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$RCL" "$W/ctl/clone"
( cd "$W/ctl/clone" && { "$G" status --porcelain; "$G" ls-remote origin; } >/dev/null 2>&1 )
for m in fsmonitor filter uploadpack; do
  [ -e "$MARK/fired-$m" ] || fail "S1114 control — unprotected git did not run the planted $m: an empty marker directory above would prove nothing about it"
done
rm -rf "$W/ctl"; rm -f "$MARK"/fired-*

# --- 3. the leftover is gone, the child's commit is merged into the WIP branch and pushed: nothing is left to name --------------
rm -f "$RCL/leftover.txt" "$RCL/.gitattributes"
"$G" -C "$PROJ" merge -q --ff-only "$ref" || fail "S1114 — the fixture could not merge the fetched child commit into the WIP branch"
"$G" -C "$PROJ" push -q origin "wip/$RP_WORK_ITEM-fixture" || fail "S1114 — the fixture could not push the WIP branch"
rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
expect_result complete "S1114 after the merge and the push"
expect_due "$PROJ" "S1114 with the file gone and the commit merged and pushed, the role clone is no reason"
fired="$(fired_markers)"
[ -z "$fired" ] || fail "S1114 — the reporter ran configuration of a role clone after the merge ($fired)"

# --- 3b. the configuration of the recorded clone itself is never run either (A108 addendum 3, rule T) -------------------------------------
# The recorded clone is as untrusted as its role clone: a role, or a bug, can write its .git/config. The reporter runs from another checkout
# (REPCO), so none of the settings below may run when it reads $PROJ. $PROJ is made dirty first (an untracked .gitattributes that selects a
# clean filter for a tracked file whose cached stat data is stale), so that the filter, the file system monitor and the index refresh would
# have work to do; the reasons are recorded before the settings are planted and must not change, and no byte of the clone may change.
printf 'README.md filter=x\n' > "$PROJ/.gitattributes"
touch -t 200001010000 "$PROJ/README.md"
rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
expect_result complete "S1114 the recorded clone made dirty, before the settings are planted"
expect_keep "$PROJ" dirty "S1114 the recorded clone's untracked .gitattributes is named (the checks below are not vacuous)"
base_reasons="$(reasons_of "$PROJ")"
"$G" -C "$PROJ" config core.fsmonitor "$MARK/fsmonitor.sh"
"$G" -C "$PROJ" config core.hooksPath "$MARK/hooks"
"$G" -C "$PROJ" config core.pager "$MARK/pager.sh"
"$G" -C "$PROJ" config diff.external "$MARK/diffext.sh"
"$G" -C "$PROJ" config core.sshCommand "$MARK/ssh.sh"
"$G" -C "$PROJ" config remote.origin.uploadpack "$MARK/uploadpack.sh"
"$G" -C "$PROJ" config filter.x.clean "$MARK/clean.sh"
rm -f "$MARK"/fired-*
tree_before="$(rr_tree_sum "$PROJ")"; index_before="$(rr_index_sig "$PROJ")"
: > "$FIX/git-calls.txt"
rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
expect_rc 0 "S1114 planted configuration in the recorded clone"
expect_result complete "S1114 planted configuration in the recorded clone"
expect_keep "$PROJ" dirty "S1114 planted configuration in the recorded clone: it is still read"
[ "$(reasons_of "$PROJ")" = "$base_reasons" ] || fail "S1114 — the configuration planted in the recorded clone changed its reasons: '$base_reasons' became '$(reasons_of "$PROJ")'"
fired="$(fired_markers)"
[ -z "$fired" ] || fail "S1114 — the reporter ran the configuration of the clone it was reading (a marker was written: $fired)"
[ "$(rr_tree_sum "$PROJ")" = "$tree_before" ] || fail "S1114 — the reporter changed a file under the recorded clone: $(diff <(printf '%s\n' "$tree_before") <(rr_tree_sum "$PROJ") | head -n 4 | tr '\n' '|')"
[ "$(rr_index_sig "$PROJ")" = "$index_before" ] || fail "S1114 — the reporter rewrote the index of the recorded clone"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1114 — the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1114 planted configuration in the recorded clone"
# control: unprotected git on a copy of the recorded clone does run what the reporter must not
rm -rf "$W/ctl"; mkdir -p "$W/ctl"; cp -R "$PROJ" "$W/ctl/clone"
( cd "$W/ctl/clone" && { "$G" status --porcelain; "$G" ls-remote origin; } >/dev/null 2>&1 )
for m in fsmonitor filter uploadpack; do
  [ -e "$MARK/fired-$m" ] || fail "S1114 control — unprotected git did not run the planted $m in the recorded clone: an empty marker directory above would prove nothing about it"
done
rm -rf "$W/ctl"; rm -f "$MARK"/fired-*

# --- 4. a role clone that cannot be read as a plain clone is unverifiable, never clean ------------------------------------------
mkv() { # issue pr name -> $p: a recorded clone of merged item <issue> in the scan directory; its role clone, made as the launcher makes one, is $r
  rr_issue "$1" open; rr_pr "$2" closed yes "feature/$1-x" main
  p="$(rr_clone "$3")"; rr_record "$1" clone "$p" item
  r="$(rr_role_clone "$p" "$1" Implementation)"
  [ -d "$r/.git" ] || fail "S1114 — the fixture could not make a role clone for $3"
  shape_ok "$r" "$p" "$3"
}
mkv 1401 141 v-gitfile;  v1="$p"; rr_role_gitfile "$r"
mkv 1402 142 v-refs;     v2="$p"; rr_role_link "$r" refs
mkv 1403 143 v-objects;  v3="$p"; rr_role_link "$r" objects
mkv 1404 144 v-head;     v4="$p"; rr_role_link "$r" HEAD
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1401 1402 1403 1404
expect_rc 0 "S1114 unreadable role clones"
expect_result incomplete "S1114 a role clone that is not what git clone makes ends the run incomplete"
for q in "$v1" "$v2" "$v3" "$v4"; do
  expect_keep "$q" unverifiable:role-clone "S1114 a role clone that is not what git clone makes is unverifiable, not clean"
  [ -e "$q" ] || fail "S1114 — the reporter removed $q"
done
# a clean role clone gives no reason, and a link at clone or at sdg-runs/<issue> to a directory outside the clone is not a role clone
mkv 1405 145 v-clean;      v5="$p"
mkv 1406 146 v-link-clone; v6="$p"; mv "$r" "$W/outside-1406"; rr_role_edit "$W/outside-1406"; ln -s "$W/outside-1406" "$r"
mkv 1407 147 v-link-issue; v7="$p"; run7="$(dirname "$r")"; iss7="$(dirname "$run7")"
mv "$iss7" "$W/outside-1407"; ln -s "$W/outside-1407" "$iss7"; rr_role_edit "$W/outside-1407/$(basename "$run7")/clone"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1405 1406 1407
expect_rc 0 "S1114 ignored links"
expect_result complete "S1114 ignored links"
expect_due "$v5" "S1114 control: a clean role clone gives no reason"
expect_due "$v6" "S1114 a link at clone to a directory outside the clone is no role clone: nothing inside the pipeline clone is at stake"
expect_due "$v7" "S1114 a link at sdg-runs/<issue> to a directory outside the clone is not followed"
for q in "$W/outside-1406" "$W/outside-1407"; do [ -e "$q/." ] || fail "S1114 — the reporter removed $q"; done

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1114 — the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1114"
leak_dir_empty "$LEAK" "S1114"
test_done

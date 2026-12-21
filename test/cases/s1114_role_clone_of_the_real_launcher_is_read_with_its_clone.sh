#!/usr/bin/env bash
# S1114 — a role clone made by the real Codex launcher is read by the reporter as part of the clone that holds it, with the real Git in the role clone's own folder: its status, its local roots and its stash entries are read there, its preservation is proved against the holder's verified remote advertisement (a newer advertised tip that only the holder holds can prove the role's root), nothing in it or in the holder is changed by the read, and a role clone that cannot be read as a plain clone is unverifiable (#1065; A108 addendum 2 N2-N5, N9; addendum 9 "Role clones" and falsifier 79; the planted-program arms of rule T are retired with the view, Decision 135)
# Covers: F89, F90
#
# Seam: the real `role-process.sh launch --runtime codex` (the stub codex, the real codex-role-launch.sh and a recording
# route-child.sh of test/fixtures/role-process-helpers.sh) writes a role clone at <git dir>/sdg-runs/<issue>/<seq>-<Stage>-<16 hex>/clone
# of the fixture project; the real role-resources.sh (with the fake gh, lsof, git, find, awk and grep of
# test/fixtures/role-resources-726.sh) reads it. The child leaves an untracked file and makes one commit that nothing else
# holds, which the supervisor fetches into refs/remotes/codex-role/<issue>/<run>. The reporter must name both; after the file is
# gone and the commit is merged into the WIP branch and pushed, it must name neither (green now).
# Section 1 (red now): the role reader is the real Git in the role clone's own folder, a `status` call and a `stash list` call run there, and no git call runs in a repository other than the reporter's
# checkout, the holder and its role clone; the reporter reads the role clone through a view in its own scratch box. Section 2 (read-only, green now): with stale stat data in the role clone and in
# the holder, one run changes no byte of either (the index included, its size and modification time too) and runs no git write or fetch. Section 3c (falsifier 79, the real-launcher control that
# addendum 9 retains, green now and to stay green): a newer commit of the holder is pushed, so the advertised tip descends from the role's commit and is known only in the holder, not in the role clone;
# the same object ID is proved against that tip by Git in the holder, so the holder is `due`; a further commit that only the role clone holds, and a local branch that nothing advertises, still keep it
# with `role-clone:local-commits`. Last, role clones that the fixture makes in the launcher's shape and then breaks (.git a gitfile; refs, objects or HEAD a link) read
# unverifiable:role-clone and end the run incomplete, while a clean role clone gives no reason (green now). Section 5 (Review round 16, `cleanup-external-role-storage-counts-as-intact`, red now): a holder
# whose launcher storage lies OUTSIDE it, by a link at the sdg-runs root, at <issue>, at <run> or at clone (the launcher's `mkdir -p` follows a link at each), is kept `trash:not-movable-intact`, never due (a
# Trash move would carry the link only, and the role clone's unsaved work stays behind); the external storage and its work stay in place and no git call is made in it (Decision 135). Amendment 2 retires
# the premise of the two earlier controls (a link at clone and a link at <issue> read `due`: "nothing behind the link is at stake"); they are now two of the four positions of that section.
# (A108 addendum 3, rules T and R) The reporter runs from a second checkout of the project's origin, with the fake hosting service
# answering that origin's URL (the clone it reads must share the repository of the checkout and of the service).
# Not asserted: the order of reasons beyond the tokens, the number of git calls the reader makes, the wording of notes, whether a program that a clone's configuration names runs (Decision 135).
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
A9_CASE=S1114
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
A9_HOME="$W/acct/s1114"; mkdir -p "$A9_HOME"; RR_HOME="$A9_HOME"            # the account of the owner's git and of the reporter's run
[ -x "$RR_SCRIPT" ] || fail "S1114 — role-resources.sh is missing or not executable at the repository root"
[ -x "$RP_SCRIPT" ] || { fail "S1114 — role-process.sh is missing or not executable"; test_done; }

shape_ok() { # role-clone pipeline-clone desc -> a failure unless the role clone lies where the launcher puts one
  local rel; rel="${1#"$(rp_real "$2/.git")"/}"
  grep -Eq '^sdg-runs/[0-9]+/[0-9]+-[A-Za-z]+-[0-9a-f]{16}/clone$' <<<"$rel" \
    || fail "S1114 — $3: the role clone is at '$rel', not at sdg-runs/<issue>/<seq>-<Stage>-<16 hex>/clone"
}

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
rr_ctx_reset
rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
expect_rc 0 "S1114 first report"
expect_result complete "S1114 first report"
expect_no_unsupported "S1114 first report"
expect_keep "$PROJ" role-clone:dirty "S1114 control, green now: the child's untracked file, in a role clone the real launcher made"
expect_keep "$PROJ" role-clone:local-commits "S1114 control, green now: the child's commit, fetched into refs/remotes/codex-role/* and merged nowhere"
# the role reader is the real Git, in the role clone's own folder: its status, and its stash entries, are asked there; no view, no other repository
for sub in status stash; do
  [ "$(rr_calls_in "$RCL" "$sub" | grep -c .)" -ge 1 ] \
    || fail "S1114 (red now: the role clone is read through a view in the reporter's scratch box, not in its own folder) — no $sub call ran in the folder of the role clone the real launcher made"
done
foreign="$(rr_ctx_calls "$REPCO" "$PROJ" | awk -F'\t' '$1 == "foreign"' | head -n 3 | cut -c1-160 | tr '\n' '|')"
[ -z "$foreign" ] || fail "S1114 (red now: the view's git directory lies in the reporter's scratch box) — git ran in a repository that is neither the reporter's checkout nor the holder with its role clone: $foreign"

# --- 2. a read changes nothing: stale stat data in the role clone and in the holder, no byte and no index changed ---------------------------------
touch -t 200001010000 "$RCL/README.md" "$PROJ/README.md"   # the cached stat data no longer matches: a plain `git status` would rewrite the index
tree_rc="$(rr_tree_sum "$RCL")"; tree_pj="$(rr_tree_sum "$PROJ")"; idx_rc="$(rr_index_sig "$RCL")"; idx_pj="$(rr_index_sig "$PROJ")"
: > "$FIX/git-calls.txt"
rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
expect_rc 0 "S1114 read-only"
expect_result complete "S1114 read-only"
expect_keep "$PROJ" role-clone:dirty "S1114 read-only control, green now: the role clone is still read (the checks below are not vacuous)"
[ "$(rr_tree_sum "$RCL")" = "$tree_rc" ] || fail "S1114 control, green now — the reporter changed a file under the role clone: $(diff <(printf '%s\n' "$tree_rc") <(rr_tree_sum "$RCL") | head -n 4 | tr '\n' '|')"
[ "$(rr_tree_sum "$PROJ")" = "$tree_pj" ] || fail "S1114 control, green now — the reporter changed a file under the holder: $(diff <(printf '%s\n' "$tree_pj") <(rr_tree_sum "$PROJ") | head -n 4 | tr '\n' '|')"
[ "$(rr_index_sig "$RCL")" = "$idx_rc" ] || fail "S1114 control, green now — the reporter rewrote the index of the role clone (its size, modification time or bytes changed)"
[ "$(rr_index_sig "$PROJ")" = "$idx_pj" ] || fail "S1114 control, green now — the reporter rewrote the index of the holder (its size, modification time or bytes changed)"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1114 — the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1114 read-only"

# --- 3. the leftover is gone, the child's commit is merged into the WIP branch and pushed: nothing is left to name ---------------------------------
rm -f "$RCL/leftover.txt"
"$G" -C "$PROJ" merge -q --ff-only "$ref" || fail "S1114 — the fixture could not merge the fetched child commit into the WIP branch"
"$G" -C "$PROJ" push -q origin "wip/$RP_WORK_ITEM-fixture" || fail "S1114 — the fixture could not push the WIP branch"
rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
expect_result complete "S1114 after the merge and the push"
expect_due "$PROJ" "S1114 control, green now: with the file gone and the commit merged and pushed, the role clone is no reason"

# --- 3c. the advertised tip is newer than the role's root and only the holder has it (falsifier 79) ----------------------------------------------
role_root="$("$G" -C "$RCL" rev-parse HEAD)"
rr_commit "$PROJ" "newer work of the holder"
"$G" -C "$PROJ" push -q origin "wip/$RP_WORK_ITEM-fixture" || fail "S1114 — the fixture could not push the holder's newer commit"
newtip="$("$G" -C "$PROJ" rev-parse HEAD)"
ok3=1
if "$G" -C "$RCL" cat-file -e "$newtip^{commit}" 2>/dev/null; then fail "S1114 — premise broken (3c): the role clone holds the newer advertised tip $newtip: the arm would prove nothing about a tip that only the holder has"; ok3=0; fi
"$G" -C "$PROJ" merge-base --is-ancestor "$role_root" "$newtip" 2>/dev/null || { fail "S1114 — premise broken (3c): the role's root $role_root is no ancestor of the advertised tip $newtip in the holder"; ok3=0; }
[ "$("$G" -C "$PROJ" ls-remote origin "refs/heads/wip/$RP_WORK_ITEM-fixture" | cut -f1)" = "$newtip" ] || { fail "S1114 — premise broken (3c): the origin does not advertise $newtip for the WIP branch"; ok3=0; }
a9_premise "3c role clone" "$RCL" '' || ok3=0
if [ "$ok3" = 1 ]; then
  rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
  expect_rc 0 "S1114 3c"; expect_result complete "S1114 3c"
  expect_due "$PROJ" "S1114 3c control, green now (the real-launcher control that A108 addendum 9 retains): the same object ID is proved against the newer advertised tip by Git in the holder"
  # a role-only commit stays unproved: the root is no ancestor of any advertised tip
  rr_role_commit "$RCL"
  rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
  expect_keep "$PROJ" role-clone:local-commits "S1114 3c control, green now: a commit that only the role clone holds is no ancestor of an advertised tip, so it still keeps the holder"
  "$G" -C "$RCL" reset -q --hard "$role_root" || fail "S1114 — the fixture could not move the role clone back to its root"
  # a local branch of the role clone that nothing advertises keeps it too
  "$G" -C "$RCL" checkout -q -b role-side && rr_commit "$RCL" "only on the side branch" && "$G" -C "$RCL" checkout -q - \
    || fail "S1114 — the fixture could not make a local branch with an unadvertised commit in the role clone"
  rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
  expect_keep "$PROJ" role-clone:local-commits "S1114 3c control, green now: a local branch of the role clone that no advertised tip holds keeps the holder, whatever else is advertised"
fi

# --- 4. a role clone that cannot be read as a plain clone is unverifiable, never clean -------------------------------------------------------------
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
  expect_keep "$q" unverifiable:role-clone "S1114 control, green now: a role clone that is not what git clone makes is unverifiable, not clean"
  [ -e "$q" ] || fail "S1114 — the reporter removed $q"
done
# a clean role clone gives no reason
mkv 1405 145 v-clean;      v5="$p"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1405
expect_rc 0 "S1114 clean role clone"
expect_result complete "S1114 clean role clone"
expect_due "$v5" "S1114 control, green now: a clean role clone gives no reason"

# --- 5. launcher storage that lies outside the holder (Review round 16, cleanup-external-role-storage-counts-as-intact, W1.1) --------------------------------------------------------------
# The launcher puts a role clone at <git dir>/sdg-runs/<issue>/<run>/clone and creates the directories with `mkdir -p`, which follows a link at any of the four positions (the sdg-runs root, the
# <issue>, the <run> and the clone): the role clone then lies in storage OUTSIDE the holder. The reporter's walk (`find -type d`) never follows a link, and Rule L accepts the name `sdg-runs`, so it
# finds no role clone, and a Trash move of the holder carries only the link: the role's work stays behind in a place the move does not cover. A108 addendum 9 amendment 2, "Launcher storage": account
# for the root, issue, run and clone positions; "skipping a link gives no evidence that there were no role clones"; "a layout proved to leave launcher Git data outside the holder gives
# `trash:not-movable-intact` alongside other reasons"; "apply Decision 135 before any in-folder read and leave external role storage in place". This replaces the two controls of the earlier
# rounds (a link at clone, a link at sdg-runs/<issue>, both read `due`), which held a premise that amendment 2 retires: nothing behind the link is at stake. Each holder is a merged, clean,
# recorded clone, and each external role clone carries unsaved work (an edit), so the old verdict is the data-loss one. Per position, red now: keep ... trash:not-movable-intact and no due line. Green
# now: the external storage and its edit stay in place, and no git call runs in or names the external role clone (Decision 135: no in-folder read outside the managed layout).
ext_calls() { # physical-dir -> how many logged git calls name that directory or anything under it (the working directory, GIT_DIR, GIT_WORK_TREE or an argument)
  awk -F'\t' -v d="$1" 'index($1, d) == 1 || index($2, d) == 1 || index($3, d) == 1 || index($4, d) > 0 { c++ } END { print c + 0 }' "$FIX/git-ctx.txt"
}
ext_hold() { # position issue pr name -> $p (the holder), $ext (the physical external storage directory) and $extcl (the physical external role clone, with an edit in it): the launcher's role clone, the directory at <position> moved outside the holder and a link in its place; $r still spells the role clone's launcher path
  local pos="$1" run iss gd
  mkv "$2" "$3" "$4"
  gd="$(rr_phys "$p/.git")"; run="$(dirname "$r")"; iss="$(dirname "$run")"
  ext="$W/outside-$2"
  case "$pos" in
    root)  mv "$gd/sdg-runs" "$ext"; ln -s "$ext" "$gd/sdg-runs"; extcl="$ext/$(basename "$iss")/$(basename "$run")/clone" ;;
    issue) mv "$iss" "$ext"; ln -s "$ext" "$iss"; extcl="$ext/$(basename "$run")/clone" ;;
    run)   mv "$run" "$ext"; ln -s "$ext" "$run"; extcl="$ext/clone" ;;
    clone) mv "$r" "$ext"; ln -s "$ext" "$r"; extcl="$ext" ;;
  esac
  rr_role_edit "$extcl"
  ext="$(rr_phys "$ext")"; extcl="$(rr_phys "$extcl")"
}
ext_ok=1; ext_holders=(); ext_dirs=(); ext_cls=(); ext_names=(); ext_n=0
for pos in clone run issue root; do
  ext_n=$((ext_n + 1))
  ext_hold "$pos" "$((1405 + ext_n))" "$((145 + ext_n))" "v-ext-$pos"
  ext_holders+=("$p"); ext_dirs+=("$ext"); ext_cls+=("$extcl"); ext_names+=("$pos")
  hp="$(rr_phys "$p")"
  case "$ext/" in "$hp"/*) fail "S1114 premise (external $pos) — the external storage lies inside the holder: $ext"; ext_ok=0 ;; esac
  [ "$(rr_phys "$r")" = "$extcl" ] || { fail "S1114 premise (external $pos) — the launcher's path of the role clone does not lead to the external role clone: '$(rr_phys "$r")' (expected $extcl)"; ext_ok=0; }
  [ -d "$extcl/.git" ] && [ -n "$("$G" -C "$extcl" status --porcelain 2>/dev/null)" ] || { fail "S1114 premise (external $pos) — the external role clone is missing or has no unsaved work"; ext_ok=0; }
  a9_premise "external $pos holder" "$p" '' || ext_ok=0
done
if [ "$ext_ok" = 1 ]; then
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1406 1407 1408 1409
  expect_rc 0 "S1114 external launcher storage"
  expect_no_due "S1114 external launcher storage (red now: a holder whose launcher clones lie outside it reads due)"
  for k in "${!ext_holders[@]}"; do
    pn="${ext_names[$k]}"
    expect_keep "${ext_holders[$k]}" trash:not-movable-intact "S1114 (red now: the walk skips the link and Rule L accepts the name, so the holder reads due) — a link at the $pn position leaves the launcher's role clone outside the holder: the move would carry the link only"
    [ -d "${ext_dirs[$k]}" ] && [ -n "$("$G" -C "${ext_cls[$k]}" status --porcelain 2>/dev/null)" ] || fail "S1114 — the external storage or the unsaved work in it is gone ($pn): ${ext_dirs[$k]}"
    [ "$(ext_calls "${ext_dirs[$k]}")" = 0 ] || fail "S1114 control, green now — $(ext_calls "${ext_dirs[$k]}") git calls name the external storage at the $pn position (Decision 135: no in-folder Git outside the managed layout), the first: $(awk -F'\t' -v d="${ext_dirs[$k]}" 'index($1, d) == 1 || index($4, d) > 0 { print $4; exit }' "$FIX/git-ctx.txt" | cut -c1-120)"
  done
fi

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1114 — the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1114"
leak_dir_empty "$LEAK" "S1114"
echo "S1114: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done

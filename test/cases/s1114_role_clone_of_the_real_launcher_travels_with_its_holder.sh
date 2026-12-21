#!/usr/bin/env bash
# S1114 — a role clone made by the real Codex launcher travels with the clone that holds it: its unsaved work, its commit that nothing else holds and the ref that the supervisor fetched are no reason to keep the holder, no git call is aimed at the holder or at its role clone, a report changes no byte of either, a session that works in the role clone keeps the holder, and the holder moves in one call with the role clone inside it; a holder whose launcher storage lies outside it (a link at the sdg-runs root, at the issue, at the run or at the clone) is kept trash:not-movable-intact and its external storage stays where it is (#1065; Decision 143; A108 addendum 10 "Reporter" and the S1112-S1114 row of its handoff table; addendum 9 amendment 2 "Launcher storage" for the four external positions)
# Covers: F89, F90
#
# Seam: the real `role-process.sh launch --runtime codex` (the stub codex, the real codex-role-launch.sh and a recording
# route-child.sh of test/fixtures/role-process-helpers.sh) writes a role clone at <git dir>/sdg-runs/<issue>/<seq>-<Stage>-<16 hex>/clone
# of the fixture project; the real role-resources.sh (with the fake gh, lsof, git, find, awk and grep of
# test/fixtures/role-resources-726.sh) reports on it, and the cleaner of that fixture (rr_cleaner, with the Trash fake) moves it.
# The child leaves an untracked file and makes one commit that nothing else holds, which the supervisor fetches into
# refs/remotes/codex-role/<issue>/<run>.
# Design (Decision 143, addendum 10): the two due facts of the holder are its owning pull request (merged or closed) and the session list; what its role clone holds decides nothing, because the folder
# moves intact and the Trash retains it (the maintainer keeps what is in the Trash for at least seven days). The reporter runs no git in a candidate, a launcher child included: it reads no status, no stash,
# no ref and no advertised tip of the holder or of the role clone.
# Section 1 (red now: the reporter keeps the holder for `role-clone:dirty` and `role-clone:local-commits`, runs git in the holder and in the role clone): the holder is due, no git call is aimed at it or at its
# role clone, and a session that works in the role clone (a descendant of the holder) keeps it with active:session until that session is gone. Section 2 (a read-only control, green now and to stay green): with
# stale stat data in the role clone and in the holder, one run changes no byte of either, the index included (its size and modification time too), and runs no git write or fetch. Section 3 (red now: the move is
# not offered): the cleaner moves the holder once (one `-s -v <physical source>` call), one receipt names the exact path, the registered head and its source, the destination keeps the whole tree of the holder
# (the role clone, its unsaved file, its commit and the fetched ref), and nothing else is moved: the role clone makes no Trash call of its own. Section 4 (Review round 16,
# `cleanup-external-role-storage-counts-as-intact`; the keeps are green now and stay green, the no-git-call proof is red now): a holder whose launcher storage lies OUTSIDE it, by a link at the sdg-runs root, at
# <issue>, at <run> or at clone (the launcher's `mkdir -p` follows a link at each), is kept `trash:not-movable-intact`, never due (a Trash move would carry the link only, and the role clone's unsaved work would stay
# behind); the external storage and its work stay in place, and no git call is aimed at the holder or names the external storage. The data behind a link is not inspected.
# Retired with the design: the child reader (status, stash, local roots), its failure and layout arms (a gitfile, a link at refs, objects or HEAD of the role clone), the ancestry controls against the holder's
# advertised tip and against the role clone's own roots (falsifier 79), the dirty/local-commits verdicts of a role clone.
# (A108 addendum 3, rules T and R) The reporter runs from a second checkout of the project's origin, with the fake hosting service answering that origin's URL (the clone it reports on must share the repository
# of the checkout and of the service).
# Not asserted: the order of reasons beyond the tokens, the number of git calls the reporter makes in its own checkout, the wording of notes.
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
A9_CASE=S1114; RR_CASE=S1114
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
# be the one its checkout and the clone it reports on share. The project of this case has its own origin (the bare remote of the launcher's fixture),
# so the reporter runs from a second checkout of that origin, with the fake service answering that origin's URL, not from the main checkout of
# the other fixture world; the runs over the clones of section 4 keep that checkout and the default answer.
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
role_head="$("$G" -C "$RCL" rev-parse HEAD)"
[ "$("$G" -C "$PROJ" rev-parse "$ref^{commit}")" = "$role_head" ] || fail "S1114 premise — the fetched ref does not hold the role clone's own commit: the arm would not show a commit that only the role holds"

# --- 1. the holder of the real launcher's role clone is due; a session in the role clone keeps it -----------------------------------------------------
rr_issue 716 open; rr_pr 71 closed yes feature/716-x main
rr_record 716 clone "$PROJ" item
SCAN="$(rp_real "$RC")"
rr_ctx_reset
rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
expect_rc 0 "S1114 first report"
expect_result complete "S1114 first report"
expect_no_unsupported "S1114 first report"
expect_due "$PROJ" "S1114 (red now: role-clone:dirty and role-clone:local-commits keep it): the child's untracked file and its commit that only the role clone and a fetched ref hold are no reason to keep the holder; the folder moves intact"
[ -z "$(rr_git_into "$PROJ" "$RCL")" ] || fail "S1114 (red now: the role reader runs git in the holder and in the role clone) — $(rr_git_into "$PROJ" "$RCL" | grep -c .) git calls are aimed at the holder or its role clone, the first: $(rr_git_into "$PROJ" "$RCL" | head -n 1 | cut -f4 | cut -c1-120)"
rr_session_add "$RCL"
rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
expect_rc 0 "S1114 a session in the role clone"
expect_result complete "S1114 a session in the role clone"
expect_keep "$PROJ" active:session "S1114 (red now: no session list is read): the child works in its role clone, a descendant of the holder: the holder is kept while that session lasts"
rr_session_clear

# --- 2. a read changes nothing: stale stat data in the role clone and in the holder, no byte and no index changed ---------------------------------
touch -t 200001010000 "$RCL/README.md" "$PROJ/README.md"   # the cached stat data no longer matches: a plain `git status` would rewrite the index
tree_rc="$(rr_tree_sum "$RCL")"; tree_pj="$(rr_tree_sum "$PROJ")"; idx_rc="$(rr_index_sig "$RCL")"; idx_pj="$(rr_index_sig "$PROJ")"
: > "$FIX/git-calls.txt"
rr_run_p --session "$RR_SESSION" --scan "$SCAN" 716
expect_rc 0 "S1114 read-only"
expect_result complete "S1114 read-only"
rr_one "$PROJ" "S1114 read-only control, green now: the holder still gets a verdict (the checks below are not vacuous)" || true
[ "$(rr_tree_sum "$RCL")" = "$tree_rc" ] || fail "S1114 control, green now — the reporter changed a file under the role clone: $(diff <(printf '%s\n' "$tree_rc") <(rr_tree_sum "$RCL") | head -n 4 | tr '\n' '|')"
[ "$(rr_tree_sum "$PROJ")" = "$tree_pj" ] || fail "S1114 control, green now — the reporter changed a file under the holder: $(diff <(printf '%s\n' "$tree_pj") <(rr_tree_sum "$PROJ") | head -n 4 | tr '\n' '|')"
[ "$(rr_index_sig "$RCL")" = "$idx_rc" ] || fail "S1114 control, green now — the reporter rewrote the index of the role clone (its size, modification time or bytes changed)"
[ "$(rr_index_sig "$PROJ")" = "$idx_pj" ] || fail "S1114 control, green now — the reporter rewrote the index of the holder (its size, modification time or bytes changed)"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1114 — the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1114 read-only"

# --- 3. the cleaner moves the holder once, and the role clone, its work and the fetched ref travel inside it ----------------------------------------
SCRATCH_DEFAULT="$SCRATCH"; SCRATCH="$SCAN"
rr_cap pj "$PROJ" clone
sum_pj="$(rr_tree_sum "$PROJ")"
rel_rc="${RCL#"$src_pj"/}"
[ "$rel_rc" != "$RCL" ] || fail "S1114 premise — the role clone does not lie inside the physical source of the holder: $RCL ($src_pj)"
n0="$(rr_trash_n)"
RR_CLONE_URL="$PURL" CLN_CWD="$REPCO" rr_cleaner "$RR_SESSION" 716
rr_one_since "$n0" "$src_pj" "S1114 (red now: the holder is kept for its role clone) — the holder moves once, on its physical source; the role clone makes no call of its own"
rr_move_ok "$PROJ" "$id_pj" "$hd_pj" "$hs_pj" "the holder of the real launcher's role clone"
dest_pj="$(rr_dec "$(rr_field "$(rr_receipt "$PROJ" | head -n 1)" trash)")"
if [ -d "$dest_pj" ]; then
  [ "$(rr_tree_sum "$dest_pj")" = "$sum_pj" ] || fail "S1114 — the moved holder differs from the holder before the move (the role clone, its run directory or the Git data of either)"
  [ -f "$dest_pj/$rel_rc/leftover.txt" ] || fail "S1114 — the role clone's unsaved file did not travel inside the moved holder: $dest_pj/$rel_rc/leftover.txt"
  [ "$("$G" -C "$dest_pj/$rel_rc" rev-parse HEAD 2>/dev/null)" = "$role_head" ] || fail "S1114 — the role clone's own commit did not travel inside the moved holder"
  "$G" -C "$dest_pj" rev-parse -q --verify "$ref^{commit}" >/dev/null 2>&1 || fail "S1114 — the ref that the supervisor fetched ($ref) is not in the moved holder"
else fail "S1114 — the receipt of the holder names no directory of the Trash: nothing to compare with the holder before the move"; fi
SCRATCH="$SCRATCH_DEFAULT"

# --- 4. launcher storage that lies outside the holder (Review round 16, cleanup-external-role-storage-counts-as-intact, W1.1) -------------------------------------
# The launcher puts a role clone at <git dir>/sdg-runs/<issue>/<run>/clone and creates the directories with `mkdir -p`, which follows a link at any of the four positions (the sdg-runs root, the
# <issue>, the <run> and the clone): the role clone then lies in storage OUTSIDE the holder, and a Trash move of the holder carries only the link: the role's work stays behind in a place the move does not
# cover. A108 addendum 10 keeps this containment check for storage that an intact move must carry ("Reuse only the specific storage paths from `outside_layout` and `launcher_linked` for containment, including the
# launcher root, issue, run and clone positions. A link matters when it places required storage outside the folder"); the walk behind the link is retired. Each holder is a merged, clean, recorded clone, and each external
# role clone carries unsaved work (an edit): the old verdict is the data-loss one. Per position, the keep is green now; no git call anywhere near holder or storage is red now.
mkv() { # issue pr name -> $p: a recorded clone of merged item <issue> in the scan directory; its role clone, made as the launcher makes one, is $r
  rr_issue "$1" open; rr_pr "$2" closed yes "feature/$1-x" main
  p="$(rr_clone "$3")"; rr_record "$1" clone "$p" item
  r="$(rr_role_clone "$p" "$1" Implementation)"
  [ -d "$r/.git" ] || fail "S1114 — the fixture could not make a role clone for $3"
  shape_ok "$r" "$p" "$3"
}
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
  expect_result complete "S1114 external launcher storage (a keep that names its reason is no incomplete run)"
  expect_no_due "S1114 external launcher storage: a holder whose launcher clones lie outside it never reads due"
  for k in "${!ext_holders[@]}"; do
    pn="${ext_names[$k]}"
    expect_keep "${ext_holders[$k]}" trash:not-movable-intact "S1114 control, green now — a link at the $pn position leaves the launcher's role clone outside the holder: the move would carry the link only"
    [ -d "${ext_dirs[$k]}" ] && [ -n "$("$G" -C "${ext_cls[$k]}" status --porcelain 2>/dev/null)" ] || fail "S1114 — the external storage or the unsaved work in it is gone ($pn): ${ext_dirs[$k]}"
    [ "$(ext_calls "${ext_dirs[$k]}")" = 0 ] || fail "S1114 control, green now — $(ext_calls "${ext_dirs[$k]}") git calls name the external storage at the $pn position (the data behind a link is not inspected), the first: $(awk -F'\t' -v d="${ext_dirs[$k]}" 'index($1, d) == 1 || index($4, d) > 0 { print $4; exit }' "$FIX/git-ctx.txt" | cut -c1-120)"
    [ -z "$(rr_git_into "$(rr_phys "${ext_holders[$k]}")")" ] || fail "S1114 (red now: the holder is read in place) — $(rr_git_into "$(rr_phys "${ext_holders[$k]}")" | grep -c .) git calls are aimed at the holder with its launcher storage at the $pn position outside, the first: $(rr_git_into "$(rr_phys "${ext_holders[$k]}")" | head -n 1 | cut -f4 | cut -c1-120)"
  done
fi

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1114 — the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1114"
leak_dir_empty "$LEAK" "S1114"
echo "S1114: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done

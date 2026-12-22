#!/usr/bin/env bash
# S1114 — a role clone made by the real Codex launcher travels with the clone that holds it: its unsaved work, its commit that nothing else holds and the ref that the supervisor fetched are no reason to keep the holder, no git call is aimed at the holder or at its role clone, a report changes no byte of either, a session that works in the role clone keeps the holder, and the holder moves in one call with the role clone inside it; a holder whose launcher storage lies outside it (a link at the sdg-runs root, at the issue, at the run or at the clone) is kept trash:not-movable-intact and its external storage stays where it is, and so is a holder whose launcher storage cannot be looked up (the directory on the way to the link cannot be searched or listed: unknown is not intact), and so is a holder whose launcher directories the reporter cannot enumerate because its shell inherited noglob through SHELLOPTS (#1065; Decision 143; A108 addendum 10 "Reporter", its amendment 1 (rule N1) and the S1112-S1114 row of its handoff table; addendum 9 amendment 2 "Launcher storage" for the four external positions)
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
# Section 5 (Review round 18, `cleanup-unsearchable-git-dir-counts-as-intact`; A108 addendum 10 amendment 1, rule N1 "unknown is not intact", rows 4 to 7 of its table; red now): section 4 keeps a holder whose link the reporter SEES.
# Here the directory that holds the link is made unsearchable (5a the git directory, row 4; 5b sdg-runs, row 5; 5c an <issue> directory, row 6; 5d a <run> directory, row 7: 5a and 5d mode 000, 5b and 5c mode 600, so that the
# names of 5b and 5c can still be listed while the entry cannot be asked about) or unreadable (5e sdg-runs, 5f an <issue> directory: search but no read, mode 100, so that the link is there by name and the names cannot be listed).
# A lookup that cannot be made is UNKNOWN, and unknown is kept trash:not-movable-intact like a link (no unverifiable: reason, no note, no incomplete run). Today the failed lstat of an entry reads "no link" and the glob of a directory
# that cannot be read expands to nothing, so each holder reads due, moves, and leaves its role clone, with its unsaved work, outside. A control holder (readable, no link, a file beside each enumerated level, a run directory with
# no clone) stays due and is the cleaner's only move. Premises per arm, asserted without the reporter and printed. Modes are restored by rr_unlock_tree after the arm and in the EXIT trap. Not run by root.
# Section 6 (Review round 19, `cleanup-launcher-glob-skips-layout-entries`; rule N1 again, the enumeration of the launcher storage; red now): the reporter lists `sdg-runs` and each <issue> directory with a glob after `ls -A` has
# succeeded. A bash that inherits `noglob` through SHELLOPTS (`SHELLOPTS=noglob` in the environment of any caller) leaves each glob as its own pattern, so no entry is ever visited: a link at <issue>, <run> or clone is never
# asked about and the holder reads due, though every directory is readable and `ls -A` exits 0. Here the reporter (and the reporter of every cleaner step) runs through a case-local wrapper that sets SHELLOPTS=noglob in its
# environment, so the option is inherited exactly as a caller's would be; the case itself is not run with it. Four holders with the readable launcher layout of section 4 (6a link at the sdg-runs root, 6b at <issue>, 6c at <run>,
# 6d at clone; 6a is a green control: the root is asked about before any listing) and a link-free control (items 1417 to 1421). Required: a complete run, the control due, each holder kept trash:not-movable-intact only,
# and then, from the cleaner, exactly one Trash call (the control), no holder moved, no receipt, the external storage and its unsaved work in place. Premises: asserted without the reporter (a probe started the way the
# reporter is started: with the option the globs of the launcher directories stay literal while `ls -A` exits 0 and lists entries; without it they expand) and, in the reporter's own run, by a recording `ls` shim on its PATH
# (the shell of each call has the option set, and the listing of `sdg-runs` of every enumerated holder ended with status 0). Not skipped for root: no mode is taken away.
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
trap 'rp_cleanup; rr_unlock_tree "${W:-}"; sandbox_destroy' EXIT   # section 5: a mode that an arm took away is given back first (rm -rf cannot enter a directory without it, and a red run moves such a directory into the Trash directory)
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

# --- 5. unknown is not intact (Review round 18, cleanup-unsearchable-git-dir-counts-as-intact, class code; A108 addendum 10 amendment 1, rule N1, rows 4 to 7 of its table) -------------------------------------------------
# Section 4 keeps a holder whose launcher storage lies behind a link that the reporter SEES. The check asks `[ -L ]` at the four positions and lists the two enumerated levels (sdg-runs and an <issue> directory) with a glob. A directory
# that cannot be searched makes the lstat of its entries fail (EACCES) and the test reads false; a directory that cannot be read gives an empty glob: both read "no link". N1: the answer comes from the lookup's own outcome, a lookup
# that cannot be made is UNKNOWN, and unknown gives the keep that a link gives, trash:not-movable-intact and nothing else. Six arms, one holder each, the link of a section 4 holder hidden by the directory that holds it:
#   5a link at the sdg-runs root, the git directory unsearchable (mode 000)       row 4: whether .git/sdg-runs is a link cannot be asked
#   5b link at <issue>, sdg-runs unsearchable but listable (mode 600)             row 5: the names are listed, the entry cannot be asked about
#   5c link at <run>, the <issue> directory unsearchable but listable (mode 600)  row 6: the same one level down
#   5d link at clone, the <run> directory unsearchable (mode 000)                 row 7: whether <run>/clone is a link cannot be asked
#   5e link at <issue>, sdg-runs searchable but unreadable (mode 100)             row 5: the link is there by name, the names cannot be listed
#   5f link at <run>, the <issue> directory searchable but unreadable (mode 100)  row 6: the same one level down
# The control holder (item 1410) has a readable launcher layout and no link, with a regular file beside the directories of both enumerated levels and a second run directory that has no clone (a present entry that is neither a link
# nor a directory is skipped, a confirmed absence is no link): it reads due in both reports and is the cleaner's one move, so that the zero Trash calls for the six holders is no vacuous zero. Premises per arm, asserted without the
# reporter (printed; a failing premise names itself and the arm does not run): the bare `[ -L ]` is true for the link with the mode intact; with the directory restricted it reads false while the entry's state is unknown (lstat) and,
# for 5b and 5c, the shell still lists the name; or (5e, 5f) it still reads true by name while the shell's own listing gives no name; and with the mode restored the link is seen and listed. Order: every directory readable (the
# controls, green now), then restricted (the arm), then the cleaner. A user for whom these modes are no barrier (root) cannot make the arms: the case says so.
UN_TAG=(5a 5b 5c 5d 5e 5f)
UN_POS=(root issue run clone issue run)
UN_MODE=(000 600 600 000 100 100)
UN_WHAT=(
  "the git directory cannot be searched, so whether .git/sdg-runs is a link cannot be asked (row 4)"
  "sdg-runs can be listed but not searched, so whether its <issue> entry is a link cannot be asked (row 5)"
  "an <issue> directory can be listed but not searched, so whether its <run> entry is a link cannot be asked (row 6)"
  "a <run> directory cannot be searched, so whether <run>/clone is a link cannot be asked (row 7)"
  "sdg-runs can be searched but not listed, so the <issue> names cannot be read (row 5)"
  "an <issue> directory can be searched but not listed, so the <run> names cannot be read (row 6)"
)
un_names() { # dir -> the names that the shell's own listing of dir gives (the reporter lists with a glob), one per line; nothing when the directory cannot be listed
  local f
  for f in "$1"/* "$1"/.[!.]* "$1"/..?*; do
    [ "$f" = "$1/*" ] || [ "$f" = "$1/.[!.]*" ] || [ "$f" = "$1/..?*" ] || printf '%s\n' "${f##*/}"
  done
}
un_lists() { # dir name -> 0 when the shell's own listing of dir names that entry (no pipe: a reader that quits early would make the writer fail under pipefail)
  local l; l="$(un_names "$1")"
  case $'\n'"$l"$'\n' in *$'\n'"$2"$'\n'*) return 0 ;; esac
  return 1
}
un_premise() { # k -> 0 when the premises of arm k hold, asserted without the reporter; the directory of the arm is left restricted on success, restored on a failure
  local k="$1" t="${UN_TAG[$1]}" md="${UN_MODE[$1]}" lk="${un_link[$1]}" dr="${un_dir[$1]}" nm ok=0 msg=""
  nm="$(basename "$lk")"
  if [ ! -L "$lk" ] || ! un_lists "$dr" "$nm"; then fail "S1114 premise ($t) — with the mode intact the link $nm is not there, or the shell does not list it in ${dr##*/}"; return 1; fi
  chmod "$md" "$dr" || { chmod 755 "$dr"; fail "S1114 premise ($t) — the fixture could not set mode $md on ${dr##*/}"; return 1; }
  case "$md" in
    100) if [ -L "$lk" ] && [ -z "$(un_names "$dr")" ]; then ok=1; msg="at mode $md the link $nm is still there by name ([ -L ] is true) while the shell's own listing of ${dr##*/} gives no name"; fi ;;
    600) if [ ! -L "$lk" ] && [ ! -e "$lk" ] && [ "$(rr_state "$lk")" = unknown ] && un_lists "$dr" "$nm"; then ok=1; msg="at mode $md the bare [ -L ] and [ -e ] on $nm read false and its state (lstat) is unknown, while the shell still lists $nm in ${dr##*/}"; fi ;;
    *)   if [ ! -L "$lk" ] && [ ! -e "$lk" ] && [ "$(rr_state "$lk")" = unknown ]; then ok=1; msg="at mode $md the bare [ -L ] and [ -e ] on $nm read false and its state (lstat) is unknown"; fi ;;
  esac
  if [ "$ok" != 1 ]; then chmod 755 "$dr"; fail "S1114 premise ($t) — ${UN_WHAT[$k]}: at mode $md the lookup does not fail as the arm needs (state of $nm: $(rr_state "$lk"); listing: '$(un_names "$dr" | tr '\n' ' ')'): the arm shows nothing about the reporter"; return 1; fi
  chmod 755 "$dr"
  if [ ! -L "$lk" ] || ! un_lists "$dr" "$nm"; then fail "S1114 premise ($t) — with the mode restored the link $nm is not seen and listed in ${dr##*/}"; return 1; fi
  chmod "$md" "$dr"
  echo "S1114 premise ($t, ${UN_POS[$k]}): $msg; with the mode restored the link is seen and listed"
  return 0
}
un_ok=1; un_p=(); un_ext=(); un_extcl=(); un_link=(); un_dir=(); un_id=(); un_src=()
if [ "$(id -u)" = 0 ]; then
  echo "S1114 section 5: not run (this user searches and lists a directory whose permission bits are 000)"
  un_ok=0
else
  mkv 1410 150 v-un-ctl; un_ctl="$p"
  c_clone="$r"; c_run="$(dirname "$c_clone")"; c_iss="$(dirname "$c_run")"; c_runs="$(dirname "$c_iss")"
  : > "$c_runs/stray-file"; : > "$c_iss/stray-file"; mkdir -p "$c_iss/2-Implementation-a1b2c3d4e5f8/inputs"
  { [ -f "$c_runs/stray-file" ] && [ ! -L "$c_runs/stray-file" ] && [ -f "$c_iss/stray-file" ] && [ ! -L "$c_iss/stray-file" ] \
    && [ "$(rr_state "$c_iss/2-Implementation-a1b2c3d4e5f8/clone")" = absent ] && [ -d "$c_clone/.git" ] && [ ! -L "$c_run" ] && [ ! -L "$c_iss" ] && [ ! -L "$c_runs" ]; } \
    || { fail "S1114 premise (5 control) — the control holder's launcher layout is not as built (files beside the enumerated levels, a run directory without a clone, no link)"; un_ok=0; }
  a9_premise "5 control holder" "$un_ctl" '' || un_ok=0
  for k in 0 1 2 3 4 5; do
    ext_hold "${UN_POS[$k]}" "$((1411 + k))" "$((151 + k))" "v-un-${UN_TAG[$k]}"
    un_p[k]="$p"; un_ext[k]="$ext"; un_extcl[k]="$extcl"
    u_clone="$r"; u_run="$(dirname "$u_clone")"; u_iss="$(dirname "$u_run")"; u_runs="$(dirname "$u_iss")"; u_gd="$(dirname "$u_runs")"
    [ "$u_gd" = "$(rr_phys "$p/.git")" ] || { fail "S1114 premise (${UN_TAG[$k]}) — the launcher's path of the role clone does not stand under the git directory of its holder: '$u_gd' ($(rr_phys "$p/.git"))"; un_ok=0; }
    case "${UN_POS[$k]}" in
      root)  un_link[k]="$u_runs";  un_dir[k]="$u_gd" ;;
      issue) un_link[k]="$u_iss";   un_dir[k]="$u_runs" ;;
      run)   un_link[k]="$u_run";   un_dir[k]="$u_iss" ;;
      clone) un_link[k]="$u_clone"; un_dir[k]="$u_run" ;;
    esac
    hp="$(rr_phys "$p")"
    case "$ext/" in "$hp"/*) fail "S1114 premise (${UN_TAG[$k]}) — the external storage lies inside the holder: $ext"; un_ok=0 ;; esac
    [ "$(rr_phys "$r")" = "$extcl" ] || { fail "S1114 premise (${UN_TAG[$k]}) — the launcher's path of the role clone does not lead to the external role clone: '$(rr_phys "$r")' (expected $extcl)"; un_ok=0; }
    { [ -d "$extcl/.git" ] && [ -n "$("$G" -C "$extcl" status --porcelain 2>/dev/null)" ]; } || { fail "S1114 premise (${UN_TAG[$k]}) — the external role clone is missing or has no unsaved work"; un_ok=0; }
    a9_premise "5 ${UN_TAG[$k]} holder" "$p" '' || un_ok=0
  done
fi
if [ "$un_ok" = 1 ]; then
  # the controls: every directory readable (green now)
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1410 1411 1412 1413 1414 1415 1416
  expect_rc 0 "S1114 section 5 control"
  expect_result complete "S1114 section 5 control"
  expect_due "$un_ctl" "S1114 section 5 control, green now: a launcher layout that holds no link reads due, whatever else stands in it (a file beside the directories of the enumerated levels, a run directory with no clone)"
  for k in 0 1 2 3 4 5; do
    expect_keep_only "${un_p[$k]}" trash:not-movable-intact "S1114 section 5 control, green now (${UN_TAG[$k]}): with every directory readable the link at the ${UN_POS[$k]} position is seen: the move would carry the link only"
  done
  # the premises of each arm, without the reporter; each arm is left restricted
  for k in 0 1 2 3 4 5; do un_premise "$k" || un_ok=0; done
fi
if [ "$un_ok" = 1 ]; then
  # the arm: the report with the six directories restricted
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1410 1411 1412 1413 1414 1415 1416
  expect_rc 0 "S1114 section 5"
  expect_result complete "S1114 section 5 (a keep for a lookup that cannot be made adds no unverifiable: reason, no note and no incomplete run)"
  expect_no_unsupported "S1114 section 5"
  expect_due "$un_ctl" "S1114 section 5: the control holder beside them still reads due (the keeps end no run incomplete)"
  for k in 0 1 2 3 4 5; do
    expect_keep_only "${un_p[$k]}" trash:not-movable-intact "S1114 section 5 (${UN_TAG[$k]}, red now: due): ${UN_WHAT[$k]}: unknown is not intact, the holder is kept trash:not-movable-intact, and for that reason alone"
    un_id[k]="$(rr_ident "${un_p[$k]}")"; un_src[k]="$(rr_phys "${un_p[$k]}")"
  done
  ctl_src="$(rr_phys "$un_ctl")"
  n0="$(rr_trash_n)"
  rr_cleaner "$RR_SESSION" 1410 1411 1412 1413 1414 1415 1416
  rr_one_since "$n0" "$ctl_src" "S1114 section 5 (red now: all seven holders are due, so all seven are moved): the cleaner moves the control holder, once, and nothing else: a holder whose launcher storage cannot be looked up has zero move attempts"
  for k in 0 1 2 3 4 5; do
    t="${UN_TAG[$k]}"
    ! rr_called "${un_src[$k]}" || fail "S1114 section 5 ($t, red now) — the cleaner called the Trash on the holder whose launcher storage cannot be looked up: ${UN_WHAT[$k]}"
    { [ -d "${un_p[$k]}" ] && [ "$(rr_ident "${un_p[$k]}")" = "${un_id[$k]}" ]; } || fail "S1114 section 5 ($t, red now: the move is made, and every check of its success holds) — the holder is not in place with its identity"
    [ -z "$(rr_receipt "${un_p[$k]}")" ] || fail "S1114 section 5 ($t, red now) — a success receipt names the holder: $(rr_receipt "${un_p[$k]}" | head -n 1)"
    { [ -d "${un_ext[$k]}" ] && [ -n "$("$G" -C "${un_extcl[$k]}" status --porcelain 2>/dev/null)" ]; } || fail "S1114 section 5 ($t) — the external storage or the unsaved work in it is gone"
    [ -z "$(rr_git_into "${un_src[$k]}" "${un_ext[$k]}")" ] || fail "S1114 section 5 ($t) — git calls are aimed at the holder or at its external storage: the first $(rr_git_into "${un_src[$k]}" "${un_ext[$k]}" | head -n 1 | cut -f4 | cut -c1-100)"
  done
fi
rr_unlock_tree "$W"

# --- 6. noglob inherited through SHELLOPTS (Review round 19, cleanup-launcher-glob-skips-layout-entries, class code; A108 addendum 10 amendment 1, rule N1) --------------------------------------------------------------------
# The reporter lists `sdg-runs` and each <issue> directory with the globs "$d"/*, "$d"/.[!.]* and "$d"/..?* after `ls -A` of the directory has exited 0. A bash that inherits `noglob` from SHELLOPTS in its environment expands none
# of them: each is its own pattern, a pattern names an entry that is not there (a confirmed absence is no link, and not a directory), and so no entry below `sdg-runs` is visited. A link at <issue>, <run> or clone is never asked about
# and the holder reads due, with every directory readable and every listing successful. The option is given to the REPORTER only: it runs through a case-local wrapper (RR_SCRIPT) that starts it with SHELLOPTS=noglob in its environment, as
# a caller's environment would, so every report of the arm and every report of the cleaner's steps is such a run; this case, the fixture and the cleaner's own code run as before. Four holders with the readable launcher layout of section 4,
# one link each (6a at the sdg-runs root: asked about before any listing, so it is kept today and stays a green control; 6b at <issue>; 6c at <run>; 6d at clone) and a link-free control (6 control, item 1417, a regular file beside the
# directories of both enumerated levels and a run directory with no clone).
NG_DIR="$W/noglob"; mkdir -p "$NG_DIR/bin"
NG_WRAP="$NG_DIR/reporter-noglob.sh"
# shellcheck disable=SC2016  # "$@" is for the wrapper's own shell, not this one
printf '#!/bin/sh\nexec /usr/bin/env SHELLOPTS=noglob "%s" "$@"\n' "$RR_SCRIPT" > "$NG_WRAP"
cat > "$NG_DIR/probe.sh" <<'PROBE'
#!/usr/bin/env bash
# What a bash that is started the way the reporter is started sees of one directory: whether noglob is set in it, the status of `ls -A`, whether it lists an entry, and whether the three globs of the reporter stay as they are written.
d="$1"; f=no; case $- in *f*) f=yes ;; esac
ls -A -- "$d" >/dev/null 2>&1; rc=$?
l=no; [ -z "$(ls -A -- "$d" 2>/dev/null)" ] || l=yes
g=literal; for e in "$d"/* "$d"/.[!.]* "$d"/..?*; do case "$e" in "$d/*"|"$d/.[!.]*"|"$d/..?*") ;; *) g=expanded ;; esac; done
echo "option=$f ls=$rc listed=$l globs=$g"
PROBE
cat > "$NG_DIR/bin/ls" <<'SHIM'
#!/usr/bin/env bash
# A recording ls, put first on the reporter's PATH for this arm: whether noglob is set in the shell of this call (its own option and the SHELLOPTS that the reporter handed down), the status of the real ls, its arguments; then the real ls's answer.
"${RR_REAL_LS:?}" "$@"; rc=$?
f=no; case $- in *f*) f=yes ;; esac
o=no; case ":${SHELLOPTS:-}:" in *:noglob:*) o=yes ;; esac
printf '%s\t%s\t%s\t%s\n' "$f" "$o" "$rc" "$*" >> "$RR726_FIXTURE/ls-calls.txt"
exit "$rc"
SHIM
chmod +x "$NG_WRAP" "$NG_DIR/probe.sh" "$NG_DIR/bin/ls"
RR_REAL_LS="$(command -v ls)"; export RR_REAL_LS
NG_TAG=(6a 6b 6c 6d)
NG_POS=(root issue run clone)
NG_WHAT=(
  "a link at the sdg-runs root, asked about before any listing"
  "a link at <issue>, an entry of sdg-runs that the glob of the reporter would visit"
  "a link at <run>, an entry of an <issue> directory that the glob would visit"
  "a link at clone, in a <run> directory that the glob would visit"
)
ng_probe() { # dir noglob|plain -> $ng_out: what a bash started the way the reporter is started (PATH of the reporter, the option in the environment or not) sees of the directory
  if [ "$2" = noglob ]; then ng_out="$(env SHELLOPTS=noglob PATH="$RR_PATH" "$NG_DIR/probe.sh" "$1")"
  else ng_out="$(env -u SHELLOPTS PATH="$RR_PATH" "$NG_DIR/probe.sh" "$1")"; fi
}
ng_ok=1; ng_p=(); ng_ext=(); ng_extcl=(); ng_lk=(); ng_dr=(); ng_rn=(); ng_id=(); ng_src=()
mkv 1417 157 v-ng-ctl; ng_ctl="$p"
g_clone="$r"; g_run="$(dirname "$g_clone")"; g_iss="$(dirname "$g_run")"; g_runs="$(dirname "$g_iss")"
: > "$g_runs/stray-file"; : > "$g_iss/stray-file"; mkdir -p "$g_iss/2-Implementation-a1b2c3d4e5f8/inputs"
{ [ -f "$g_runs/stray-file" ] && [ ! -L "$g_runs/stray-file" ] && [ -f "$g_iss/stray-file" ] && [ ! -L "$g_iss/stray-file" ] \
  && [ "$(rr_state "$g_iss/2-Implementation-a1b2c3d4e5f8/clone")" = absent ] && [ -d "$g_clone/.git" ] && [ ! -L "$g_run" ] && [ ! -L "$g_iss" ] && [ ! -L "$g_runs" ]; } \
  || { fail "S1114 premise (6 control) — the control holder's launcher layout is not as built (files beside the enumerated levels, a run directory without a clone, no link)"; ng_ok=0; }
a9_premise "6 control holder" "$ng_ctl" '' || ng_ok=0
for k in 0 1 2 3; do
  ext_hold "${NG_POS[$k]}" "$((1418 + k))" "$((158 + k))" "v-ng-${NG_TAG[$k]}"
  ng_p[k]="$p"; ng_ext[k]="$ext"; ng_extcl[k]="$extcl"
  n_clone="$r"; n_run="$(dirname "$n_clone")"; n_iss="$(dirname "$n_run")"; n_runs="$(dirname "$n_iss")"; n_gd="$(dirname "$n_runs")"
  ng_rn[k]="$n_runs"
  [ "$n_gd" = "$(rr_phys "$p/.git")" ] || { fail "S1114 premise (${NG_TAG[$k]}) — the launcher's path of the role clone does not stand under the git directory of its holder: '$n_gd' ($(rr_phys "$p/.git"))"; ng_ok=0; }
  case "${NG_POS[$k]}" in
    root)  ng_lk[k]="$n_runs";  ng_dr[k]="$n_gd" ;;
    issue) ng_lk[k]="$n_iss";   ng_dr[k]="$n_runs" ;;
    run)   ng_lk[k]="$n_run";   ng_dr[k]="$n_iss" ;;
    clone) ng_lk[k]="$n_clone"; ng_dr[k]="$n_run" ;;
  esac
  hp="$(rr_phys "$p")"
  case "$ext/" in "$hp"/*) fail "S1114 premise (${NG_TAG[$k]}) — the external storage lies inside the holder: $ext"; ng_ok=0 ;; esac
  [ "$(rr_phys "$r")" = "$extcl" ] || { fail "S1114 premise (${NG_TAG[$k]}) — the launcher's path of the role clone does not lead to the external role clone: '$(rr_phys "$r")' (expected $extcl)"; ng_ok=0; }
  { [ -d "$extcl/.git" ] && [ -n "$("$G" -C "$extcl" status --porcelain 2>/dev/null)" ]; } || { fail "S1114 premise (${NG_TAG[$k]}) — the external role clone is missing or has no unsaved work"; ng_ok=0; }
  a9_premise "6 ${NG_TAG[$k]} holder" "$p" '' || ng_ok=0
done
if [ "$ng_ok" = 1 ]; then
  # the premises, without the reporter: every directory is readable and the link is seen and listed; started the way the reporter is started, with the option in the environment, the globs stay as written
  # while `ls -A` of sdg-runs exits 0 and lists an entry; without the option the same directory is expanded
  for k in 0 1 2 3; do
    t="${NG_TAG[$k]}"
    if [ ! -L "${ng_lk[$k]}" ] || ! un_lists "${ng_dr[$k]}" "$(basename "${ng_lk[$k]}")"; then fail "S1114 premise ($t) — the link $(basename "${ng_lk[$k]}") is not there, or the shell does not list it in ${ng_dr[$k]##*/}"; ng_ok=0; continue; fi
    ng_probe "${ng_rn[$k]}" noglob; ng_a="$ng_out"
    ng_probe "${ng_rn[$k]}" plain; ng_b="$ng_out"
    if [ "$ng_a" = "option=yes ls=0 listed=yes globs=literal" ] && [ "$ng_b" = "option=no ls=0 listed=yes globs=expanded" ]; then
      echo "S1114 premise ($t, ${NG_POS[$k]}): ${NG_WHAT[$k]}, every directory readable and the link seen and listed by the shell; a bash started as the reporter is, with SHELLOPTS=noglob: $ng_a; without it: $ng_b"
    else
      fail "S1114 premise ($t) — a bash started as the reporter is does not behave as the arm needs: with SHELLOPTS=noglob '$ng_a' (expected option=yes ls=0 listed=yes globs=literal), without it '$ng_b' (expected option=no ls=0 listed=yes globs=expanded): the arm shows nothing about the reporter"; ng_ok=0
    fi
  done
fi
if [ "$ng_ok" = 1 ]; then
  # the control without the option (green now): the same five holders, the reporter as every other section runs it; the layout is read as section 4 reads it, so that the arm below differs by the option alone
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1417 1418 1419 1420 1421
  expect_rc 0 "S1114 section 6 control without the option"
  expect_result complete "S1114 section 6 control without the option"
  expect_due "$ng_ctl" "S1114 section 6 control without the option, green now: the link-free layout reads due"
  for k in 0 1 2 3; do
    expect_keep_only "${ng_p[$k]}" trash:not-movable-intact "S1114 section 6 control without the option, green now (${NG_TAG[$k]}): ${NG_WHAT[$k]}: the glob expands, the link is seen, the holder is kept"
  done
  NG_SAVE_SCRIPT="$RR_SCRIPT"; NG_SAVE_PATH="$RR_PATH"
  RR_SCRIPT="$NG_WRAP"; RR_PATH="$NG_DIR/bin:$RR_PATH"   # the reporter, of this arm only, starts with the option and with the recording ls first on its PATH
  rr_ctx_reset; : > "$FIX/ls-calls.txt"
  rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1417 1418 1419 1420 1421
  expect_rc 0 "S1114 section 6"
  expect_result complete "S1114 section 6 (a keep for a layout that is not intact adds no unverifiable: reason, no note and no incomplete run; the option makes no other check of the reporter fail)"
  expect_no_unsupported "S1114 section 6"
  # the premises in the reporter's own run: the shell of every ls call that it made has the option, and it listed sdg-runs of each enumerated holder with status 0
  [ -s "$FIX/ls-calls.txt" ] || fail "S1114 premise (section 6) — the reporter made no ls call: the recording ls was not on its PATH, or nothing was listed"
  ng_bad="$(grep -vc "$(printf '^yes\tyes\t')" "$FIX/ls-calls.txt")"
  [ "$ng_bad" = 0 ] || fail "S1114 premise (section 6) — $ng_bad ls call(s) of the reporter ran in a shell without noglob (its own option, then the SHELLOPTS it handed down): $(grep -v "$(printf '^yes\tyes\t')" "$FIX/ls-calls.txt" | head -n 1 | tr '\t' ' ')"
  for pth in "$ng_ctl" "${ng_p[1]}" "${ng_p[2]}" "${ng_p[3]}"; do
    ng_want="$(printf 'yes\tyes\t0\t')-A -- $(rr_phys "$pth")/.git/sdg-runs"
    grep -qxF -- "$ng_want" "$FIX/ls-calls.txt" || fail "S1114 premise (section 6) — no ls call of the reporter listed $(rr_phys "$pth")/.git/sdg-runs with noglob set and status 0 (the glob after that listing is the lookup under test)"
  done
  echo "S1114 premise (section 6): the reporter made $(grep -c . "$FIX/ls-calls.txt") ls calls, each in a shell with noglob set, and listed sdg-runs of the control and of 6b, 6c and 6d with status 0"
  expect_due "$ng_ctl" "S1114 section 6 control, green now: a launcher layout that holds no link reads due under noglob too, whatever else stands in it"
  for k in 0 1 2 3; do
    expect_keep_only "${ng_p[$k]}" trash:not-movable-intact "S1114 section 6 (${NG_TAG[$k]}, $([ "$k" = 0 ] && echo 'green now: asked about before any listing' || echo 'red now: due')): ${NG_WHAT[$k]}: the glob of the reporter stays a pattern under noglob and visits nothing, the holder is kept trash:not-movable-intact, and for that reason alone"
    ng_id[k]="$(rr_ident "${ng_p[$k]}")"; ng_src[k]="$(rr_phys "${ng_p[$k]}")"
  done
  ng_csrc="$(rr_phys "$ng_ctl")"
  n0="$(rr_trash_n)"
  rr_cleaner "$RR_SESSION" 1417 1418 1419 1420 1421
  rr_one_since "$n0" "$ng_csrc" "S1114 section 6 (red now: the holders of 6b, 6c and 6d are due, so they are moved too): the cleaner moves the control holder, once, and nothing else, with the report and the recheck both run under noglob"
  for k in 0 1 2 3; do
    t="${NG_TAG[$k]}"
    ! rr_called "${ng_src[$k]}" || fail "S1114 section 6 ($t, red now) — the cleaner called the Trash on a holder whose launcher storage lies outside it: ${NG_WHAT[$k]}"
    { [ -d "${ng_p[$k]}" ] && [ "$(rr_ident "${ng_p[$k]}")" = "${ng_id[$k]}" ]; } || fail "S1114 section 6 ($t, red now: the move is made, and every check of its success holds) — the holder is not in place with its identity"
    [ -z "$(rr_receipt "${ng_p[$k]}")" ] || fail "S1114 section 6 ($t, red now) — a success receipt names the holder: $(rr_receipt "${ng_p[$k]}" | head -n 1)"
    { [ -d "${ng_ext[$k]}" ] && [ -n "$("$G" -C "${ng_extcl[$k]}" status --porcelain 2>/dev/null)" ]; } || fail "S1114 section 6 ($t) — the external storage or the unsaved work in it is gone"
    [ -z "$(rr_git_into "${ng_src[$k]}" "${ng_ext[$k]}")" ] || fail "S1114 section 6 ($t) — git calls are aimed at the holder or at its external storage: the first $(rr_git_into "${ng_src[$k]}" "${ng_ext[$k]}" | head -n 1 | cut -f4 | cut -c1-100)"
  done
  RR_SCRIPT="$NG_SAVE_SCRIPT"; RR_PATH="$NG_SAVE_PATH"
fi

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1114 — the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1114"
leak_dir_empty "$LEAK" "S1114"
echo "S1114: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done

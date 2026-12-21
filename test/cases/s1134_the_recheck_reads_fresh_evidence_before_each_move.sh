#!/usr/bin/env bash
# S1134 — the recheck before each move reads fresh evidence: a candidate that is due in the first report and gains a session (in the folder or in a descendant), loses its pull request's closed state (the PR is reopened), or meets an unavailable pull-request answer or an unavailable session list before its move is kept with its own reason, the Trash is not called, and the folder stays in place with its identity; a late edit, commit or untracked file changes neither due fact, so the folder still moves once, the file travels with it and the receipt states the registered head; the session list is read again for each candidate, so a session that appears for the second candidate keeps that one and not the first; a world in which nothing changes moves once (#1065 AC1, AC4, AC6, AC12; Decision 143; A108 addendum 10 "Action and log" step 1 and the S1130-S1135 row of its handoff table; the status, settings, ignore and Proc/configuration recheck of the view era, falsifier 78, is retired)
# Covers: F89, F90
#
# Design (Decision 143, addendum 10, "Action and log"): "Immediately before each move, use the same reporter with current GitHub and session data for all issues that name the folder or a separately registered
# descendant. Require a complete due verdict for the same directory instance ... Log a keep if either due fact no longer holds or the source identity or containment changes." The caller "obtains the list again for each
# action recheck". What the folder holds when it moves is never read: "Neither an unknown nor a changed head blocks a move", and the due folder can contain uncommitted and local-only work that the intact move and the Trash's
# retention recover. The seam is the adapter rr_cleaner of test/fixtures/role-resources-726.sh: the first report, CLN_BETWEEN evaluated for each candidate between the two reports (the changes below), a fresh report (fresh GitHub
# data from the fake service, the session list rewritten from RR_SESSIONS on every run), then the move or a logged keep (resource-kept: path=<p> reason=<the reporter's reason words>), in a new comment of the item.
# Worlds (each a recorded clone of a merged item in a scan directory of its own, each run once; premises are asserted):
#   ctl   nothing changes: the folder moves once, on its physical source, with one receipt (the registered head and its source);
#   ses   a session appears in the folder between the reports: kept active:session (red now: no session list is read, the folder moves);
#   desc  a session appears in a descendant of the folder: kept active:session (red now);
#   pr    the pull request is reopened between the reports: kept not-due (green now: the fresh read of GitHub is the base's own);
#   gh    the pull-request answer is unavailable at the recheck (RR_FAILURE=pulls): kept unverifiable:pulls, never moved on the first report's word (green now);
#   sl    the session list is unavailable at the recheck (the file is not there): kept unverifiable:sessions (red now: no session list is read, the folder moves);
#   late  an uncommitted edit, an untracked file and a commit on no ref appear between the reports: the folder still moves once and carries them, and the receipt states the REGISTERED head (red now: dirty, local-commits);
#   two   two due folders; a session appears in the first one only when it is its turn: it is kept, the other one moves (red now), so the data is fresh for each move, not once for the pass.
# Review round 17 (#1065) adds three arms:
#   dalias  (code, `cleanup-session-descendant-alias-misses-active-use`) a session appears between the reports under an outside LINK to a descendant of the folder (premise: the path is not spelled below the
#           folder and no lexical parent of it is the folder): kept active:session, zero Trash calls (red now: the folder moves);
#   two2    (test, `cleanup-recheck-case-allows-stale-second-session-list`) two due folders; the first one moves, and a session appears in the folder that is considered SECOND, before its turn: that one is
#           kept active:session, there is exactly one Trash call and no receipt for it. The arm does not say which folder comes first. An adapter that takes one fresh list before the first action and
#           reuses it for the pass would keep the first folder and move the second, satisfying every assertion of the arm `two`: the mutation control runs the arm against such an adapter
#           (CLN_STALE_SESSIONS) and the arm must report it;
#   reuse   (test, `cleanup-reused-path-receipt-borrows-head`) one folder registered under two merged items at DIFFERENT heads moves once, and the receipt under each item states that registration's
#           exact head (head-source registry). The mutation control runs it against an adapter that looks the head up by the path alone (CLN_HEAD_BY_PATH): the second item's receipt then carries the first
#           registration's head, and the arm must report it.
# Not asserted: the order in which the candidates are taken, the wording of the comment beyond the keep's path and reason words, the reports' other lines.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
G="$RR_REAL_GIT"
RR_CASE=S1134
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1134 — role-resources.sh is missing or not executable at the repository root"

NW=0
world() { # name -> a recorded clone of a merged item in a scan directory of its own, clean and unheld: $wp, $wi, the capture w (src_w id_w hd_w hs_w) and the call mark $wn0
  NW=$((NW + 1)); wi=$((3800 + NW)); rr_issue "$wi" open; rr_pr "$((wi + 1000))" closed yes "feature/$wi-x" main
  SCRATCH="$W/scan-$1"; mkdir -p "$SCRATCH"
  wp="$(rr_clone_in "$SCRATCH" "$1")"; rr_record "$wi" clone "$wp" item
  rr_cap w "$wp" clone; wn0="$(rr_trash_n)"
}
stays() { # desc -> no Trash call since the world was made, and the folder is in place with its identity
  rr_zero_since "$wn0" "$1"
  [ -d "$wp" ] && [ "$(rr_ident "$wp")" = "$id_w" ] || fail "S1134 — $1: the folder is not in place with its identity"
}
kept_has() { # path reason -> 0 when a cleanup comment holds a resource-kept: line for this path whose reasons (a comma-separated list) include this one
  local f l r hit="" pre="resource-kept: path=$(rr_enc "$1") reason="
  for f in "$FIX"/comment.*; do
    [ -e "$f" ] || continue
    while IFS= read -r l; do
      case "$l" in "$pre"*) r="${l#"$pre"}"; r="${r%% *}"; case ",$r," in *",$2,"*) hit=1 ;; esac ;; esac
    done < "$f"
  done
  [ -n "$hit" ]
}
kept_logged() { # path reason desc -> a cleanup comment holds a resource-kept: line for this path whose reasons (a comma-separated list) include this one
  kept_has "$1" "$2" || fail "S1134 — $3: no resource-kept: line names $1 with the reason $2 (the cleanup comments hold: $(cat "$FIX"/comment.* 2>/dev/null | grep -F 'resource-kept:' | head -n 3 | tr '\n' '|'))"
}
reset_world() { rr_session_clear; RR_FAILURE=""; RR_SESSIONS_MODE=ok; }

# --- ctl: nothing changes between the reports ---------------------------------------------------------------------------------------------------------------
world ctl
rr_cleaner "$RR_SESSION" "$wi"
out="$CLN_BEFORE"; expect_due "$wp" "S1134 ctl control: the passing world is due in its first report"
rr_one_since "$wn0" "$src_w" "S1134 ctl control: the due folder moves once, on its physical source"
rr_move_ok "$wp" "$id_w" "$hd_w" "$hs_w" "S1134 ctl control: one receipt with the registered head and its source"

# --- ses: a session appears in the folder between the reports ------------------------------------------------------------------------------------------------
world ses
CLN_BETWEEN='rr_session_add "$p"' rr_cleaner "$RR_SESSION" "$wi"; reset_world
stays "S1134 ses (red now: no session list is read, so a session that appears between the reports changes nothing): a session that works in the folder at its move keeps it"
kept_logged "$wp" active:session "S1134 ses: the keep is logged with its reason"

# --- desc: a session appears in a descendant of the folder -------------------------------------------------------------------------------------------------------
world desc
CLN_BETWEEN='mkdir -p "$p/sub/deeper" && rr_session_add "$p/sub/deeper"' rr_cleaner "$RR_SESSION" "$wi"; reset_world
stays "S1134 desc (red now): a session whose working directory is a descendant of the folder, started between the reports, keeps it"
kept_logged "$wp" active:session "S1134 desc: the keep is logged with its reason"

# --- dalias: a session appears under an outside link to a descendant of the folder between the reports (review round 17: cleanup-session-descendant-alias-misses-active-use) ----------------------------
# The link exists from the start; only the session list changes between the reports. Premise (asserted): the session's path is not spelled below the folder and neither it nor any lexical parent of it
# is the folder, so only a resolution of the whole path, every link followed, shows that the session works in the folder.
world dalias
mkdir -p "$wp/sub/deeper"; ln -s "$wp/sub/deeper" "$W/alias-late"
rr_enters_below_by_link "$W/alias-late" "$wp" || fail "S1134 dalias premise — $W/alias-late does not reach the folder only through a link to a directory below it"
CLN_BETWEEN='rr_session_add "$W/alias-late"' rr_cleaner "$RR_SESSION" "$wi"; reset_world
out="$CLN_BEFORE"; expect_due "$wp" "S1134 dalias premise: the first report finds the folder due, no session works there yet"
stays "S1134 dalias (red now: a walk of the path's own parents never meets the folder): a session that works under a link to a descendant of the folder, started between the reports, keeps it"
kept_logged "$wp" active:session "S1134 dalias: the keep is logged with its reason"

# --- pr: the pull request is reopened between the reports ---------------------------------------------------------------------------------------------------------
world pr
CLN_BETWEEN="rr_pr_state $((wi + 1000)) open no" rr_cleaner "$RR_SESSION" "$wi"; reset_world
stays "S1134 pr control, green now: a pull request that is reopened between the reports is not closed or merged any more"
kept_logged "$wp" not-due "S1134 pr: the keep is logged with its reason"

# --- gh: the pull-request answer is unavailable at the recheck --------------------------------------------------------------------------------------------------
world gh
CLN_BETWEEN='RR_FAILURE=pulls' rr_cleaner "$RR_SESSION" "$wi"; reset_world
stays "S1134 gh control, green now: an unavailable pull-request answer at the recheck keeps the folder, whatever the first report said"
kept_logged "$wp" unverifiable:pulls "S1134 gh: the keep is logged with its reason"

# --- sl: the session list is unavailable at the recheck ------------------------------------------------------------------------------------------------------------
world sl
CLN_BETWEEN='RR_SESSIONS_MODE=missing' rr_cleaner "$RR_SESSION" "$wi"; reset_world
stays "S1134 sl (red now: no session list is read): a session list that cannot be read at the recheck gives no proof that no session works in the folder"
kept_logged "$wp" unverifiable:sessions "S1134 sl: the keep is logged with its reason"

# --- late: an edit, an untracked file and a commit appear between the reports -------------------------------------------------------------------------------------
world late
CLN_BETWEEN='echo late > "$p/late.txt"; echo edit >> "$p/f"; rr_commit "$p" late-work' rr_cleaner "$RR_SESSION" "$wi"
one="$wn0"
rr_one_since "$one" "$src_w" "S1134 late (red now: the fresh report keeps a clone with a commit on no ref, a dirty tree and an untracked file): the folder still moves once"
rr_move_ok "$wp" "$id_w" "$hd_w" "$hs_w" "S1134 late: the receipt states the registered head and its source, not the commit made after it"
dest_w="$(rr_dec "$(rr_field "$(rr_receipt "$wp" | head -n 1)" trash)")"
if [ -d "$dest_w" ]; then
  [ -f "$dest_w/late.txt" ] && grep -q '^edit$' "$dest_w/f" || fail "S1134 late — the file and the edit that appeared between the reports did not travel with the folder: $dest_w"
  [ "$(rr_head_of "$dest_w")" != "$hd_w" ] || fail "S1134 late premise — the folder's last commit is still the registered head: the arm shows nothing about a changed head"
else fail "S1134 late — the receipt names no directory of the Trash: nothing to look into"; fi
reset_world

# --- two: the session list is read again for each candidate ---------------------------------------------------------------------------------------------------------
NW=$((NW + 1)); xi=$((3800 + NW)); rr_issue "$xi" open; rr_pr "$((xi + 1000))" closed yes "feature/$xi-x" main
NW=$((NW + 1)); yi=$((3800 + NW)); rr_issue "$yi" open; rr_pr "$((yi + 1000))" closed yes "feature/$yi-x" main
SCRATCH="$W/scan-two"; mkdir -p "$SCRATCH"
xp="$(rr_clone_in "$SCRATCH" two-x)"; rr_record "$xi" clone "$xp" item; rr_cap x "$xp" clone
yp="$(rr_clone_in "$SCRATCH" two-y)"; rr_record "$yi" clone "$yp" item; rr_cap y "$yp" clone
n0="$(rr_trash_n)"
CLN_BETWEEN='[ "$p" != "$xp" ] || rr_session_add "$p"' rr_cleaner "$RR_SESSION" "$xi" "$yi"; reset_world
rr_one_since "$n0" "$src_y" "S1134 two (red now: no session list is read, so the folder that a session works in moves): only the folder without a session moves"
rr_move_ok "$yp" "$id_y" "$hd_y" "$hs_y" "S1134 two: the folder that no session works in"
[ -d "$xp" ] && [ "$(rr_ident "$xp")" = "$id_x" ] || fail "S1134 two — the folder that a session works in is not in place with its identity"
kept_logged "$xp" active:session "S1134 two: the keep of the first folder is logged with its reason"

# --- two2: the list is read again for the SECOND candidate too (review round 17: cleanup-recheck-case-allows-stale-second-session-list) ------------------------------------------------------------------
# The arm `two` introduces its session when the first folder is considered and leaves the list as it is for the second, so an adapter that takes one fresh list before the first action and reuses it
# would keep the first folder and move the second, and every assertion of `two` holds. Here the first folder moves and the session appears only AFTER that move, in the folder that is considered second
# (the change is made when exactly one Trash call has been made since the pass began, so the arm does not say which folder comes first): that folder is kept active:session, there is exactly one Trash
# call and no receipt for it. The mutation control runs the same arm against the adapter that hands ONE list (the first fresh one) to the whole pass, and the arm must report it.
two_world() { # name -> two due folders, each in a scan directory of its own: $xp and $yp with their issues and captures (x, y), and the Trash mark $n0
  NW=$((NW + 1)); xi=$((3800 + NW)); NW=$((NW + 1)); yi=$((3800 + NW))
  rr_issue "$xi" open; rr_pr "$((xi + 1000))" closed yes "feature/$xi-x" main
  rr_issue "$yi" open; rr_pr "$((yi + 1000))" closed yes "feature/$yi-x" main
  SCRATCH="$W/scan-$1"; mkdir -p "$SCRATCH"
  xp="$(rr_clone_in "$SCRATCH" "$1-x")"; rr_record "$xi" clone "$xp" item; rr_cap x "$xp" clone
  yp="$(rr_clone_in "$SCRATCH" "$1-y")"; rr_record "$yi" clone "$yp" item; rr_cap y "$yp" clone
  n0="$(rr_trash_n)"
}
late_second() { # -> $viol: what is wrong with a pass in which the first folder moved and a session appeared in the second one before its turn (empty: the pass is right)
  local calls kp ik moved=0
  viol=""
  calls=$(( $(rr_trash_n) - n0 ))
  [ "$calls" = 1 ] || viol="$viol; $calls Trash calls, expected exactly one"
  [ -d "$xp" ] || moved=$((moved + 1)); [ -d "$yp" ] || moved=$((moved + 1))
  [ "$moved" = 1 ] || viol="$viol; $moved of the two folders moved, expected exactly one"
  if [ -d "$xp" ] && [ ! -d "$yp" ]; then kp="$xp"; ik="$id_x"
  elif [ -d "$yp" ] && [ ! -d "$xp" ]; then kp="$yp"; ik="$id_y"
  else return 0; fi   # none or both of them are in place: said above
  [ "$(rr_ident "$kp")" = "$ik" ] || viol="$viol; the folder that stays is not in place with its identity"
  [ -z "$(rr_receipt "$kp")" ] || viol="$viol; a receipt names the folder that a session works in"
  kept_has "$kp" active:session || viol="$viol; no resource-kept line names the folder that a session works in with the reason active:session"
  return 0
}
SECOND='[ "$(rr_trash_n)" = "$n0" ] || rr_session_add "$p"'   # the session appears in the candidate that is considered after the first move
two_world two2
[ -z "$RR_SESSIONS" ] || fail "S1134 two2 premise — the session list is not empty when the pass begins: $RR_SESSIONS"
CLN_BETWEEN="$SECOND" rr_cleaner "$RR_SESSION" "$xi" "$yi"; reset_world
out="$CLN_BEFORE"; expect_due "$xp" "S1134 two2 premise: the first report finds the first folder due"; expect_due "$yp" "S1134 two2 premise: the first report finds the second folder due"
late_second
[ -z "$viol" ] || fail "S1134 two2 (the list is read again for the second candidate): ${viol#; }"
if [ ! -e "$xp" ]; then rr_move_ok "$xp" "$id_x" "$hd_x" "$hs_x" "S1134 two2: the folder that was considered first moved once, with the registered head"
else rr_move_ok "$yp" "$id_y" "$hd_y" "$hs_y" "S1134 two2: the folder that was considered first moved once, with the registered head"; fi
two_world two2m
CLN_STALE_SESSIONS=1 CLN_BETWEEN="$SECOND" rr_cleaner "$RR_SESSION" "$xi" "$yi"; reset_world
late_second
[ -n "$viol" ] || fail "S1134 two2 mutation control — an adapter that hands one session list to the whole pass passes the arm: it cannot tell a list read again for the second candidate from a stale one"
echo "S1134 two2 mutation control: against the one-list adapter the arm reports '${viol#; }'"

# --- reuse: one folder registered under two merged items at DIFFERENT heads (review round 17: cleanup-reused-path-receipt-borrows-head) --------------------------------------------------------------
# The second item registers the folder after it moved on by a commit, so the two registrations hold two heads. The folder moves once, and the receipt under each item states THAT registration's exact head
# and head-source registry (the head is the last valid commit the registration recorded, never the folder's own state, and never another item's registration of the same path). The arm S1105 next-b
# holds the same world through the whole pass; this one is the quick one, and its mutation control runs it against the adapter that looks the head up by the path alone.
reuse_world() { # name -> one folder $rp registered for $ri, then, after a commit, for $rj: the heads $h_i and $h_j that the two registrations recorded, its capture (r) and the Trash mark $n0
  NW=$((NW + 1)); ri=$((3800 + NW)); NW=$((NW + 1)); rj=$((3800 + NW))
  rr_issue "$ri" open; rr_pr "$((ri + 1000))" closed yes "feature/$ri-x" main
  rr_issue "$rj" open; rr_pr "$((rj + 1000))" closed yes "feature/$rj-x" main
  SCRATCH="$W/scan-$1"; mkdir -p "$SCRATCH"
  rp="$(rr_clone_in "$SCRATCH" "$1")"
  h_i="$(rr_head "$rp")"; rr_record "$ri" clone "$rp" item
  rr_commit "$rp" second-registration
  h_j="$(rr_head "$rp")"; rr_record "$rj" clone "$rp" item
  rr_cap r "$rp" clone; n0="$(rr_trash_n)"
}
reuse_check() { # -> $viol: what is wrong with a pass that moved the reused folder (empty: one Trash call on its physical source, and under each item a receipt that states that registration's head)
  local pair item want body
  viol=""
  [ "$(rr_calls_since "$n0")" = "-s -v $src_r" ] || viol="$viol; the Trash calls were not exactly one -s -v <physical source>: $(rr_calls_since "$n0" | tr '\n' '|')"
  [ ! -e "$rp" ] || viol="$viol; the folder is still there"
  for pair in "$ri:$h_i" "$rj:$h_j"; do
    item="${pair%%:*}"; want="${pair#*:}"
    body="$(cat "$FIX"/comment."$item".* 2>/dev/null)"
    case "$body" in
      *"resource-removed: path=$(rr_enc "$rp") head=$want head-source=registry "*) ;;
      *) viol="$viol; the receipt under #$item does not state head=$want head-source=registry (it holds: $(printf '%s' "$body" | grep -F 'resource-removed:' | head -n 1 | cut -c1-200))" ;;
    esac
  done
  return 0
}
reuse_world reuse
{ [ "${#h_i}" = 40 ] && [ "${#h_j}" = 40 ] && [ "$h_i" != "$h_j" ]; } || fail "S1134 reuse premise — the two registrations must hold two different full heads: '$h_i' and '$h_j'"
[ "$(rr_field "$(cat "$FIX/lines.$ri")" head)" = "$h_i" ] && [ "$(rr_field "$(cat "$FIX/lines.$rj")" head)" = "$h_j" ] || fail "S1134 reuse premise — the records of the two items do not hold the heads that the folder had when each was registered"
rr_cleaner "$RR_SESSION" "$ri" "$rj"; reset_world
out="$CLN_BEFORE"; [ "$(printf '%s\n' "$out" | grep -c "^due $rp ")" = 2 ] || fail "S1134 reuse premise — the first report does not find the folder due under both registrations: $(printf '%s\n' "$out" | grep -F "$rp" | head -n 3 | tr '\n' '|')"
reuse_check
[ -z "$viol" ] || fail "S1134 reuse (a folder that two items register at different heads): ${viol#; }"
reuse_world reusem
CLN_HEAD_BY_PATH=1 rr_cleaner "$RR_SESSION" "$ri" "$rj"; reset_world
reuse_check
[ -n "$viol" ] || fail "S1134 reuse mutation control — an adapter that looks the head up by the path alone passes the arm: it cannot tell the second registration's head from the first one's"
echo "S1134 reuse mutation control: against the by-path adapter the arm reports '${viol#; }'"

leak_dir_empty "$LEAK" "S1134"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1134 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1134"
echo "S1134: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done

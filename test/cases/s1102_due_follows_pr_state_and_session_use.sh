#!/usr/bin/env bash
# S1102 — a recorded folder is due exactly when its item's PR is merged or closed on GitHub (into main, into a release branch or into any other base; for scope=release, its release PR) AND no session in the caller's session list works in the folder, in a descendant of it or under another spelling of it (physical identity); whoever created the record is irrelevant; an open, missing or ambiguous PR is a distinct keep; an unavailable PR list or session list is unverifiable and prints no due line; a reused clone must qualify for every registration; the issue's own state is no input at all (#1065 AC1, AC4, AC12; Decision 143; A108 addendum 10)
# Covers: F89
#
# World: rows of recorded clones (every record has a foreign owner, session S-other, no agent=, but one that the running session owns). The PR of the item is
# merged into main, merged into a release branch, merged into another base, closed unmerged (each due); open, missing with the issue open, missing with the
# issue closed, two PRs one of which is open (each kept; the reasons of open, missing and ambiguous are distinct); item=#12 against a merged feature/123-x
# (no PR of item 12: kept); scope=release with its release PR merged into main (due), open (not-due), missing, and with only its child's PR merged (not-due).
# Each row is then judged under one session list at a time: none (an empty list read successfully), a session in the folder, in a descendant, under a link to it
# and, where the volume folds letter case, under another case; a session in a sibling folder whose name merely starts with the same text, and in the parent
# directory (neither works in the folder); and a list that is omitted, missing, unreadable or malformed. Then the PR list fails, and the issue read fails.
# A108 addendum 10 (Decision 143), the design this case pins: two due facts, from GitHub (PR merged or closed) and the session list. Open, missing,
# ambiguous (more than one PR of the item) and unavailable PR answers are distinct keeps; an active session is a named keep in a complete report; an
# unavailable session list or PR list is unverifiable and the run is incomplete (no due line). Issue closure and a deleted WIP ref are no PR state. The
# reporter reads no issue state (a failing issue read changes no verdict), no owner, no disposition and no lock. Not asserted: the order of reasons, the
# reason words of a missing or ambiguous PR beyond their being distinct from each other and from not-due, and what an unrecorded evidence line says.
# Review round 17 (#1065) adds three arms, each red now for the finding's reason (premises asserted before every one):
#   `cleanup-session-descendant-alias-misses-active-use` (code): a session that enters through an OUTSIDE link to a DESCENDANT of the folder (a link to a directory two levels
#     down, a path that goes through a link to a child, a link to a child of a scope=release folder) works in the folder: keep active:session and nothing else. None of those paths is
#     spelled below the folder and no lexical parent of any is the folder, so only a resolution of the whole path finds it. Controls: a link below a lookalike sibling (a name that only
#     begins like the folder's) and a link to the folders' parent directory keep nothing. A session working directory that cannot be resolved (a link outside the folder whose target
#     lies inside it and is gone) is no proof that no session works there: unverifiable:sessions for the folder it was aimed at, the run incomplete, no due line; with the entry
#     gone the same world is due again.
#   `cleanup-pr-match-loses-head-repository` (code): the owning PR is the one whose HEAD lies in the verified repository. An item whose only PR is a fork's, merged or closed
#     unmerged, with the branch name that the item's PR would have, has no PR: the same keep as an item with none, and the cleanup moves nothing for it (zero Trash calls, no receipt).
#     Controls: a closed PR of the verified repository qualifies (into main, and into a release branch): due, and moved once. The service's answer is read for each premise
#     (the head's repository against the verified repository's), not taken from the fixture's variables.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1102 — role-resources.sh is missing or not executable at the repository root"
REL=release/742-process-hygiene
FOREIGN=S-other
HM="$(rr_head "$MAIN")"

row() { # name issue [scope] -> a clean clone with a foreign owner, recorded for that item, in $p
  p="$(rr_clone "$1")"; rr_record "$2" clone "$p" "${3:-item}" "$FOREIGN"
}
expect_kept() { # path desc -> a keep line (the reason words are not pinned)
  rr_one "$1" "$2" || return 0
  case "$line" in keep\ *) ;; *) fail "$2 — expected a keep, got: ${line//"$W"/…}" ;; esac
}
expect_dir_due() { # path desc -> the directory is due under every registration that names it: a due line names it and no keep line does (one registration, one line)
  local v; v="$(rr_verdict "$1")"
  [ -n "$v" ] || { fail "$2 — no verdict line names $1"; return 0; }
  grep -q '^keep ' <<<"$v" && fail "$2 — a keep line names $1: $(grep '^keep ' <<<"$v" | head -n 1 | sed "s#$W#…#g")"
  grep -q '^due ' <<<"$v" || fail "$2 — no due line names $1"
}
reasons_of() { rr_reasons "$(rr_verdict "$1")" | sort | tr '\n' ','; }   # path -> its reasons, sorted, comma-joined

# the PR is merged or closed: due
rr_issue 1201 open;   rr_pr 21 closed yes fix/1201-x main;          row due-main 1201;     r_main="$p"
rr_issue 1202 open;   rr_pr 22 closed yes feature/1202-x "$REL";     row due-rel 1202;      r_rel="$p"
rr_issue 1205 closed; rr_pr 25 closed no feature/1205-x main;        row due-closed 1205;   r_closed="$p"
rr_issue 1213 open;   rr_pr 33 closed yes feature/1213-x develop;    row due-other 1213;    r_other="$p"
rr_issue 1208 open;   rr_pr 29 closed yes release/1208-x main;       row rel-merged 1208 release; g_m="$p"
rr_issue 1240 open;   rr_pr 48 closed yes feature/1240-x main;       p="$(rr_clone own)"; rr_record 1240 clone "$p" item; own="$p"   # the running session's own record
# the PR is open, missing or ambiguous: kept, each in its own way
rr_issue 1203 open;   rr_pr 23 open no feature/1203-x main;          row keep-open 1203;    r_open="$p"
rr_issue 1204 open;                                                  row keep-miss 1204;    r_miss="$p"
rr_issue 1206 closed;                                                row keep-missc 1206;   r_missc="$p"
rr_issue 1207 open;   rr_pr 27 closed yes feature/1207-x main; rr_pr 28 open no feature/1207-y main; row keep-amb 1207; r_amb="$p"
rr_issue 12 open;     rr_pr 47 closed yes feature/123-x main;        row keep-12 12;        r_12="$p"
rr_issue 1209 open;   rr_pr 30 open no release/1209-x main;          row rel-open 1209 release;  g_o="$p"
rr_issue 1210 open;                                                  row rel-none 1210 release;  g_n="$p"
rr_issue 1211 open;   rr_pr 31 closed yes feature/1211-x main; rr_pr 32 open no release/1211-x main; row rel-child 1211 release; g_c="$p"
DUE_ROWS=("$r_main" "$r_rel" "$r_closed" "$r_other" "$g_m" "$own")
ISSUES="1201 1202 1205 1213 1208 1240 1203 1204 1206 1207 12 1209 1210 1211"

report() { # desc -> one report over every row with the session list as it stands: complete, nothing written
  rr_run --session "$RR_SESSION" --scan "$SCRATCH" $ISSUES
  expect_rc 0 "S1102 $1"; expect_result complete "S1102 $1"; expect_no_unsupported "S1102 $1"; expect_no_witness "S1102 $1"
}
all_due() { local q; for q in "${DUE_ROWS[@]}"; do expect_due "$q" "S1102 $1: $(basename "$q")"; done; }
all_kept_for() { # token desc -> every due-by-PR row is kept for exactly this one reason (the session fact), and no due line is printed
  local q; for q in "${DUE_ROWS[@]}"; do expect_keep_only "$q" "$1" "S1102 $2: $(basename "$q")"; done
  expect_no_due "S1102 $2"
}

# --- the interface: --sessions <file> is an option, the usage names it, an empty file read successfully is a list of no session ---
help="$("$RR_SCRIPT" --help 2>&1)"
case "$help" in *--sessions*) ;; *) fail "S1102 interface — the usage text does not name --sessions: $help" ;; esac
: > "$FIX/empty-sessions.txt"
rr_run --session "$RR_SESSION" --sessions "$FIX/empty-sessions.txt" --scan "$SCRATCH" 1201
expect_rc 0 "S1102 interface: --sessions <file> is accepted"
expect_result complete "S1102 interface: an empty file read successfully is a successful, empty list"
expect_due "$r_main" "S1102 interface: no session, PR merged into main: due"

# --- no session anywhere (an empty list): the PR state decides ---------------------------------------------------------------
report "an empty session list"
all_due "merged or closed PR, no session"
expect_keep "$r_open" not-due "S1102 an open PR is not due"
for q in "$r_miss" "$r_missc" "$r_amb" "$r_12" "$g_n"; do expect_kept "$q" "S1102 no single merged or closed PR of the item: kept ($(basename "$q"))"; done
expect_keep "$g_o" not-due "S1102 scope=release: the release PR is open"
expect_keep "$g_c" not-due "S1102 scope=release follows its own release PR: a merged child PR makes it no earlier due"
# no merge into main and no owner needed: the foreign-owned rows above are due; open, missing and ambiguous are three different answers
ro="$(reasons_of "$r_open")"; rm_="$(reasons_of "$r_miss")"; ra="$(reasons_of "$r_amb")"
[ -n "$ro" ] && [ -n "$rm_" ] && [ -n "$ra" ] || fail "S1102 — a kept row has no reason: open '$ro', missing '$rm_', ambiguous '$ra'"
[ "$ro" != "$rm_" ] || fail "S1102 — an open PR and a missing PR give the same keep ($ro): the two answers must be distinct"
[ "$ro" != "$ra" ] || fail "S1102 — an open PR and an ambiguous association give the same keep ($ro): the two answers must be distinct"
[ "$rm_" != "$ra" ] || fail "S1102 — a missing PR and an ambiguous association give the same keep ($rm_): the two answers must be distinct"
[ "$(reasons_of "$r_miss")" = "$(reasons_of "$r_missc")" ] || fail "S1102 — a closed issue changes the keep of an item with no PR ($(reasons_of "$r_missc") against $(reasons_of "$r_miss")): issue closure is no PR state"
for q in "$r_miss" "$r_missc" "$r_amb"; do
  rr_has_reason "$(rr_verdict "$q")" closed-unmerged && fail "S1102 — the retired closed-unmerged reason names $(basename "$q")"
done
v_ref="$(printf '%s\n' "$out" | grep -E '^(due|keep) ' | sort)"

# --- a session works in the folder, a descendant of it, or under another spelling of it: kept, for that reason only -----------------
rr_session_add "${DUE_ROWS[@]}" "$r_open"
report "a session in every folder"
all_kept_for active:session "a session works in the folder"
expect_kept "$r_open" "S1102 an open PR with a session in the folder: kept"
rr_session_clear
for q in "${DUE_ROWS[@]}"; do mkdir -p "$q/sub/deeper"; rr_session_add "$q/sub/deeper"; done
report "a session in a descendant of every folder"
all_kept_for active:session "a session works in a descendant"
rr_session_clear
ln -s "$r_main" "$W/alias-main"; ln -s "$g_m" "$W/alias-rel"
rr_session_add "$W/alias-main" "$W/alias-rel"
report "a session under a link to two folders"
expect_keep_only "$r_main" active:session "S1102 a session under a link to the folder works in the folder (physical identity)"
expect_keep_only "$g_m" active:session "S1102 the same for a scope=release folder"
for q in "$r_rel" "$r_closed" "$r_other" "$own"; do expect_due "$q" "S1102 control: a session under a link to another folder keeps this one nothing ($(basename "$q"))"; done
rr_session_clear
if rr_case_folds "$SCRATCH"; then
  up="$(printf '%s' "$r_rel" | tr 'a-z' 'A-Z')"
  if [ -d "$up" ] && [ "$(rr_ident "$up")" = "$(rr_ident "$r_rel")" ]; then
    rr_session_add "$up"
    report "a session under another letter case of the folder"
    expect_keep_only "$r_rel" active:session "S1102 on a volume that folds letter case, a session under another case works in the folder"
    expect_due "$r_main" "S1102 control: the other folders stay due"
    rr_session_clear
  else
    echo "S1102 note: the volume folds letter case but the upper-cased path does not name the folder; the case arm is skipped"
  fi
else
  echo "S1102 note: the volume does not fold letter case; the case arm is skipped"
fi
# controls: a session that is not in the folder keeps nothing. A sibling whose name only starts with the same text, and every ancestor, work elsewhere.
mkdir -p "${r_main}-2"
rr_session_add "${r_main}-2" "$SCRATCH" "$W"
report "sessions in a lookalike sibling folder and in its ancestors"
all_due "a session that does not work in the folder keeps nothing"
rr_session_clear

# --- a session that enters through an outside link to a DESCENDANT of the folder works in the folder (review round 17: cleanup-session-descendant-alias-misses-active-use) ---------------
# Each session path below is not spelled below its folder, is not the folder or a link to it, and has no lexical parent that is the folder (rr_enters_below_by_link, asserted for each): a walk
# of the path's own parents never meets the folder, so only a resolution of the whole path, every link followed, finds the folder above it. A link below a lookalike sibling (a name that only begins
# like the folder's: the physical path starts with the folder's text but not with its text and a slash) and a link to the folders' parent directory are the controls: neither works in the folder.
mkdir -p "$r_main/sub/deeper" "$r_rel/sub/deeper" "$g_m/sub" "${r_other}-2/sub"
ln -s "$r_main/sub/deeper" "$W/alias-deep"        # the session's path IS a link to a descendant, two levels down
ln -s "$r_rel/sub" "$W/alias-sub"                  # the session's path goes THROUGH a link to a child of the folder: <link>/deeper
ln -s "$g_m/sub" "$W/alias-child"                  # a link to a child of a scope=release folder
ln -s "${r_other}-2/sub" "$W/alias-lookalike"      # control: a link below a sibling whose name only begins like the folder's
ln -s "$SCRATCH" "$W/alias-up"                      # control: a link to the folders' parent directory
rr_enters_below_by_link "$W/alias-deep" "$r_main" || fail "S1102 premise (a link to a descendant) — $W/alias-deep does not reach $r_main only through a link to a directory below it"
rr_enters_below_by_link "$W/alias-sub/deeper" "$r_rel" || fail "S1102 premise (a path through a link to a child) — $W/alias-sub/deeper does not reach $r_rel only through a link to a directory below it"
rr_enters_below_by_link "$W/alias-child" "$g_m" || fail "S1102 premise (a link to a child of a scope=release folder) — $W/alias-child does not reach $g_m only through a link to a directory below it"
lk="$(rr_phys "$W/alias-lookalike")"; fo="$(rr_phys "$r_other")"
case "$lk" in
  "$fo"/*) fail "S1102 premise (a lookalike sibling) — the link lies below the folder: $lk" ;;
  "$fo"*) ;;
  *) fail "S1102 premise (a lookalike sibling) — the physical path of the link does not begin with the folder's text: $lk / $fo" ;;
esac
[ "$(rr_phys "$W/alias-up")" = "$(rr_phys "$SCRATCH")" ] || fail "S1102 premise (the parent directory) — the link does not lead to the folders' parent directory"
rr_session_add "$W/alias-deep" "$W/alias-sub/deeper" "$W/alias-child" "$W/alias-lookalike" "$W/alias-up"
report "sessions that enter through links to descendants, below a lookalike sibling and to the parent directory"
expect_keep_only "$r_main" active:session "S1102 (red now: a walk of the path's own parents never meets the folder) a session whose path is a link to a descendant two levels down works in the folder"
expect_keep_only "$r_rel" active:session "S1102 (red now) a session whose path goes through a link to a child of the folder works in the folder"
expect_keep_only "$g_m" active:session "S1102 (red now) the same for a scope=release folder: a link to a child of it"
for q in "$r_closed" "$r_other" "$own"; do expect_due "$q" "S1102 control: a link below a lookalike sibling and a link to the parent directory keep this folder nothing ($(basename "$q"))"; done
rr_session_clear

# --- a session working directory that cannot be resolved is no proof that no session works in the folder (review round 17, the same finding) -----------------------------------------------
# The entry is a link outside the folder whose target lies INSIDE the folder and is gone (a directory deleted under a session): its path cannot be resolved, and the folder that it was aimed at cannot be
# shown free of a session. The folder reads unverifiable:sessions, the run is incomplete and prints no due line; with the entry gone, the same world is due again (the control).
ln -s "$r_main/sub/gone-since" "$W/alias-dangling"
{ [ -L "$W/alias-dangling" ] && [ ! -e "$W/alias-dangling" ] && [ ! -e "$r_main/sub/gone-since" ]; } || fail "S1102 premise (a working directory that cannot be resolved) — $W/alias-dangling is not a link whose target is gone"
[ -z "$(rr_phys "$W/alias-dangling")" ] || fail "S1102 premise (a working directory that cannot be resolved) — the link resolves to $(rr_phys "$W/alias-dangling")"
case "$(readlink "$W/alias-dangling")" in "$r_main"/*) ;; *) fail "S1102 premise (a working directory that cannot be resolved) — the link is not aimed at a path inside $r_main" ;; esac
rr_session_add "$W/alias-dangling"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" $ISSUES
expect_rc 0 "S1102 a working directory that cannot be resolved"
expect_result incomplete "S1102 (red now: the entry falls through as no session) a working directory that cannot be resolved leaves session use unknown: the run is incomplete and prints no due line"
expect_keep "$r_main" unverifiable:sessions "S1102 (red now) a working directory that cannot be resolved: the folder that its link was aimed at is kept unverifiable:sessions"
expect_no_due "S1102 a working directory that cannot be resolved"
rr_session_clear
report "the same world with the unresolvable entry gone"
all_due "control: without the unresolvable entry every folder is due again"

# --- an omitted, missing, unreadable or malformed session list: unverifiable, and no due line ------------------------------------
for mode in omit missing unreadable malformed-relative malformed-control malformed-nul; do
  if [ "$mode" = unreadable ] && [ "$(id -u)" = 0 ]; then continue; fi   # root reads a file with no permission bits: the arm proves nothing there
  RR_SESSIONS_MODE="$mode" rr_run --session "$RR_SESSION" --scan "$SCRATCH" $ISSUES
  expect_rc 0 "S1102 session list $mode"
  expect_result incomplete "S1102 session list $mode: a folder that is due by its PR cannot be judged without the list: the run is incomplete and prints no due line"
  for q in "${DUE_ROWS[@]}"; do expect_keep "$q" unverifiable:sessions "S1102 session list $mode: $(basename "$q") is kept unverifiable:sessions"; done
done
RR_SESSIONS_MODE=ok

# --- an unavailable PR list is unverifiable for every row, and a different keep from open, missing and ambiguous ------------------
RR_FAILURE=pulls rr_run --session "$RR_SESSION" --scan "$SCRATCH" $ISSUES
expect_rc 0 "S1102 the PR list fails"
expect_result incomplete "S1102 the PR list fails: the run is incomplete and prints no due line"
for q in "$r_main" "$r_rel" "$g_m" "$r_open" "$r_miss" "$r_amb"; do expect_keep "$q" unverifiable:pulls "S1102 the PR list fails: $(basename "$q") is kept unverifiable:pulls"; done
ru="$(reasons_of "$r_main")"
for x in "$ro" "$rm_" "$ra"; do [ "$ru" != "$x" ] || fail "S1102 — an unavailable PR list gives the same keep as another PR answer ($ru): it must be distinct"; done

# --- the issue's own state is no input: a failing issue read changes no verdict ---------------------------------------------------
RR_FAILURE=issues rr_run --session "$RR_SESSION" --scan "$SCRATCH" $ISSUES
expect_rc 0 "S1102 the issue read fails"
expect_result complete "S1102 the issue read fails: nothing reads the state of an issue, so the run stays complete"
[ "$(printf '%s\n' "$out" | grep -E '^(due|keep) ' | sort)" = "$v_ref" ] || fail "S1102 — a failing issue read changed a verdict: $(diff <(printf '%s\n' "$v_ref") <(printf '%s\n' "$out" | grep -E '^(due|keep) ' | sort) | head -n 4 | tr '\n' '|')"

# --- scope=pipeline does not exist: the record is rejected as an invalid scope, the run is incomplete --------------------------------
rr_issue 1231 open
pipe="$SCRATCH/pipe-1231"; mkdir -p "$pipe"
rr_rawrec 1231 "kind=scratch path=$pipe session=$FOREIGN item=#1231 scope=pipeline base=main head=$HM created=2026-11-28T10:00:00Z"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1231
expect_rc 0 "S1102 scope=pipeline"
expect_rejected_not_due "$pipe" "S1102 scope=pipeline is not a scope (an unrecorded line for the scanned directory may name it)"
grep -q 'invalid scope' <<<"$err" || fail "S1102 — the note for scope=pipeline does not say invalid scope (stderr: $(printf '%s' "$err" | head -n 2))"

# --- the owning PR is the one whose HEAD lies in the verified repository (review round 17: cleanup-pr-match-loses-head-repository) ------------------------------------------------------
# The reporter asks the hosting service for the PRs of the verified repository (every state) and matches an item's PR by the branch name of its head. A fork's PR with that branch name is a PR of
# the verified repository (its base is there) whose head lies elsewhere: it is no PR of the item. Items: only a fork's merged PR (1301), only a fork's PR closed unmerged (1302), the verified
# repository's own PR merged into a release branch (1303) and closed unmerged into main (1304), and no PR at all (1305, the reference keep for "no PR"). Each premise reads the fake service's answer.
FK="$W/scan-fork"; FORK=fork-owner/repo-726
rr_issue 1301 open; rr_pr 71 closed yes feature/1301-x main "$FORK"
rr_issue 1302 open; rr_pr 72 closed no  fix/1302-x main "$FORK"
rr_issue 1303 open; rr_pr 73 closed yes feature/1303-x "$REL"
rr_issue 1304 open; rr_pr 74 closed no  fix/1304-x main "$RR_REPO"
rr_issue 1305 open
fk_m="$(rr_clone_in "$FK" fork-merged)"; rr_record 1301 clone "$fk_m" item
fk_u="$(rr_clone_in "$FK" fork-closed)"; rr_record 1302 clone "$fk_u" item
ow_r="$(rr_clone_in "$FK" own-release)"; rr_record 1303 clone "$ow_r" item
ow_m="$(rr_clone_in "$FK" own-main)"; rr_record 1304 clone "$ow_m" item
fk_n="$(rr_clone_in "$FK" no-pr)"; rr_record 1305 clone "$fk_n" item
vr="$(rr_gh_repo_field .full_name)"
[ -n "$vr" ] && [ "$vr" = "$RR_REPO" ] || fail "S1102 premise (the verified repository) — the service names '$vr', expected '$RR_REPO'"
for pr in 71:feature/1301-x 72:fix/1302-x; do
  h="$(rr_gh_pr_field "${pr%%:*}" .head.repo.full_name)"; r="$(rr_gh_pr_field "${pr%%:*}" .head.ref)"
  { [ -n "$h" ] && [ "$h" != "$vr" ] && [ "$r" = "${pr#*:}" ]; } || fail "S1102 premise (a fork's PR #${pr%%:*}) — the service answers head repository '$h' and head branch '$r'; expected another repository than '$vr' and the branch ${pr#*:}"
done
for pr in 73 74; do
  h="$(rr_gh_pr_field "$pr" .head.repo.full_name)"
  [ -n "$h" ] && [ "$h" = "$vr" ] || fail "S1102 premise (the verified repository's own PR #$pr) — the service answers head repository '$h', expected '$vr'"
done
[ "$(rr_gh_pr_field 73 .base.ref)" = "$REL" ] || fail "S1102 premise — PR #73 is not into the release branch: '$(rr_gh_pr_field 73 .base.ref)'"
rr_run --session "$RR_SESSION" --scan "$FK" 1301 1302 1303 1304 1305
expect_rc 0 "S1102 a fork's PR"
expect_result complete "S1102 a fork's PR: every read could be made"
expect_no_unsupported "S1102 a fork's PR"; expect_no_witness "S1102 a fork's PR"
expect_kept "$fk_m" "S1102 (red now: due) an item whose only PR is a fork's merged PR has no owning PR: kept"
expect_kept "$fk_u" "S1102 (red now: due) an item whose only PR is a fork's PR closed unmerged has no owning PR: kept"
rf0="$(reasons_of "$fk_n")"
{ [ -n "$rf0" ] && [ "$(reasons_of "$fk_m")" = "$rf0" ] && [ "$(reasons_of "$fk_u")" = "$rf0" ]; } || fail "S1102 (red now) — a fork's PR must give the keep of an item with no PR at all ('$rf0'), got '$(reasons_of "$fk_m")' for the merged one and '$(reasons_of "$fk_u")' for the unmerged one"
expect_due "$ow_r" "S1102 control: a closed PR of the verified repository into a release branch qualifies: due"
expect_due "$ow_m" "S1102 control: a PR of the verified repository closed unmerged into main qualifies: due"
# the cleanup moves nothing for an item that has no owning PR, and moves each folder whose PR is the verified repository's once
SCRATCH_KEEP="$SCRATCH"; SCRATCH="$FK"
rr_cap fkm "$fk_m" clone; rr_cap fku "$fk_u" clone; rr_cap fkn "$fk_n" clone; rr_cap owr "$ow_r" clone; rr_cap owm "$ow_m" clone
RR_CASE=S1102; n0="$(rr_trash_n)"
rr_cleaner "$RR_SESSION" 1301 1302 1303 1304 1305
SCRATCH="$SCRATCH_KEEP"
[ "$(( $(rr_trash_n) - n0 ))" = 2 ] || fail "S1102 (red now: a fork's PR makes its folder due) — $(( $(rr_trash_n) - n0 )) Trash calls for the five folders, expected two (the verified repository's own): $(rr_calls_since "$n0" | tr '\n' '|')"
for nm in fkm fku fkn; do
  eval "q=\$src_$nm; i0=\$id_$nm"
  rr_called "$q" && fail "S1102 (red now) — the Trash was called on the folder of an item with no owning PR: $q"
  { [ -d "$q" ] && [ "$(rr_ident "$q")" = "$i0" ]; } || fail "S1102 (red now) — the folder of an item with no owning PR is not in place with its identity: $q"
done
for q in "$fk_m" "$fk_u" "$fk_n"; do [ -z "$(rr_receipt "$q")" ] || fail "S1102 (red now) — a receipt names the folder of an item with no owning PR: $q"; done
rr_move_ok "$ow_r" "$id_owr" "$hd_owr" "$hs_owr" "S1102 control: the verified repository's PR into a release branch: the folder moves once"
rr_move_ok "$ow_m" "$id_owm" "$hd_owm" "$hs_owm" "S1102 control: the verified repository's PR closed unmerged into main: the folder moves once"

# --- a clone reused for a next item must qualify for every registration it has --------------------------------------------------
SCR="$W/scan-reuse"
rr_issue 1250 open; rr_pr 50 closed yes feature/1250-x main      # the first item: merged
rr_issue 1251 open                                               # the next item the manager gave the same clone: no PR yet
reuse="$(rr_clone_in "$SCR" reuse)"
rr_record 1250 clone "$reuse" item "$FOREIGN"; rr_record 1251 clone "$reuse" item "$FOREIGN"
rr_run --session "$RR_SESSION" --scan "$SCR" 1250 1251
expect_result complete "S1102 a reused clone"
expect_kept "$reuse" "S1102 the first item merged but the clone is registered for a next item that has no PR yet: kept (one verdict per directory, the strictest)"
rr_session_add "$reuse"
rr_run --session "$RR_SESSION" --scan "$SCR" 1250 1251
expect_keep "$reuse" active:session "S1102 a session that works in the reused clone on the next item keeps it, through the same rule"
rr_session_clear
rr_pr 51 closed yes feature/1251-x main                          # the next item merges too
rr_run --session "$RR_SESSION" --scan "$SCR" 1250 1251
expect_result complete "S1102 a reused clone whose every registration qualifies"
expect_dir_due "$reuse" "S1102 control: both items merged and no session works there: due"

leak_dir_empty "$LEAK" "S1102"
test_done

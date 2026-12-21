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

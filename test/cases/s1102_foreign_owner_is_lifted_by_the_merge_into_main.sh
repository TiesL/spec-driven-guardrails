#!/usr/bin/env bash
# S1102 — the owner clause of a foreign session's resource is lifted by exactly two facts, the item's PR merged into main (for scope=release: the release PR) or a valid disposition for that path (its decision follows the grammar of a decision: an https URL with a dotted host and a path), never by another line, and never in place of another check, the work in a launcher-made role clone inside the clone included (#1065 AC4, AC12; A108 addendum 1 M3, M8, addendum 2 N9, addendum 3 P7)
# Covers: F89
#
# World: every record has a foreign owner (session S-other, no agent=). Rows: the item PR merged into main (clone,
# worktree, scratch: due); merged into a release branch, open, none, closed unmerged (kept, owner-unverified);
# scope=release (due once the release PR merged into main, not-due while open); a valid disposition (due), and a
# disposition for another path, without decision=, a pasted suggest line, one from a foreign login and one whose
# decision is a placeholder (`<URL>`), `TBD` or an http URL, or (A108 addendum 3, P7) an `https://` value that breaks the
# grammar of a decision (`https:///record`, `https://x`, `https://host`, `https://.com/x`) (kept, owner-unverified,
# closed-unmerged), against two decisions that follow it (due); each
# other check still keeps a lifted resource, among them (A108 addendum 2) the work in a role clone inside it: a dirty
# one, one with a commit nothing else holds, one with a stash entry, one with a lock in its git directory (each kept for
# its role-clone reason, the owner clause lifted) and a clean one (due); a stash record; item=#12 against
# feature/123-x; after-merge: and pipeline-done: lines; scope=pipeline. Not asserted: the order of reasons beyond the
# tokens, the wording of notes.
#
# A108 addendum 9 (falsifier 80/81; the disposition table keeps S1102's lifecycle and disposition controls): the owner clause is still
# lifted by exactly those two facts and by nothing else, and a lifted resource is still kept by every other check. What changes is the
# worktree and the stash record: a registered linked worktree and a standalone stash record keep their Git data outside any folder that a
# Trash move could carry, so each is kept trash:not-movable-intact even when the owner clause is lifted by the merge, and never due.
#
# Review round 15 (`cleanup-release-lifecycle-failure-leaves-report-complete`, W1.1, last section): "An unavailable lifecycle answer produces an
# `unverifiable:` reason for either scope" (addendum 9, point 2). Three worlds of their own, each a run of its own over its own scan directory: a scope=release record
# whose item's issue lookup fails while the pull request list is read, next to an unrelated eligible clone (red now: the release branch maps an unknown state to not-due, so the
# run is complete and the clone is due); the same failure for an item-scope record (green now: unverifiable:issue); a release record whose issue lookup succeeds, its release PR open
# (green now: not-due, the run is complete and the eligible clone is due).
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1102 — role-resources.sh is missing or not executable at the repository root"
REL=release/742-process-hygiene
URL=https://github.com/TiesL/spec-driven-guardrails/issues/1065#issuecomment-1102
FOREIGN=S-other
HM="$(rr_head "$MAIN")"

fc() { # issue name scope -> a clean clone with a foreign owner in $p
  p="$(rr_clone "$2")"; rr_record "$1" clone "$p" "${3:-item}" "$FOREIGN"
}
fw() { # issue name -> a linked worktree with a foreign owner in $p
  p="$W/wts/$2"; "$G" -C "$MAIN" worktree add -q "$p" -b "wip/726-$2" origin/main 2>/dev/null; rr_record "$1" worktree "$p" item "$FOREIGN"
}
fs() { # issue name -> a scratch directory with a foreign owner in $p
  p="$SCRATCH/$2"; mkdir -p "$p"; echo n > "$p/n"; rr_record "$1" scratch "$p" item "$FOREIGN"
}

# 1. the item PR merged into main: due, for each kind
rr_issue 1201 open; rr_pr 21 closed yes fix/1201-x main
fc 1201 a-clone; a_c="$p"; fw 1201 a-wt; a_w="$p"; fs 1201 a-scr; a_s="$p"
# 2. merged into a release branch, open, none, closed unmerged without a disposition: kept, as S738 has it
rr_issue 1202 open; rr_pr 22 closed yes feature/1202-x "$REL"
fc 1202 b-clone; b_c="$p"; fw 1202 b-wt; b_w="$p"; fs 1202 b-scr; b_s="$p"
rr_issue 1203 open; rr_pr 23 open no feature/1203-x main;  fc 1203 c-open; c_o="$p"
rr_issue 1204 open;                                       fc 1204 d-nopr; d_n="$p"
rr_issue 1205 closed; rr_pr 25 closed no feature/1205-x main; fc 1205 e-closed; e_c="$p"
# 3. scope=release: the release PR merged into main is due, an open one is not-due
rr_issue 1207 open; rr_pr 27 closed yes release/1207-x main; fc 1207 g-rel-merged release; g_m="$p"
rr_issue 1208 open; rr_pr 28 open no release/1208-x main;    fc 1208 g-rel-open release;   g_o="$p"
# 4. a valid disposition lifts the clause for its own path only
rr_issue 1206 closed; rr_pr 26 closed no feature/1206-x main; fc 1206 f-disp; f_d="$p"
rr_log 1206 "resource-disposition: path=$f_d disposition=archive:archive/1206-x decision=$URL"
rr_issue 1210 closed; rr_pr 30 closed no feature/1210-x main; fc 1210 h-otherpath; h_p="$p"
rr_log 1210 "resource-disposition: path=$SCRATCH/not-this-one disposition=discard decision=$URL"
rr_issue 1211 closed; rr_pr 31 closed no feature/1211-x main; fc 1211 h-nodecision; h_n="$p"
rr_log 1211 "resource-disposition: path=$h_n disposition=discard"
rr_issue 1212 closed; rr_pr 32 closed no feature/1212-x main; fc 1212 h-suggest; h_s="$p"
rr_log 1212 "suggest resource-disposition: path=$h_s disposition=discard decision=$URL"
rr_issue 1213 closed; rr_pr 33 closed no feature/1213-x main; fc 1213 h-foreign; h_f="$p"
rr_forge 1213 "resource-disposition: path=$h_f disposition=discard decision=$URL"
# 4b. a disposition whose decision is a placeholder, or a value that is no https URL, is no disposition (review r1 finding 3)
rr_issue 1214 closed; rr_pr 34 closed no feature/1214-x main; fc 1214 h-placeholder; h_ph="$p"
rr_log 1214 "resource-disposition: path=$h_ph disposition=discard decision=<URL>"
rr_issue 1215 closed; rr_pr 35 closed no feature/1215-x main; fc 1215 h-tbd; h_tb="$p"
rr_log 1215 "resource-disposition: path=$h_tb disposition=archive:archive/1215-x decision=TBD"
rr_issue 1216 closed; rr_pr 36 closed no feature/1216-x main; fc 1216 h-http; h_ht="$p"
rr_log 1216 "resource-disposition: path=$h_ht disposition=patch:patch/1216-x.diff decision=http://example.invalid/x"
# 4c. (A108 addendum 3, P7) a decision must follow the grammar of a decision: https://, a host with a dot, an optional port, / and a path.
# The four values the design names are no decision; two that follow it are. (S1101 holds the full table.)
rr_issue 1217 closed; rr_pr 37 closed no feature/1217-x main; fc 1217 h-g-nohost; h_g1="$p"
rr_log 1217 "resource-disposition: path=$h_g1 disposition=discard decision=https:///record"
rr_issue 1218 closed; rr_pr 38 closed no feature/1218-x main; fc 1218 h-g-nodot; h_g2="$p"
rr_log 1218 "resource-disposition: path=$h_g2 disposition=discard decision=https://x"
rr_issue 1219 closed; rr_pr 39 closed no feature/1219-x main; fc 1219 h-g-hostonly; h_g3="$p"
rr_log 1219 "resource-disposition: path=$h_g3 disposition=discard decision=https://host"
rr_issue 1209 closed; rr_pr 29 closed no feature/1209-x main; fc 1209 h-g-label; h_g4="$p"
rr_log 1209 "resource-disposition: path=$h_g4 disposition=discard decision=https://.com/x"
rr_issue 1227 closed; rr_pr 56 closed no feature/1227-x main; fc 1227 h-g-ok1; h_o1="$p"
rr_log 1227 "resource-disposition: path=$h_o1 disposition=discard decision=https://github.com/o/r/issues/1#issuecomment-2"
rr_issue 1228 closed; rr_pr 57 closed no feature/1228-x main; fc 1228 h-g-ok2; h_o2="$p"
rr_log 1228 "resource-disposition: path=$h_o2 disposition=discard decision=https://host.example:8443/x"
# 5. a lifted resource is still kept by every other check
rr_issue 1220 open; rr_pr 40 closed yes feature/1220-x main; fc 1220 i-dirty; i_d="$p"; echo d >> "$i_d/f"
rr_issue 1221 open; rr_pr 41 closed yes feature/1221-x main; fc 1221 i-commits; i_c="$p"; rr_commit "$i_c" unpushed
rr_issue 1222 open; rr_pr 42 closed yes feature/1222-x main; rr_pr 43 open no feature/1222-y main; fc 1222 i-openpr; i_p="$p"
rr_issue 1223 open; rr_pr 44 closed yes feature/1223-x main; fc 1223 i-stash; i_t="$p"; echo s >> "$i_t/f"; "$G" -C "$i_t" stash -q
rr_issue 1224 open; rr_pr 45 closed yes feature/1224-x main; fc 1224 i-lsof; i_l="$p"
rr_issue 1225 open; rr_pr 46 closed yes feature/1225-x main; fc 1225 i-lock; i_k="$p"; : > "$i_k/.git/index.lock"
# 5b. (A108 addendum 2, N9) a lifted resource is also kept by the work in a launcher-made role clone inside it; a clean one is no reason
rr_issue 1241 open; rr_pr 51 closed yes feature/1241-x main; fc 1241 m-dirty;  m_d="$p"; r="$(rr_role_clone "$p" 1241 Developer)"; rr_role_edit "$r"
rr_issue 1242 open; rr_pr 52 closed yes feature/1242-x main; fc 1242 m-commit; m_c="$p"; r="$(rr_role_clone "$p" 1242 Developer)"; rr_role_commit "$r"
rr_issue 1243 open; rr_pr 53 closed yes feature/1243-x main; fc 1243 m-stash;  m_t="$p"; r="$(rr_role_clone "$p" 1243 Reviewer)"; rr_role_stash "$r"
rr_issue 1244 open; rr_pr 54 closed yes feature/1244-x main; fc 1244 m-lock;   m_k="$p"; r="$(rr_role_clone "$p" 1244 Reviewer)"; rr_role_lock "$r" index.lock
rr_issue 1245 open; rr_pr 55 closed yes feature/1245-x main; fc 1245 m-clean;  m_n="$p"; r="$(rr_role_clone "$p" 1245 Reviewer)"
[ -d "$r/.git" ] || fail "S1102 — the fixture could not make a role clone"
# 7. item=#12 is not lifted by a merged feature/123-x
rr_issue 12 open; rr_pr 47 closed yes feature/123-x main; fc 12 j-item12; j_i="$p"
# 8. after-merge: and pipeline-done: lines lift nothing (the PR of the item is open)
rr_issue 1230 open; rr_pr 77 open no feature/1230-x main; fc 1230 k-lines; k_l="$p"
# green control: the running session's own resource, merged into main, is due as before
rr_issue 1240 open; rr_pr 48 closed yes feature/1240-x main; p="$(rr_clone own)"; rr_record 1240 clone "$p" item; own="$p"

ISSUES="1201 1202 1203 1204 1205 1206 1207 1208 1210 1211 1212 1213 1214 1215 1216 1217 1218 1219 1209 1227 1228 1220 1221 1222 1223 1224 1225 1241 1242 1243 1244 1245 12 1230 1240"
RR_LSOF_MODE=hit RR_LSOF_HIT="$i_l" rr_run --session "$RR_SESSION" --scan "$SCRATCH" $ISSUES
expect_rc 0 "S1102"
expect_result complete "S1102 every row is readable"
expect_no_unsupported "S1102"
expect_no_witness "S1102"

expect_due "$own" "S1102 control: the running session's own merged resource is due"
# 1.
expect_due "$a_c" "S1102 a foreign clone whose item PR merged into main is due (AC4)"
expect_keep_only "$a_w" trash:not-movable-intact "S1102 (A108 addendum 9) a foreign worktree whose item PR merged into main has its owner clause lifted, and is still never due: its Git data lives outside its folder, so the one reason is trash:not-movable-intact (red now: due)"
expect_keep_not "$a_w" active:owner-unverified "S1102 the merge lifts the owner clause of the foreign worktree"
expect_due "$a_s" "S1102 a foreign scratch directory whose item PR merged into main is due"
# 2. S738's world
for q in "$b_c" "$b_w" "$b_s"; do
  expect_keep "$q" active:owner-unverified "S1102 merged into a release branch lifts nothing"
done
expect_keep "$c_o" active:owner-unverified "S1102 an open PR: the owner stays unverified"
expect_keep "$c_o" not-due "S1102 an open PR is not due"
expect_keep "$d_n" active:owner-unverified "S1102 no PR: the owner stays unverified"
expect_keep "$d_n" not-due "S1102 no PR, issue open: not due"
expect_keep "$e_c" active:owner-unverified "S1102 closed unmerged without a disposition: the owner stays unverified"
expect_keep "$e_c" closed-unmerged "S1102 closed unmerged without a disposition"
# 3.
expect_due "$g_m" "S1102 a scope=release resource is due once the release PR merged into main"
expect_keep "$g_o" not-due "S1102 a scope=release resource whose release PR is open is not-due"
expect_keep "$g_o" active:owner-unverified "S1102 an open release PR lifts nothing"
# 4.
expect_due "$f_d" "S1102 a valid disposition lifts the owner clause for its own path"
for q in "$h_p" "$h_n" "$h_s" "$h_f"; do
  expect_keep "$q" active:owner-unverified "S1102 a disposition that is not valid for this path lifts nothing"
  expect_keep "$q" closed-unmerged "S1102 and the path stays closed-unmerged"
done
for q in "$h_ph" "$h_tb" "$h_ht"; do   # the action is filled in, the decision is the printed placeholder, TBD, or an http URL
  expect_keep "$q" active:owner-unverified "S1102 a half-filled disposition (decision is a placeholder or no https URL) lifts no owner clause"
  expect_keep "$q" closed-unmerged "S1102 and the path stays closed-unmerged"
done
# 4c. a decision that breaks the grammar is no disposition: it lifts no owner clause and leaves the path closed-unmerged
for q in "$h_g1" "$h_g2" "$h_g3" "$h_g4"; do
  expect_keep "$q" active:owner-unverified "S1102 a decision that is no grammatical URL (https:///record, https://x, https://host, https://.com/x) lifts no owner clause"
  expect_keep "$q" closed-unmerged "S1102 and the path stays closed-unmerged, whatever the decision starts with"
done
expect_due "$h_o1" "S1102 a decision that follows the grammar (https://github.com/o/r/issues/1#issuecomment-2) lifts the owner clause for its path"
expect_due "$h_o2" "S1102 a decision with a port (https://host.example:8443/x) follows the grammar and lifts the owner clause"
# 5.
expect_keep "$i_d" dirty "S1102 a lifted dirty clone is kept"
expect_keep_not "$i_d" active:owner-unverified "S1102 the owner clause is lifted for the dirty clone, only the dirty check keeps it"
expect_keep "$i_c" local-commits "S1102 a lifted clone with a commit on no ref is kept"
expect_keep_not "$i_c" active:owner-unverified "S1102 the owner clause is lifted for the clone with a commit"
expect_keep "$i_p" open-pr "S1102 a lifted clone with an open PR for the item is kept"
expect_keep_not "$i_p" active:owner-unverified "S1102 the owner clause is lifted for the clone with an open PR"
expect_keep "$i_t" stash "S1102 a lifted clone with a stash entry is kept"
expect_keep_not "$i_t" active:owner-unverified "S1102 the owner clause is lifted for the clone with a stash entry"
expect_keep "$i_l" active:lsof "S1102 a lifted clone with a process in it is kept"
expect_keep_not "$i_l" active:owner-unverified "S1102 the owner clause is lifted for the clone with a process"
expect_keep "$i_k" active:lock "S1102 a lifted clone with a lock file is kept"
expect_keep_not "$i_k" active:owner-unverified "S1102 the owner clause is lifted for the clone with a lock file"
# 5b. the same four checks for the work in a role clone inside the lifted clone
expect_keep "$m_d" role-clone:dirty "S1102 a lifted clone whose role clone has an edited file is kept"
expect_keep_not "$m_d" active:owner-unverified "S1102 the owner clause is lifted for the clone with a dirty role clone"
expect_keep "$m_c" role-clone:local-commits "S1102 a lifted clone whose role clone holds a commit nothing else holds is kept"
expect_keep_not "$m_c" active:owner-unverified "S1102 the owner clause is lifted for the clone with a role clone's commit"
expect_keep "$m_t" role-clone:stash "S1102 a lifted clone whose role clone has a stash entry is kept"
expect_keep_not "$m_t" active:owner-unverified "S1102 the owner clause is lifted for the clone with a role clone's stash entry"
expect_keep "$m_k" role-clone:lock "S1102 a lifted clone with a lock in its role clone's git directory is kept"
expect_keep_not "$m_k" active:lock "S1102 the lock of a role clone is no lock of the clone itself"
expect_keep_not "$m_k" active:owner-unverified "S1102 the owner clause is lifted for the clone with a role clone's lock"
expect_due "$m_n" "S1102 control: a lifted clone with a clean role clone is due"
# 7.
expect_keep "$j_i" not-due "S1102 item=#12 is not matched by the merged feature/123-x"
expect_keep "$j_i" active:owner-unverified "S1102 so nothing is lifted for item=#12"
# 8. before and after adding lines of other kinds, the verdict of the open item is the same
v0="$(rr_verdict "$k_l")"
expect_keep "$k_l" active:owner-unverified "S1102 an open PR keeps the owner unverified"
rr_log 1230 "after-merge: item=#1230 pr=77 clone=$k_l"
rr_log 1230 "pipeline-done: item=#1230 pr=77 decision=$URL"
rr_log 1230 "pipeline-done: path=$k_l decision=$URL"
RR_LSOF_MODE=hit RR_LSOF_HIT="$i_l" rr_run --session "$RR_SESSION" --scan "$SCRATCH" $ISSUES
expect_result complete "S1102 lines of other kinds do not break the reading"
v1="$(rr_verdict "$k_l")"
[ -n "$v0" ] && [ "$v0" = "$v1" ] || fail "S1102 — after-merge: and pipeline-done: lines changed a verdict: before '$v0', after '$v1'"
expect_keep "$k_l" active:owner-unverified "S1102 after-merge: and pipeline-done: lift nothing"
expect_due "$a_c" "S1102 the lines of other kinds change no other verdict"

# 8b. scope=pipeline does not exist: the record is rejected as an invalid scope, the run is incomplete
rr_issue 1231 open
pipe="$SCRATCH/pipe-1231"; mkdir -p "$pipe"
rr_rawrec 1231 "kind=scratch path=$pipe session=$FOREIGN item=#1231 scope=pipeline base=main head=$HM created=2026-11-28T10:00:00Z"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1231
expect_rc 0 "S1102 scope=pipeline"
expect_rejected_not_due "$pipe" "S1102 scope=pipeline is not a scope (an unrecorded line for the scanned directory may name it)"
grep -q 'invalid scope' <<<"$err" || fail "S1102 — the note for scope=pipeline does not say invalid scope (stderr: $(printf '%s' "$err" | head -n 2))"

# 6. a stash record is unchanged: it has no owner clause, so the merge lifts nothing and it is kept for the stash
echo s >> "$MAIN/f"; "$G" -C "$MAIN" stash -q
sha="$("$G" -C "$MAIN" rev-parse refs/stash)"
rr_issue 1226 open; rr_pr 49 closed yes feature/1226-x main
rr_record 1226 stash "$sha" item "$FOREIGN"
rr_run --session "$RR_SESSION" 1226
expect_keep "$sha" stash "S1102 a foreign stash record of a merged item is kept for the stash, as before"
expect_keep_not "$sha" active:owner-unverified "S1102 a stash record never had the owner clause"

# nothing was removed by the report
for q in "$a_c" "$a_w" "$a_s" "$g_m" "$f_d" "$own"; do [ -e "$q" ] || fail "S1102 — the reporter removed $q"; done

# 9. (Review round 15, cleanup-release-lifecycle-failure-leaves-report-complete) an unavailable lifecycle answer is unverifiable for either scope
# Each world has an unrelated eligible clone (the item's PR merged into main, its owner the running session): due while the run is complete, unverifiable:run once it is not.
lc_clone() { # dir name issue scope -> a clean clone of the fixture origin in dir, recorded for that issue and scope (owner: the running session) in $p
  p="$(rr_clone_in "$1" "$2")"; rr_record "$3" clone "$p" "$4"
}
lc_gh_premise() { # arm issue-with-no-answer-or-empty issue-that-answers -> the fake gh's issue read of the first (when given) fails, that of the second answers open, and the pull request list is read (asserted)
  local arm="$1" bad="$2" good="$3"
  rr_world
  if [ -n "$bad" ] && "$W/bin/gh" api "repos/{owner}/{repo}/issues/$bad" --jq .state >/dev/null 2>&1; then fail "S1102 premise broken ($arm) — the issue read of #$bad answers: the lifecycle lookup does not fail"; return 1; fi
  [ "$("$W/bin/gh" api "repos/{owner}/{repo}/issues/$good" --jq .state 2>/dev/null)" = open ] || { fail "S1102 premise broken ($arm) — the issue read of #$good does not answer open"; return 1; }
  "$W/bin/gh" api 'repos/{owner}/{repo}/pulls?state=all&per_page=100' --paginate --jq '.[] | .number' >/dev/null 2>&1 || { fail "S1102 premise broken ($arm) — the pull request list is not read"; return 1; }
  echo "S1102 premise ($arm): ${bad:+the issue read of #$bad fails, }the issue read of #$good answers open, the pull request list is read"
}
# 9a. scope=release, the issue lookup of its item fails (no answer for #1251), its release PR is open: red now
LC1="$W/scan-lc1"
rr_issue 1250 open; rr_pr 250 closed yes feature/1250-x main
lc_clone "$LC1" lc-eligible 1250 item; lu1="$p"
rr_pr 251 open no release/1251-x main
lc_clone "$LC1" lc-release 1251 release; lr1="$p"
if lc_gh_premise "lifecycle arm 1" 1251 1250; then
  rr_run --session "$RR_SESSION" --scan "$LC1" 1250 1251
  expect_rc 0 "S1102 lifecycle arm 1"; expect_no_unsupported "S1102 lifecycle arm 1"; expect_no_witness "S1102 lifecycle arm 1"
  grep -qF 'pull request list unreadable' <<<"$err" && fail "S1102 lifecycle arm 1 — the failed read is the pull request list, not the release issue alone: $(printf '%s' "$err" | head -n 2)"
  expect_result incomplete "S1102 lifecycle arm 1 (red now: the release branch maps an unknown issue state to not-due, so the run is complete): the release issue's lookup failed, the run is incomplete and prints no due line"
  rr_one "$lr1" "S1102 lifecycle arm 1 (the release record)" && case "$line" in keep\ *reason=*unverifiable:*) ;; *) fail "S1102 lifecycle arm 1 (red now: not-due): the release record whose lifecycle answer is unavailable is a keep with a named unverifiable: reason, got: ${line//"$W"/…}" ;; esac
  expect_keep "$lu1" unverifiable:run "S1102 lifecycle arm 1 (red now: the unrelated eligible clone stays due next to an unverifiable release record): an incomplete run prints no due line"
  expect_no_due "S1102 lifecycle arm 1"
fi
# 9b. control, green now: the same failure for an item-scope record is unverifiable:issue and ends the run incomplete
LC2="$W/scan-lc2"
rr_issue 1254 open; rr_pr 254 closed yes feature/1254-x main
lc_clone "$LC2" lc-eligible 1254 item; lu2="$p"
lc_clone "$LC2" lc-item 1255 item; lr2="$p"
if lc_gh_premise "lifecycle arm 2" 1255 1254; then
  rr_run --session "$RR_SESSION" --scan "$LC2" 1254 1255
  expect_rc 0 "S1102 lifecycle arm 2"
  expect_result incomplete "S1102 lifecycle arm 2 control, green now: an item-scope record whose issue lookup fails ends the run incomplete"
  expect_keep "$lr2" unverifiable:issue "S1102 lifecycle arm 2 control, green now: the item branch names an unknown issue state unverifiable:issue"
  expect_keep "$lu2" unverifiable:run "S1102 lifecycle arm 2 control, green now: the unrelated eligible clone is held by the incomplete run"
fi
# 9c. control, green now: a verified open release (its issue answers open, the release PR is open) is not-due and leaves the run complete
LC3="$W/scan-lc3"
rr_issue 1256 open; rr_pr 256 closed yes feature/1256-x main
lc_clone "$LC3" lc-eligible 1256 item; lu3="$p"
rr_issue 1253 open; rr_pr 253 open no release/1253-x main
lc_clone "$LC3" lc-release 1253 release; lr3="$p"
if lc_gh_premise "lifecycle arm 3" "" 1253; then
  rr_run --session "$RR_SESSION" --scan "$LC3" 1253 1256
  expect_rc 0 "S1102 lifecycle arm 3"
  expect_result complete "S1102 lifecycle arm 3 control, green now: a verified open release leaves the run complete"
  expect_keep_only "$lr3" not-due "S1102 lifecycle arm 3 control, green now: a release whose issue answers open and whose release PR is open is not-due, and nothing else"
  expect_due "$lu3" "S1102 lifecycle arm 3 control, green now: the unrelated eligible clone is due while the run is complete"
fi

leak_dir_empty "$LEAK" "S1102"
test_done

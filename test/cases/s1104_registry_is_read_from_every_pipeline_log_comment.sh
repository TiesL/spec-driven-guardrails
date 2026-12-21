#!/usr/bin/env bash
# S1104 — the registry is every Pipeline log comment of the authenticated login (the orchestrator's and the cleanup session's, never an edit), a foreign author counts for nothing, and a resource the registry lacks is reported unrecorded with evidence and never due; an old missing-path record is still read as history and the cleaner writes no new one as a success (#1065 AC5, AC6; A108 D1, addendum 1 M8, addendum 9 falsifier 80)
# Covers: F90
#
# Green by design at the base head except the last assertion of the missing-record row (the evidence line is new).
# The cleaner is the test adapter of the manager's duty (rr_cleaner in the fixture library); it only appends comments, and (A108
# addendum 9) it moves a due folder to the Trash with one `-s -v <physical source>` call and writes a receipt for it. Every arm that
# concerns the login, the headings, the append-only rule, rule H and the missing-record rows is kept as it was. Added, green now by
# construction of the harness: the two clones that the cleaner takes are moved (one call each, the receipt names the folder), and the
# old `resource-removed: ... head=unknown report=missing` line is still recognised as history while the cleaner writes no new line of
# that kind (a missing path is missing evidence, never a success).
# Last (A108 addendum 3, rule G): a table of Pipeline log headings, held to the one answer of pipeline-log-fields.sh (a heading it reads, the
# reporter reads; a registry line under a heading it does not read ends the run incomplete with a note), two controls that must not block a
# run (no registry line; a role report next to the real log), and a follow-on item whose record sits under a `## Pipeline log` heading.
# Review round 15 (receipts, last section): a receipt explains a MISSING source for its own registration and nothing else. Arm 1: an old history line of an open
# follow-on item names a path that stands there again, and a merged item records the same clone: the follow-on item's keep is the one verdict, no due line (red now).
# Arm 2: the same old line for the one item that records the clone: the folder is judged again and reads due (red now). Arm 3: a receipt whose trash= is a relative path or a bare
# name explains nothing, the report is incomplete and the record is kept unverifiable (red now); its control, the same line with an absolute destination, is green now.
# Review round 16 (lookup arms, last section; `cleanup-receipt-suppresses-required-verdict`): a receipt explains a folder whose ABSENCE IS CONFIRMED, not one that cannot be looked up. A108
# addendum 9 amendment 2 ("Receipt lookup"): distinguish a present directory, confirmed absence and an unknown lookup, for the registered path and for the receipt's named physical source=,
# and in the removed-worktree validation too. The shell tests `[ ! -e ]` and `[ ! -L ]` are both TRUE when the lookup itself fails (a link loop, a parent that cannot be searched), so the
# arms break the lookup that way: 4a the registered clone's parent is a link loop, 4b its parent cannot be searched (not run as root, said in the output), 5 the receipt's source= lies
# inside a link loop while the registered path is plainly gone, 6 a removed linked worktree's parent is a link loop. Required (red now, each beside a clean eligible clone): a named
# unverifiable: keep for the record (arm 6: or a note that names its path, for a record that cannot validate), result=incomplete, zero due lines. Each arm has its control, green now: the same
# receipt with the lookup answering "no such file" explains the record (no verdict line) and the clone is due; arm 5 adds the source that is still there (kept unverifiable).
# Premises asserted per arm: a clean eligible clone, the record's folder is gone, and the broken lookup fails (python's lstat: not ENOENT or ENOTDIR) while `-e` and `-L` both say no.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
LK_PARENTS=""   # directories of the lookup arms whose search permission an arm takes away (arm 4b): restored by the arm and by this trap if the case ends early (rm -rf cannot enter a mode 000 directory)
lk_restore() { local d; for d in $LK_PARENTS; do chmod 755 "$d" 2>/dev/null; done; }
trap 'lk_restore; sandbox_destroy' EXIT
rr_init
G="$RR_REAL_GIT"
R="$TEST_REPO_ROOT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1104 — role-resources.sh is missing or not executable at the repository root"
RR_CASE=S1104
MGR=S-manager

recline() { # issue path -> a record line, as the orchestrator writes it (owner: the cleaner's session)
  printf 'resource: kind=clone path=%s session=%s item=#%s scope=item base=main head=%s created=2026-11-28T10:00:00Z' "$2" "$MGR" "$1" "$(rr_head "$2")"
}

# the world: two records in two comments of the same login, a forged record, a clone nobody recorded
rr_issue 1401 open; rr_pr 141 closed yes feature/1401-x main
r1="$(rr_clone r1)"; rr_log 1401 "$(recline 1401 "$r1")"
r2="$(rr_clone r2)"; rr_comment 1401 "Pipeline log" "$(recline 1401 "$r2")"
rr_issue 1402 open; rr_pr 142 closed yes feature/1402-x main
f1="$(rr_clone f1)"; rr_forge 1402 "$(recline 1402 "$f1")"
m1="$(rr_clone m1)"
rr_issue 1403 open; rr_pr 143 closed yes feature/1403-x main
h1="$(rr_clone h1)"; rr_log 1403 "$(recline 1403 "$h1")"

# --- both comments of the login are read; the foreign one and the missing record are unrecorded, never due -------------
rr_run --session "$MGR" --scan "$SCRATCH" 1401 1402
expect_rc 0 "S1104"
expect_result complete "S1104"
expect_no_unsupported "S1104"
expect_due "$r1" "S1104 a record in the first Pipeline log comment is read"
expect_due "$r2" "S1104 a record in a second Pipeline log comment of the same login is read"
expect_unrecorded "$f1" "S1104 a record in a comment of another login counts for nothing: the clone is unrecorded"
expect_unrecorded "$m1" "S1104 a clone without a record is unrecorded, never due"
[ "$(grep -c '^due ' <<<"$out")" = 2 ] || fail "S1104 — expected exactly the two registered clones due: $(grep '^due ' <<<"$out" | tr '\n' '|')"
ev="$(rr_attached "$m1" evidence)"
case "$ev" in "evidence $m1 kind=clone group="*" reasons="*) ;; *) fail "S1104 — a resource the registry lacks must show up in the report with its evidence (AC5): got '$ev'" ;; esac

# --- a path removed by hand: the run is incomplete until a cleanup comment says so ---------------------------------------
rm -r "$h1"
rr_run --session "$MGR" --scan "$SCRATCH" 1403
expect_result incomplete "S1104 a recorded path that is gone makes the report incomplete (a missing path is missing evidence, the premise of the old line)"
expect_keep "$h1" unverifiable:git "S1104 a recorded clone that is gone and has no receipt is kept as missing evidence, never due"
rr_cleanup_comment 1403 "$MGR" "resource-removed: path=$h1 head=unknown report=missing"
rr_run --session "$MGR" --scan "$SCRATCH" 1403
expect_result complete "S1104 an old cleanup comment with head=unknown report=missing is still recognised as history: the run is complete"
expect_no_line "$h1" "S1104 and the hand-removed path has no verdict line"

# --- the cleaner only appends: the comments it did not create are byte-identical afterwards -----------------------------
sum_before="$(cksum "$FIX"/lines.* "$FIX"/foreign.* 2>/dev/null)"
n_before="$(ls "$FIX" | grep -c '^comment\.')"
: > "$FIX/witness.jsonl"
rr_cap r1 "$r1" clone; rr_cap r2 "$r2" clone
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1401 1402
sum_after="$(cksum "$FIX"/lines.* "$FIX"/foreign.* 2>/dev/null)"
n_after="$(ls "$FIX" | grep -c '^comment\.')"
[ "$sum_before" = "$sum_after" ] || fail "S1104 — the cleaner changed a comment it did not create"
[ "$n_after" -gt "$n_before" ] || fail "S1104 — the cleaner wrote no new comment ($n_before before, $n_after after)"
expect_no_witness "S1104 the cleaner"
for q in "$r1" "$r2"; do
  case " $CLN_REMOVED " in *" $q "*) ;; *) fail "S1104 — the cleaner did not remove the registered clone $q: removed '$CLN_REMOVED'" ;; esac
done
[ ! -e "$r1" ] && [ ! -e "$r2" ] || fail "S1104 — a registered clone is still there"
[ -d "$f1" ] && [ -d "$m1" ] || fail "S1104 — the cleaner removed an unrecorded clone"
[ "$(rr_calls_since "$n0" | LC_ALL=C sort)" = "$(printf '%s\n' "-s -v $src_r1" "-s -v $src_r2" | LC_ALL=C sort)" ] || fail "S1104 — the cleaner made other Trash calls than one -s -v <physical source> for each of the two registered clones: $(rr_calls_since "$n0" | tr '\n' '|')"
rr_move_ok "$r1" "$id_r1" "$hd_r1" none "the clone of the first Pipeline log comment"
rr_move_ok "$r2" "$id_r2" "$hd_r2" none "the clone of the second Pipeline log comment of the same login"
rr_never_called "$f1" "a clone recorded in a comment of another login"; rr_never_called "$m1" "a clone without a record"
[ "$(grep -h 'head=unknown' "$FIX"/comment.* | grep -c .)" = 1 ] || fail "S1104 — the cleaner wrote a missing-path success line (head=unknown) of its own: the only one allowed is the old record that this case planted"
grep -q '^due ' <<<"$CLN_AFTER" && fail "S1104 — the report after the cleanup still has a due line: $(grep '^due ' <<<"$CLN_AFTER" | head -n 1)"
grep -q '^result=complete$' <<<"$CLN_AFTER" || fail "S1104 — the report after the cleanup is not complete"
# the cleanup comments, with their copied reports and keep lines, are read as nothing but their removed lines
rr_run --session "$MGR" --scan "$SCRATCH" 1401 1402
expect_result complete "S1104 the report reads past the cleanup comments"
n_unrec="$(grep -c '^unrecorded ' <<<"$out")"
[ "$n_unrec" = 2 ] || fail "S1104 — the unrecorded set changed after the cleanup comments: $(grep '^unrecorded ' <<<"$out" | tr '\n' '|')"

# --- S742's control, for the new comment: pipeline-log-fields.sh does not read a cleanup comment as a dispatch line ----------
fakebin="$(fake_gh_bin 'cat "$RR_COMMENT_BODY"')"
body="$SANDBOX/body.txt"
{ printf 'Pipeline log\n\n'; cat "$FIX/lines.1401"; for f in "$FIX"/comment.*; do printf '\n'; cat "$f"; done; } > "$body"
grep -q '^Pipeline log (cleanup, session ' "$body" || fail "S1104 control — the combined body holds no cleanup comment"
plf="$(PATH="$fakebin:$PATH" RR_COMMENT_BODY="$body" "$R/pipeline-log-fields.sh" 1401 2>&1)"; plf_rc=$?
[ "$plf_rc" = 0 ] || fail "S1104 — pipeline-log-fields.sh exited $plf_rc on a log with cleanup comments"
case "$plf" in *missing*|*"over the limit"*) fail "S1104 — a cleanup comment line is read as a dispatch line: $plf" ;; esac
printf '%s\n' 'dispatch: agent=a-9 role=QA stage=Test model=claude-sonnet-5-5' >> "$body"
plf="$(PATH="$fakebin:$PATH" RR_COMMENT_BODY="$body" "$R/pipeline-log-fields.sh" 1401 2>&1)"
case "$plf" in *missing*) ;; *) fail "S1104 control — a dispatch line without continued= was not reported next to the cleanup comments; the checker is not looking: $plf" ;; esac

# --- A108 addendum 3, rule G: one heading rule for every reader; a registry the reporter cannot recognise is unread, not empty --------
# The rule is the checker's own predicate (pipeline-log-fields.sh: optional white space, optional # marks, then "Pipeline log"). The table asks
# the checker, through the same fake service, whether it finds a log in a comment with each heading; the reporter must read the record in that
# comment exactly then, so that the next reader cannot drift. Under a heading the checker does not read, a comment of the login that holds a
# registry line is an unread registry: the run ends incomplete, with a note, never complete with an empty registry.
plf_found() { # issue -> 0 when pipeline-log-fields.sh finds a Pipeline log comment on the issue (the world is written first)
  local msg
  rr_world
  msg="$(PATH="$W/bin:$PATH" "$R/pipeline-log-fields.sh" "$1" 2>&1)"
  case "$msg" in *"no Pipeline log comment found"*) return 1 ;; esac
  return 0
}
heads=('Pipeline log' '## Pipeline log' '  Pipeline log' '#Pipeline log' '### Pipeline log (cleanup, session S-x)' $'\tPipeline log'
  'Pipeline log (cleanup, session S-x)' 'Pipeline logs' '**Pipeline log**' 'Log' 'pipeline log' 'Pipeline Log' '# # Pipeline log')
wants=(read read read read read read read read unread unread unread unread unread)
for i in "${!heads[@]}"; do
  H="${heads[$i]}"; want="${wants[$i]}"; N=$((1450 + i)); hq="'${H//$'\t'/<TAB>}'"
  rr_issue "$N" open; rr_pr $((160 + i)) closed yes "feature/$N-x" main
  hc="$(rr_clone_in "$W/scan-h$i" c)"
  rr_comment "$N" "$H" "$(recline "$N" "$hc")"
  if plf_found "$N"; then oracle="read"; else oracle="unread"; fi
  [ "$oracle" = "$want" ] || fail "S1104 control — pipeline-log-fields.sh answers '$oracle' for the heading $hq, the table expects '$want'"
  rr_run --session "$MGR" --scan "$W/scan-h$i" "$N"
  expect_rc 0 "S1104 heading $hq"
  if [ "$oracle" = read ]; then
    expect_result complete "S1104 the heading $hq is a Pipeline log for pipeline-log-fields.sh, so it is one for the reporter"
    expect_due "$hc" "S1104 the record in a comment headed $hq is read: the reporter reads every heading the checker reads"
  else
    expect_result incomplete "S1104 the heading $hq is no Pipeline log for pipeline-log-fields.sh: a registry line under it is an unread registry, not an empty one"
    grep -qF -- "#$N" <<<"$err" || fail "S1104 — the heading $hq: the note does not name issue #$N (stderr: $(printf '%s' "$err" | head -n 2))"
  fi
done

# controls: an issue with no registry line reads as today whatever its headings are, and a role report that quotes a resource: line next to
# the real log blocks no run (the rule is per issue); the quoted record is unread, so its clone reads unrecorded, which fails toward keep
rr_issue 1470 open
rr_comment 1470 'Log' 'nothing to record here' 'dispatch: agent=a-1 role=QA stage=Test model=claude-sonnet-5-5 continued=no rule=OR13 tokens=1k tools=1'
rr_run --session "$MGR" 1470
expect_rc 0 "S1104 an issue with no registry line"
expect_result complete "S1104 a comment under an unrecognised heading that holds no registry line leaves the registry empty, as before"
rr_issue 1471 open; rr_pr 171 closed yes feature/1471-x main
q1="$(rr_clone_in "$W/scan-h-ctl" q1)"; q2="$(rr_clone_in "$W/scan-h-ctl" q2)"
rr_log 1471 "$(recline 1471 "$q1")"
rr_comment 1471 'QA report' "$(recline 1471 "$q2")"
rr_run --session "$MGR" --scan "$W/scan-h-ctl" 1471
expect_result complete "S1104 a role report that quotes a resource: line next to the real log blocks no run"
expect_due "$q1" "S1104 the record in the recognised log is read"
expect_unrecorded "$q2" "S1104 the record quoted under another heading is unread: the clone reads unrecorded"

# a follow-on item that records the clone under a ## Pipeline log heading holds it: no due line, and the manager removes nothing
SCH="$W/scan-hold"
rr_issue 1472 open; rr_pr 172 closed yes feature/1472-x main
rr_issue 1473 open; rr_pr 173 open no feature/1473-x main
hold="$(rr_clone_in "$SCH" hold)"
rr_log 1472 "$(recline 1472 "$hold")"
rr_comment 1473 '## Pipeline log' "$(recline 1473 "$hold")"
rr_run --session "$MGR" --scan "$SCH" 1472 1473
expect_result complete "S1104 the report of the follow-on world"
l="$(rr_verdict "$hold")"
case "$l" in *"keep $hold item=#1473 reason="*not-due*) ;; *) fail "S1104 — the open follow-on item's record under a ## Pipeline log heading is unread: no keep ... not-due line for the clone: $l" ;; esac
if grep -q '^due ' <<<"$l"; then fail "S1104 — a due line names a clone that an open follow-on item holds (its record sits under a ## Pipeline log heading): $(grep '^due ' <<<"$l" | head -n 1)"; fi
SCRATCH="$SCH" rr_cleaner "$MGR" 1472 1473
[ -d "$hold" ] || fail "S1104 — the manager removed a clone that an open follow-on item holds (its record sits under a ## Pipeline log heading)"

# --- Review round 15, cleanup-receipt-suppresses-required-verdict (W1.1, W1.4): a receipt explains a MISSING source for its own registration and nothing else ---
# A108 addendum 9, Removal: a validated receipt is matched "to the record's item and exact path. It explains a missing source for that registration only. ... An extant
# directory must be judged again, even if a prior receipt uses its path. Keep historical missing-path records readable as historical evidence"; its destination is
# `trash=<encoded-absolute-destination>`. Arms 1 and 2 are red now (check_resource returns at an old history line before it asks whether the path is there); arm 3 is red
# now (receipt_for accepts any non-empty trash=). Every arm has its control, and a control that is green now says so. Premises are asserted: a clean clone, a folder that is
# there (arms 1 and 2) or gone (arm 3), and a line that differs from the control's in its destination alone.
rs_clean() { # arm clone -> 0 when the clone is a clean clone of its own (its owner's git prints nothing); a failure of the case otherwise (the arm would prove nothing)
  if [ -d "$2/.git" ] && [ -z "$("$G" -C "$2" status --porcelain 2>/dev/null)" ]; then echo "S1104 receipts premise ($1): $(basename "$2") is a clean clone, so a merged item makes it due"; return 0; fi
  fail "S1104 — premise broken ($1): $2 is not a clean clone of its own: the arm proves nothing about the reporter"; return 1
}
expect_unresolved() { # path desc -> the one verdict of the path is a keep with a reason that begins unverifiable: (a recorded path that no valid receipt explains)
  rr_one "$1" "$2" || return 0
  case "$line" in keep\ *reason=*unverifiable:*) ;; *) fail "$2 — expected a keep with an unverifiable: reason, got: ${line//"$W"/…}" ;; esac
}
# arm 1: an old history line of item B (1481) names a path that stands there again; item A (1480) merged and item B (open, no PR) both record that clone
SCL="$W/scan-legacy"
rr_issue 1480 open; rr_pr 480 closed yes feature/1480-x main    # item A: its PR merged, so its record alone reads due
rr_issue 1481 open                                              # item B: an open follow-on item with no PR, so its record alone reads keep ... not-due
pa="$(rr_clone_in "$SCL" legacy-a)"
rr_log 1480 "$(recline 1480 "$pa")"; rr_log 1481 "$(recline 1481 "$pa")"
if rs_clean "arm 1" "$pa"; then
  rr_run --session "$MGR" --scan "$SCL" 1480 1481
  expect_rc 0 "S1104 receipts arm 1 control"; expect_result complete "S1104 receipts arm 1 control"
  expect_keep "$pa" not-due "S1104 receipts arm 1 control, green now: the open follow-on item holds the clone, and its keep is the one verdict of the directory (rule I: no due line beside it)"
  expect_no_due "S1104 receipts arm 1 control, green now"
  rr_cleanup_comment 1481 "$MGR" "resource-removed: path=$pa head=unknown report=missing"
  [ -d "$pa/.git" ] || fail "S1104 — premise broken (receipts arm 1): the folder that the old line names is not there"
  rr_run --session "$MGR" --scan "$SCL" 1480 1481
  expect_rc 0 "S1104 receipts arm 1"; expect_result complete "S1104 receipts arm 1"
  expect_keep "$pa" not-due "S1104 receipts arm 1 (red now: an old history line hides the record of item 1481 although its folder stands there again, and the due line of item 1480 is printed): the folder is there, so it is judged again, and the follow-on item's keep is the one verdict"
  expect_no_due "S1104 receipts arm 1 (red now: a due line names a directory that a current keep holds)"
fi
# arm 2: the same history line for the one item that records the clone: a folder that stands there is judged again, so a merged item's clean clone reads due
SCM="$W/scan-legacy-single"
rr_issue 1482 open; rr_pr 482 closed yes feature/1482-x main
pb="$(rr_clone_in "$SCM" legacy-b)"; rr_log 1482 "$(recline 1482 "$pb")"
if rs_clean "arm 2" "$pb"; then
  rr_run --session "$MGR" --scan "$SCM" 1482
  expect_rc 0 "S1104 receipts arm 2 control"; expect_result complete "S1104 receipts arm 2 control"
  expect_due "$pb" "S1104 receipts arm 2 control, green now: the clean clone of a merged item is due before any history line"
  rr_cleanup_comment 1482 "$MGR" "resource-removed: path=$pb head=$(rr_head "$pb") report=due"
  [ -d "$pb/.git" ] || fail "S1104 — premise broken (receipts arm 2): the folder that the old line names is not there"
  rr_run --session "$MGR" --scan "$SCM" 1482
  expect_rc 0 "S1104 receipts arm 2"; expect_result complete "S1104 receipts arm 2"
  expect_due "$pb" "S1104 receipts arm 2 (red now: an old history line hides the record of a folder that stands there): the folder is there, so it is judged again and reads due"
fi
# arm 3: a receipt whose trash= is no absolute destination explains nothing; the control is the same line with an absolute one. The folders are gone, as a hand removal leaves them.
SCR="$W/scan-rcpt"; mkdir -p "$SCR"
rr_issue 1483 open; rr_pr 483 closed yes feature/1483-x main
rr_issue 1484 open; rr_pr 484 closed yes feature/1484-x main
rr_issue 1485 open; rr_pr 485 closed yes feature/1485-x main
rs_abs="$(rr_clone_in "$SCR" rs-abs)"; rr_log 1483 "$(recline 1483 "$rs_abs")"
rs_rel="$(rr_clone_in "$SCR" rs-rel)"; rr_log 1484 "$(recline 1484 "$rs_rel")"
rs_bare="$(rr_clone_in "$SCR" rs-bare)"; rr_log 1485 "$(recline 1485 "$rs_bare")"
rs_abs_h="$(rr_head_of "$rs_abs")"; rs_abs_i="$(rr_ident "$rs_abs")"
rs_rel_h="$(rr_head_of "$rs_rel")"; rs_rel_i="$(rr_ident "$rs_rel")"
rs_bare_h="$(rr_head_of "$rs_bare")"; rs_bare_i="$(rr_ident "$rs_bare")"
if [ -n "$rs_abs_h" ] && [ -n "$rs_rel_h" ] && [ -n "$rs_bare_h" ] && [ -n "$rs_abs_i" ] && [ -n "$rs_rel_i" ] && [ -n "$rs_bare_i" ]; then
  rm -rf "$rs_abs" "$rs_rel" "$rs_bare"
  [ ! -e "$rs_abs" ] && [ ! -e "$rs_rel" ] && [ ! -e "$rs_bare" ] || fail "S1104 — premise broken (receipts arm 3): a folder that the receipts name is still there"
  rr_cleanup_comment 1483 "$MGR" "$(rr_receipt_line "$(rr_enc "$rs_abs")" "$rs_abs_h" "$(rr_enc "$RR_TRASH_DIR/rs-abs")" "$rs_abs_i")"
  rr_cleanup_comment 1484 "$MGR" "$(rr_receipt_line "$(rr_enc "$rs_rel")" "$rs_rel_h" "relative/rs-rel" "$rs_rel_i")"
  rr_cleanup_comment 1485 "$MGR" "$(rr_receipt_line "$(rr_enc "$rs_bare")" "$rs_bare_h" "rs-bare" "$rs_bare_i")"
  rr_run --session "$MGR" --scan "$SCR" 1483
  expect_rc 0 "S1104 receipts arm 3 control"; expect_result complete "S1104 receipts arm 3 control"
  expect_no_line "$rs_abs" "S1104 receipts arm 3 control, green now: a well-formed receipt (absolute destination) explains the folder that is gone"
  rr_run --session "$MGR" --scan "$SCR" 1484 1485
  expect_rc 0 "S1104 receipts arm 3"
  expect_result incomplete "S1104 receipts arm 3 (red now: any non-empty trash= is accepted): a receipt with no absolute destination leaves its record unresolved, so the report is incomplete"
  expect_unresolved "$rs_rel" "S1104 receipts arm 3 (red now: a relative trash= explains the folder that is gone): trash=relative/rs-rel is no absolute destination"
  expect_unresolved "$rs_bare" "S1104 receipts arm 3 (red now: a bare trash= name explains the folder that is gone): trash=rs-bare is no absolute destination"
  expect_no_due "S1104 receipts arm 3"
else fail "S1104 — premise broken (receipts arm 3): the fixture could not read the commit and identity of a clone"; fi

# --- Review round 16, cleanup-receipt-suppresses-required-verdict (W1.1, W1.4): a failed lookup is no confirmed absence ---------------------------------------------------------
# check_resource, receipt_for (the source=) and path_ok (a removed worktree) all ask `[ ! -e path ]`, and receipt_for adds `[ ! -L source ]`: both are true when the lookup fails, so a valid receipt
# makes a record vanish from a COMPLETE report whose clean clones read due. Amendment 2: only a confirmed absence lets a receipt explain a record; an unknown lookup is a named unverifiable: keep.
lk_n=1485   # the items of this section: 1486 and up, each pair (the record under test, a clean eligible clone) with the merged PR number 486 and up
lk_loop() { rm -rf "$1" && ln -s "$1-b" "$1" && ln -s "$1" "$1-b"; }   # dir -> the name is a link loop: the lookup of anything inside it fails with ELOOP, on every platform and for every user
lk_premise() { # path arm -> 0 when the lookup of the path FAILS (the state is neither present nor confirmed absent) although both shell tests say that nothing is there; a failure of the case otherwise
  local st; st="$(rr_state "$1")"
  if [ "$st" != unknown ] || [ -e "$1" ] || [ -L "$1" ]; then
    fail "S1104 — premise broken ($2): the state of ${1//"$W"/…} is '$st' (expected unknown) and the shell tests say -e:$([ -e "$1" ] && echo yes || echo no) -L:$([ -L "$1" ] && echo yes || echo no) (expected no, no): the arm proves nothing about the reporter"
    return 1
  fi
  echo "S1104 lookup premise ($2): the lookup of ${1//"$W"/…} fails (state unknown) while -e and -L both answer no"
}
lk_prepare() { # tag kind(clone|worktree) where(holder|scan) source(yes|no) -> $LKS (scan root), $LKA (an empty directory that the arm breaks), $LKO (a clean eligible clone of the merged item $LKN), $LKR (the merged item whose record is under test), $LKP (its path), $LKSRC (the receipt's source=, when asked); the record's folder is gone and one valid receipt of $LKR explains it
  local tag="$1" kind="$2" where="$3" want_src="$4" dir h=none i=1:1
  lk_n=$((lk_n + 1)); LKR=$lk_n; lk_n=$((lk_n + 1)); LKN=$lk_n
  LKS="$W/scan-lk-$tag"; LKA="$LKS/holder"; mkdir -p "$LKA"
  rr_issue "$LKR" open; rr_pr "$((LKR - 1000))" closed yes "feature/$LKR-x" main
  rr_issue "$LKN" open; rr_pr "$((LKN - 1000))" closed yes "feature/$LKN-x" main
  LKO="$(rr_clone_in "$LKS" ok)"; rr_log "$LKN" "$(recline "$LKN" "$LKO")"; rs_clean "lookup $tag" "$LKO" || return 1
  dir="$LKS"; [ "$where" != holder ] || dir="$LKA"
  LKP="$dir/rec"; LKSRC=''
  if [ "$kind" = clone ]; then
    LKP="$(rr_clone_in "$dir" rec)"; rr_log "$LKR" "$(recline "$LKR" "$LKP")"
    h="$(rr_head_of "$LKP")"; i="$(rr_ident "$LKP")"
    [ -n "$h" ] && [ -n "$i" ] || { fail "S1104 — premise broken (lookup $tag): the fixture could not read the commit and identity of the clone"; return 1; }
    rm -rf "$LKP"
  else
    rr_rawrec "$LKR" "kind=worktree path=$LKP session=$MGR item=#$LKR scope=item base=main head=$(rr_head "$MAIN") created=2026-11-28T10:00:00Z"
  fi
  [ ! -e "$LKP" ] && [ ! -L "$LKP" ] || { fail "S1104 — premise broken (lookup $tag): the folder that the receipt names is still there"; return 1; }
  [ "$want_src" != yes ] || LKSRC="$LKA/moved"
  rr_cleanup_comment "$LKR" "$MGR" "$(rr_receipt_line "$(rr_enc "$LKP")" "$h" "$(rr_enc "$RR_TRASH_DIR/lk-$tag")" "$i" '' "${LKSRC:+$(rr_enc "$LKSRC")}")"
}
lk_control() { # arm -> the report in which the lookup works and answers "no such file": the receipt explains the record (no verdict line for it), the report is complete and the clean clone is due
  rr_run --session "$MGR" --scan "$LKS" "$LKR" "$LKN"
  expect_rc 0 "S1104 lookup $1 control"; expect_result complete "S1104 lookup $1 control"
  expect_no_line "$LKP" "S1104 lookup $1 control, green now: a well-formed receipt explains a folder whose absence is confirmed (the lookup answers no such file)"
  expect_due "$LKO" "S1104 lookup $1 control, green now: the clean clone of a merged item is due"
}
lk_expect() { # desc strict(yes|no) -> the report in which the lookup fails: incomplete, no due line, and the record named (a keep with an unverifiable: reason; when strict is no, a note that names path=<path> is enough: a record that cannot validate)
  local n
  rr_run --session "$MGR" --scan "$LKS" "$LKR" "$LKN"
  expect_rc 0 "$1"
  expect_result incomplete "$1 (red now: a failed lookup counts as absence, so the receipt explains the record and the report is complete)"
  n="$(rr_verdict "$LKP" | grep -c .)"
  if [ "$2" = no ] && [ "$n" = 0 ]; then
    grep -qF -- "path=$LKP" <<<"$err" || fail "$1 (red now: the record is hidden) — no verdict line and no note names the record (stderr: $(printf '%s' "$err" | head -n 2))"
  else expect_unresolved "$LKP" "$1 (red now: the record is hidden by its receipt and has no verdict line): a record whose folder cannot be looked up is kept with an unverifiable: reason"; fi
  expect_no_due "$1 (red now: the clean clone is due in a complete report that hides the record)"
}
# arm 4a: the registered path's parent is a link loop (the lookup of the path fails with ELOOP), with a clean eligible clone beside it
if lk_prepare rec-loop clone holder no; then
  lk_control "arm 4a"
  lk_loop "$LKA"
  if lk_premise "$LKP" "arm 4a"; then lk_expect "S1104 lookup arm 4a" yes; fi
fi
# arm 4b: the same, with a parent that cannot be searched (EACCES); not run as root, for which a mode 000 directory can still be searched
if [ "$(id -u)" = 0 ]; then echo "S1104 lookup arm 4b: skipped (running as root: a mode 000 directory can still be searched)"
elif lk_prepare rec-mode clone holder no; then
  lk_control "arm 4b"
  LK_PARENTS="$LK_PARENTS $LKA"; chmod 000 "$LKA"
  if lk_premise "$LKP" "arm 4b"; then lk_expect "S1104 lookup arm 4b" yes; fi
  chmod 755 "$LKA"
fi
# arm 5: the receipt names a physical source= that lies inside a link loop, while the registered path itself is plainly gone (ENOENT): the source is unknown, not absent
if lk_prepare src-loop clone scan yes; then
  lk_control "arm 5"
  mkdir -p "$LKSRC"
  rr_run --session "$MGR" --scan "$LKS" "$LKR" "$LKN"
  expect_rc 0 "S1104 lookup arm 5 control, source still there"; expect_result incomplete "S1104 lookup arm 5 control, green now: a source that is still there explains nothing, so the record is unresolved and the report is incomplete"
  expect_unresolved "$LKP" "S1104 lookup arm 5 control, green now: the receipt does not explain a record whose physical source is still there"
  rmdir "$LKSRC"; lk_loop "$LKA"
  if lk_premise "$LKSRC" "arm 5 source"; then
    if [ "$(rr_state "$LKP")" = absent ]; then lk_expect "S1104 lookup arm 5" yes
    else fail "S1104 — premise broken (lookup arm 5): the registered path is not plainly absent (state '$(rr_state "$LKP")')"; fi
  fi
fi
# arm 6: a registered linked worktree that git no longer lists is valid only through a receipt (path_ok); a failed lookup of its path is no such evidence
if lk_prepare wt-loop worktree holder no; then
  lk_control "arm 6"
  lk_loop "$LKA"
  if lk_premise "$LKP" "arm 6"; then lk_expect "S1104 lookup arm 6" no; fi
fi

leak_dir_empty "$LEAK" "S1104"
test_done

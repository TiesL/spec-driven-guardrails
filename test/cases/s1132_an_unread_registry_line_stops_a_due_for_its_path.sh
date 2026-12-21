#!/usr/bin/env bash
# S1132 — a resource reads due only while no resource: line of the login that sits in no Pipeline log comment, and that no accepted record accounts for, names its directory or its stash: such a line is no record, so the resource reads keep ... unverifiable:registry, the run is incomplete and a note names the issue and the path (a record that the run rejected accounts for no copy of itself: the copy is held the same way, and its reason is the registry, not the run); a quotation of an accepted record, a placeholder, a path that does not exist, another directory and a line of another login change nothing, and after the record moves into a recognised log the item reads not-due (#1065 review round 3; A108 addendum 4 Q4, rule H; addendum 5 W4 (c))
# Covers: F89
#
# The finding: an open item's record for a directory that a finished item's record also names sits in a comment of the authenticated login
# whose heading no reader recognises, next to a recognised Pipeline log. The log of that issue is not empty, so P6 point 2 never looks, and the
# directory reads due although another item holds it. Rule H: for every issue on the command line the reporter also reads the lines that start
# with `resource: ` in the comments of the login that are no Pipeline log. Such a line is no record (it starts no check, lifts nothing, prints
# no line of its own). It is accounted for when a record that the run accepted (one that passes validation: a rejected record draws a note,
# holds nothing and accounts for no copy of itself, A108 addendum 5 W4 (c)) has the same path, as text, and the same item (its item= word,
# or else the issue that holds the comment). An unaccounted line whose path is the same directory (rule I) or the same stash SHA as a
# resource that would read due turns that resource into `keep ... reason=unverifiable:registry`, ends the run incomplete (so every other due of
# that run reads unverifiable:run, rule O) and gets a note that names the issue and the path.
#   1. the finding, in four shapes: a prose line before the record under one heading, the record first under a bold heading, a handover heading
#      with the record between two prose lines, and a line without an item= word (its item is the issue that holds the comment);
#   2. the same directory under another spelling: a link, a .. component, a trailing slash, a . component, a double slash, another letter case
#      (where the volume folds case);
#   3. controls, each due and complete: a quotation of a logged record (under its own issue, without the item word, and under another issue
#      with the item word), then a placeholder, a path that does not exist, another existing directory and a line without a path word;
#   4. the same line in a comment of another login: nothing; and with the login's own comment added next to it: held;
#   5. the record moves into the recognised log: keep ... not-due and complete (the stale copy outside the log is now accounted for);
#   6. a stash: an unread line with the same stash SHA holds it; a quotation of its logged record does not;
#   7. a copy of a record that the run rejected (A108 addendum 5 W4 (c)): a finished item's record of a clone is valid and logged; the open
#      item's logged record of the same clone has scope=bogus, so the run rejects it (a note, the run incomplete), and a comment of the login
#      outside the log holds a copy of that record. The rejected record accounts for no copy of itself, so the copy is an unread line and the
#      clone reads keep ... unverifiable:registry, not unverifiable:run (a reader that accounts for a copy by every logged line, the rejected
#      ones included, reads unverifiable:run). The arm asserts the reason word and not the note: the rejected record's own note already names
#      the path and the item. The run is incomplete and prints no due line (rule O): the arm's own control, which is green before the change.
# Green by design at the base head: every control, the foreign login, the repair, the premise lines and world 7's incomplete run without a due
# line; red: the findings of 1, 2, 4 (second run), 5 (first run), 6 (first run) and the reason word of 7.
# A108 addendum 9 (Rule H stays as written): a standalone stash SHA is kept trash:not-movable-intact whatever its record says, so a stash can no
# longer be the would-be-due control of this rule. World 6's quotation arm keeps its stash with that one reason and no registry reason (red now: the
# reporter prints it due), and the would-be-due control of the quotation is a clone of a finished item, an otherwise movable path (green now).
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
G="$RR_REAL_GIT"
R="$TEST_REPO_ROOT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1132 — role-resources.sh is missing or not executable at the repository root"

recline() { # issue path [dir whose HEAD the head= word names [scope]] -> a clone record line, as the orchestrator writes it (scope item unless one is given)
  printf 'resource: kind=clone path=%s session=%s item=#%s scope=%s base=main head=%s created=2026-11-28T10:00:00Z' "$2" "$RR_SESSION" "$1" "${4:-item}" "$(rr_head "${3:-$2}")"
}
stashline() { # issue sha -> a stash record line
  printf 'resource: kind=stash path=%s session=%s item=#%s scope=item base=main head=%s created=2026-11-28T10:00:00Z' "$2" "$RR_SESSION" "$1" "$(rr_head "$MAIN")"
}
mkopen() { # b -> item b is open (an open pull request), and its Pipeline log is recognised: it holds a dispatch line and no registry line
  rr_issue "$1" open; rr_pr "$(( $1 + 1000 ))" open no "feature/$1-x" main
  rr_log "$1" "$(rr_dispatch "agent-$1")"
}
mkmerged() { # dir tag a -> $PC: a clone in dir, recorded in the Pipeline log of the finished item a (its pull request is merged into main)
  rr_issue "$3" open; rr_pr "$(( $3 + 1000 ))" closed yes "feature/$3-x" main
  PC="$(rr_clone_in "$1" "$2")"
  rr_record "$3" clone "$PC" item
}
note_names() { # issue needle... -> 0 when one line of standard error names #<issue> and one of the needles (a path, as the record or the line spells it)
  local l n i="$1"; shift
  while IFS= read -r l; do
    case "$l" in *"#$i"*) ;; *) continue ;; esac
    for n in "$@"; do case "$l" in *"$n"*) return 0 ;; esac; done
  done <<<"$err"
  return 1
}
blocked() { # path issue desc [other spelling of the path...] -> kept as unverifiable:registry, and a line of standard error names the issue and the path
  local p="$1" i="$2" d="$3"; shift 3
  expect_keep "$p" unverifiable:registry "S1132 $d"
  note_names "$i" "$p" "$@" || fail "S1132 — $d: no line of standard error names #$i and the path $p (stderr: $(printf '%s' "$err" | head -n 3 | tr '\n' '|'))"
}
quiet() { # desc -> the ends every run must meet: no git write, no gh write, no read that the fake gh does not serve
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1132 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1132 $1"; expect_no_unsupported "S1132 $1"
}
plf_found() { # issue -> 0 when pipeline-log-fields.sh finds a Pipeline log comment on the issue (the world is written first)
  local msg
  rr_world
  msg="$(PATH="$W/bin:$PATH" "$R/pipeline-log-fields.sh" "$1" 2>&1)"
  case "$msg" in *"no Pipeline log comment found"*) return 1 ;; esac
  return 0
}

# the headings of the comments that no reader takes for a Pipeline log (held to the answer of pipeline-log-fields.sh, as S1104 does)
H_A='Pipeline Log (round 2)'; H_B='**Pipeline log**'; H_C='Handover to the next session'; H_D='Pipeline Log (round 3)'
n=3390
for h in "$H_A" "$H_B" "$H_C" "$H_D"; do
  n=$((n + 1)); rr_issue "$n" open; rr_comment "$n" "$h" 'text of the comment'
  ! plf_found "$n" || fail "S1132 control — pipeline-log-fields.sh reads the heading '$h' as a Pipeline log, so a record under it would be read as a record and not be unread"
done
rr_issue 3399 open; rr_comment 3399 'Pipeline log' 'text of the comment'
plf_found 3399 || fail "S1132 control — pipeline-log-fields.sh does not read the heading 'Pipeline log' as a Pipeline log: the recognised logs of this case are none"

# --- 1. the finding, in four shapes -----------------------------------------------------------------------------------------------------------
# One open item (3300) with a recognised log; four finished items, one clone each; the open item's record of each clone sits in a comment of the
# login that no reader recognises as a Pipeline log.
SD1="$W/scan-1"; mkdir -p "$SD1"
mkopen 3300
mkmerged "$SD1" f-prose 3301; P1="$PC"
mkmerged "$SD1" f-bold 3302; P2="$PC"
mkmerged "$SD1" f-handover 3303; P3="$PC"
mkmerged "$SD1" f-noitem 3304; P4="$PC"
rr_comment 3300 "$H_A" 'Recorded by the next session:' "$(recline 3300 "$P1")"
rr_comment 3300 "$H_B" "$(recline 3300 "$P2")"
rr_comment 3300 "$H_C" 'Notes for whoever picks this up.' '' "$(recline 3300 "$P3")" 'More notes.'
rr_comment 3300 "$H_D" "resource: kind=clone path=$P4 session=$RR_SESSION scope=item base=main head=$(rr_head "$P4") created=2026-11-28T10:00:00Z"
rr_run --session "$RR_SESSION" --scan "$SD1" 3300 3301 3302 3303 3304
expect_rc 0 "S1132 world 1"
quiet "world 1"
blocked "$P1" 3300 "world 1: an open item's record sits in a comment of the login headed '$H_A' next to a recognised log, and a finished item's record names the same directory: the directory is held, never due"
blocked "$P2" 3300 "world 1: the same under the heading '$H_B', the record as the first line"
blocked "$P3" 3300 "world 1: the same under the heading '$H_C', the record between two prose lines"
blocked "$P4" 3300 "world 1: a line without an item= word counts for the issue that holds the comment (#3300), which is not the item of the logged record (#3304), so nothing accounts for it"
expect_result incomplete "S1132 world 1: an unread registry line ends the run incomplete"
if grep -qF 'item=#3300' <<<"$out"; then fail "S1132 — world 1: a line that sits in no Pipeline log gave a line of its own on standard output: $(grep -F 'item=#3300' <<<"$out" | head -n 1)"; fi
# A108 addendum 9, falsifier 80 (control, green now: the Adapter reads the report): the manager's pass over the same world makes no Trash call, because the report
# is incomplete and holds no due line, and every directory that an unread registry line holds is still in place with its identity.
zn_ids="$(for q in "$P1" "$P2" "$P3" "$P4"; do rr_ident "$q"; done | tr '\n' ' ')"; SCRATCH_W1="$SCRATCH"; SCRATCH="$SD1"; zn0="$(rr_trash_n)"
rr_cleaner "$RR_SESSION" 3300 3301 3302 3303 3304
SCRATCH="$SCRATCH_W1"
[ "$(rr_trash_n)" = "$zn0" ] || fail "S1132 (80) world 1 control, green now — the manager's pass made $(( $(rr_trash_n) - zn0 )) Trash call(s) over four directories that an unread registry line holds: $(rr_calls_since "$zn0" | tr '\n' '|')"
[ -z "$CLN_REMOVED" ] || fail "S1132 (80) world 1 control, green now — the manager moved: $CLN_REMOVED"
[ "$(for q in "$P1" "$P2" "$P3" "$P4"; do rr_ident "$q"; done | tr '\n' ' ')" = "$zn_ids" ] || fail "S1132 (80) world 1 control, green now — a directory that an unread registry line holds is gone or is another object"
grep -qx 'result=incomplete' <<<"$CLN_BEFORE" || fail "S1132 (80) world 1 control, green now — the manager's first report is not incomplete"

# --- 2. the same directory under another spelling ---------------------------------------------------------------------------------------------
SD2="$W/scan-2"; mkdir -p "$SD2" "$W/alias"
mkopen 3310
mkmerged "$SD2" s-link 3311; Q1="$PC"; sp1="$W/alias/link"; ln -s "$Q1" "$sp1"
mkmerged "$SD2" s-dotdot 3312; Q2="$PC"; sp2="$SD2/../scan-2/s-dotdot"
mkmerged "$SD2" s-slash 3313; Q3="$PC"; sp3="$Q3/"
mkmerged "$SD2" s-dot 3314; Q4="$PC"; sp4="$SD2/./s-dot"
mkmerged "$SD2" s-double 3315; Q5="$PC"; sp5="$SD2//s-double"
fold=0; Q6=''; sp6=''
if rr_case_folds "$SD2"; then fold=1; mkmerged "$SD2" s-case 3316; Q6="$PC"; sp6="$SD2/S-CASE"; fi
rr_comment 3310 "$H_A" "$(recline 3310 "$sp1" "$Q1")" "$(recline 3310 "$sp2" "$Q2")" "$(recline 3310 "$sp3" "$Q3")" \
  "$(recline 3310 "$sp4" "$Q4")" "$(recline 3310 "$sp5" "$Q5")"
[ "$fold" = 0 ] || rr_comment 3310 "$H_B" "$(recline 3310 "$sp6" "$Q6")"
ISS2=(3310 3311 3312 3313 3314 3315); [ "$fold" = 0 ] || ISS2=("${ISS2[@]}" 3316)
rr_run --session "$RR_SESSION" --scan "$SD2" "${ISS2[@]}"
expect_rc 0 "S1132 world 2"
quiet "world 2"
blocked "$Q1" 3310 "world 2: the line names the directory through a link: the same directory by device and inode (rule I)" "$sp1"
blocked "$Q2" 3310 "world 2: the line names the directory with a .. component" "$sp2"
blocked "$Q3" 3310 "world 2: the line names the directory with a trailing slash" "$sp3"
blocked "$Q4" 3310 "world 2: the line names the directory with a . component" "$sp4"
blocked "$Q5" 3310 "world 2: the line names the directory with a double slash" "$sp5"
[ "$fold" = 0 ] || blocked "$Q6" 3310 "world 2: the line names the directory in another letter case, which this volume treats as the same name" "$sp6"
expect_result incomplete "S1132 world 2: an unread registry line ends the run incomplete"

# --- 3. controls: each is due and the run is complete ---------------------------------------------------------------------------------------------
SD3="$W/scan-3"; mkdir -p "$SD3"
mkopen 3320
mkmerged "$SD3" c-quote 3321; C1="$PC"
mkmerged "$SD3" c-quote-noitem 3322; C2="$PC"
mkmerged "$SD3" c-quote-cross 3323; C3="$PC"
mkmerged "$SD3" c-nameless 3324; C4="$PC"
OTHER="$(rr_clone_in "$SD3" c-other)"   # a clone that nobody records: it stays unrecorded
rr_comment 3321 'QA report' 'The record of the clone that I checked:' "$(recline 3321 "$C1")"
rr_comment 3322 'QA report' "resource: kind=clone path=$C2 session=$RR_SESSION scope=item"
rr_comment 3320 'Status of the finished items' "$(recline 3323 "$C3")"
rr_comment 3320 'Notes' \
  'resource: kind=clone path=<path> session=<session> item=#<item> scope=item base=main head=<sha> created=<time>' \
  "resource: kind=clone path=$SD3/no-such-clone session=$RR_SESSION item=#3320 scope=item" \
  "resource: kind=clone path=$OTHER session=$RR_SESSION item=#3320 scope=item" \
  'resource: kind=clone item=#3320 scope=item'
rr_run --session "$RR_SESSION" --scan "$SD3" 3320 3321 3322 3323 3324
expect_rc 0 "S1132 world 3"
expect_result complete "S1132 world 3: no line of this world holds a directory, so the run is complete"
quiet "world 3"
expect_due "$C1" "S1132 world 3 control: a role report quotes the logged record of its own item (same path, same item): it changes nothing"
expect_due "$C2" "S1132 world 3 control: the quotation without an item= word counts for the issue that holds it, which is the logged record's item"
expect_due "$C3" "S1132 world 3 control: a quotation of a logged record under another issue, with the item= word of the record, is accounted for"
expect_due "$C4" "S1132 world 3 control: a placeholder line, a line whose path does not exist, a line for another directory and a line without a path word hold no directory"
expect_unrecorded "$OTHER" "S1132 world 3 control: the directory that only a line names stays unrecorded"
if grep -q 'unverifiable:registry' <<<"$out"; then fail "S1132 — world 3: a control read unverifiable:registry: $(grep 'unverifiable:registry' <<<"$out" | head -n 1)"; fi

# --- 4. a comment of another login counts for nothing ---------------------------------------------------------------------------------------------
SD4="$W/scan-4"; mkdir -p "$SD4"
mkopen 3330
mkmerged "$SD4" l-shared 3331; L1="$PC"
rr_forge_comment 3330 "$H_A" "$(recline 3330 "$L1")"
rr_run --session "$RR_SESSION" --scan "$SD4" 3330 3331
expect_rc 0 "S1132 world 4"
expect_result complete "S1132 world 4: a line in a comment of another login holds nothing"
quiet "world 4"
expect_due "$L1" "S1132 world 4: the same line that holds the directory when the authenticated login writes it counts for nothing in a comment of another login"
rr_comment 3330 "$H_A" "$(recline 3330 "$L1")"
rr_run --session "$RR_SESSION" --scan "$SD4" 3330 3331
expect_rc 0 "S1132 world 4, with the login's own comment"
quiet "world 4, with the login's own comment"
blocked "$L1" 3330 "world 4: with the authenticated login's own comment next to the other login's copy, the directory is held"
expect_result incomplete "S1132 world 4, with the login's own comment"

# --- 5. after the record moves into a recognised log ----------------------------------------------------------------------------------------------
SD5="$W/scan-5"; mkdir -p "$SD5"
mkopen 3340
mkmerged "$SD5" r-shared 3341; M1="$PC"
rr_comment 3340 "$H_A" "$(recline 3340 "$M1")"
rr_run --session "$RR_SESSION" --scan "$SD5" 3340 3341
expect_rc 0 "S1132 world 5, before the move"
blocked "$M1" 3340 "world 5, before the move: the open item's record is unread, so the directory is held"
expect_result incomplete "S1132 world 5, before the move"
rr_log 3340 "$(recline 3340 "$M1")"   # a session adds the record to a Pipeline log comment; the copy outside the log stays where it was
rr_run --session "$RR_SESSION" --scan "$SD5" 3340 3341
expect_rc 0 "S1132 world 5, after the move"
expect_result complete "S1132 world 5, after the move: the record is read as the record that it is"
quiet "world 5, after the move"
expect_keep "$M1" not-due "S1132 world 5, after the move: the open item holds the directory, as one keep line (the finished item's due is not printed, rule I)"
expect_keep_not "$M1" unverifiable:registry "S1132 world 5, after the move: the copy outside the log is accounted for by the logged record"

# --- 6. a stash ----------------------------------------------------------------------------------------------------------------------------------
mkopen 3350
rr_issue 3351 open; rr_pr 4351 closed yes feature/3351-x main
echo s1 >> "$MAIN/f"; "$G" -C "$MAIN" stash -q
ST1="$("$G" -C "$MAIN" rev-parse 'stash@{0}')"
rr_record 3351 stash "$ST1" item
rr_log 3351 "resource-disposition: path=$ST1 disposition=archive:archive/3351-stash decision=https://github.com/TiesL/spec-driven-guardrails/issues/3351#issuecomment-1"
rr_comment 3350 "$H_A" "$(stashline 3350 "$ST1")"
rr_run --session "$RR_SESSION" 3350 3351
expect_rc 0 "S1132 world 6"
quiet "world 6"
blocked "$ST1" 3350 "world 6: an unread line names the stash of a finished item that has its disposition: the stash is the same stash by its SHA, so it is held"
expect_result incomplete "S1132 world 6"
rr_issue 3361 open; rr_pr 4361 closed yes feature/3361-x main
echo s2 >> "$MAIN/f"; "$G" -C "$MAIN" stash -q
ST2="$("$G" -C "$MAIN" rev-parse 'stash@{0}')"
rr_record 3361 stash "$ST2" item
rr_log 3361 "resource-disposition: path=$ST2 disposition=archive:archive/3361-stash decision=https://github.com/TiesL/spec-driven-guardrails/issues/3361#issuecomment-1"
rr_comment 3361 'QA report' "$(stashline 3361 "$ST2")"
SD6="$W/scan-6"; mkdir -p "$SD6"
mkmerged "$SD6" q-clone 3362; K1="$PC"   # an otherwise movable path: a clone of a finished item whose logged record its own QA report quotes
rr_comment 3362 'QA report' 'The record of the clone that I checked:' "$(recline 3362 "$K1")"
rr_run --session "$RR_SESSION" --scan "$SD6" 3361 3362
expect_rc 0 "S1132 world 6, quotation"
expect_result complete "S1132 world 6, quotation: a quotation of a logged record (a stash's, a clone's) changes nothing"
quiet "world 6, quotation"
expect_due "$K1" "S1132 world 6 control: the clone that its own QA report quotes is due (the would-be-due control of the quotation, on a movable path)"
expect_keep_only "$ST2" trash:not-movable-intact "S1132 world 6: the stash that its own QA report quotes has no registry reason, only the keep of a standalone stash SHA (red now: due)"
[ "$("$G" -C "$MAIN" stash list | wc -l | tr -d ' ')" = 2 ] || fail "S1132 — the reporter dropped a stash"

# --- 7. a copy of a record that the run rejected is held, and its reason is the registry, not the run ----------------------------------------------
# A108 addendum 5 W4 (c): a line is accounted for by a record that the run accepted. The finished item's record of the clone is valid and logged.
# The open item's logged record of the same clone has scope=bogus, which validate_record rejects (a note, the run incomplete, nothing held), and a
# comment of the login outside the log holds a copy of that record. The rejected record accounts for no copy of itself, so the copy is an unread
# line (its item is #3370, the item of the finished record is #3371): the clone reads keep ... unverifiable:registry. A reader that accounts for
# a copy by every logged line, the rejected ones included, finds no unread line, and the clone reads unverifiable:run (rule O) instead.
SD7="$W/scan-7"; mkdir -p "$SD7"
mkopen 3370
mkmerged "$SD7" j-rejected 3371; J1="$PC"
BAD7="$(recline 3370 "$J1" "$J1" bogus)"
rr_log 3370 "$BAD7"
rr_comment 3370 "$H_A" "$BAD7"
rr_run --session "$RR_SESSION" --scan "$SD7" 3370 3371
expect_rc 0 "S1132 world 7"
quiet "world 7"
grep -qF 'invalid scope' <<<"$err" || fail "S1132 — world 7: the fixture's logged record of the open item was not rejected as an invalid scope, so the arm holds no rejected record (stderr: $(printf '%s' "$err" | head -n 3 | tr '\n' '|'))"
expect_result incomplete "S1132 world 7 control: the rejected logged record ends the run incomplete, and an incomplete run prints no due line (rule O)"
expect_keep "$J1" unverifiable:registry "S1132 world 7: the copy of a record that the run rejected is an unread line, for the rejected record accounts for no copy of itself: the clone of the finished item is held, with the registry as its reason"
expect_keep_not "$J1" unverifiable:run "S1132 world 7: the reason is the registry and not the run (a reader that accounts for a copy by every logged line, the rejected ones included, reads unverifiable:run)"
if grep -qF 'item=#3370' <<<"$out"; then fail "S1132 — world 7: a rejected record or a line outside a log gave a line of its own on standard output: $(grep -F 'item=#3370' <<<"$out" | head -n 1)"; fi

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1132 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1132"
leak_dir_empty "$LEAK" "S1132"
test_done

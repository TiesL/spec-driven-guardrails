#!/usr/bin/env bash
# S739 — role-resources.sh due events: item PR merged (scope=item), release PR merged into main (scope=release, D5), a PR closed unmerged is due like a merged one and no disposition is read, an item with no PR is kept; item= is # and digits (#726 AC5; D5; A68, A68 Addendum 1 #779; A68 Addendum 2 #787 AC5; #1065 addendum 10)
# Covers: F78
#
# A108 addendum 10 (#1065, Decision 143, the simple bar; the handoff has the older S736-S742 consumers updated where they assert superseded behavior): a PR
# closed without a merge is due exactly like a merged one, so the closed-unmerged keep, the disposition words (archive, patch, discard and its URL), the
# author filter of a disposition line (A68 Addendum 1) and the failing disposition checker (C2) are retired with the AC3 and D3 rules they pinned: a
# disposition line, whatever it says and whoever wrote it, is history that decides nothing (each arm is due, red where the current build still keeps the
# folder as closed-unmerged). An item with no PR at all is not due (nothing says its work reached GitHub's merged or closed state, a closed issue or a deleted WIP
# ref is no PR state), but its keep is the missing-PR one, not `not-due`, which stays the open PR's (S1101 and S1102 pin the distinctness).
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
[ -x "$RR_SCRIPT" ] || fail "S739 — role-resources.sh is missing or not executable at the repository root"
REL=release/742-process-hygiene
URL=https://github.com/TiesL/spec-driven-guardrails/issues/726#issuecomment-7246395766

mk() { # issue scope name -> clean recorded clone path in $p
  p="$(rr_clone "$3")"; rr_record "$1" clone "$p" "$2"
}
expect_kept() { # path desc -> a keep line (the reason words are not pinned)
  rr_one "$1" "$2" || return 0
  case "$line" in keep\ *) ;; *) fail "$2 — expected a keep, got: ${line//"$W"/…}" ;; esac
}

# scope=item: due exactly when the item's own PR has merged (into the release branch or main)
rr_issue 801 open; rr_pr 31 closed yes feature/801-x "$REL";           mk 801 item item-into-release; a="$p"
rr_issue 802 open; rr_pr 32 closed yes fix/802-x main;                 mk 802 item item-into-main;    b="$p"
rr_issue 803 open; rr_pr 33 open no feature/803-x "$REL";              mk 803 item item-open;         c="$p"
rr_issue 809 open;                                                     mk 809 item item-no-pr-open;   d="$p"

# scope=release (D5): not due while only a child merged into the release branch; due once the release PR merged into main
rr_issue 742 open; rr_pr 34 closed yes feature/810-x "$REL"; rr_pr 35 open no "$REL" main
mk 742 release release-open; e="$p"
rr_issue 810 open;                                                     mk 810 item child-of-open-release; f="$p"
rr_issue 743 open; rr_pr 36 closed yes release/743-other main;         mk 743 release release-merged; g="$p"

# closed without merge (AC3, D3)
rr_issue 804 closed; rr_pr 37 closed no feature/804-x "$REL";          mk 804 item closed-bare;       h="$p"
rr_issue 805 closed; rr_pr 38 closed no feature/805-x "$REL";          mk 805 item closed-archive;    i="$p"
rr_log 805 "resource-disposition: path=$i disposition=archive:archive/805-x decision=$URL"
rr_issue 806 closed; rr_pr 39 closed no feature/806-x "$REL";          mk 806 item discard-no-url;    j="$p"
rr_log 806 "resource-disposition: path=$j disposition=discard"
rr_issue 807 closed; rr_pr 40 closed no feature/807-x "$REL";          mk 807 item discard-with-url;  k="$p"
rr_log 807 "resource-disposition: path=$k disposition=discard decision=$URL"
rr_issue 808 closed;                                                   mk 808 item closed-no-pr;      l="$p"
rr_issue 812 closed; rr_pr 41 closed no feature/812-x "$REL";          mk 812 item patch-disposition; m="$p"
rr_log 812 "resource-disposition: path=$m disposition=patch:/tmp/812.patch decision=$URL"

rr_run --session "$RR_SESSION" --scan "$SCRATCH" 801 802 803 809 742 810 743 804 805 806 807 808 812
expect_rc 0 "S739"
expect_result complete "S739"
expect_no_unsupported "S739"

expect_due "$a" "S739 item merged into the release branch is due (AC5)"
expect_due "$b" "S739 item merged into main is due"
expect_keep "$c" not-due "S739 item PR still open: not due"
expect_kept "$d" "S739 item without a PR, issue open: kept (no PR state to act on)"
expect_keep_not "$d" not-due "S739 (Decision 143) the keep of an item with no PR is not the open PR's not-due: the missing answer and the open answer are distinct (red now: not-due)"
expect_keep "$e" not-due "S739 scope=release stays not due while the release PR is open (D5)"
expect_due "$f" "S739 a child of that release is due at its own merge, resources of the release are not (AC5)"
expect_due "$g" "S739 scope=release is due once the release PR merged into main (D5)"
expect_due "$h" "S739 (Decision 143) a PR closed unmerged, no disposition: due like a merged one (red now: closed-unmerged)"
expect_due "$i" "S739 control, green now: closed unmerged with an archive disposition is due"
expect_due "$j" "S739 (Decision 143) a discard line without the maintainer-words URL changes nothing: due (red now: closed-unmerged)"
expect_due "$k" "S739 control, green now: a discard line with the maintainer-words URL changes nothing: due"
expect_kept "$l" "S739 issue closed with no PR: kept (a closed issue is no PR state)"
expect_keep_not "$l" closed-unmerged "S739 (Decision 143) an item with a closed issue and no PR is not closed-unmerged: no PR was closed (red now: closed-unmerged)"
expect_due "$m" "S739 control, green now: a patch disposition with a URL changes nothing: due"
sel="$(grep -E '^(due|keep) ' <<< "$out")"; [ -n "$sel" ] && grep -vq 'item=#' <<< "$sel" && fail "S739 — a verdict line lacks item=#<n>"

# A disposition is not a due fact, and a dirty clone is not kept: the edit travels with the folder (A108 addendum 10)
rr_issue 813 closed; rr_pr 42 closed no feature/813-x "$REL"; mk 813 item disposed-but-dirty; n="$p"
echo x >> "$n/f"
rr_log 813 "resource-disposition: path=$n disposition=archive:archive/813-x decision=$URL"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 813
expect_due "$n" "S739 (Decision 143) a dirty clone of a closed PR is due: its edit travels with the folder (red now: dirty)"
[ "$(tail -n 1 "$n/f")" = x ] || fail "S739 — the report changed the edit of the dirty clone"

# A disposition from any account is history that decides nothing: the one a foreign login wrote and the one the authenticated account wrote are both due
rr_issue 814 closed; rr_pr 43 closed no feature/814-x "$REL"; mk 814 item forged-discard; o="$p"
rr_forge 814 "resource-disposition: path=$o disposition=discard decision=$URL"
rr_issue 815 closed; rr_pr 44 closed no feature/815-x "$REL"; mk 815 item real-discard; q="$p"
rr_log 815 "resource-disposition: path=$q disposition=discard decision=$URL"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 814 815
expect_result complete "S739 forged disposition: world readable"
expect_due "$o" "S739 (Decision 143) a discard line by a foreign login changes nothing: due like the one of the account (red now: closed-unmerged)"
expect_due "$q" "S739 control, green now: the same discard line from the gh api user login: due"
[ -d "$o" ] || fail "S739 — the reporter removed the forged-disposition clone"

# --- item= is "#" and digits, never a pattern (A68 Addendum 2, #787 AC5) --------------------------------------
# The merged PRs below would match each malformed item if it were used as a regex or as a literal, so
# every control is `due` at 0e39d12. A valid item behaves as before.
HM="$(rr_head "$MAIN")"
rr_pr 90 closed yes feature/5-x "$REL"; rr_pr 91 closed yes feature/12x-y "$REL"; rr_pr 92 closed yes feature/-x "$REL"
rr_pr 93 closed yes release/9-x main
rr_issue 870 open
rr_issue 1870 open   # F (amendment 4): the valid records sit in their own issue, so their due controls run complete
itemrec() { # name scope item-field -> record of a scratch directory with that literal item= value (issue ${IREC:-870})
  mkdir -p "$W/item-$1"
  rr_rawrec "${IREC:-870}" "kind=scratch path=$W/item-$1 session=$RR_SESSION item=$3 scope=$2 base=main head=$HM created=2026-11-28T10:00:00Z"
}
itemrec regex item '#.*'
itemrec anything item '.*'
itemrec suffix item '12x'
itemrec empty item ''
itemrec nohash item '5'
itemrec zero item '#05'
itemrec relregex release '#.*'
itemrec relnohash release '9'
IREC=1870 itemrec valid item '#5'
IREC=1870 itemrec relvalid release '#9'
rr_run --session "$RR_SESSION" 870
expect_rc 0 "S739 AC5"
for n in regex anything suffix empty nohash zero relregex relnohash; do
  expect_rejected "$W/item-$n" "S739 AC5 item rule: $n"
done
rr_run --session "$RR_SESSION" 1870
expect_result complete "S739 AC5 green counterpart run"
expect_due "$W/item-valid" "S739 AC5 green counterpart: item=#5 matches the merged feature/5-x PR as before"
expect_due "$W/item-relvalid" "S739 AC5 green counterpart: scope=release item=#9 matches the merged release/9-x PR as before"
grep -q 'item=#5$' <<< "$(rr_verdict "$W/item-valid")" || fail "S739 AC5 — the valid verdict line lacks item=#5: $(rr_verdict "$W/item-valid")"

# --- no disposition line is read, whatever its words (A68 Addendum 2, #787, retired by A108 addendum 10) ---------------------------
# The words rule (exactly path=, disposition=, decision=) kept a closed-unmerged folder unless a line met it. A closed PR is due without any line, so a line
# with an extra word, a repeated key or a word between the keys changes nothing either: each of the four folders is due.
rr_issue 871 closed; rr_pr 94 closed no feature/871-x "$REL"
mk 871 item disp-space;  s1="$p"
mk 871 item disp-extra;  s2="$p"
mk 871 item disp-dup;    s3="$p"
mk 871 item disp-exact;  s4="$p"
rr_log 871 "resource-disposition: path=$s1 notes disposition=archive:archive/871-x decision=$URL"
rr_log 871 "resource-disposition: path=$s2 disposition=archive:archive/871-x decision=$URL trailing"
rr_log 871 "resource-disposition: path=$s3 disposition=discard disposition=archive:archive/871-x decision=$URL"
rr_log 871 "resource-disposition: path=$s4 disposition=archive:archive/871-x decision=$URL"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 871
expect_rc 0 "S739 disposition words"
expect_due "$s1" "S739 (Decision 143) a disposition line with a word between path= and disposition= changes nothing: due (red now: closed-unmerged)"
expect_due "$s2" "S739 (Decision 143) a disposition line with an extra trailing word changes nothing: due (red now: closed-unmerged)"
expect_due "$s3" "S739 (Decision 143) a disposition line that repeats a key changes nothing: due (red now: closed-unmerged)"
expect_due "$s4" "S739 control, green now: a disposition line of exactly path=, disposition=, decision= changes nothing: due"

# --- resource-removed: matches the whole recorded path, not a shorter one (A68 Addendum 2, #787 Q5) ----------
rr_issue 872 open; rr_pr 95 closed yes feature/872-x "$REL"
mk 872 item rem-short; r1="$p"
mk 872 item rem-gone;  r2="$p"
rr_log 872 "resource-removed: path=$r1 notes head=$(rr_head "$r1") report=due"
rr_log 872 "resource-removed: path=$r2 head=$(rr_head "$r2") report=due"
# Review round 15 (cleanup-receipt-suppresses-required-verdict, test-class repair of this arm's premise): an old line is history of a path that is
# GONE (A108 addendum 9, Removal: a receipt "explains a missing source for that registration only. ... An extant directory must be judged again, even
# if a prior receipt uses its path"). The folder that the line names is therefore removed first, as the line says it was; S1104 holds the arms
# for a folder that stands there again.
rm -rf "$r2"; [ ! -e "$r2" ] && [ ! -L "$r2" ] || fail "S739 premise — the folder that the old line names is still there: $r2"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 872
expect_due "$r1" "S739 a resource-removed line for '<path> notes' does not hide the shorter recorded path"
expect_no_line "$r2" "S739 green counterpart: a resource-removed line for exactly the recorded path hides the record of a path that is gone"

# Due is not enough to remove: the reporter removes nothing
for q in "$a" "$b" "$g" "$i" "$k"; do [ -d "$q" ] || fail "S739 — the reporter removed a due resource: $q"; done

# --- A68 Addendum 2, amendment 1 (#787 C2): the failing disposition grammar check is retired ---------------------------------------------
# It held a closed-unmerged folder while the awk that checked the disposition words failed. No disposition is read, so no check of its words can fail:
# the arm (item 873 and its fake awk mode) is retired with the check, and the words arms above hold what is left of it.

# --- A68 Addendum 2, amendment 2 (#787 E3): a log grep that fails part-way is an unreadable log -----------------------------
# The fake grep prints the first `^resource: ` line and exits 2 (a partial result, then a failure). Exit 1 (no match) stays
# normal. At 0120097 the status is not read: the run says result=complete with no note while a record is silently lost.
rr_issue 874 open; rr_pr 97 closed yes feature/874-x "$REL"
mkdir -p "$W/g1-874" "$W/g2-874"
rr_rawrec 874 "kind=scratch path=$W/g1-874 session=$RR_SESSION item=#874 scope=item base=main head=$(rr_head "$MAIN") created=2026-11-28T10:00:00Z"
rr_rawrec 874 "kind=scratch path=$W/g2-874 session=$RR_SESSION item=#874 scope=item base=main head=$(rr_head "$MAIN") created=2026-11-28T10:00:00Z"
RR_GREP_MODE=log; export RR_GREP_MODE
rr_run --session "$RR_SESSION" 874
unset RR_GREP_MODE
expect_rc 0 "S739 E3 log grep fails"
expect_result incomplete "S739 E3 the record extraction fails part-way: the result is incomplete"
expect_keep "$W/g1-874" unverifiable:run "S739 E3 the record read before the failure is held, never due (A4-1)"
grep -qi 'log' <<< "$err" || fail "S739 E3 log grep fails: no note about the unreadable log (stderr: $(printf '%s' "$err" | head -n 2))"
rr_run --session "$RR_SESSION" 874
expect_result complete "S739 E3 green counterpart: with a working grep the same log is complete"
expect_due "$W/g1-874" "S739 E3 green counterpart: the first record is due"
expect_due "$W/g2-874" "S739 E3 green counterpart: the second record is due"
rr_issue 875 open; rr_pr 98 closed yes feature/875-x "$REL"
rr_log 875 "dispatch: agent=a1 role=Developer stage=Build model=claude-sonnet-5-5 continued=no rule=OR13 tokens=40k tools=12"
RR_GREP_MODE=log; export RR_GREP_MODE
rr_run --session "$RR_SESSION" 875
unset RR_GREP_MODE
expect_result complete "S739 E3 control: a log without a resource: line (grep exits 1, no match) is complete"

test_done

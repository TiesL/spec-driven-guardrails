#!/usr/bin/env bash
# S739 — role-resources.sh due events: item PR merged (scope=item), release PR merged into main (scope=release, D5), closed unmerged needs a recorded disposition, discard needs the maintainer-words URL (#726 AC3, AC5; D3, D5; A68, A68 Addendum 1 #779)
# Covers: F78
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
expect_keep "$d" not-due "S739 item without a PR, issue open: not due"
expect_keep "$e" not-due "S739 scope=release stays not due while the release PR is open (D5)"
expect_due "$f" "S739 a child of that release is due at its own merge, resources of the release are not (AC5)"
expect_due "$g" "S739 scope=release is due once the release PR merged into main (D5)"
expect_keep "$h" closed-unmerged "S739 PR closed unmerged, no disposition: kept (AC3)"
expect_due "$i" "S739 closed unmerged with an archive disposition and passing checks is due"
expect_keep "$j" closed-unmerged "S739 discard without the maintainer-words URL is no disposition (D3)"
expect_due "$k" "S739 discard with the maintainer-words URL is a disposition (D3)"
expect_keep "$l" closed-unmerged "S739 issue closed with no PR: closed-unmerged until a disposition"
expect_due "$m" "S739 patch disposition with a URL is a disposition"
sel="$(grep -E '^(due|keep) ' <<< "$out")"; [ -n "$sel" ] && grep -vq 'item=#' <<< "$sel" && fail "S739 — a verdict line lacks item=#<n>"

# A disposition never overrides the other checks: a dirty clone with an archive disposition stays kept
rr_issue 813 closed; rr_pr 42 closed no feature/813-x "$REL"; mk 813 item disposed-but-dirty; n="$p"
echo x >> "$n/f"
rr_log 813 "resource-disposition: path=$n disposition=archive:archive/813-x decision=$URL"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 813
expect_keep "$n" dirty "S739 a disposition does not waive the AC2 checks (dirty)"

# A disposition counts only from the authenticated account's Pipeline log (A68 Addendum 1, #779)
rr_issue 814 closed; rr_pr 43 closed no feature/814-x "$REL"; mk 814 item forged-discard; o="$p"
rr_forge 814 "resource-disposition: path=$o disposition=discard decision=$URL"
rr_issue 815 closed; rr_pr 44 closed no feature/815-x "$REL"; mk 815 item real-discard; q="$p"
rr_log 815 "resource-disposition: path=$q disposition=discard decision=$URL"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 814 815
expect_result complete "S739 forged disposition: world readable"
expect_keep "$o" closed-unmerged "S739 a discard disposition by a foreign login is no disposition"
expect_due "$q" "S739 green counterpart: the same discard disposition from the gh api user login is one"
[ -d "$o" ] || fail "S739 — the reporter removed the forged-disposition clone"

# Due is not enough to remove: the reporter removes nothing
for q in "$a" "$b" "$g" "$i" "$k"; do [ -d "$q" ] || fail "S739 — the reporter removed a due resource: $q"; done

test_done

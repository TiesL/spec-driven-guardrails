#!/usr/bin/env bash
# S834 — 2>&1, >&2 and &> after a known cd are redirections, not background, and a redirection after the cd operand is not an operand: the cd is followed (#813 AC6; Q-b; A79 L3, rule 4)
# Covers: F7
#
# Architect A79 L3 and rule 4, seam 3 (guard end to end). Round-1 finding
# fd-dup-amp-reads-as-background: each "follows" row in .1 exited 2 at
# 52af40c with "cannot follow (pipeline)" or "(arguments)". Sessions:
# M = a repository on main, W = a repository on wip/1-x.
# Kill table:
#   fd-dup-pipeline  2>&1 / >&2 / &> read as background & (today)        -> .1
#   redirect-operand cd X 2>/dev/null read as two operands (today)        -> .1 cd-redirect rows
#   judged-unknown   still refused, but as "cannot follow" not as main     -> .2 message checks
#   bg-lost          a real background cd no longer unknown                -> .3

# Command texts are literal on purpose: the guard reads them, no shell expands them.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/cd-813-helpers.sh disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/cd-813-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT
unset CDPATH
cd813_repos
W="$CD813_WIP"
M="$CD813_MAIN"

# .1 session on main, known cd into a clone on wip/1-x: not refused
gd_pass "S834.1 commit 2>&1"        "$M" "cd '$W' && git commit -m x 2>&1"
gd_pass "S834.1 commit >&2"         "$M" "cd '$W' && git commit -m x >&2"
gd_pass "S834.1 commit &>"          "$M" "cd '$W' && git commit -m x &>/dev/null"
gd_pass "S834.1 commit &>>"         "$M" "cd '$W' && git commit -m x &>>log.txt"
gd_pass "S834.1 commit+push 2>&1"   "$M" "cd '$W' && git commit -m x 2>&1 && git push 2>&1"
gd_pass "S834.1 status quiet, push" "$M" "cd '$W' && git status >/dev/null 2>&1 && git push -u origin HEAD"
gd_pass "S834.1 add 2>&1; commit"   "$M" "cd '$W' && git add -A 2>&1; git commit -m x"
gd_pass "S834.1 cd 2>/dev/null"     "$M" "cd '$W' 2>/dev/null && git commit -m x"
gd_pass "S834.1 cd 2> /dev/null"    "$M" "cd '$W' 2> /dev/null && git commit -m x"
gd_pass "S834.1 cd >/dev/null 2>&1" "$M" "cd '$W' >/dev/null 2>&1 && git commit -m x"

# .2 session on wip/1-x, known cd into a checkout on main: refused as a
# commit/push on main, not as a directory the guard cannot follow
check_main_refusal() {
  gd_block "$1" "$W" "$2"
  case "$GD_ERR" in
    *"cannot follow"*) fail "$1 — refused as an unknown directory, not judged in the cd target: $(printf '%s' "$GD_ERR" | head -1)" ;;
  esac
}
check_main_refusal "S834.2 status 2>&1, push"  "cd '$M' && git status 2>&1 && git push"
check_main_refusal "S834.2 commit 2>&1"        "cd '$M' && git commit -m x 2>&1"
check_main_refusal "S834.2 commit &>"          "cd '$M' && git commit -m x &>/dev/null"
check_main_refusal "S834.2 cd 2>/dev/null"     "cd '$M' 2>/dev/null && git commit -m x"
check_main_refusal "S834.2 cd >/dev/null 2>&1" "cd '$M' >/dev/null 2>&1 && git push"

# .3 a real background & still makes the directory unknown (rule 7)
gd_block "S834.3 background cd" "$M" "cd '$W' & git commit -m x"
assert_contains "S834.3 background names git -C" "git -C" "$GD_ERR"

test_done

#!/usr/bin/env bash
# S837 — after a cd, git -C, --git-dir or --work-tree still decides which repository a commit is judged in, the no-commits exemption included (#813 AC1, AC2; A79 Violated when)
# Covers: F7
#
# Round-1 finding abs-C-commit-revparse-ignores-path-options (code, blocking
# regression): the commit case's no-commits exemption ran
# `git -C "$workdir" rev-parse --verify HEAD` without the command's path
# options, so after a cd into a directory that is not a repository it fired
# for a commit aimed at a repository on main. A79 Violated-when: "a
# directory-dependent read (rev-parse --verify HEAD, current_branch) drops the
# command's path options". Seam 3 (guard end to end). W = a repository on
# wip/1-x, M = a repository on main (with commits), U = a repository on main
# with no commits, P = a plain directory (no repository), R = their parent.
# Kill table:
#   revparse-cwd     rev-parse reads the cd directory, not -C (52af40c)   -> .1, .2, .3
#   relative-C-cwd   relative -C after a known cd not joined to it        -> .2
#   unborn-blocked   a -C repository with no commits refused              -> .4
#   abs-C-unknown    absolute -C after an unknown cd refused              -> .4 unknown rows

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
R="$CD813_ROOT"
u="$(fresh_project unborn-repo)"
U="$(cd "$u" && pwd -P)"
mkdir -p "$R/plain"
P="$R/plain"
git -C "$P" rev-parse --git-dir >/dev/null 2>&1 && fail "S837 — fixture: $P is inside a repository"

# .1 session on wip/1-x, known cd into a plain directory, absolute -C on main
gd_block "S837.1 cd /tmp, -C main"          "$W" "cd /tmp && git -C '$M' commit -m x"
gd_block "S837.1 cd plain, -C main"         "$W" "cd '$P' && git -C '$M' commit -m x"
gd_block "S837.1 cd plain, --git-dir main"  "$W" "cd '$P' && git --git-dir='$M/.git' --work-tree='$M' commit -m x"
gd_block "S837.1 cd plain; -C main"         "$W" "cd '$P'; git -C '$M' commit -m x"

# .2 a relative -C is joined to the cd directory
gd_block "S837.2 cd parent, -C rel main"    "$W" "cd '$R' && git -C main-repo commit -m x"
gd_pass  "S837.2 cd parent, -C rel wip"     "$W" "cd '$R' && git -C wip-repo commit -m x"

# .3 session in a plain directory: unknown cd, absolute -C on main
gd_block "S837.3 unknown cd, -C main"       "$P" 'cd "$X" && git -C '"'$M'"' commit -m x'
gd_block "S837.3 known cd, -C main"         "$P" "cd /tmp && git -C '$M' commit -m x"

# .4 the no-commits exemption still holds for the -C repository itself
gd_pass "S837.4 control -C unborn"          "$P" "git -C '$U' commit -m x"
gd_pass "S837.4 cd plain, -C unborn"        "$W" "cd '$P' && git -C '$U' commit -m x"
gd_pass "S837.4 cd main, -C unborn"         "$W" "cd '$M' && git -C '$U' commit -m x"
gd_pass "S837.4 unknown cd, -C unborn"      "$W" 'cd "$X" && git -C '"'$U'"' commit -m x'
gd_pass "S837.4 unknown cd, -C wip"         "$P" 'cd "$X" && git -C '"'$W'"' commit -m x'

test_done

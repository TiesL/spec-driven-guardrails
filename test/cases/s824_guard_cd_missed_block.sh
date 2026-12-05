#!/usr/bin/env bash
# S824 — a session on a wip branch that cds into a checkout on main is refused a commit and a branch-reading push there (#813 AC1, AC2)
# Covers: F7
#
# Architect A79 seam 3 (guard end to end on scratch repositories). Session cwd
# is a repository on wip/1-x; the target is a repository on main.
# Kill table:
#   no-follow       guard judges the session cwd (today)        -> every .1-.3 arm
#   no-relative     relative cd not joined to the hook cwd       -> .2
#   no-chain        only the first cd followed                   -> .2 chain
#   no-nl-boundary  cd && newline not a boundary                 -> .3

# Command texts are literal on purpose: the reader and the guard read them, no shell expands them.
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

# control: the same commands without the cd pass in the session repository
gd_pass  "S824.0 control commit" "$CD813_WIP" 'git commit -m x'
gd_pass  "S824.0 control push"   "$CD813_WIP" 'git push'

# .1 absolute cd, && and ;
gd_block "S824.1 commit &&"      "$CD813_WIP" "cd '$CD813_MAIN' && git commit -m x"
gd_block "S824.1 commit ;"       "$CD813_WIP" "cd '$CD813_MAIN'; git commit -m x"
gd_block "S824.1 bare push"      "$CD813_WIP" "cd '$CD813_MAIN' && git push"
gd_block "S824.1 push HEAD"      "$CD813_WIP" "cd '$CD813_MAIN' && git push origin HEAD"
gd_block "S824.1 || exit"        "$CD813_WIP" "cd '$CD813_MAIN' || exit 1; git commit -m x"
gd_run "$CD813_WIP" "cd '$CD813_MAIN' && git commit -m x"
assert_contains "S824.1 names commit on main" "git commit on main" "$GD_ERR"

# .2 relative to the hook cwd, and chains relative to the previous cd
gd_block "S824.2 relative"       "$CD813_WIP"  'cd ../main-repo && git commit -m x'
gd_block "S824.2 -P relative"    "$CD813_WIP"  'cd -P ../main-repo && git commit -m x'
gd_block "S824.2 chain"          "$CD813_WIP"  "cd '$CD813_ROOT' && cd main-repo && git commit -m x"
gd_block "S824.2 chain ;"        "$CD813_WIP"  "cd '$CD813_ROOT'; cd main-repo; git push"
gd_block "S824.2 later segment"  "$CD813_WIP"  "cd '$CD813_MAIN' && git status && git commit -m x"

# .3 a line break after && is a boundary too
gd_block "S824.3 &&nl"           "$CD813_WIP"  $'cd ../main-repo &&\ngit commit -m x'

# .4 back out of main within the same command: the later cd wins
gd_pass  "S824.4 back to wip"    "$CD813_WIP"  "cd '$CD813_MAIN' && cd '$CD813_WIP' && git commit -m x"

test_done

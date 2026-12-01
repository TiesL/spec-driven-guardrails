#!/usr/bin/env bash
# S825 — a session on main that cds into a clone on a wip branch may commit and push there (#813 AC1, AC3)
# Covers: F7
#
# Architect A79 seam 3. Session cwd is a repository on main; the target is a
# repository on wip/1-x. The #684 Planning evidence: the Architect's
# `cd <clone> && git commit` was refused as a commit on main.
# Kill table:
#   no-follow       guard judges the session cwd (today)       -> every .1-.3 arm
#   no-relative     relative cd not joined to the hook cwd      -> .2
#   no-nl-boundary  cd && newline not a boundary                -> .3
#   over-follow     guard stops checking the session repo       -> .0 control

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

# .0 control: without the cd the session repository on main is still protected
gd_block "S825.0 control commit" "$CD813_MAIN" 'git commit -m x'
gd_block "S825.0 control push"   "$CD813_MAIN" 'git push'

# .1 absolute cd, && and ;, commit and branch-reading pushes
gd_pass "S825.1 commit &&"   "$CD813_MAIN" "cd '$CD813_WIP' && git commit -m x"
gd_pass "S825.1 commit ;"    "$CD813_MAIN" "cd '$CD813_WIP'; git commit -m x"
gd_pass "S825.1 bare push"   "$CD813_MAIN" "cd '$CD813_WIP' && git push"
gd_pass "S825.1 push HEAD"   "$CD813_MAIN" "cd '$CD813_WIP' && git push origin HEAD"
gd_pass "S825.1 || exit"     "$CD813_MAIN" "cd '$CD813_WIP' || exit 1; git commit -m x"
gd_pass "S825.1 add+commit"  "$CD813_MAIN" "cd '$CD813_WIP' && git add -A && git commit -m x && git push origin HEAD"

# .2 relative to the hook cwd, and a chain
gd_pass "S825.2 relative"    "$CD813_MAIN" 'cd ../wip-repo && git commit -m x'
gd_pass "S825.2 chain"       "$CD813_MAIN" "cd '$CD813_ROOT' && cd wip-repo && git commit -m x"

# .3 multi-line form
gd_pass "S825.3 &&nl"        "$CD813_MAIN" $'cd ../wip-repo &&\ngit commit -m x'

# .4 an explicit refspec to main is refused wherever the cd points
gd_block "S825.4 push main"  "$CD813_MAIN" "cd '$CD813_WIP' && git push origin main"

test_done

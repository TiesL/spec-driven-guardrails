#!/usr/bin/env bash
# S833 — a backslash-newline continuation or a # comment cannot hide a git command from the guard (#813 AC5; Q-a; A79 L1, L2)
# Covers: F7
#
# Architect A79 L1/L2, seam 3 (guard end to end on fresh_project repos).
# Round-1 findings line-continuation-and-comment-hide-next-command and
# backslash-newline-hides-next-command: each refused row below exited 0 at
# 52af40c. Sessions: W = a repository on wip/1-x, M = a repository on main.
# Kill table:
#   bsnl-escape      continuation glued into the next word (today)   -> .1
#   hash-in-word     x# starts a comment and hides the rest (today)   -> .2
#   comment-eats-nl  the newline after a comment is skipped (today)   -> .2
#   over-block       literal text in quotes judged as a command        -> .3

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

# .1 backslash-newline continuation (L1)
for op in '&&' '||' '|' ';' '&' '|&'; do
  gd_block "S833.1 [$op \\nl] push main" "$W" "git status $op \\"$'\n'"git push origin main"
done
gd_block "S833.1 word \\nl push main"  "$W" "git \\"$'\n'"push origin main"
gd_block "S833.1 ; \\nl commit on main" "$M" "git status;\\"$'\n'"git commit -m x"
gd_block "S833.1 cd \\nl commit"        "$W" "cd '$M' && \\"$'\n'"git commit -m x"

# .2 # comments (L2)
gd_block "S833.2 # nl push main"        "$W" "git status # c"$'\n'"git push origin main"
gd_block "S833.2 x# push main"          "$W" 'git status x#; git push origin main'
gd_block "S833.2 x# push main on M"     "$M" 'git status x#; git push origin main'
gd_block "S833.2 # nl commit on main"   "$M" "git status # c"$'\n'"git commit -m x"
gd_block "S833.2 # nl cd commit"        "$W" "git status # c"$'\n'"cd '$M' && git commit -m x"

# .3 controls: quoted text and comments at the end stay data, not commands
gd_pass "S833.3 sq \\nl message"  "$W" "git commit -m 'a \\"$'\n'"git push origin main'"
gd_pass "S833.3 quoted #"         "$W" 'git commit -m "x#; git push origin main"'
gd_pass "S833.3 trailing comment" "$W" 'git commit -m x # git push origin main'
gd_pass "S833.3 continued commit" "$W" "git commit \\"$'\n'"  -m x"

test_done

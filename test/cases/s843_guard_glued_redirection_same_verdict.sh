#!/usr/bin/env bash
# S843 — a redirection glued to a word, or a CR after a bare operator, never changes a verdict: each glued form is refused like its unglued form, and a cd with a glued redirection is followed (#813 AC7, AC1; D813-1; A79 L3, L4, rule 3 as amended R2-a)
# Covers: F7
#
# Architect A79 R2-a (option A, D813-1), seam 3 (guard end to end on
# fresh_project repos). Round-2 findings amp-redirect-glued-to-word-hides-refspec
# (Reviewer finding 1; lens-Adapter 1's push/commit/reset forms) and
# l4-cr-after-bare-operator-drops-argument. Sessions: W = a repository on
# wip/1-x, M = a repository on main.
# Kill table:
#   amp-glued        main&>x hides the refspec main (round-1 head; base refused) -> .1 &> rows
#   gt-glued         main>x, main>&2, HEAD:main>x hide the refspec (base, head)  -> .1 > rows
#   word-glued       git push&>x / git commit&>>x / --hard&>x not that command   -> .1 lens-1 rows
#   cr-eats-word     > CR main drops main (round-1 head; base refused)           -> .2
#   glued-cd-unknown cd>/dev/null X read as an unknown cd, not followed          -> .3
#   control-drift    the unglued control itself not refused                      -> every row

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

# same_block <label> <session> <glued form> <unglued control>
same_block() {
  gd_block "$1 control" "$2" "$4"
  gd_block "$1" "$2" "$3"
}

# .1 glued redirections after a word
same_block "S843.1 main&>"        "$W" 'git push origin main&>/dev/null'      'git push origin main &>/dev/null'
same_block "S843.1 main&>>"       "$W" 'git push origin main&>>log'           'git push origin main &>>log'
same_block "S843.1 work:main&>"   "$W" 'git push origin work:main&>/dev/null' 'git push origin work:main &>/dev/null'
same_block "S843.1 \"main\"&>"    "$W" 'git push origin "main"&>/dev/null'    'git push origin "main" &>/dev/null'
same_block "S843.1 HEAD&> on M"   "$M" 'git push origin HEAD&>/dev/null'      'git push origin HEAD &>/dev/null'
same_block "S843.1 main>"         "$W" 'git push origin main>/dev/null'       'git push origin main >/dev/null'
same_block "S843.1 main>&2"       "$W" 'git push origin main>&2'              'git push origin main >&2'
same_block "S843.1 HEAD:main>x"   "$W" 'git push origin HEAD:main>x'          'git push origin HEAD:main >x'
same_block "S843.1 push&> on M"   "$M" 'git push&>/dev/null'                  'git push &>/dev/null'
same_block "S843.1 commit&>> on M" "$M" 'git commit&>>/tmp/x'                 'git commit &>>/tmp/x'
same_block "S843.1 reset --hard&>" "$W" 'git reset --hard&>/dev/null'         'git reset --hard &>/dev/null'
same_block "S843.1 x&>f; push"    "$W" 'echo x&>f; git push origin main'      'echo x &>f; git push origin main'

# .2 a CR directly after a bare operator is the target; main is still pushed
same_block "S843.2 > CR main"  "$W" "git push origin >"$'\r'" main"  'git push origin >x main'
same_block "S843.2 2> CR main" "$W" "git push origin 2>"$'\r'" main" 'git push origin 2>x main'

# .3 a redirection glued to cd is split off and the cd is followed: judged in
# the cd target, refused as main there, never as "cannot follow"
followed_main() {
  gd_block "$1" "$W" "$2"
  case "$GD_ERR" in
    *"cannot follow"*) fail "$1 — refused as an unknown directory, not judged in the cd target: $(printf '%s' "$GD_ERR" | head -1)" ;;
  esac
}
followed_main "S843.3 cd>/dev/null commit" "cd>/dev/null '$M' && git commit -m x"
followed_main "S843.3 cd<<<x commit"       "cd<<<x '$M' && git commit -m x"
followed_main "S843.3 cd>/dev/null push"   "cd>/dev/null '$M' && git push"
gd_pass "S843.3 cd>/dev/null into W" "$M" "cd>/dev/null '$W' && git commit -m x"
gd_pass "S843.3 cd<<<x into W"       "$M" "cd<<<x '$W' && git push"

test_done

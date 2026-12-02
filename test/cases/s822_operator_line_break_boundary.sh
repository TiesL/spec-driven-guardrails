#!/usr/bin/env bash
# S822 — a line break directly after &&, ||, | or ; is a segment boundary, so the next command is judged (#813 AC1; Q3)
# Covers: F7
#
# Architect A79 rule 2. Seams 1 (pure reader stream) and 3 (guard end to end
# on a scratch repository on main). No cd is involved: this is the operator-run
# missed block found while verifying #813.
# Kill table:
#   run-is-token    an operator run is emitted as a t token (today) -> .1, .3
#   blank-line      two newlines read as one token                  -> .1 blank, .3 blank
#   bad-run-known   newline-then-&& treated as a plain boundary     -> .2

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

# .1 reader: one operator followed only by newlines is that operator
rd_expect "S822.1 &&nl"     /s $'git status &&\ngit push origin main' 'git push origin main' 'c:/s'
rd_expect "S822.1 &&nl lhs" /s $'git status &&\ngit push origin main' 'git status'           'c:/s'
rd_expect "S822.1 ;nl"      /s $'git status;\ngit commit -m x'        'git commit -m x'      'c:/s'
rd_expect "S822.1 |nl"      /s $'git status |\ngit push origin main'  'git push origin main' 'c:/s'
rd_expect "S822.1 ||nl"     /s $'git status ||\ngit push origin main' 'git push origin main' 'c:/s'
rd_expect "S822.1 &&nlnl"   /s $'git status &&\n\ngit push origin main' 'git push origin main' 'c:/s'
rd_expect "S822.1 blank"    /s $'git status\n\ngit push origin main'  'git push origin main' 'c:/s'
rd_expect "S822.1 cd &&nl"  /s $'cd /r &&\ngit commit -m x'           'git commit -m x'      'c:/r'

# .2 reader: any other run is a boundary followed by an unknown directory
rd_expect "S822.2 nl&&" /s $'git status\n&& git push origin main' 'git push origin main' 'u:operator'
rd_expect "S822.2 ;&"   /s 'git status;& git push origin main'    'git push origin main' 'u:operator'

# .3 guard on a repository on main: the hidden command is refused
cd813_repos
gd_block "S822.3 &&nl push"   "$CD813_MAIN" $'git status &&\ngit push origin main'
gd_block "S822.3 ;nl commit"  "$CD813_MAIN" $'git status;\ngit commit -m x'
gd_block "S822.3 ||nl push"   "$CD813_MAIN" $'git status ||\ngit push origin main'
gd_block "S822.3 |nl reset"   "$CD813_MAIN" $'git status |\ngit reset --hard'
gd_block "S822.3 blank push"  "$CD813_MAIN" $'git status\n\ngit push origin main'
# controls: the same commands on one line, and an innocent multi-line chain
gd_block "S822.3 one line"    "$CD813_MAIN" 'git status && git push origin main'
gd_pass  "S822.3 innocent"    "$CD813_WIP"  $'git status &&\ngit push origin HEAD'
gd_pass  "S822.3 quoted nl"   "$CD813_WIP"  $'git commit -m "a;\nb &&\nc"'

test_done

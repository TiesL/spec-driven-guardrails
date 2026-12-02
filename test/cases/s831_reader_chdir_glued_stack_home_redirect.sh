#!/usr/bin/env bash
# S831 — chdir, a glued directory word, a +N/-N operand and a touched HOME or CDPATH give a u record; a redirection after a cd operand or glued to cd is not an operand (#813 AC4, AC6; A79 rules 3, 4)
# Covers: F7
#
# Architect A79 rules 3 and 4 as amended for PR #830 rounds 1 and 2 (seam 1: the
# pure reader stream). The reader's own environment has CDPATH unset and HOME
# set to the sandbox home, so a guess from that environment is a known c
# record: the defect.
# Kill table:
#   chdir-missed     chdir not a directory word (today)               -> .1
#   glued-missed     cd${IFS}x not a directory word                    -> .1
#   glued-redirect   cd>/x X, cd<<<x X not followed to X (R2-a, round 1) -> .1
#   glued-greedy     cdk / cd.sh treated as directory words            -> .1 controls
#   stack-operand    +N read as a relative path (today)                -> .2
#   home-guessed     HOME touched, reader's own HOME used (today)      -> .3
#   cdpath-guessed   CDPATH touched, operand joined to the base        -> .3
#   touch-overreach  absolute or ./ operand made unknown by a touch    -> .3 controls
#   redirect-operand a redirection read as a second operand (today)    -> .4

# Command texts are literal on purpose: the reader reads them, no shell expands them.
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

# .1 rule 3: chdir and glued directory words are unrecognized; a redirection
# glued to cd is split off first (L4 as amended R2-a, D813-1), so cd>/dev/null X
# and cd<<<x X are followed to X, as the shell does; other words that merely
# start with cd are other commands
rd_expect "S831.1 chdir &&"     /s 'chdir /r && git push'       'git push' 'u:unrecognized'
rd_expect "S831.1 chdir ;"      /s 'chdir /r; git push'         'git push' 'u:unrecognized'
rd_expect "S831.1 cd>/dev/null" /s 'cd>/dev/null /r && git push' 'git push' 'c:/r'
rd_expect "S831.1 cd<<<x"       /s 'cd<<<x /r && git push'      'git push' 'c:/r'
rd_expect "S831.1 cd\${IFS}"    /s 'cd${IFS}/r && git push'     'git push' 'u:unrecognized'
rd_expect "S831.1 cdk control"  /s 'cdk /r && git push'         'git push' 'c:/s'
rd_expect "S831.1 cd.sh control" /s 'cd.sh /r && git push'      'git push' 'c:/s'

# .2 rule 4: the zsh directory-stack operands
rd_expect "S831.2 +1" /s 'cd +1 && git push' 'git push' 'u:arguments'
rd_expect "S831.2 -2" /s 'cd -2 && git push' 'git push' 'u:arguments'

# .3 rule 4: once the command touches HOME or CDPATH/cdpath, a cd that
# reads it is unknown; absolute and ./ operands are unaffected
rd_expect "S831.3 HOME= prefix"    /s 'HOME=/x cd && git push'          'git push' 'u:home'
rd_expect "S831.3 HOME= then ~"    /s 'HOME=/x; cd ~; git push'         'git push' 'u:home'
rd_expect "S831.3 export HOME="    /s 'export HOME=/x; cd; git push'    'git push' 'u:home'
rd_expect "S831.3 export HOME"     /s 'export HOME; cd ~/y; git push'   'git push' 'u:home'
rd_expect "S831.3 unset HOME"      /s 'unset HOME; cd ~/y; git push'    'git push' 'u:home'
rd_expect "S831.3 HOME abs ctl"    /s 'HOME=/x cd /abs && git push'     'git push' 'c:/abs'
rd_expect "S831.3 CDPATH= prefix"  /s 'CDPATH=/x cd y && git push'      'git push' 'u:cdpath'
rd_expect "S831.3 export CDPATH"   /s 'export CDPATH=/x; cd y; git push' 'git push' 'u:cdpath'
rd_expect "S831.3 zsh cdpath="     /s 'cdpath=/x; cd y; git push'       'git push' 'u:cdpath'
rd_expect "S831.3 CDPATH ./ ctl"   /s 'export CDPATH=/x; cd ./y; git push' 'git push' 'c:/s/y'
rd_expect "S831.3 CDPATH abs ctl"  /s 'CDPATH=/x cd /abs && git push'   'git push' 'c:/abs'
rd_expect "S831.3 untouched ctl"   /s 'cd y && git push'                'git push' 'c:/s/y'

# .4 rule 4: a redirection word (and a split-off target) is not an operand
rd_expect "S831.4 2>/dev/null"     /s 'cd /r 2>/dev/null && git push'        'git push' 'c:/r'
rd_expect "S831.4 2> /dev/null"    /s 'cd /r 2> /dev/null && git push'       'git push' 'c:/r'
rd_expect "S831.4 >/dev/null 2>&1" /s 'cd /r >/dev/null 2>&1 && git push'    'git push' 'c:/r'
rd_expect "S831.4 relative"        /s 'cd sub 2>/dev/null; git push'         'git push' 'c:/s/sub'

test_done

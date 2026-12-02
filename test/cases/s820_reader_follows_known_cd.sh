#!/usr/bin/env bash
# S820 — the command reader records the directory a statically readable cd moves to, between segments, for every following segment (#813 AC1)
# Covers: F7
#
# Architect A79 D2, rules 1, 3-6 (seam 1: pure reader stream). The reader is
# filesystem-free, so every path here is invented (/s, /r); HOME is the sandbox's.
# Kill table:
#   no-follow       reader ignores cd (today)                 -> every arm
#   no-chain        relative cd joined to the session cwd      -> .2 chain arms
#   no-normalize    -L joined without normpath                 -> .3
#   physical-norm   -P normalized like -L                      -> .3 (-P arm)
#   home-ignored    bare cd / ~ not read as HOME               -> .4
#   list-drops-x    cd X || exit dropped                       -> .5
#   git-word-cd     a `cd` word inside a git segment counted   -> .6
#   no-getcwd       missing cwd key leaves the base empty      -> .7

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
H="$HOME"

# .1 absolute cd, with && and with ;, and the first c record stays the input cwd
rd_expect "S820.1 &&"       /s 'cd /r && git commit -m x' 'git commit -m x' 'c:/r'
rd_expect "S820.1 ;"        /s 'cd /r; git push'          'git push'        'c:/r'
rd_expect "S820.1 cd seg"   /s 'cd /r && git push'        'cd /r'           'c:/s'
rd_expect "S820.1 -- opt"   /s 'cd -- /r && git push'     'git push'        'c:/r'
rd_expect "S820.1 env pfx"  /s 'X=1 cd /r && git push'    'git push'        'c:/r'
rd_expect "S820.1 brace"    /s '{ cd /r; git push; }'     'git push'        'c:/r'

# .2 relative cd joins the hook cwd, then the previous cd in a chain
rd_expect "S820.2 relative" /s 'cd a && git push'             'git push' 'c:/s/a'
rd_expect "S820.2 chain ;"  /s 'cd a; cd b; git push'         'git push' 'c:/s/a/b'
rd_expect "S820.2 chain &&" /s 'cd /r && cd sub && git push'  'git push' 'c:/r/sub'
rd_expect "S820.2 list end" /s 'cd /r && cd sub; git push'    'git push' 'c:/r/sub'
rd_expect "S820.2 later"    /s 'cd /r && git status; git push' 'git push' 'c:/r'
rd_expect "S820.2 abs after unknown" /s 'cd $X; cd /r; git push' 'git push' 'c:/r'

# .3 logical (default, -L) normalizes lexically; -P joins only
rd_expect "S820.3 dotdot"   /s/a 'cd .. && git push'        'git push' 'c:/s'
rd_expect "S820.3 -L"       /s/a 'cd -L ../x && git push'   'git push' 'c:/s/x'
rd_expect "S820.3 dots"     /s   'cd ./x/../y/ && git push' 'git push' 'c:/s/y'
rd_expect "S820.3 -P"       /s/a 'cd -P ../x && git push'   'git push' 'c:/s/a/../x'

# .4 HOME: bare cd, ~ and ~/x
rd_expect "S820.4 bare"     /s 'cd && git push'     'git push' "c:$H"
rd_expect "S820.4 tilde"    /s 'cd ~ && git push'   'git push' "c:$H"
rd_expect "S820.4 tilde/x"  /s 'cd ~/x && git push' 'git push' "c:$H/x"

# .5 and-or lists: cd X || exit/return keeps X; a newline ends a list like ;
rd_expect "S820.5 || exit 1" /s 'cd /r || exit 1; git push' 'git push' 'c:/r'
rd_expect "S820.5 || exit"   /s 'cd /r || exit; git push'   'git push' 'c:/r'
rd_expect "S820.5 || return" /s 'cd /r || return 2; git push' 'git push' 'c:/r'
rd_expect "S820.5 newline"   /s $'cd /r\ngit push'          'git push' 'c:/r'

# .6 a `cd` word inside a git or gh segment is data, not a directory change
rd_expect "S820.6 git word" /s 'git commit -m cd; git push' 'git push' 'c:/s'
rd_expect "S820.6 gh word"  /s 'gh pr view cd; git push'    'git push' 'c:/s'

# .7 no cwd in the input: the base is the reader's own working directory
here="$(cd "$SANDBOX" && pwd -P)"
mkdir -p "$here/sub"
out="$(cd "$here" && python3 -I "$CD813_PARSE" "$CD813_READER" segments - 'cd sub && git push' 2>&1)"
case "$out" in
  *$'c:'"$here/sub"$'\tgit push'*) ;;
  *) fail "S820.7 — no cwd key: 'git push' not in $here/sub: $(printf '%s' "$out" | tr '\n\t' '| ')" ;;
esac

# .8 the reader never stats: a nonexistent base still joins
rd_expect "S820.8 no fs" /nonexistent-813 'cd sub && git push' 'git push' 'c:/nonexistent-813/sub'

test_done

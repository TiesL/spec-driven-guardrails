#!/usr/bin/env bash
# S821 — a cd the reader cannot follow yields a u record with a fixed reason word, never a guess and never command text (#813 AC4; Q1)
# Covers: F7
#
# Architect A79 D2, rules 3, 4, 6, 7 (seam 1: pure reader stream).
# Kill table:
#   no-follow        reader ignores cd (today)                  -> every arm
#   guess            variable/oldpwd/home read as a path        -> .1
#   cdpath-ignored   CDPATH set, relative operand joined        -> .2
#   compound-follow  cd in if/while/subshell followed           -> .3
#   list-follow      conditional cd after && or before ||       -> .4
#   pipe-follow      cd in a pipeline or background followed    -> .5
#   word-miss        pushd/popd/command cd ignored              -> .6
#   leak             reason carries command text                -> structure check, every arm
#   sticky-unknown   relative cd after unknown becomes known    -> .7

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

# .1 operands that cannot be read statically (rule 4)
rd_expect "S821.1 variable"     /s 'cd $SECRET_DIR_813 && git push' 'git push' 'u:expansion'
rd_expect "S821.1 quoted var"   /s 'cd "$X" && git push'            'git push' 'u:expansion'
rd_expect "S821.1 cmd subst"    /s 'cd "$(pwd)" && git push'        'git push' 'u:expansion'
rd_expect "S821.1 backquote"    /s 'cd `pwd` && git push'           'git push' 'u:expansion'
rd_expect "S821.1 glob"         /s 'cd /r* && git push'             'git push' 'u:expansion'
rd_expect "S821.1 oldpwd"       /s 'cd - && git push'               'git push' 'u:oldpwd'
rd_expect "S821.1 ~user"        /s 'cd ~nobody813 && git push'      'git push' 'u:home'
rd_expect "S821.1 ~+"           /s 'cd ~+ && git push'              'git push' 'u:home'
rd_expect "S821.1 two operands" /s 'cd a b && git push'             'git push' 'u:arguments'
rd_expect "S821.1 empty operand" /s "cd '' && git push"             'git push' 'u:arguments'
(
  unset HOME
  rd_expect "S821.1 HOME unset" /s 'cd && git push' 'git push' 'u:home'
  test_done
) || _test_failures=$((_test_failures + 1))
# Run inside the sandbox: python may write a cache under a relative HOME.
(
  cd "$SANDBOX" || exit 1
  HOME=relative-home rd_expect "S821.1 HOME relative" /s 'cd ~/x && git push' 'git push' 'u:home'
  test_done
) || _test_failures=$((_test_failures + 1))

# .2 CDPATH set and non-empty: a bare relative operand is unknown; ./, ../ and
# absolute operands are still followed
CDPATH=/z rd_expect "S821.2 cdpath"    /s 'cd sub && git push'   'git push' 'u:cdpath'
CDPATH=/z rd_expect "S821.2 ./ known"  /s 'cd ./sub && git push' 'git push' 'c:/s/sub'
CDPATH=/z rd_expect "S821.2 abs known" /s 'cd /r && git push'    'git push' 'c:/r'
CDPATH='' rd_expect "S821.2 empty"     /s 'cd sub && git push'   'git push' 'c:/s/sub'

# .3 subshell and compound commands (rule 3)
rd_expect "S821.3 subshell"   /s '(cd /r && git push)' 'git push)' 'u:subshell'
rd_expect "S821.3 after )"    /s '(cd /r); git push'   'git push'  'u:subshell'
rd_expect "S821.3 if/then"    /s 'if true; then cd /r; fi; git push'        'git push' 'u:compound'
rd_expect "S821.3 while/do"   /s 'while false; do cd /r; done; git push'    'git push' 'u:compound'
rd_expect "S821.3 negation"   /s '! cd /r; git push'                        'git push' 'u:compound'

# .4 conditional cd in an and-or list (rule 6)
rd_expect "S821.4 not first"   /s 'test -d /r && cd /r; git push'          'git push' 'u:conditional'
rd_expect "S821.4 || other"    /s 'cd /r || echo no; git push'             'git push' 'u:conditional'
rd_expect "S821.4 via ||"      /s 'cd /r || git push'                      'git push' 'u:conditional'
rd_expect "S821.4 in list"     /s 'cd /r && git status || git log; git push' 'git status' 'c:/r'
rd_expect "S821.4 after ||"    /s 'cd /r && git status || git log; git push' 'git log'    'u:conditional'
rd_expect "S821.4 list has ||" /s 'cd /r && git status || git log; git push' 'git push'   'u:conditional'

# .5 pipelines and background (rule 7)
rd_expect "S821.5 pipe"       /s 'cd /r | cat; git push'  'git push' 'u:pipeline'
rd_expect "S821.5 pipe right" /s 'cd /r | git push'       'git push' 'u:pipeline'
rd_expect "S821.5 |&"         /s 'cd /r |& cat; git push' 'git push' 'u:pipeline'
rd_expect "S821.5 background" /s 'cd /r & git push'       'git push' 'u:pipeline'

# .6 other words that move the directory (rule 3)
rd_expect "S821.6 pushd"      /s 'pushd /r; git push'      'git push' 'u:unrecognized'
rd_expect "S821.6 popd"       /s 'popd; git push'          'git push' 'u:unrecognized'
rd_expect "S821.6 command cd" /s 'command cd /r; git push' 'git push' 'u:unrecognized'
rd_expect "S821.6 builtin cd" /s 'builtin cd /r; git push' 'git push' 'u:unrecognized'

# .7 unknown stays unknown until an absolute cd: a relative cd cannot recover it
rd_expect_u "S821.7 relative after unknown" /s 'cd $X; cd sub; git push' 'git push'

# .8 the reason is never command text (the structure check rejects any word
# outside the fixed set; this arm also asserts the variable name is absent
# from every non-token record)
raw="$(python3 -I "$CD813_PARSE" "$CD813_READER" stream /s 'cd $SECRET_DIR_813 && git push' 2>&1)"
leak="$(printf '%s' "$raw" | python3 -c '
import base64, sys
recs = base64.b64decode(sys.stdin.read().strip()).split(b"\0")
print(sum(1 for r in recs if r[:1] in (b"c", b"u") and b"SECRET_DIR_813" in r))
' 2>&1)"
[ "$leak" = "0" ] || fail "S821.8 — a c/u record carries command text ($leak)"

test_done

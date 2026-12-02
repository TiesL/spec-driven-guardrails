#!/usr/bin/env bash
# S845 — a HOME+= or CDPATH+= append assignment touches HOME or CDPATH like HOME= does, and a cd into a directory the shell cannot enter leaves the command judged as a cd the guard cannot follow, never in that directory (#813 AC4; D813-2; A79 rules 3, 4, the guard as amended R2-c)
# Covers: F7
#
# Architect A79 R2-c (lows fixed in #813, D813-2). Seam 1 (the pure reader
# stream) for the append assignments, seam 3 (guard end to end on
# fresh_project repos) for both. Round-2 findings home-cdpath-append-assignment
# and cd-unenterable-dir-judged-there. Sessions: W = a repository on wip/1-x,
# M = a repository on main, R their parent; L = a directory with mode 000.
# Kill table:
#   append-home      HOME+=x not a HOME touch: the reader's own HOME used     -> .1 home rows, .2
#   append-cdpath    CDPATH+=/cdpath+= not a CDPATH touch                     -> .1 cdpath rows
#   append-prefix    HOME+=x cd: the prefix word not skipped (unrecognized)    -> .1 prefix row
#   append-overreach an absolute operand made unknown by an append            -> .1 controls
#   enter-unchecked  cd L; git commit/push judged in L, where the reads fail
#                    and the commit passes as a no-commits repo (head)        -> .3

# Command texts are literal on purpose: the reader reads them, no shell expands them.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/cd-813-helpers.sh disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/cd-813-helpers.sh"

sandbox_create
L=""
# shellcheck disable=SC2329 # invoked by the EXIT trap
cleanup_845() {
  [ -n "$L" ] && chmod 755 "$L" 2>/dev/null
  sandbox_destroy
}
trap cleanup_845 EXIT
unset CDPATH

# .1 reader: an append assignment is a touch (rule 4) and a skipped prefix
# word (rule 3)
rd_expect "S845.1 HOME+=; cd"           /s 'HOME+=/x; cd; git push'           'git push' 'u:home'
rd_expect "S845.1 HOME+=; cd ~"         /s 'HOME+=/x; cd ~/y; git push'       'git push' 'u:home'
rd_expect "S845.1 export HOME+="        /s 'export HOME+=/x; cd; git push'    'git push' 'u:home'
rd_expect "S845.1 HOME+= prefix"        /s 'HOME+=/x cd && git push'          'git push' 'u:home'
rd_expect "S845.1 CDPATH+="             /s 'CDPATH+=:/x; cd y; git push'      'git push' 'u:cdpath'
rd_expect "S845.1 export CDPATH+="      /s 'export CDPATH+=:/x; cd y; git push' 'git push' 'u:cdpath'
rd_expect "S845.1 CDPATH+= prefix"      /s 'CDPATH+=:/x cd y && git push'     'git push' 'u:cdpath'
rd_expect "S845.1 cdpath+="             /s 'cdpath+=(/x); cd y; git push'     'git push' 'u:cdpath'
rd_expect "S845.1 HOME+= abs ctl"       /s 'HOME+=/x; cd /abs; git push'      'git push' 'c:/abs'
rd_expect "S845.1 HOME+= prefix abs"     /s 'HOME+=/x cd /abs && git push'    'git push' 'c:/abs'
rd_expect "S845.1 CDPATH+= ./ ctl"      /s 'CDPATH+=:/x; cd ./y; git push'    'git push' 'c:/s/y'

cd813_repos
W="$CD813_WIP"
M="$CD813_MAIN"
R="$CD813_ROOT"

# .2 guard: HOME=R, so HOME+=/main-repo moves a real shell's bare cd into M
for form in 'HOME+=/main-repo; cd; ' 'export HOME+=/main-repo; cd; ' 'HOME+=/main-repo cd && '; do
  HOME="$R" gd_block "S845.2 [$form] commit" "$W" "${form}git commit -m x"
  assert_contains "S845.2 [$form] commit names git -C" "git -C" "$GD_ERR"
  HOME="$R" gd_block "S845.2 [$form] bare push" "$W" "${form}git push"
  HOME="$R" gd_pass  "S845.2 [$form] status"    "$W" "${form}git status"
done
gd_block "S845.2 CDPATH+= commit" "$W" "CDPATH+=:'$R'; cd main-repo; git commit -m x"

# .3 guard: a cd into a directory the shell cannot enter fails; after ; the
# shell runs on in the session directory, so the commit and the bare push
# must not be judged in L
L="$SANDBOX/locked"
mkdir -p "$L"
L="$(cd "$L" && pwd -P)"
chmod 000 "$L"
if [ -x "$L" ]; then
  echo "    note: S845.3 skipped: this user can enter a mode-000 directory (root), so the shell would too"
else
  gd_block "S845.3 cd L; commit on M"      "$M" "cd '$L'; git commit -m x"
  gd_block "S845.3 cd L; push on M"        "$M" "cd '$L'; git push"
  gd_block "S845.3 cd L; push HEAD on M"   "$M" "cd '$L'; git push origin HEAD"
  gd_pass  "S845.3 cd L; status"           "$M" "cd '$L'; git status"
  gd_pass  "S845.3 cd L; explicit refspec" "$M" "cd '$L'; git push origin feature/x"
fi

test_done

#!/usr/bin/env bash
# S835 — a redirection word is never read as a push refspec or any other argument: every command keeps the verdict it has without the redirection (#813 AC7; Q-c)
# Covers: F7
#
# #813 AC7 (Q-c, accepted 2026-12-01; A79 "Related" / Q-c), seam 3 (guard
# end to end). At 52af40c `git push origin 2>/dev/null` and
# `git push origin 2>&1` from a session on main exit 0: the guard reads the
# redirection word as an explicit refspec. Sessions: M = a repository on
# main, W = a repository on wip/1-x. No cd in this scenario.
# Kill table:
#   redirect-refspec  redirection word read as the push refspec (today) -> .1, .2 on M
#   split-target      "2> /dev/null": the split-off target read instead -> .1 split rows
#   over-block        a redirection makes a passing command refused      -> .2 on W, explicit refspec rows
#   refspec-dropped   a real refspec next to a redirection ignored       -> .2 push origin main rows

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

suffixes=(' 2>/dev/null' ' 2>&1' ' >out.log' ' <in.txt' ' &>/dev/null' ' 2> /dev/null' ' >/dev/null 2>&1' ' >>out.log')

# .1 the AC7 rows, named: on main, git push origin with a redirection is
# refused exactly like git push origin
gd_block "S835.1 control push origin" "$M" 'git push origin'
for s in "${suffixes[@]}"; do
  gd_block "S835.1 push origin[$s]"    "$M" "git push origin$s"
  gd_block "S835.1 push -u origin[$s]" "$M" "git push -u origin$s"
done

# .2 every base command keeps its verdict, with each redirection, in a
# session on main and on wip/1-x
bases=(
  'git push origin'
  'git push'
  'git push origin main'
  'git push origin HEAD'
  'git push origin HEAD:wip/1-x'
  'git push origin wip/1-x'
  'git push -u origin HEAD'
  'git commit -m x'
  'git status'
  'git reset --hard'
)
for session in "$M" "$W"; do
  case "$session" in "$M") tag=main ;; *) tag=wip ;; esac
  for base in "${bases[@]}"; do
    gd_run "$session" "$base"
    want=$GD_STATUS
    [ "$want" -eq 2 ] || want=0
    for s in "${suffixes[@]}"; do
      gd_run "$session" "$base$s"
      got=$GD_STATUS
      [ "$got" -eq 2 ] || got=0
      [ "$got" = "$want" ] || fail "S835.2 [$tag] '$base$s' — verdict $got, without the redirection $want: $(printf '%s' "$GD_ERR" | head -1)"
    done
  done
done

test_done

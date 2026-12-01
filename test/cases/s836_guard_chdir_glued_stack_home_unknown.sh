#!/usr/bin/env bash
# S836 — after chdir, a glued cd word, cd +N/-N or a cd that reads a touched HOME or CDPATH, git commit, the branch-reading push and gh pr merge are refused naming the way out; other commands pass (#813 AC4; Q1, Q2; A79 rules 3, 4)
# Covers: F7
#
# Architect A79 rules 3 and 4 as amended for PR #830 round 1, with D1/Q1/Q2
# as accepted; seam 3 (guard end to end). A redirection glued to cd
# (cd>/dev/null X, cd<<<x X) is followed since R2-a (D813-1): S843 (3).
# Round-1 findings zsh-chdir-not-tracked,
# reader-glued-cd-word and home-cdpath-assignment-guessed. Session W = a
# repository on wip/1-x; M = a repository on main, the directory each form
# really moves to in Bash/zsh. W also holds an untracked directory main-repo,
# so a reader that ignores CDPATH lands in a wip checkout and passes.
# Kill table:
#   chdir-missed     chdir not followed and not unknown (today)        -> chdir row
#   glued-missed     cd${IFS}x judged in W (today)                    -> glued row
#   stack-operand    cd +1 read as a relative directory (today)        -> +1 row
#   home-guessed     HOME touched, the reader's own HOME used (today)  -> HOME rows
#   cdpath-guessed   CDPATH touched, operand joined to W (today)       -> CDPATH rows
#   no-way-out       refusal without git -C / without the cd            -> message checks
#   over-block       status, explicit refspec or gh pr view refused     -> pass rows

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
R="$CD813_ROOT"
mkdir -p "$W/main-repo"
# The merge guard's gh fake: review marker matches, so a merge passes unless
# the guard refuses it for the directory.
merge_fake="$(fake_gh_merge_bin match '')"

for form in \
  "chdir '$M' && " \
  "cd\${IFS}'$M' && " \
  'cd +1 && ' \
  "HOME='$M' cd && " \
  "HOME='$M'; cd ~; " \
  "export HOME='$M'; cd; " \
  'unset HOME; cd ~; ' \
  "CDPATH='$R' cd main-repo && " \
  "export CDPATH='$R'; cd main-repo; " \
  "cdpath=('$R'); cd main-repo; "; do
  gd_block "S836 [$form] commit" "$W" "${form}git commit -m x"
  assert_contains "S836 [$form] commit names git -C" "git -C" "$GD_ERR"
  gd_block "S836 [$form] bare push"        "$W" "${form}git push"
  gd_block "S836 [$form] push origin HEAD" "$W" "${form}git push origin HEAD"
  gd_block "S836 [$form] gh pr merge"      "$W" "${form}gh pr merge 41 --squash" "$merge_fake"
  assert_contains "S836 [$form] merge says without the cd" "without the cd" "$GD_ERR"
  gd_pass  "S836 [$form] status"           "$W" "${form}git status"
  gd_pass  "S836 [$form] explicit refspec" "$W" "${form}git push origin feature/x"
  gd_pass  "S836 [$form] gh pr view"       "$W" "${form}gh pr view 41" "$merge_fake"
done

# control: without the form, the merge and the commit pass in W
gd_pass "S836 control merge"  "$W" 'gh pr merge 41 --squash' "$merge_fake"
gd_pass "S836 control commit" "$W" 'git commit -m x'

test_done

#!/usr/bin/env bash
# S826 — after a cd the guard cannot follow, git commit and the branch-reading git push are refused with a message naming git -C; every other command passes; always-refused commands stay refused (#813 AC4; Q1)
# Covers: F7
#
# Architect A79 "The guard" and D1 as accepted (Q1). Session cwd is a
# repository on wip/1-x, so a silent fallback to the session directory passes
# the commit: that fallback is the defect.
# Kill table:
#   silent-fallback  unknown cd judged against the session cwd (today) -> .1, .2, .3
#   no-git-C         refusal message without the way out               -> .1 message
#   over-block       status / explicit refspec refused                 -> .4
#   abs-C-blocked    absolute git -C refused after an unknown cd       -> .4
#   rel-C-trusted    relative git -C trusted after an unknown cd       -> .3
#   missing-dir      nonexistent directory treated as known            -> .2
#   destructive      reset --hard verdict changes with cd              -> .5
#   hatch-broken     escape hatch no longer passes                     -> .6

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
S="$CD813_WIP"
M="$CD813_MAIN"

# .1 every kind of unreadable cd refuses git commit
for form in \
  'cd "$TARGET_813" && ' \
  'cd - && ' \
  "pushd '$M' && " \
  "if true; then cd '$M'; fi; " \
  "test -d '$M' && cd '$M'; " \
  "cd '$M' | true; " \
  "cd '$M' & " \
  "cd '$M' || echo no; " \
  "command cd '$M'; " \
  'cd ~nobody813 && ' \
  "cd a b && "; do
  gd_block "S826.1 [$form] commit" "$S" "${form}git commit -m x"
  case "$GD_ERR" in
    *"git -C"*) ;;
    *) fail "S826.1 [$form] — refusal does not name git -C: $(printf '%s' "$GD_ERR" | head -1)" ;;
  esac
  assert_contains "S826.1 [$form] escape hatch kept" "CLAUDE_WORKFLOW_GUARDRAILS_OFF=1" "$GD_ERR"
done
gd_block "S826.1 subshell commit" "$S" "(cd '$M' && git commit -m x)"

# .2 a directory that does not exist is unknown
gd_block "S826.2 missing commit" "$S" "cd '$CD813_ROOT/no-such-dir' && git commit -m x"
assert_contains "S826.2 missing names git -C" "git -C" "$GD_ERR"
gd_block "S826.2 missing push"   "$S" "cd '$CD813_ROOT/no-such-dir' && git push"
gd_pass  "S826.2 missing status" "$S" "cd '$CD813_ROOT/no-such-dir' && git status"

# .3 branch-reading pushes, and a relative -C, are refused
gd_block "S826.3 bare push"      "$S" 'cd "$TARGET_813" && git push'
gd_block "S826.3 push origin HEAD" "$S" 'cd "$TARGET_813" && git push origin HEAD'
gd_block "S826.3 push -u HEAD"   "$S" 'cd "$TARGET_813" && git push -u origin HEAD'
assert_contains "S826.3 push names git -C" "git -C" "$GD_ERR"
gd_block "S826.3 relative -C"    "$S" 'cd "$TARGET_813" && git -C wip-repo commit -m x'

# .4 everything that does not read the directory passes
gd_pass "S826.4 status"          "$S" 'cd "$TARGET_813" && git status'
gd_pass "S826.4 log"             "$S" 'cd - && git log --oneline -3'
gd_pass "S826.4 explicit refspec" "$S" 'cd "$TARGET_813" && git push origin feature/x'
gd_pass "S826.4 non-git"         "$S" 'cd "$TARGET_813" && ls'
gd_pass "S826.4 absolute -C"     "$S" "cd \"\$TARGET_813\" && git -C '$S' commit -m x"
gd_pass "S826.4 absolute -C push" "$S" "cd \"\$TARGET_813\" && git -C '$S' push origin HEAD"

# .5 always-refused commands stay refused with and without a cd
for c in 'git reset --hard' 'git clean -fd' 'git branch -D feature/old' 'git checkout .' 'git restore .' 'git push origin main' 'git push --all origin'; do
  gd_block "S826.5 plain [$c]"   "$S" "$c"
  gd_block "S826.5 known [$c]"   "$S" "cd '$S' && $c"
  gd_block "S826.5 unknown [$c]" "$S" "cd \"\$TARGET_813\" && $c"
done

# .6 the escape hatch still passes after an unknown cd, loudly
gd_pass "S826.6 hatch" "$S" 'cd "$TARGET_813" && CLAUDE_WORKFLOW_GUARDRAILS_OFF=1 git commit -m x'
assert_contains "S826.6 hatch warns" "turned off" "$GD_ERR"

test_done

#!/usr/bin/env bash
# S844 — a << the shell does not read as a heredoc (in single quotes, in a comment, in double quotes without $( or a backquote) cannot hide the next line from the guard; a real heredoc body stays data and the command after its terminator is judged (#813 AC5; D813-1; A79 L4 heredoc as amended R2-b)
# Covers: F7
#
# Architect A79 "Heredoc, amended R2-b", seam 3 (guard end to end on
# fresh_project repos). Round-2 finding heredoc-lookalike-hides-following-command
# (lens-Adapter 2, Reviewer finding 3). Sessions: W = a repository on
# wip/1-x, M = a repository on main. `git push origin main` is refused in
# every session, so each lookalike row below is refused only if the line
# after the lookalike reaches the guard.
# Kill table:
#   comment-heredoc  << in a comment cuts the next lines (base, head)           -> .1 comment rows
#   sq-heredoc       << in single quotes cuts the next lines (base, head)       -> .1 sq rows
#   dq-heredoc       << in double quotes without $( cuts the next lines         -> .1 dq row
#   body-judged      a real heredoc body judged as commands (false block)       -> .2 body rows
#   after-term-lost  the command after a real terminator not judged             -> .2 after rows
#   idiom-broken     the -m "$(cat <<'EOF' ...)" commit idiom with a " in the
#                    body read as a quote error, so the guard passes or blocks  -> .3
#   word-hash        x#<<EOF read as a comment, not as the real heredoc it is   -> .4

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
nl=$'\n'

# .1 heredoc lookalikes: the next line is a command and is judged
gd_block "S844.1 # <<EOF"            "$W" "git status # <<EOF${nl}git push origin main"
gd_block "S844.1 # <<EOF on M"       "$M" "git status # <<EOF${nl}git push origin main"
gd_block "S844.1 # <<EOF terminated" "$W" "git status # <<EOF${nl}git push origin main${nl}EOF"
gd_block "S844.1 # <<EOF commit M"   "$M" "git status # <<EOF${nl}git commit -m x"
gd_block "S844.1 '<<EOF'"            "$W" "echo '<<EOF'${nl}git push origin main"
gd_block "S844.1 '<<EOF' terminated" "$W" "echo '<<EOF'${nl}git push origin main${nl}EOF"
gd_block "S844.1 \"<<EOF\""          "$W" "echo \"<<EOF\"${nl}git push origin main"

# .2 a real heredoc: its body is data, the command after the terminator is judged
gd_pass  "S844.2 body is data"        "$W" "cat <<EOF${nl}git push origin main${nl}EOF"
gd_pass  "S844.2 quoted body is data" "$W" "cat <<'EOF'${nl}git push origin main${nl}EOF"
gd_pass  "S844.2 <<- body is data"    "$W" "cat <<-EOF${nl}	git push origin main${nl}	EOF"
gd_block "S844.2 after terminator"    "$W" "cat <<EOF${nl}x${nl}EOF${nl}git push origin main"
gd_block "S844.2 after terminator M"  "$M" "cat <<'EOF'${nl}x${nl}EOF${nl}git commit -m x"

# .3 the commit idiom, with an odd " in the message body
idiom="git commit -m \"\$(cat <<'EOF'${nl}fix: 5\" display${nl}git push origin main${nl}EOF${nl})\""
gd_pass  "S844.3 idiom in W"             "$W" "$idiom"
gd_block "S844.3 idiom on M"             "$M" "$idiom"
gd_block "S844.3 idiom then push main"   "$W" "$idiom${nl}git push origin main"
gd_block "S844.3 idiom && push main"     "$W" "$idiom && git push origin main"
gd_pass  "S844.3 idiom backquote in W"   "$W" "git commit -m \"\`cat <<'EOF'${nl}fix: 5\" display${nl}EOF${nl}\`\""

# .4 x#<<EOF is a real heredoc (a # inside a word is literal, L2): bash and
# zsh run no push for it, so the guard passes it
gd_pass "S844.4 x#<<EOF" "$W" "git status x#<<EOF${nl}git push origin main"

test_done

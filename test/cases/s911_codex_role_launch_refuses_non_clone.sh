#!/usr/bin/env bash
# S911 — The launch refuses, before Codex or routing starts, anything but an isolated clone's top level with a real .git directory (#860; AC2; D860-1)
# Covers: F81
#
# Seam: the launch Interface `codex-role-launch.sh -- codex exec [args...]`
# as a process; the working directory is the variable. Refusal means: non-zero
# exit, no child started, no probe call, a message. A positive control in the
# same run keeps a missing launcher from passing the refusals.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"
# shellcheck source=../fixtures/codex-role-launch-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/codex-role-launch-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT
crl_init

[ -x "$CRL_LAUNCH" ] || fail "S911 — codex-role-launch.sh is missing or not executable at the repository root"

# Control: the isolated clone itself launches (routed, answer yes).
crl_launch_ok "S911/control" --ephemeral p

# Not a repository: home, the clone's parent, an unrelated directory.
for d in "$RC/home" "$RC" "$RC/elsewhere"; do
  RC_CWD="$d"
  crl_refused "S911/not-a-clone/$d" -- "$RC/bin/codex" exec p
done

# A subdirectory of the clone: not its top level.
RC_CWD="$CRL_CLONE/sub/dir"
crl_refused "S911/subdirectory" -- "$RC/bin/codex" exec p

# A linked worktree of the clone (D860-1): refused, neither its per-worktree
# nor its common Git directory granted; the message names the worktree.
git -C "$CRL_CLONE" worktree add -q -b wt "$RC/wt" 2>/dev/null || fail "S911 — fixture: git worktree add failed"
RC_CWD="$RC/wt"
crl_refused "S911/linked-worktree" -- "$RC/bin/codex" exec p
grep -qi worktree <<<"$rc_err" || fail "S911/linked-worktree — the message does not name the worktree: $rc_err"

# A .git pointer file outside a worktree (separate Git directory).
git init -q -b main --separate-git-dir "$RC/elsewhere/sep.git" "$RC/sepclone"
crl_seed "$RC/sepclone"
RC_CWD="$RC/sepclone"
crl_refused "S911/gitfile" -- "$RC/bin/codex" exec p

# A .git that is a symlink to a directory outside the clone.
git init -q -b main "$RC/symclone"
crl_seed "$RC/symclone"
mv "$RC/symclone/.git" "$RC/elsewhere/symgit"
ln -s "$RC/elsewhere/symgit" "$RC/symclone/.git"
RC_CWD="$RC/symclone"
crl_refused "S911/symlinked-git" -- "$RC/bin/codex" exec p

# The same refusals hold with routing not yes (the wrapper's pass-through).
rc_answer no
for d in "$RC/home" "$RC/wt" "$RC/sepclone"; do
  RC_CWD="$d"
  crl_refused "S911/not-yes/$d" -- "$RC/bin/codex" exec p
done

test_done

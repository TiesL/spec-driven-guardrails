#!/usr/bin/env bash
# S913 — The launch adds no network or wider filesystem grant, and refuses caller arguments that would add one (#860; AC1, AC2)
# Covers: F81
#
# Seam: the launch Interface `codex-role-launch.sh -- codex exec [args...]`
# as a process; the caller's arguments after `exec` are the variable. The
# launch's own additions are checked in every control (crl_launch_ok: one
# grant, workspace-write, no widening argument) and, here, the inserted
# approval_policy="never" exactly once; a widening caller argument, or one
# that overrides approval_policy (A87), refuses before routing or Codex starts.
# D860-2: the controls also assert the full inserted set (--ignore-rules and
# both sandbox_workspace_write.exclude_* keys) and the TMPDIR redirect via
# crl_launch_ok; a caller undoing either exclusion key is refused; a role
# temporary path that is a symlink or a regular file is refused before Codex.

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

[ -x "$CRL_LAUNCH" ] || fail "S913 — codex-role-launch.sh is missing or not executable at the repository root"

# Controls: ordinary role arguments, and widening words only as prompt text
# after a lone `--`.
crl_launch_ok "S913/control" --ephemeral -m gpt-x -o "$RC/last.txt" "role prompt"
[ "$(crl_approvals)" = '"never"' ] || fail "S913/control — the child does not get exactly one approval_policy=\"never\": [$(crl_approvals)]"
grep -q -x -e 'approval_policy="never"' <<<"$(crl_child_args)" || fail "S913/control — approval_policy=\"never\" is not a separate argument"
# A duplicate caller --ignore-rules is harmless and passes (A87); the
# launch's own copy is still inserted once, before the caller's arguments.
crl_launch_ok "S913/control-duplicate-ignore-rules" --ephemeral --ignore-rules p
crl_launch_ok "S913/control-prompt-text" --ephemeral -- "-C x --add-dir y danger-full-access network_access -c approval_policy=on-request"
[ "$(crl_approvals)" = '"never"' ] || fail "S913/control-prompt-text — approval is not exactly the inserted \"never\": [$(crl_approvals)]"

# Widening caller arguments, one per run.
widening=(
  "--add-dir|$RC/home"
  "--add-dir=$RC"
  "--add-dir|$CRL_OTHER/.git"
  "--add-dir|$CRL_OTHER"
  "-C|$CRL_OTHER"
  "--cd=$CRL_OTHER"
  "-s|danger-full-access"
  "--sandbox=danger-full-access"
  "-sdanger-full-access"
  "--dangerously-bypass-approvals-and-sandbox"
  "-c|sandbox_workspace_write.network_access=true"
  "-csandbox_workspace_write.network_access=true"
  "--config=sandbox_workspace_write={network_access=true}"
  "-c|sandbox_workspace_write.writable_roots=[\"/\"]"
  "-c|approval_policy=on-request"
  "-capproval_policy=on-request"
  "-c|approval_policy=\"on-request\""
  "--config|approval_policy=on-request"
  "--config=approval_policy=on-request"
  "-c|sandbox_workspace_write.exclude_slash_tmp=false"
  "-csandbox_workspace_write.exclude_slash_tmp=false"
  "--config=sandbox_workspace_write.exclude_slash_tmp=false"
  "-c|sandbox_workspace_write.exclude_tmpdir_env_var=false"
  "-csandbox_workspace_write.exclude_tmpdir_env_var=false"
  "--config=sandbox_workspace_write.exclude_tmpdir_env_var=false"
  "-c|sandbox_workspace_write={exclude_slash_tmp=false,exclude_tmpdir_env_var=false}"
)
for spec in "${widening[@]}"; do
  IFS='|' read -r -a extra <<<"$spec"
  crl_refused "S913/widening/$spec" -- "$RC/bin/codex" exec --ephemeral "${extra[@]}" p
done

# The role temporary directory must be a real directory inside the grant:
# in a fresh clone, .git/codex-role-tmp as a symlink to a directory outside
# the clone, and in another fresh clone as a regular file, each refuse before
# routing or Codex starts, and the symlink's target stays untouched.
for kind in symlink file; do
  c="$RC/roletmp-$kind"
  mkdir -p "$c"
  git -C "$c" init -q -b main
  crl_seed "$c"
  case "$kind" in
    symlink) mkdir -p "$RC/elsewhere/roletmp-target"
             ln -s "$RC/elsewhere/roletmp-target" "$c/.git/codex-role-tmp" ;;
    file) echo not-a-directory >"$c/.git/codex-role-tmp" ;;
  esac
  RC_CWD="$c"
  crl_refused "S913/role-tmp-$kind" -- "$RC/bin/codex" exec --ephemeral p
done
[ -z "$(ls -A "$RC/elsewhere/roletmp-target")" ] || fail "S913/role-tmp-symlink — the launch wrote into the symlink's target outside the clone"
[ "$(cat "$RC/roletmp-file/.git/codex-role-tmp")" = not-a-directory ] || fail "S913/role-tmp-file — the launch changed the regular file"
RC_CWD="$CRL_CLONE"

# Same with routing not yes: the pass-through form widens nothing either.
rc_answer no
crl_launch_ok "S913/not-yes-control" --ephemeral p
crl_refused "S913/not-yes/add-dir-home" -- "$RC/bin/codex" exec --add-dir "$RC/home" p

test_done

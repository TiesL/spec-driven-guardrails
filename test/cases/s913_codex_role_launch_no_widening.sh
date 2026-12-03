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
)
for spec in "${widening[@]}"; do
  IFS='|' read -r -a extra <<<"$spec"
  crl_refused "S913/widening/$spec" -- "$RC/bin/codex" exec --ephemeral "${extra[@]}" p
done

# Same with routing not yes: the pass-through form widens nothing either.
rc_answer no
crl_launch_ok "S913/not-yes-control" --ephemeral p
crl_refused "S913/not-yes/add-dir-home" -- "$RC/bin/codex" exec --add-dir "$RC/home" p

test_done

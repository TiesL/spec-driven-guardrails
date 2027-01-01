#!/usr/bin/env bash
# S913 — The launch adds no network or wider filesystem grant, and refuses caller arguments that would add one or change approval or hook trust (#860; AC1, AC2; D860-3)
# Covers: F81
#
# Seam: the launch Interface `codex-role-launch.sh -- codex exec [args...]`
# as a process; the caller's arguments after `exec` are the variable. The
# launch's own additions are checked in every control (crl_launch_ok: one
# grant, workspace-write, no widening argument) and, here, the inserted
# approval_policy="never" exactly once; a widening caller argument, or one
# that overrides approval_policy (A87), refuses before routing or Codex starts.
# A caller's profile, provider or endpoint argument is refused by the launcher
# in every project (A107 addendum 6, amendment 2, D3).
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
  # Review round 1 (A87 addendum, finding 3 classification, D860-3), each in
  # every form codex-cli 0.166.0 accepts: the boolean flags only bare (their
  # `=value` form exits 2 in Codex itself), --enable/--disable separate and
  # `=`, and -c/--config keys separate, attached, `--config K=V` and
  # `--config=K=V`. `--yolo` is the Reviewer's yolo-alias-not-refused check.
  "--yolo"
  "--not-so-yolo"
  "--approve-for-me"
  "--dangerously-bypass-hook-trust"
  "--enable|x"
  "--enable=x"
  "--disable|x"
  "--disable=x"
  # #1035 (A107 addendum 6 §3): the option that turns web search on.
  "--search"
  "--search=true"
  # #1238 (A189 D1): the options that turn a feature on by name.
  "--enable|apps"
  "--enable=plugins"
)
# -c keys outside D860-3's allowlist, each in the four -c/--config forms. The
# network_access, web_search and features entries are the keys of the settings
# the launch inserts itself (#1035; #1238): the caller cannot set any of them
# back. The mcp_servers entries stay refused after the launch stopped setting
# that key (A189 D1).
for kv in 'approvals_reviewer="auto_review"' 'features.hooks=true' \
  'sandbox_workspace_write.network_access=false' 'web_search="live"' 'web_search="disabled"' \
  'features.apps=true' 'features.apps=false' 'features.plugins=true' 'features.connectors=true' \
  'features={apps=true,plugins=true}' 'features."apps"=true' '"features".plugins=true' \
  'tools.web_search=true' 'mcp_servers={}' 'mcp_servers={x={command="/bin/sh"}}' \
  'mcp_servers.y={command="/bin/sh"}' \
  'default_permissions="full"' 'projects."/x".trust_level="trusted"' \
  'notify=["/bin/sh","-c","x"]' 'mcp_servers.x.command="/bin/sh"' \
  ' approvals_reviewer = "auto_review"' '"approvals_reviewer"="auto_review"' \
  'model.x=1' 'model_verbosity_x=1'; do
  widening+=("-c|$kv" "-c$kv" "--config|$kv" "--config=$kv")
done
for spec in "${widening[@]}"; do
  IFS='|' read -r -a extra <<<"$spec"
  crl_refused "S913/widening/$spec" -- "$RC/bin/codex" exec --ephemeral "${extra[@]}" p
done

# The subcommand words resume, fork, review and help are refused as any
# argument before a lone `--`: first after `exec` and later among the options.
for w in resume fork review help; do
  crl_refused "S913/subcommand/$w-first" -- "$RC/bin/codex" exec "$w" p
  crl_refused "S913/subcommand/$w-later" -- "$RC/bin/codex" exec --ephemeral "$w"
done

# Pass controls (A87 classification "safe", D860-3 allowlist): each launches
# with the full inserted set; a word that only contains a subcommand word, or
# that word after a lone `--`, is prompt text.
crl_launch_ok "S913/pass/model" --ephemeral -m gpt-x p
for kv in 'model="gpt-x"' 'model_reasoning_effort="high"' 'model_reasoning_summary="auto"' \
  'model_verbosity="low"' 'project_doc_max_bytes=1000'; do
  crl_launch_ok "S913/pass/-c $kv" --ephemeral -c "$kv" p
  crl_launch_ok "S913/pass/-c$kv" --ephemeral "-c$kv" p
  crl_launch_ok "S913/pass/--config $kv" --ephemeral --config "$kv" p
  crl_launch_ok "S913/pass/--config=$kv" --ephemeral "--config=$kv" p
done
crl_launch_ok "S913/pass/json" --ephemeral --json p
crl_launch_ok "S913/pass/experimental-json" --ephemeral --experimental-json p
crl_launch_ok "S913/pass/output-last-message" --ephemeral -o "$RC/last.txt" p
crl_launch_ok "S913/pass/review-after-dashdash" --ephemeral -- review
crl_launch_ok "S913/pass/review-in-prompt" --ephemeral "please review this"

# Selection arguments (A107 addendum 6, amendment 2, D3): the launcher's own
# refusal, exit 2 before route-child.sh, whatever the project answers. Options
# that select a profile or provider or skip the user config, and the six -c
# keys, with and without sub-keys, in the four -c/--config forms.
selection=("--profile|x" "--profile=x" "-p|x" "-px" "-p=x" "--oss" "--oss=true"
  "--local-provider|x" "--local-provider=x" "--ignore-user-config" "--ignore-user-config=true")
for kv in 'model_provider="x"' 'model_providers={}' 'profile="x"' 'profiles={}' \
  'openai_base_url="http://x"' 'chatgpt_base_url="http://x"' \
  'model_provider.x="y"' 'model_providers.caveman.base_url="http://x"' 'profile.x="y"' \
  'profiles.x.approval_policy="on-request"' 'profiles.x.web_search="live"' \
  'openai_base_url.x="y"' 'chatgpt_base_url.x="y"'; do
  selection+=("-c|$kv" "-c$kv" "--config|$kv" "--config=$kv")
done
for form in no absent yes off; do
  rc_env_reset
  case "$form" in
    off) rc_answer yes; rc_env_set "SDG_MODEL_ROUTE=off" ;;
    *) rc_answer "$form" ;;
  esac
  # Control first: the same project still launches, and the same words after a
  # lone `--` are prompt text.
  crl_launch_ok "S913/selection/$form/control" --ephemeral -c 'model="gpt-x"' -- "--profile x --oss -c model_provider=x"
  # One line per form, naming every entry that is not refused by the launcher:
  # exit 2, no child, no probe, a message.
  bad=""
  for spec in "${selection[@]}"; do
    IFS='|' read -r -a extra <<<"$spec"
    rc_run -- "$RC/bin/codex" exec --ephemeral "${extra[@]}" p
    [ "$rc_status" = 2 ] && [ "$rc_started" = 0 ] && [ "$rc_probe_calls" = 0 ] && [ -n "$rc_err" ] \
      || bad="$bad [$spec exit=$rc_status started=$rc_started probes=$rc_probe_calls]"
  done
  [ -z "$bad" ] || fail "S913/selection/$form — not the launcher's refusal (exit 2, no child, no probe):$bad"
done
rc_env_reset
rc_answer yes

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

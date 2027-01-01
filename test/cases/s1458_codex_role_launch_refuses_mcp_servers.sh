#!/usr/bin/env bash
# S1458 — A Codex home or clone config.toml with an MCP server entry starts no child: `mcp-servers`, in every TOML form and routing form (#1238; AC2)
# Covers: F81
#
# Seam: the launch Interface `codex-role-launch.sh -- codex exec [args...]` run
# as a process; the files are the case's scratch CODEX_HOME, scratch HOME and
# scratch clone, and `codex` is the stub. No real Codex: which of these forms
# Codex itself lists as a server is the orchestrator's check (A189 E4).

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

srv=s1458srv
val=/s1458/value-7f3a
cmd="command = \"$val\""

# s1458_add <shape>: adds that form of one server entry to CRL_FILE.
s1458_add() {
  case "$1" in
    header) crl_toml "$CRL_FILE" end "[mcp_servers.$srv]
$cmd" ;;
    inline) crl_toml "$CRL_FILE" top "mcp_servers = { $srv = { $cmd } }" ;;
    dotted) crl_toml "$CRL_FILE" top "mcp_servers.$srv.$cmd" ;;
    quoted) crl_toml "$CRL_FILE" end "[\"mcp_servers\".\"$srv\"]
$cmd" ;;
    escaped) crl_toml "$CRL_FILE" end "[\"mcp_\\u0073ervers\".$srv]
$cmd" ;;
    array) crl_toml "$CRL_FILE" end "[[mcp_servers]]
name = \"$srv\"
$cmd" ;;
    no-table) crl_toml "$CRL_FILE" top "mcp_servers = \"$val\"" ;;
    disabled) crl_toml "$CRL_FILE" end "[mcp_servers.$srv]
$cmd
enabled = false" ;;
    profile-table) crl_toml "$CRL_FILE" end "[profiles.other.mcp_servers.$srv]
$cmd" ;;
    profile-dotted) crl_toml "$CRL_FILE" end "[profiles.other]
mcp_servers.$srv.$cmd" ;;
    profile-inline) crl_toml "$CRL_FILE" top "profiles = { other = { mcp_servers = { $srv = { $cmd } } } }" ;;
  esac
}

# Controls first: no entry and an empty table are no server.
for form in $CRL_FORMS; do
  for where in home default-home clone; do
    for shape in no-entry empty-table empty-inline empty-profile; do
      crl_files "$form"
      crl_where "$where"
      case "$shape" in
        no-entry) crl_toml "$CRL_FILE" end "# [mcp_servers.$srv]" ;;
        empty-table) crl_toml "$CRL_FILE" end "[mcp_servers]" ;;
        empty-inline) crl_toml "$CRL_FILE" top "mcp_servers = {}" ;;
        empty-profile) crl_toml "$CRL_FILE" end "[profiles.other.mcp_servers]" ;;
      esac
      crl_starts "S1458/$form/$where/control/$shape"
    done
  done
  # CODEX_HOME is set, so Codex does not read $HOME/.codex.
  crl_files "$form"
  CRL_FILE="$RC/home/.codex/config.toml"
  s1458_add header
  crl_starts "S1458/$form/control/unused-default-home"
done

# A file with a token variable as well still names the variable, and so does a
# server in the home beside a token variable in the clone (D2: the token pass
# finishes for every file first).
token="[shell_environment_policy.set]
GH_TOKEN = \"x\""
for clone_token in 0 1; do
  crl_files not-yes-no
  crl_where home
  s1458_add header
  if [ "$clone_token" = 1 ]; then crl_toml "$CRL_CLONE/.codex/config.toml" end "$token"
  else crl_toml "$CRL_FILE" end "$token"; fi
  rc_run -- "$RC/bin/codex" exec --ephemeral p
  [ "$rc_status" = 2 ] && [ "$rc_started" = 0 ] && grep -q GH_TOKEN <<<"$rc_err" \
    || fail "S1458/token-first/clone=$clone_token — not the token variable's refusal: exit $rc_status, stderr: $rc_err"
done

# One line per form and location, naming every shape that is not refused.
for form in $CRL_FORMS; do
  for where in home default-home clone; do
    bad=""
    for shape in header inline dotted quoted escaped array no-table disabled profile-table profile-dotted profile-inline; do
      crl_files "$form"
      crl_where "$where"
      s1458_add "$shape"
      crl_code_problems mcp-servers "$srv" "$val"
      p="$CRL_PROBLEM"
      grep -qi 'dedicated' <<<"$rc_err" || p="$p no dedicated Codex home is named;"
      grep -qiE '(without|no) MCP server' <<<"$rc_err" || p="$p it does not say the home has no MCP server;"
      case "$rc_err" in *docs/codex-role-launch.md*) ;; *) p="$p docs/codex-role-launch.md is not named;" ;; esac
      case "$rc_err" in *"The role home"*) ;; *) p="$p the section 'The role home' is not named;" ;; esac
      [ "$where" != clone ] || grep -q 'branch' <<<"$rc_err" || p="$p it does not say the entry is in the branch;"
      # The first failing shape says what differs; later ones are only named.
      if [ -n "$p" ]; then
        if [ -n "$bad" ]; then bad="$bad [$shape]"; else bad="[$shape:$p]"; fi
      fi
    done
    [ -z "$bad" ] || fail "S1458/$form/$where — not the mcp-servers refusal: $bad"
  done
done

test_done

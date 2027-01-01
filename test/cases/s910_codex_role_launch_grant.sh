#!/usr/bin/env bash
# S910 — An isolated role clone's launch grants its own canonical .git once, in F75's routed, off and not-yes forms (#860; AC1, AC2)
# Covers: F81, F75
#
# Seam: the launch Interface `codex-role-launch.sh -- codex exec [args...]`
# run as a process from the clone's top level (A87), with the stub `codex`
# from route-child-helpers.sh recording the arguments and environment it gets.
# No real Codex, proxy or network. D860-2: every form also gets the full
# inserted set (--ignore-rules, both sandbox_workspace_write.exclude_* keys)
# once, and TMPDIR replaced by the clone's .git/codex-role-tmp. Changed
# (#1035; A107 addendum 6 §3): the set also holds network_access=false and
# web_search="disabled" once each, and the seven token variables are gone, so
# the only environment difference beyond routing's own is TMPDIR and those
# removals. Changed (#1238; A189 D1): the set holds features.apps=false and
# features.plugins=false once each and mcp_servers={} no longer
# (codex-role-launch-helpers.sh, CRL_OWN), and the launch runs from a home
# without an MCP server.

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

[ -x "$CRL_LAUNCH" ] || fail "S910 — codex-role-launch.sh is missing or not executable at the repository root"

has_openai_override() {
  crl_child_args | python3 -I -c '
import sys
a = sys.stdin.read().split("\n")
ok = any(a[i] in ("-c", "--config") and a[i + 1] == "model_provider=\"openai\"" for i in range(len(a) - 1))
sys.exit(0 if ok else 1)'
}

# Routed: answer yes, valid Caveman config, probe up. Every form's run
# environment holds the token variables the launch removes (#1035).
rc_answer yes
rc_env_reset
crl_set_tokens
rc_direct "$RC/bin/codex" exec x
crl_launch_ok "S910/routed" --ephemeral "a prompt with spaces"
[ "$rc_probe_calls" -ge 1 ] || fail "S910/routed — the probe did not run, so the launch was not routed"
[ "$(crl_env_diff)" = "$(crl_expected_env_diff "$(rc_expected_loopback_diff)")" ] \
  || fail "S910/routed — the environment does not differ from a direct run in exactly the loopback, TMPDIR and the removed token variables: got '$(crl_env_diff)'"
has_openai_override && fail "S910/routed — the routed child got the direct-provider override"

# Off: answer yes, SDG_MODEL_ROUTE=off for this run. From here on the caller
# also exports its own TMPDIR, which the launch must replace, not inherit.
mkdir -p "$RC/caller-tmp"
rc_env_set "SDG_MODEL_ROUTE=off"
rc_env_set "TMPDIR=$RC/caller-tmp/"
rc_direct "$RC/bin/codex" exec x
crl_launch_ok "S910/off" --ephemeral "a prompt with spaces"
[ "$rc_probe_calls" = 0 ] || fail "S910/off — the probe ran"
has_openai_override || fail "S910/off — the child lacks -c model_provider=\"openai\": $(crl_child_args | tr '\n' ' ')"
[ "$(crl_env_diff)" = "$(crl_expected_env_diff)" ] || fail "S910/off — the environment does not differ from a direct run in exactly TMPDIR and the removed token variables: $(crl_env_diff)"

# Not yes: answers no and absent; the routing wrapper passes through.
for answer in no absent; do
  rc_answer "$answer"
  rc_env_reset
  crl_set_tokens
  rc_env_set "TMPDIR=$RC/caller-tmp/"
  rc_direct "$RC/bin/codex" exec x
  crl_launch_ok "S910/not-yes/$answer" --ephemeral "a prompt with spaces"
  [ "$rc_probe_calls" = 0 ] || fail "S910/not-yes/$answer — the probe ran"
  has_openai_override && fail "S910/not-yes/$answer — the child got the direct-provider override"
  [ "$(crl_env_diff)" = "$(crl_expected_env_diff)" ] || fail "S910/not-yes/$answer — the environment does not differ from a direct run in exactly TMPDIR and the removed token variables: $(crl_env_diff)"
done

# A clone whose path has a space, reached through a symlinked parent: the
# grant is that clone's canonical .git, not the logical path or a parent,
# and TMPDIR is that canonical .git's codex-role-tmp.
mkdir -p "$RC/real parent"
git -C "$RC/real parent" init -q -b main spaced
crl_seed "$RC/real parent/spaced"
ln -s "$RC/real parent" "$RC/linked parent"
RC_CWD="$RC/linked parent/spaced"
CRL_GIT="$(crl_real "$RC/real parent/spaced/.git")"
rc_env_reset
# The caller's shell exports its logical directory, as an interactive one does.
rc_env_set "PWD=$RC_CWD"
crl_launch_ok "S910/spaced-symlinked" --ephemeral "p"

test_done

#!/usr/bin/env bash
# S1252 — the Codex launch gives the child no token variable, no network, no web search and no MCP server,
#         whatever config.toml and the caller's environment say (#1035 AC1; A107 addendum 6 §3)
# Covers: F74, F81
#
# The file keeps its earlier name; it now holds the launcher case.
#
# Seam: the launch Interface `codex-role-launch.sh -- codex exec [args...]`
# run as a process from the clone's top level (A87), with the stub `codex` from
# route-child-helpers.sh recording the arguments and environment it gets. No
# real Codex, proxy or network: that Codex honours the three settings is shown
# only by the live protocol (S914).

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

[ -x "$CRL_LAUNCH" ] || fail "S1252 — codex-role-launch.sh is missing or not executable at the repository root"

# A user's config.toml that turns all three on: web search, the sandbox's
# network and an MCP server (the valid fixture already has [mcp_servers.x]).
hostile_config() {
  local f="$RC/codexhome/config.toml"
  rc_codex_config valid
  { printf 'web_search = "live"\n'; cat "$f"; printf '\n[sandbox_workspace_write]\nnetwork_access = true\n'; } >"$f.new"
  mv "$f.new" "$f"
  grep -q '^\[mcp_servers\.x\]' "$f" || fail "S1252 — fixture: the hostile config has no MCP server"
}

# s1252_env_problems: one line per token variable the child still has and per
# login variable it lost or got changed.
s1252_env_problems() {
  [ -e "$RC/child.env" ] || { echo "no child environment"; return 0; }
  python3 -I - "$RC/child.env" "$CRL_TOKENS" <<'PY'
import sys
env = {}
for item in open(sys.argv[1], "rb").read().split(b"\0"):
    if item:
        k, _, v = item.partition(b"=")
        env[k.decode()] = v.decode("utf-8", "replace")
held = [n for n in sys.argv[2].split() if n in env]
if held:
    print("the child still has " + ", ".join(held))
for n, want in (("OPENAI_API_KEY", "fixture-openai"), ("CODEX_API_KEY", "fixture-codex"),
                ("SSH_AUTH_SOCK", "/nonexistent/agent.sock")):
    if env.get(n) != want:
        print("the child's %s is not the caller's" % n)
PY
}

s1252_form() { # <label> <answer> <SDG_MODEL_ROUTE or empty>
  local label="S1252/$1" answer="$2" route="$3" routing="" p
  hostile_config
  rc_answer "$answer"
  rc_env_reset
  crl_set_tokens
  rc_env_set "OPENAI_API_KEY=fixture-openai"
  rc_env_set "CODEX_API_KEY=fixture-codex"
  rc_env_set "SSH_AUTH_SOCK=/nonexistent/agent.sock"
  [ -z "$route" ] || rc_env_set "SDG_MODEL_ROUTE=$route"
  # A set but empty token variable is removed as well.
  [ "$label" != S1252/off ] || rc_env_set "GH_TOKEN="
  rc_direct "$RC/bin/codex" exec x
  crl_launch_ok "$label" --ephemeral "a prompt"
  [ "$label" != S1252/routed ] || routing="$(rc_expected_loopback_diff)"
  p="$(s1252_env_problems)"
  [ -z "$p" ] || fail "$label — $p"
  [ "$(crl_env_diff)" = "$(crl_expected_env_diff "$routing")" ] \
    || fail "$label — the child's environment differs from a direct run in more or less than routing, TMPDIR and the seven removals: $(crl_env_diff)"
}

s1252_form routed yes ""
[ "$rc_probe_calls" -ge 1 ] || fail "S1252/routed — the probe did not run, so the launch was not routed"
s1252_form off yes off
s1252_form not-yes-no no ""
s1252_form not-yes-absent absent ""

test_done

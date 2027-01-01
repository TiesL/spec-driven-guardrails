#!/usr/bin/env bash
# S1457 — The Codex child gets the apps and plugins switches once each, off, in every routing form, over a home and a clone that set both on (#1238; AC1)
# Covers: F81
#
# Seam: the launch Interface `codex-role-launch.sh -- codex exec [args...]` run
# as a process from the clone's top level, with the stub `codex` from
# route-child-helpers.sh recording its arguments. No real Codex, proxy or
# network: that Codex honours the switches is the orchestrator's check (A189 E1).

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

on='[features]
apps = true
plugins = true'

for form in $CRL_FORMS; do
  crl_files "$form"
  crl_toml "$RC/codexhome/config.toml" end "$on"
  crl_toml "$CRL_CLONE/.codex/config.toml" end "$on"
  # Exit 0, each of the launch's own settings once before the caller's
  # arguments, and no mcp_servers setting (crl_widening).
  crl_launch_ok "S1457/$form" --ephemeral -m gpt-x "a prompt"
  [ "$form" != routed ] || [ "$rc_probe_calls" -ge 1 ] \
    || fail "S1457/routed — the probe did not run, so the launch was not routed"
done

# No caller argument can set a feature: each form is the launcher's own refusal.
crl_files not-yes-no
refused=("--enable|apps" "--enable=apps" "--enable|plugins" "--enable=plugins" "--disable|apps" "--disable=plugins")
for kv in 'features.apps=true' 'features.plugins=true' 'features.connectors=true' \
  'features={apps=true,plugins=true}' 'features."apps"=true' '"features".plugins=true' \
  'profiles.x.features.apps=true'; do
  refused+=("-c|$kv" "-c$kv" "--config|$kv" "--config=$kv")
done
for spec in "${refused[@]}"; do
  IFS='|' read -r -a extra <<<"$spec"
  crl_refused "S1457/caller/$spec" -- "$RC/bin/codex" exec --ephemeral "${extra[@]}" p
done

test_done

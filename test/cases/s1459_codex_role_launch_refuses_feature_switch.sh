#!/usr/bin/env bash
# S1459 — A profile or `connectors` setting that could undo the switches starts no child: `feature-switch` (#1238; AC1, AC2)
# Covers: F81
#
# Seam: the launch Interface `codex-role-launch.sh -- codex exec [args...]` run
# as a process; the files are the case's scratch CODEX_HOME, scratch HOME and
# scratch clone, and `codex` is the stub (A189 D2).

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

prof=s1459prof
val=value-9c1e

# s1459_add <shape>: adds that setting to CRL_FILE.
s1459_add() {
  case "$1" in
    # At top level only `connectors` refuses.
    top-table) crl_toml "$CRL_FILE" end "[features]
connectors = true" ;;
    top-dotted) crl_toml "$CRL_FILE" top "features.connectors = true" ;;
    top-inline) crl_toml "$CRL_FILE" top "features = { connectors = true }" ;;
    top-quoted) crl_toml "$CRL_FILE" end "[\"features\"]
\"connectors\" = true" ;;
    top-escaped) crl_toml "$CRL_FILE" end "[features]
\"conn\\u0065ctors\" = true" ;;
    top-other-value) crl_toml "$CRL_FILE" end "[features]
connectors = \"$val\"" ;;
    profile-apps) crl_toml "$CRL_FILE" end "[profiles.$prof.features]
apps = true" ;;
    profile-plugins) crl_toml "$CRL_FILE" end "[profiles.$prof.features]
plugins = true" ;;
    profile-connectors) crl_toml "$CRL_FILE" end "[profiles.$prof.features]
connectors = true" ;;
    profile-dotted) crl_toml "$CRL_FILE" end "[profiles.$prof]
features.apps = true" ;;
    profile-inline) crl_toml "$CRL_FILE" top "profiles = { $prof = { features = { apps = true } } }" ;;
    profile-other-value) crl_toml "$CRL_FILE" end "[profiles.$prof.features]
plugins = \"$val\"" ;;
    profile-selected)
      crl_toml "$CRL_FILE" top "profile = \"$prof\""
      crl_toml "$CRL_FILE" end "[profiles.$prof.features]
apps = true" ;;
  esac
}

# Controls first: the same keys false, and a top-level apps or plugins on,
# which the launch's own -c settings turn off.
for form in $CRL_FORMS; do
  for where in home default-home clone; do
    for shape in top-false profile-false top-on profile-other-feature; do
      crl_files "$form"
      crl_where "$where"
      case "$shape" in
        top-false) crl_toml "$CRL_FILE" end "[features]
apps = false
plugins = false
connectors = false" ;;
        profile-false) crl_toml "$CRL_FILE" end "[profiles.$prof.features]
apps = false
plugins = false
connectors = false" ;;
        top-on) crl_toml "$CRL_FILE" end "[features]
apps = true
plugins = true" ;;
        profile-other-feature) crl_toml "$CRL_FILE" end "[profiles.$prof.features]
web_search_request = true" ;;
      esac
      crl_starts "S1459/$form/$where/control/$shape"
    done
  done
done

# A file with a token variable as well still names the variable.
crl_files not-yes-no
crl_where home
s1459_add profile-apps
crl_toml "$CRL_FILE" end "[shell_environment_policy.set]
GH_TOKEN = \"x\""
rc_run -- "$RC/bin/codex" exec --ephemeral p
[ "$rc_status" = 2 ] && [ "$rc_started" = 0 ] && grep -q GH_TOKEN <<<"$rc_err" \
  || fail "S1459/token-first — not the token variable's refusal: exit $rc_status, stderr: $rc_err"

# One line per form and location, naming every shape that is not refused.
for form in $CRL_FORMS; do
  for where in home default-home clone; do
    bad=""
    for shape in top-table top-dotted top-inline top-quoted top-escaped top-other-value \
      profile-apps profile-plugins profile-connectors profile-dotted profile-inline profile-other-value \
      profile-selected; do
      crl_files "$form"
      crl_where "$where"
      s1459_add "$shape"
      crl_code_problems feature-switch "$prof" "$val"
      p="$CRL_PROBLEM"
      # The first failing shape says what differs; later ones are only named.
      if [ -n "$p" ]; then
        if [ -n "$bad" ]; then bad="$bad [$shape]"; else bad="[$shape:$p]"; fi
      fi
    done
    [ -z "$bad" ] || fail "S1459/$form/$where — not the feature-switch refusal: $bad"
  done
done

test_done

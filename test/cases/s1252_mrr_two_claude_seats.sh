#!/usr/bin/env bash
# S1252 — the Codex launch gives the child no token variable, no network, no web search and no MCP server,
#         whatever config.toml and the caller's environment say (#1035 AC1; A107 addendum 6 §3); a Codex .env
#         or config.toml that would give a removed variable back starts no child (amendment 2, D1, D2)
# Changed (#1238 AC1; A189 D1): no account connector and no plugin either.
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

# A user's config.toml that turns all of it on: web search, the sandbox's
# network, apps and plugins (#1238: an MCP server is refused, S1458).
hostile_config() {
  local f="$RC/codexhome/config.toml"
  rc_codex_config no-mcp
  { printf 'web_search = "live"\n'; cat "$f"; printf '\n[sandbox_workspace_write]\nnetwork_access = true\n'
    printf '\n[features]\napps = true\nplugins = true\n'; } >"$f.new"
  mv "$f.new" "$f"
  grep -q '^apps = true$' "$f" || fail "S1252 — fixture: the hostile config does not turn apps on"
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

# --- Codex's own files (A107 addendum 6, amendment 2: D1, D2) ----------------
# Codex adds what these files set after the launcher's removal, so the launcher
# refuses them. Every file here is in the case's scratch CODEX_HOME, scratch
# HOME or scratch clone.
S1252_FORMS="routed off not-yes-no not-yes-absent"

# s1252_files <form>: a fresh set of Codex files (only the routed user
# config.toml) and that routing form's answer and run environment.
s1252_files() {
  rm -rf "$RC/home/.codex" "$CRL_CLONE/.codex" "$RC/codexhome/.env"
  rc_codex_config no-mcp
  rc_env_reset
  case "$1" in
    routed) rc_answer yes ;;
    off) rc_answer yes; rc_env_set "SDG_MODEL_ROUTE=off" ;;
    not-yes-no) rc_answer no ;;
    not-yes-absent) rc_answer absent ;;
  esac
}

# s1252_dotenv <dir> <line>: a .env whose second line is <line>.
s1252_dotenv() {
  mkdir -p "$1"
  printf 'FOO=1\n%s\n' "$2" >"$1/.env"
}

# s1252_toml <file> <top|end> <text>: adds <text> before or after the file's
# content; an absent file starts with one unrelated table.
s1252_toml() {
  mkdir -p "$(dirname "$1")"
  [ -e "$1" ] || printf '[history]\npersistence = "none"\n' >"$1"
  if [ "$2" = top ]; then
    { printf '%s\n' "$3"; cat "$1"; } >"$1.new"
    mv "$1.new" "$1"
  else
    printf '\n%s\n' "$3" >>"$1"
  fi
}

# s1252_refuses <label> <file, as the message names it> <variable or ""> <value or "">
s1252_refuses() {
  local label="$1" file="$2" name="$3" value="$4" p=""
  rc_run -- "$RC/bin/codex" exec --ephemeral p
  [ "$rc_status" = 2 ] || p="$p exit $rc_status, not the launcher's 2;"
  [ "$rc_started" = 0 ] || p="$p the child was started;"
  [ "$rc_probe_calls" = 0 ] || p="$p the probe ran;"
  case "$rc_err" in *"$file"*) ;; *) p="$p the message does not name $file;" ;; esac
  if [ -n "$name" ]; then
    grep -qE "(^|[^A-Z0-9_])$name([^A-Z0-9_]|\$)" <<<"$rc_err" || p="$p the message does not name $name;"
  fi
  if [ -n "$value" ]; then
    case "$rc_out$rc_err" in *"$value"*) p="$p the output holds the variable's value;" ;; esac
  fi
  [ -z "$p" ] || fail "$label —$p"
}

# Controls first: what does not set one of the seven names still launches.
for form in $S1252_FORMS; do
  s1252_files "$form"
  [ "$form" = routed ] || rm -f "$RC/codexhome/config.toml"
  crl_launch_ok "S1252/$form/control/no-file" --ephemeral p
  [ "$form" != routed ] || [ "$rc_probe_calls" -ge 1 ] || fail "S1252/routed/control — the probe did not run, so the launch was not routed"

  s1252_files "$form"
  s1252_dotenv "$RC/codexhome" "# GH_TOKEN=x
GH_TOKEN_X=x
XGH_TOKEN=x
OPENAI_API_KEY=x"
  benign="# shell_environment_policy.set.GH_TOKEN = \"x\"
[shell_environment_policy]
exclude = [\"GH_TOKEN\", \"ANTHROPIC_API_KEY\"]
[shell_environment_policy.set]
FOO = \"GH_TOKEN\"
GH_TOKEN_X = \"x\"
OPENAI_API_KEY = \"x\"
[profiles.other.shell_environment_policy.set]
CODEX_API_KEY = \"x\""
  s1252_toml "$RC/codexhome/config.toml" end "$benign"
  s1252_toml "$CRL_CLONE/.codex/config.toml" end "$benign"
  crl_launch_ok "S1252/$form/control/other-keys" --ephemeral p

  # CODEX_HOME is set, so Codex does not read $HOME/.codex.
  s1252_files "$form"
  s1252_dotenv "$RC/home/.codex" "GH_TOKEN=x"
  crl_launch_ok "S1252/$form/control/other-home" --ephemeral p
done

# Every one of the seven names, in every routing form, in each of the three files.
for form in $S1252_FORMS; do
  for name in $CRL_TOKENS; do
    v="s1252-value-$name"
    set_table="[shell_environment_policy.set]
$name = \"$v\""
    s1252_files "$form"
    s1252_dotenv "$RC/codexhome" "$name=$v"
    s1252_refuses "S1252/$form/.env/$name" codexhome/.env "$name" "$v"
    s1252_files "$form"
    s1252_toml "$RC/codexhome/config.toml" end "$set_table"
    s1252_refuses "S1252/$form/config.toml/$name" codexhome/config.toml "$name" "$v"
    s1252_files "$form"
    s1252_toml "$CRL_CLONE/.codex/config.toml" end "$set_table"
    s1252_refuses "S1252/$form/clone-config/$name" .codex/config.toml "$name" "$v"
  done
done

# The other spellings, in the routed form and in a form with no adoption answer.
v=s1252-value-shape
nbsp="$(printf '\302\240')"
for form in routed not-yes-absent; do
  # .env: A61's line grammar.
  s1252_files "$form"
  s1252_dotenv "$RC/codexhome" "GH_TOKEN="
  s1252_refuses "S1252/$form/.env/empty-value" codexhome/.env GH_TOKEN ""
  s1252_files "$form"
  s1252_dotenv "$RC/codexhome" "export GH_TOKEN = \"$v\""
  s1252_refuses "S1252/$form/.env/export" codexhome/.env GH_TOKEN "$v"
  s1252_files "$form"
  s1252_dotenv "$RC/codexhome" "${nbsp}GH_TOKEN=$v"
  s1252_refuses "S1252/$form/.env/unicode-space" codexhome/.env GH_TOKEN "$v"
  s1252_files "$form"
  s1252_dotenv "$RC/codexhome" "export${nbsp}GH_TOKEN=$v"
  s1252_refuses "S1252/$form/.env/export-unicode-space" codexhome/.env GH_TOKEN "$v"
  s1252_files "$form"
  printf '\357\273\277GH_TOKEN=%s\nFOO=1\n' "$v" >"$RC/codexhome/.env"
  s1252_refuses "S1252/$form/.env/byte-order-mark" codexhome/.env GH_TOKEN "$v"
  s1252_files "$form"
  s1252_dotenv "$RC/codexhome" "FOO=2"
  chmod 000 "$RC/codexhome/.env"
  s1252_refuses "S1252/$form/.env/unreadable" codexhome/.env "" ""
  # CODEX_HOME unset: the default home is $HOME/.codex.
  s1252_files "$form"
  rc_env_del CODEX_HOME
  mkdir -p "$RC/home/.codex"
  cp "$RC/codexhome/config.toml" "$RC/home/.codex/config.toml"
  s1252_dotenv "$RC/home/.codex" "GH_TOKEN=$v"
  s1252_refuses "S1252/$form/.env/default-home" home/.codex/.env GH_TOKEN "$v"
  s1252_files "$form"
  rc_env_del CODEX_HOME
  mkdir -p "$RC/home/.codex"
  cp "$RC/codexhome/config.toml" "$RC/home/.codex/config.toml"
  s1252_toml "$RC/home/.codex/config.toml" end "[shell_environment_policy.set]
GH_TOKEN = \"$v\""
  s1252_refuses "S1252/$form/config.toml/default-home" home/.codex/config.toml GH_TOKEN "$v"

  # config.toml and the clone's file: every TOML form of the same key.
  for where in user clone; do
    for shape in dotted-top dotted-in-table inline-top inline-in-table quoted-key empty-value profile-table profile-dotted unparsable unreadable; do
      s1252_files "$form"
      if [ "$where" = user ]; then
        f="$RC/codexhome/config.toml"
        named=codexhome/config.toml
      else
        f="$CRL_CLONE/.codex/config.toml"
        named=.codex/config.toml
      fi
      name=GH_TOKEN
      value="$v"
      case "$shape" in
        dotted-top) s1252_toml "$f" top "shell_environment_policy.set.GH_TOKEN = \"$v\"" ;;
        dotted-in-table) s1252_toml "$f" end "[shell_environment_policy]
set.GH_TOKEN = \"$v\"" ;;
        inline-top) s1252_toml "$f" top "shell_environment_policy = { set = { GH_TOKEN = \"$v\" } }" ;;
        inline-in-table) s1252_toml "$f" end "[shell_environment_policy]
set = { FOO = \"1\", GH_TOKEN = \"$v\" }" ;;
        quoted-key) s1252_toml "$f" end "[shell_environment_policy.set]
\"GH_TOKEN\" = \"$v\"" ;;
        empty-value) s1252_toml "$f" end "[shell_environment_policy.set]
GH_TOKEN = \"\""
          value="" ;;
        profile-table) s1252_toml "$f" end "[profiles.other.shell_environment_policy.set]
GH_TOKEN = \"$v\"" ;;
        profile-dotted) s1252_toml "$f" end "[profiles.other]
shell_environment_policy.set.GH_TOKEN = \"$v\"" ;;
        unparsable) s1252_toml "$f" end "[shell_environment_policy.set
GH_TOKEN = \"$v\""
          name="" ;;
        unreadable) s1252_toml "$f" end "# nothing"
          chmod 000 "$f"
          name="" value="" ;;
      esac
      s1252_refuses "S1252/$form/$where-config/$shape" "$named" "$name" "$value"
    done
  done
done
rm -rf "$RC/home/.codex" "$CRL_CLONE/.codex" "$RC/codexhome/.env"

test_done

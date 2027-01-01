#!/usr/bin/env bash
# Launch a process Codex role from an isolated clone, granting only its Git
# metadata directory. Routing remains the responsibility of route-child.sh.
# After the child exits, the clone's executable Git metadata is compared with
# a snapshot taken before the launch; drift exits 97 (A87, D860-3 F1-B).

set -euo pipefail

refuse() { printf 'codex-role-launch: %s\n' "$1" >&2; exit 2; }

# The GitHub, Anthropic and Claude credential variables a role child never gets
# (#1035), held once: the removal below and both Codex-file checks use this list.
TOKEN_VARS='GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN GITHUB_ENTERPRISE_TOKEN ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN CLAUDE_CODE_OAUTH_TOKEN'

[[ $# -ge 3 && $1 == -- ]] || refuse 'usage: codex-role-launch.sh -- codex exec [args...]'
shift
codex=$1
[[ ${codex##*/} == codex && $2 == exec ]] || refuse 'expected codex exec'
command -v "$codex" >/dev/null 2>&1 || refuse 'Codex executable not found'
shift 2

# Git can redirect metadata and hooks through inherited environment. Reject
# those values before asking Git where the current checkout lives.
for name in GIT_DIR GIT_COMMON_DIR GIT_WORK_TREE GIT_INDEX_FILE \
  GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_CONFIG \
  GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM \
  GIT_TEMPLATE_DIR; do
  [[ ! ${!name+x} ]] || refuse "Git environment redirection: $name"
done
while IFS='=' read -r name _; do
  case $name in GIT_CONFIG_KEY_*|GIT_CONFIG_VALUE_*) refuse "Git environment redirection: $name";; esac
done < <(env)

[[ -d .git && ! -L .git ]] || refuse 'an isolated clone with a real .git directory is required; linked worktrees are refused'
root=$(pwd -P) || refuse 'cannot resolve checkout root'
git_root=$(git rev-parse --show-toplevel 2>/dev/null) || refuse 'not a Git checkout'
git_root=$(cd "$git_root" && pwd -P) || refuse 'cannot resolve Git top level'
[[ $root == "$git_root" ]] || refuse 'launch from the clone top level'
git_dir=$(git rev-parse --path-format=absolute --git-dir 2>/dev/null) || refuse 'cannot resolve Git directory'
common_dir=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || refuse 'cannot resolve common Git directory'
git_dir=$(cd "$git_dir" && pwd -P) || refuse 'cannot canonicalize Git directory'
common_dir=$(cd "$common_dir" && pwd -P) || refuse 'cannot canonicalize common Git directory'
clone_git=$(cd .git && pwd -P) || refuse 'cannot canonicalize clone .git'
[[ $git_dir == "$clone_git" && $common_dir == "$clone_git" ]] || refuse 'Git directories do not match this isolated clone; linked worktrees are refused'

hooks=$(git config --path --get core.hooksPath 2>/dev/null || true)
if [[ -n $hooks ]]; then
  case $hooks in /*) hooks_path=$hooks;; *) hooks_path=$root/$hooks;; esac
  hooks_path=$(python3 -I -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$hooks_path") || refuse 'cannot resolve hooks path'
  case $hooks_path in "$root"|"$root"/*) ;; *) refuse 'core.hooksPath resolves outside the clone';; esac
fi

# Options stop at a lone --; following words are prompt content. Refuse every
# option that can widen roots or network, change the working root, the
# sandbox or the approval route, or lower hook trust (A87 classification for
# codex-cli 0.166.0), and the subcommand words. An option that selects a Codex
# profile or provider or skips the user config is refused here in every project,
# because route-child.sh checks nothing without the routing answer (#1035, A107
# addendum 6, amendment 2). -c/--config is an allowlist; the provider, profile
# and base-URL keys are not on it, with or without sub-keys.
args=("$@")
i=0
while (( i < ${#args[@]} )); do
  arg=${args[i]}
  [[ $arg != -- ]] || break
  config=
  case $arg in
    --dangerously-bypass-approvals-and-sandbox|--dangerously-bypass-approvals-and-sandbox=*|--yolo|--yolo=*) # never passed through
      refuse "caller option is not allowed: $arg";;
    --approve-for-me|--approve-for-me=*|--not-so-yolo|--not-so-yolo=*|--dangerously-bypass-hook-trust|--dangerously-bypass-hook-trust=*)
      refuse "caller option is not allowed: $arg";;
    --enable|--enable=*|--disable|--disable=*|--full-auto)
      refuse "caller option is not allowed: $arg";;
    --add-dir|--add-dir=*|-C|-C*|--cd|--cd=*|--worktree|--worktree=*|--search|--search=*)
      refuse "caller option is not allowed: $arg";;
    -p|-p?*|--profile|--profile=*|--oss|--oss=*|--local-provider|--local-provider=*|--ignore-user-config|--ignore-user-config=*)
      option=${arg%%=*} # the value is never printed
      [[ $option != -p?* ]] || option=-p
      refuse "caller option is not allowed: $option (it selects a Codex profile or provider or skips the user config)";;
    resume|fork|review|help)
      refuse "caller subcommand is not allowed: $arg (a prompt of this word goes after --)";;
    -s|--sandbox|-a|--ask-for-approval|-s*|--sandbox=*|-a*|--ask-for-approval=*)
      refuse "caller cannot override sandbox or approval: $arg";;
    -c|--config)
      (( i + 1 < ${#args[@]} )) || refuse "missing value for $arg"
      config=${args[i+1]}
      (( i += 1 ));;
    -c?*) config=${arg#-c};;
    --config=*) config=${arg#--config=};;
  esac
  if [[ $arg == -c* || $arg == --config || $arg == --config=* ]]; then
    key=${config%%=*}
    key=${key//[[:space:]]/}
    case $key in
      model|model_reasoning_effort|model_reasoning_summary|model_verbosity|project_doc_max_bytes) ;;
      *) refuse "caller configuration key is not on the allowlist: $key";;
    esac
  fi
  (( i += 1 ))
done

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P) || refuse 'cannot find the directory of codex-role-launch.sh'

# Codex's own files (#1035, A107 addendum 6, amendment 2). Codex loads
# $CODEX_HOME/.env over the environment it inherits, and sets the variables of
# shell_environment_policy.set in the role's shell commands, so either file
# would give a removed variable back. The launcher starts no child, in every
# routing form and under every adoption answer, when one of them assigns a
# TOKEN_VARS name or exists and cannot be read or parsed. Codex treats an empty
# CODEX_HOME as unset, as ${CODEX_HOME:-...} does. A message names the file and
# the variable, never a value.
#
# The same two config.toml files get a second pass (#1238, A189 D2), after the
# token pass has finished for every file: no child starts from a home or clone
# that configures an MCP server (mcp-servers), or whose profile, or top-level
# connectors key, could undo the two feature switches below (feature-switch).
# Both messages name the file and never a server's name or a value of it.
codex_home=${CODEX_HOME:-${HOME:+$HOME/.codex}}
[[ -n $codex_home ]] || refuse 'neither CODEX_HOME nor HOME is set, so the Codex files cannot be checked'
checked=0
problem=$(python3 -I -B - "$script_dir/lib/codex-home.py" "$TOKEN_VARS" \
  "$codex_home/.env" "$codex_home/config.toml" "$root/.codex/config.toml" <<'PY'
import importlib.util, os, re, sys

names, dotenv, configs = sys.argv[2].split(), sys.argv[3], sys.argv[4:]
try:
    spec = importlib.util.spec_from_file_location("codex_home", sys.argv[1])
    codex_home = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(codex_home)
except Exception:
    sys.exit(3)

def stop(message):
    print(message)
    sys.exit(1)

def unescaped(key):
    # A quoted key written with a unicode escape reads as the name Codex reads.
    def decode(match):
        point = int(match.group(1) or match.group(2) or match.group(3), 16)
        return chr(point) if point <= 0x10FFFF else match.group(0)
    return re.sub(r"\\(?:u([0-9A-Fa-f]{4})|U([0-9A-Fa-f]{8})|x([0-9A-Fa-f]{2}))", decode, key)

def under(node, name):
    if not isinstance(node, dict):
        return []
    return [value for key, value in node.items() if unescaped(key) == name]

if os.path.lexists(dotenv):
    try:
        assigned = list(codex_home.dotenv_names(dotenv))
    except OSError as error:
        stop("%s exists but cannot be read (%s), so the launcher cannot tell whether it sets a removed token variable"
             % (dotenv, error.strerror))
    for name in assigned:
        if name in names:
            stop("%s sets %s, which Codex would load after the launcher removed it" % (dotenv, name))

loaded = []
for path in configs:
    if not os.path.lexists(path):
        continue
    try:
        with open(path, encoding="utf-8") as handle:
            data = codex_home.parse(handle.read())
    except (OSError, UnicodeDecodeError) as error:
        stop("%s cannot be read (%s), so the launcher cannot tell whether it sets a removed token variable"
             % (path, getattr(error, "strerror", None) or "not UTF-8 text"))
    except (codex_home.TomlError, RecursionError):
        stop("%s cannot be parsed, so the launcher cannot tell whether it sets a removed token variable" % path)
    tables = [data]
    for profiles in under(data, "profiles"):
        if isinstance(profiles, dict):
            tables += profiles.values()
    loaded.append((path, tables))
    for table in tables:
        for policy in under(table, "shell_environment_policy"):
            for variables in under(policy, "set"):
                if isinstance(variables, dict):
                    for key in variables:
                        if unescaped(key) in names:
                            stop("%s sets %s in shell_environment_policy.set, which would put it back into the shell of the role"
                                 % (path, unescaped(key)))

def stop_own(code, path, problem, what, needs):
    branch = ", and %s is in the branch" % what if path == configs[-1] else ""
    print("%s: %s %s%s; %s (docs/codex-role-launch.md, section \"The role home\")" % (code, path, problem, branch, needs))
    sys.exit(4)

for path, tables in loaded:
    # tables[0] is the top level, the rest are the profiles, selected or not.
    for number, table in enumerate(tables):
        for servers in under(table, "mcp_servers"):
            if not isinstance(servers, dict) or servers:
                stop_own("mcp-servers", path, "configures an MCP server (an mcp_servers entry)", "the entry",
                         "Codex roles need a dedicated Codex home without MCP servers")
        for features in under(table, "features"):
            # At top level the launch's own -c settings override apps and plugins.
            for name in ("apps", "plugins", "connectors") if number else ("connectors",):
                if any(value != "false" for value in under(features, name)):
                    stop_own("feature-switch", path,
                             "has a profile or connectors setting that could turn apps or plugins back on",
                             "the setting", "Codex roles need a dedicated Codex home without such a setting")
PY
) || checked=$?
case $checked in
  0) ;;
  1) refuse "$problem; remove the setting, or make the file readable and valid";;
  4) refuse "$problem";; # no "remove the setting": that would invite an edit of ~/.codex
  *) refuse "the Codex files could not be checked (checker exit status $checked)";;
esac

# The sandbox excludes /tmp and $TMPDIR as writable roots (role clones live
# under /tmp), so the child gets a private temporary directory inside the
# granted .git. It is never deleted here; it goes away with the clone.
role_tmp=$clone_git/codex-role-tmp
[[ ! -L $role_tmp ]] || refuse "role temporary directory is a symlink: $role_tmp"
if [[ -e $role_tmp ]]; then
  [[ -d $role_tmp ]] || refuse "role temporary path is not a directory: $role_tmp"
else
  mkdir -m 700 "$role_tmp" || refuse "cannot create role temporary directory: $role_tmp"
fi
[[ $(cd "$role_tmp" && pwd -P) == "$role_tmp" ]] || refuse "role temporary directory is not canonical: $role_tmp"
chmod 700 "$role_tmp" || refuse "cannot restrict role temporary directory: $role_tmp"
export TMPDIR=$role_tmp

# git_snapshot [<previous snapshot>]: the state of the clone's executable Git
# metadata, read from files only (git would run what a role planted):
# .git/config bytes; config.worktree, commondir and worktrees; every
# .git/hooks entry's type, link target and content hash (read through a
# link). Without an argument it prints the snapshot as JSON; with one it
# prints each path whose state differs from it.
git_snapshot() {
  python3 -I - "$clone_git" "$@" <<'SNAPSHOT'
import hashlib, json, os, stat, sys
g = sys.argv[1]
def digest(p):
    try:
        with open(p, "rb") as f:
            return hashlib.sha256(f.read()).hexdigest()
    except OSError as e:
        return "unreadable:%s" % e.errno
def state(p, content=True):
    try:
        st = os.lstat(p)
    except FileNotFoundError:
        return "absent"
    if stat.S_ISLNK(st.st_mode):
        link = "link:" + os.readlink(p)
        return link + " " + digest(p) if content else link
    if stat.S_ISDIR(st.st_mode):
        return "dir"
    return "file " + digest(p) if content else "file"
snap = {p: state(os.path.join(g, p)) for p in ("config", "config.worktree", "commondir", "worktrees")}
hooks = os.path.join(g, "hooks")
snap["hooks"] = state(hooks, content=False)
if os.path.isdir(hooks):
    for n in os.listdir(hooks):
        snap["hooks/" + n] = state(os.path.join(hooks, n))
if len(sys.argv) > 2:
    before = json.loads(sys.argv[2])
    for p in sorted(set(before) | set(snap)):
        if before.get(p, "absent") != snap.get(p, "absent"):
            print(os.path.join(g, p))
else:
    print(json.dumps(snap, sort_keys=True))
SNAPSHOT
}
snapshot=$(git_snapshot) || refuse 'cannot snapshot the clone Git metadata'

# The inserted set (A87): rules are ignored because an exec-policy allow rule
# runs a command outside the sandbox. The child runs in the background so the
# check can follow it. The explicit stdin keeps the caller's (a background job
# would get /dev/null). perl restores the default INT disposition, which bash
# sets to ignored in a background job of a non-interactive shell, so a
# forwarded INT takes effect. perl also sets SHLVL to this shell's level minus
# one, the value this shell's own top-level exec would pass (as a direct run's
# exec does). Whether bash decrements SHLVL on an exec inside a ( ) subshell
# differs between bash versions, so that value is set here, not inherited.
# The child, and only the child, loses the TOKEN_VARS variables;
# OPENAI_API_KEY, CODEX_API_KEY and SSH_AUTH_SOCK stay, because they may be
# Codex's own login or commit signing. The four last -c settings turn off the
# network, web search, apps (account connectors) and plugins over the user's
# config.toml, and the allowlist above keeps the caller from setting any of them
# back (#1035, #1238). MCP servers get no such setting: -c merges with the
# configured table and removes nothing, so the check above refuses them.
# shellcheck disable=SC2086 # TOKEN_VARS is split into names on purpose
( unset $TOKEN_VARS
  exec perl -e '$SIG{INT} = "DEFAULT"; $ENV{SHLVL} = shift; exec { $ARGV[0] } @ARGV or die "codex-role-launch: cannot run $ARGV[0]: $!\n"' \
  "$((SHLVL - 1))" "$script_dir/route-child.sh" codex -- "$codex" exec \
  -s workspace-write -c 'approval_policy="never"' --ignore-rules \
  -c 'sandbox_workspace_write.exclude_slash_tmp=true' \
  -c 'sandbox_workspace_write.exclude_tmpdir_env_var=true' \
  -c 'sandbox_workspace_write.network_access=false' \
  -c 'web_search="disabled"' \
  -c 'features.apps=false' \
  -c 'features.plugins=false' \
  --add-dir "$clone_git" "${args[@]}" ) <&0 &
child=$!
forwarded=0
for sig in INT TERM HUP; do
  # shellcheck disable=SC2064 # the child PID is fixed from here on
  trap "forwarded=1; kill -$sig $child 2>/dev/null || true" "$sig"
done
# A forwarded signal interrupts wait; wait again for the child's own status
# (128+n when it dies by signal n). When the trap ran after a completed wait,
# the child is already reaped and the next wait returns 127.
status=
while :; do
  forwarded=0
  rc=0
  wait "$child" || rc=$?
  [[ $rc == 127 && -n $status ]] && break
  status=$rc
  (( forwarded )) || break
done
trap - INT TERM HUP

# Drift wins over the child's status. Nothing is changed or removed here: on
# drift the orchestrator removes the clone without fetching from it.
drift=$(git_snapshot "$snapshot") || {
  printf 'codex-role-launch: drift: %s (the integrity check could not read it)\n' "$clone_git" >&2
  exit 97
}
if [[ -n $drift ]]; then
  while IFS= read -r path; do
    printf 'codex-role-launch: drift: %s\n' "$path" >&2
  done <<<"$drift"
  exit 97
fi
exit "$status"

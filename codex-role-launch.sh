#!/usr/bin/env bash
# Launch a process Codex role from an isolated clone, granting only its Git
# metadata directory. Routing remains the responsibility of route-child.sh.
# After the child exits, the clone's executable Git metadata is compared with
# a snapshot taken before the launch; drift exits 97 (A87, D860-3 F1-B).

set -euo pipefail

refuse() { printf 'codex-role-launch: %s\n' "$1" >&2; exit 2; }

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
# codex-cli 0.166.0), and the subcommand words. -c/--config is an allowlist;
# F75's own selection keys pass through to route-child.sh, which refuses them.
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
      model_provider|model_providers|profile|profiles|openai_base_url|chatgpt_base_url) ;;
      model_provider.*|model_providers.*|profile.*|profiles.*|openai_base_url.*|chatgpt_base_url.*) ;;
      *) refuse "caller configuration key is not on the allowlist: $key";;
    esac
  fi
  (( i += 1 ))
done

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
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# The child, and only the child, loses the GitHub and Claude credential
# variables; OPENAI_API_KEY, CODEX_API_KEY and SSH_AUTH_SOCK stay, because they
# may be Codex's own login or commit signing. The three last -c settings turn
# off the network, web search and MCP servers over the user's config.toml, and
# the allowlist above keeps the caller from setting any of them back (#1035).
( unset GH_TOKEN GITHUB_TOKEN GH_ENTERPRISE_TOKEN GITHUB_ENTERPRISE_TOKEN \
    ANTHROPIC_API_KEY ANTHROPIC_AUTH_TOKEN CLAUDE_CODE_OAUTH_TOKEN
  exec perl -e '$SIG{INT} = "DEFAULT"; $ENV{SHLVL} = shift; exec { $ARGV[0] } @ARGV or die "codex-role-launch: cannot run $ARGV[0]: $!\n"' \
  "$((SHLVL - 1))" "$script_dir/route-child.sh" codex -- "$codex" exec \
  -s workspace-write -c 'approval_policy="never"' --ignore-rules \
  -c 'sandbox_workspace_write.exclude_slash_tmp=true' \
  -c 'sandbox_workspace_write.exclude_tmpdir_env_var=true' \
  -c 'sandbox_workspace_write.network_access=false' \
  -c 'web_search="disabled"' \
  -c 'mcp_servers={}' \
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

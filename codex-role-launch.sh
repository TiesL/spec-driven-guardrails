#!/usr/bin/env bash
# Launch a process Codex role from an isolated clone, granting only its Git
# metadata directory. Routing remains the responsibility of route-child.sh.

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

# Options stop at a lone --; following words are prompt content. Be strict
# about options that can replace the fixed sandbox/approval or add roots.
args=("$@")
i=0
while (( i < ${#args[@]} )); do
  arg=${args[i]}
  [[ $arg != -- ]] || break
  case $arg in
    --add-dir|--add-dir=*|-C|-C*|--cd|--cd=*|--worktree|--worktree=*|--full-auto|--dangerously-bypass-approvals-and-sandbox|--dangerously-bypass-approvals-and-sandbox=*)
      refuse "caller option is not allowed: $arg";;
    -s|--sandbox|-a|--ask-for-approval)
      refuse "caller cannot override sandbox or approval: $arg";;
    -s*|--sandbox=*|-a*|--ask-for-approval=*)
      refuse "caller cannot override sandbox or approval: $arg";;
    -c|--config)
      (( i + 1 < ${#args[@]} )) || refuse "missing value for $arg"
      config=${args[i+1]}
      (( i += 1 ));;
    -c?*|--config=*)
      config=${arg#-c}
      [[ $arg != --config=* ]] || config=${arg#--config=}
      ;;
    *) config=;;
  esac
  if [[ -n $config ]]; then
    key=${config%%=*}
    key=${key//[[:space:]]/}
    case $key in
      approval_policy|sandbox|sandbox_mode|sandbox_permissions|sandbox_workspace_write|sandbox_workspace_write.*|*network_access*|*writable_roots*)
        refuse "caller configuration is not allowed: $key";;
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

# The inserted set (A87): rules are ignored because an exec-policy allow rule
# runs a command outside the sandbox.
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
exec "$script_dir/route-child.sh" codex -- "$codex" exec \
  -s workspace-write -c 'approval_policy="never"' --ignore-rules \
  -c 'sandbox_workspace_write.exclude_slash_tmp=true' \
  -c 'sandbox_workspace_write.exclude_tmpdir_env_var=true' \
  --add-dir "$clone_git" "${args[@]}"

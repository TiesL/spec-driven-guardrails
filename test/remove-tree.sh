#!/usr/bin/env bash
# test/remove-tree.sh — the test harness's rules for its temporary files (#1160, A143 E5 and amendment 5): where they
# may lie, and how a tree of them is removed. Source, don't execute: test/run.sh and test/lib.sh source it, and
# sourcing it only defines functions. Bash 3.2-compatible.

# remove_tree <path>: removes <path>, also when directories in it lack u+rwx. Only real directories get a mode change,
# never a link or a file: chmod follows a link that it gets as its argument, and a file may be a hard link to one
# outside the tree. What cannot be removed keeps the last rm's message and status.
remove_tree() {
  rm -rf "$1" 2>/dev/null
  if [ ! -e "$1" ] && [ ! -L "$1" ]; then return 0; fi
  if [ -d "$1" ] && [ ! -L "$1" ]; then
    chmod u+rwx "$1" 2>/dev/null
    find "$1" -type d -exec chmod u+rwx {} \; 2>/dev/null
  fi
  rm -rf "$1"
}

# _tmp_in_repo <dir>: whether <dir>, resolved, or a directory above it holds a .git entry or is itself a git directory
# (HEAD, objects and refs: a bare repository). A path that cannot be entered counts as outside.
_tmp_in_repo() {
  local dir
  dir="$(cd "$1" >/dev/null 2>&1 && pwd -P)" || return 1
  while :; do
    if [ -e "$dir/.git" ] || [ -L "$dir/.git" ]; then return 0; fi
    if [ -e "$dir/HEAD" ] && [ -d "$dir/objects" ] && [ -d "$dir/refs" ]; then return 0; fi
    if [ "$dir" = / ]; then return 1; fi
    dir="${dir%/*}"
    dir="${dir:-/}"
  done
}

# tmp_outside_repos: exports as TMPDIR, as given, the first of $TMPDIR, the user's temporary directory on macOS and
# /tmp that is set and not inside a git repository. Status 1 with a message when none is, so that the harness never
# falls back into a repository.
tmp_outside_repos() {
  local dir
  for dir in "${TMPDIR:-}" "$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null)" /tmp; do
    if [ -n "$dir" ] && ! _tmp_in_repo "$dir"; then
      export TMPDIR="$dir"
      return 0
    fi
  done
  echo "test harness: no temporary directory outside a git repository (tried TMPDIR, the user's and /tmp)" >&2
  return 1
}

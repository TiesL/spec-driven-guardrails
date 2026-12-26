#!/usr/bin/env bash
# test/remove-tree.sh — the one rule that removes a tree of the test harness (#1160, A143 E5). Source, don't execute:
# test/run.sh and test/lib.sh source it, and sourcing it only defines the function. Bash 3.2-compatible.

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

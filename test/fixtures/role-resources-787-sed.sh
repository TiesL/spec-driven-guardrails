#!/usr/bin/env bash
# #787 fake sed (A68 Addendum 2, amendment 2, E1/E3): runs the real sed, except RR_SED_MODE=wtparse: for the
# worktree-entry program `s/^worktree //p` it prints the first entry only and exits 2 (a parser that fails part-way).
# Any other value, or none: pass-through.
if [ "${RR_SED_MODE:-}" = wtparse ]; then
  for a in "$@"; do
    case "$a" in
      's/^worktree //p') "$RR_REAL_SED" "$@" | head -n 1; exit 2 ;;
    esac
  done
fi
exec "$RR_REAL_SED" "$@"

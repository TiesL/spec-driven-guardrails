#!/usr/bin/env bash
# #787 fake grep (A68 Addendum 2, amendment 2, E3): runs the real grep, except RR_GREP_MODE=log: for the
# extraction of `^resource: ` lines it prints the first match only and exits 2 (a partial result, then a failure).
# When nothing matches it keeps the real status (1). Any other value, or none: pass-through.
if [ "${RR_GREP_MODE:-}" = log ]; then
  for a in "$@"; do
    case "$a" in
      '^resource: ')
        o="$("$RR_REAL_GREP" "$@")"; s=$?
        [ "$s" = 0 ] || exit "$s"
        printf '%s\n' "$o" | head -n 1; exit 2 ;;
    esac
  done
fi
exec "$RR_REAL_GREP" "$@"

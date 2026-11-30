#!/usr/bin/env bash
# #787 fake awk (A68 Addendum 2, amendment 1, C2): runs the real awk, except in one failing mode that
# exits 2 with no output. RR_AWK_MODE:
#   words-record  the record-key grammar check (-v allowed= with the key "kind")
#   words-disp    the disposition-key grammar check (-v allowed= with the key "disposition")
#   open-pr       the open-PR lookup (a program that tests $2=="open")
# Any other value, or none: pass-through. Only the reporter's own awk calls run through it.
mode="${RR_AWK_MODE:-}"
if [ -n "$mode" ]; then
  for a in "$@"; do
    case "$mode:$a" in
      words-record:allowed=*" kind "*|words-disp:allowed=*" disposition "*) exit 2 ;;
      open-pr:*'$2=="open"'*) exit 2 ;;
    esac
  done
fi
exec "$RR_REAL_AWK" "$@"

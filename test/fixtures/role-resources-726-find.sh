#!/usr/bin/env bash
# #787 fake find: logs argv, runs the real find, and exits 1 when RR_FIND_MODE=fail
# (output is printed first: a search that fails after partial output). Otherwise
# it never changes behavior. Only the reporter's lock search runs through it.
printf '%s\n' "$*" >> "$RR726_FIXTURE/find-calls.txt"
"$RR_REAL_FIND" "$@"; rc=$?
[ "${RR_FIND_MODE:-pass}" = fail ] && exit 1
exit "$rc"

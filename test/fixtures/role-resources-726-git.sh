#!/usr/bin/env bash
# #726 git shim: logs argv, then runs the real git. Never changes behavior.
printf '%s\n' "$*" >> "$RR726_FIXTURE/git-calls.txt"
exec "$RR_REAL_GIT" "$@"

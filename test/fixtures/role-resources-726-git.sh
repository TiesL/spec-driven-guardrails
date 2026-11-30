#!/usr/bin/env bash
# #726 git shim: logs argv, then runs the real git. RR_GIT_MODE=wtfail (#787): `worktree list` exits 1
# with no output; every other command runs the real git unchanged.
printf '%s\n' "$*" >> "$RR726_FIXTURE/git-calls.txt"
if [ "${RR_GIT_MODE:-}" = wtfail ]; then
  case " $* " in *" worktree list "*) echo "git: fixture failure" >&2; exit 1 ;; esac
fi
exec "$RR_REAL_GIT" "$@"

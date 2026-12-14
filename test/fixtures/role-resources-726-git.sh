#!/usr/bin/env bash
# #726 git shim: logs argv, then runs the real git. RR_GIT_MODE (#787; every other command runs the real git unchanged):
#   wtfail    `worktree list` exits 1 with no output
#   wtpartial `worktree list` prints only its first entry, then exits 1 (a partial list)
#   reffail   `for-each-ref` exits 1 with no output
#   viewfail  (#1065, A108 addendum 2) every call that names a git directory other than by -C (a --git-dir option in
#             either spelling, or a GIT_DIR in the environment) exits 1 with no output: the reporter's view of a role
#             clone is the only caller that does so, so each of its reads fails
printf '%s\n' "$*" >> "$RR726_FIXTURE/git-calls.txt"
# #1065, A108 addendum 3 (rule T): the context of every call, for the witness that git runs only in the reporter's own
# repository: working directory (physical), GIT_DIR and GIT_WORK_TREE of the environment, then the arguments. One line a call.
printf '%s\t%s\t%s\t%s\n' "$(pwd -P)" "${GIT_DIR:-}" "${GIT_WORK_TREE:-}" "$*" >> "$RR726_FIXTURE/git-ctx.txt"
case "${RR_GIT_MODE:-}" in
  wtfail) case " $* " in *" worktree list "*) echo "git: fixture failure" >&2; exit 1 ;; esac ;;
  wtpartial) case " $* " in *" worktree list "*) "$RR_REAL_GIT" "$@" | tr '\0' '\n' | head -n 1; exit 1 ;; esac ;;
  reffail) case " $* " in *" for-each-ref "*) echo "git: fixture failure" >&2; exit 1 ;; esac ;;
  viewfail)
    if [ -n "${GIT_DIR:-}" ]; then echo "git: fixture failure" >&2; exit 1; fi
    case " $* " in *" --git-dir="* | *" --git-dir "*) echo "git: fixture failure" >&2; exit 1 ;; esac ;;
esac
exec "$RR_REAL_GIT" "$@"

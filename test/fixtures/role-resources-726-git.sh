#!/usr/bin/env bash
# #726 git shim: logs argv, then runs the real git. RR_GIT_MODE (#787; every other command runs the real git unchanged):
#   wtfail    `worktree list` exits 1 with no output
#   wtpartial `worktree list` prints only its first entry, then exits 1 (a partial list)
#   reffail   `for-each-ref` exits 1 with no output
#   pathfail  (#1065, A108 addendum 9) every call that reads the repository at RR_FAIL_PATH, or below it, exits 1 with no output. A call reads it when its
#             physical working directory, its last -C, its --work-tree (either spelling) or its GIT_WORK_TREE is that path or lies under it, so the mode
#             acts the same whatever way the reporter reaches the repository (in place, by -C, or through a work tree named on the command line)
#   statusfail (#1065, A108 addendum 9, falsifier 78) a `status` call that reads the repository at RR_FAIL_PATH (as above) ends with status RR_STATUS_RC
#             (default 128) and nothing on standard output: the owner's git fails, and no other call and no other repository is touched
#   inventory (#1065, A108 addendum 8 amendment 6 J50, addendum 9 J55) acts on the call that asks git for the names of its repository-local variables, `rev-parse
#             --local-env-vars` (both words among the arguments, in that order, whatever else precedes them), and on no other call. It is the
#             one call that J47 point 1 makes before any repository is read; the case counts it in git-ctx.txt like every call. RR_INV_ACTION says what
#             the call does:
#               extra=<NAME>  git runs and ends as it does, then one more line is printed after its own: <NAME> (a valid name that this git does not list)
#               bad=<text>    the same, with <text> as the one more line (a record that is no variable name)
#               nul=<A>|<B>   the same, with the bytes A, one NUL and B, then a newline, as the one more record (J55: a name that holds a NUL byte, which a
#                             shell's command substitution drops, so that A and B join into one valid-looking name)
#               fail          git is not run: it prints nothing on standard output and ends with status 1
#               failout       git runs, and its own list is printed, then the call ends with status 1 (a list that is not whole)
#               empty         git is not run: it prints nothing and ends with status 0
#             A call that names no action runs the real git unchanged, as does every other call in this mode.
#   swapafter (#1065, A108 addendum 9 amendment 2, S1113 arm L) the first call that reads the repository at RR_SWAP_DIR (as pathfail judges it) runs the real git and ends with
#             its status; just after it, the directory at RR_SWAP_DIR is moved to RR_SWAP_ASIDE and a link to RR_SWAP_TO takes its place, and the file RR_SWAP_MARK says `swapped`
#             (or `failed` when the move or the link could not be made). Every later call, whether it enters the old place or the new one, runs the real git unchanged. The mode
#             replaces a directory whose evidence is being read: the reporter has verified it once, and an in-folder call that enters it again by path meets the replacement.
#             Only absolute paths of mv and ln are used here, never the reporter's PATH.
# RR_GIT_VERSION (#1065, A108 addendum 9 "Reporter and eligibility" point 4, Review round 15), independent of RR_GIT_MODE: when set, the call `git version` (that one word, nothing
# else) prints `git version $RR_GIT_VERSION` and ends with status 0 instead of asking the real git. Nothing else changes: the reporter decides whether the installed git honours
# GIT_NO_LAZY_FETCH (2.44 and later) from that one answer, so a case can show what it does with an older git (2.43.0) or a newer one (2.44.0) on any machine.
# Every call is logged first, before any mode is looked at: git-calls.txt (the arguments), git-ctx.txt (physical working directory, GIT_DIR, GIT_WORK_TREE,
# arguments) and git-env.txt (physical working directory, the arguments, then the variables that decide what configuration, index lock and lazy fetch the
# real git uses; a variable that is not set shows as <unset>). Built-ins only: the shim must not run another tool of the reporter's PATH.
printf '%s\n' "$*" >> "$RR726_FIXTURE/git-calls.txt"
printf '%s\t%s\t%s\t%s\n' "$(pwd -P)" "${GIT_DIR:-}" "${GIT_WORK_TREE:-}" "$*" >> "$RR726_FIXTURE/git-ctx.txt"
printf '%s\t%s\tGIT_CONFIG_GLOBAL=%s\tGIT_CONFIG_SYSTEM=%s\tGIT_CONFIG_NOSYSTEM=%s\tGIT_ATTR_NOSYSTEM=%s\tGIT_CONFIG_COUNT=%s\tGIT_CONFIG_PARAMETERS=%s\tGIT_CONFIG=%s\tGIT_NO_LAZY_FETCH=%s\tGIT_OPTIONAL_LOCKS=%s\n' \
  "$(pwd -P)" "$*" "${GIT_CONFIG_GLOBAL-<unset>}" "${GIT_CONFIG_SYSTEM-<unset>}" "${GIT_CONFIG_NOSYSTEM-<unset>}" "${GIT_ATTR_NOSYSTEM-<unset>}" \
  "${GIT_CONFIG_COUNT-<unset>}" "${GIT_CONFIG_PARAMETERS-<unset>}" "${GIT_CONFIG-<unset>}" "${GIT_NO_LAZY_FETCH-<unset>}" "${GIT_OPTIONAL_LOCKS-<unset>}" >> "$RR726_FIXTURE/git-env.txt"
# The repository a call reads: its last -C and its --work-tree (either spelling), beside the physical working directory and GIT_WORK_TREE.
shim_C=""; shim_wt=""; shim_prev=""
for shim_a in "$@"; do
  [ "$shim_prev" != -C ] || shim_C="$shim_a"
  case "$shim_a" in --work-tree=*) shim_wt="${shim_a#--work-tree=}" ;; esac
  [ "$shim_prev" != --work-tree ] || shim_wt="$shim_a"
  shim_prev="$shim_a"
done
if [ "$#" = 1 ] && [ "${1:-}" = version ] && [ -n "${RR_GIT_VERSION:-}" ]; then echo "git version $RR_GIT_VERSION"; exit 0; fi   # the answer of an older or a newer git (see RR_GIT_VERSION)
shim_hit() { # path -> 0 when this call reads the repository at that path or below it (see pathfail)
  local want="${1:-}" c
  [ -n "$want" ] || return 1
  for c in "$(pwd -P)" "${GIT_WORK_TREE:-}" "$shim_C" "$shim_wt"; do
    case "$c" in "$want" | "$want"/*) return 0 ;; esac
  done
  return 1
}
case "${RR_GIT_MODE:-}" in
  wtfail) case " $* " in *" worktree list "*) echo "git: fixture failure" >&2; exit 1 ;; esac ;;
  wtpartial) case " $* " in *" worktree list "*) "$RR_REAL_GIT" "$@" | tr '\0' '\n' | head -n 1; exit 1 ;; esac ;;
  reffail) case " $* " in *" for-each-ref "*) echo "git: fixture failure" >&2; exit 1 ;; esac ;;
  pathfail) if shim_hit "${RR_FAIL_PATH:-}"; then echo "git: fixture failure" >&2; exit 1; fi ;;
  swapafter)
    if [ ! -e "${RR_SWAP_MARK:-/nonexistent}" ] && shim_hit "${RR_SWAP_DIR:-}"; then
      "$RR_REAL_GIT" "$@"; shim_rc=$?
      if /bin/mv "$RR_SWAP_DIR" "$RR_SWAP_ASIDE" && /bin/ln -s "$RR_SWAP_TO" "$RR_SWAP_DIR"; then echo swapped > "$RR_SWAP_MARK"; else echo failed > "$RR_SWAP_MARK"; fi
      exit "$shim_rc"
    fi ;;
  statusfail)
    case " $* " in
      *" status "*) if shim_hit "${RR_FAIL_PATH:-}"; then echo "fatal: fixture failure (status)" >&2; exit "${RR_STATUS_RC:-128}"; fi ;;
    esac ;;
  inventory)   # the call that lists git's repository-local variable names: `rev-parse` and `--local-env-vars` among its arguments (two tests: the words may touch)
    case " $* " in
      *" rev-parse "*)
        case " $* " in
          *" --local-env-vars "*)
            inv_act="${RR_INV_ACTION:-}"
            case "$inv_act" in
              extra=* | bad=*) "$RR_REAL_GIT" "$@" || exit $?; printf '%s\n' "${inv_act#*=}"; exit 0 ;;   # git's own list first, then one more record
              nul=*)   # git's own list first, then one record that holds a NUL byte: <A> NUL <B> and a newline
                inv_rest="${inv_act#nul=}"
                "$RR_REAL_GIT" "$@" || exit $?
                printf '%s\0%s\n' "${inv_rest%%|*}" "${inv_rest#*|}"
                exit 0 ;;
              fail) echo "git: fixture failure" >&2; exit 1 ;;
              failout) "$RR_REAL_GIT" "$@"; exit 1 ;;
              empty) exit 0 ;;
            esac ;;
        esac ;;
    esac ;;
esac
exec "$RR_REAL_GIT" "$@"

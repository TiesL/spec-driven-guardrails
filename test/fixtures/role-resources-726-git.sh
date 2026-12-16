#!/usr/bin/env bash
# #726 git shim: logs argv, then runs the real git. RR_GIT_MODE (#787; every other command runs the real git unchanged):
#   wtfail    `worktree list` exits 1 with no output
#   wtpartial `worktree list` prints only its first entry, then exits 1 (a partial list)
#   reffail   `for-each-ref` exits 1 with no output
#   viewfail  (#1065, A108 addendum 2) every call that names a git directory other than by -C (a --git-dir option in
#             either spelling, or a GIT_DIR in the environment) exits 1 with no output: the reporter's view of a role
#             clone is the only caller that does so, so each of its reads fails
#   scopeglobal (#1065, A108 addendum 4, rule X) a call that asks for the scope of each configuration value (--show-scope) and names a
#             git directory other than by -C (the test of viewfail: the probe of rule X is the only such call) runs the real git and then
#             prints one more value, of scope `global`: a git that still reads a file outside the view
#   scopefail (#1065, A108 addendum 4, rule X) a call that asks for the scope of each configuration value and names a git directory
#             other than by -C exits 1 with no output
#   Both scope modes act on a call on a view only (#1065, A108 addendum 8 J7): every read of the account's values, in the reporter's own
#   checkout, asks for scopes too (J2), and a forged value or a failure there would close the views before the probe is reached.
printf '%s\n' "$*" >> "$RR726_FIXTURE/git-calls.txt"
# #1065, A108 addendum 3 (rule T): the context of every call, for the witness that git runs only in the reporter's own
# repository: working directory (physical), GIT_DIR and GIT_WORK_TREE of the environment, then the arguments. One line a call.
printf '%s\t%s\t%s\t%s\n' "$(pwd -P)" "${GIT_DIR:-}" "${GIT_WORK_TREE:-}" "$*" >> "$RR726_FIXTURE/git-ctx.txt"
# #1065, A108 addendum 4 (rule X): the configuration-source variables of every call, one line a call: the arguments, then the
# seven variables that decide what configuration the real git reads (a variable that is not set shows as <unset>), tab separated.
printf '%s\tGIT_CONFIG_GLOBAL=%s\tGIT_CONFIG_SYSTEM=%s\tGIT_CONFIG_NOSYSTEM=%s\tGIT_ATTR_NOSYSTEM=%s\tGIT_CONFIG_COUNT=%s\tGIT_CONFIG_PARAMETERS=%s\tGIT_CONFIG=%s\n' \
  "$*" "${GIT_CONFIG_GLOBAL-<unset>}" "${GIT_CONFIG_SYSTEM-<unset>}" "${GIT_CONFIG_NOSYSTEM-<unset>}" "${GIT_ATTR_NOSYSTEM-<unset>}" \
  "${GIT_CONFIG_COUNT-<unset>}" "${GIT_CONFIG_PARAMETERS-<unset>}" "${GIT_CONFIG-<unset>}" >> "$RR726_FIXTURE/git-env.txt"
# #1065, A108 addendum 4 (rule U): for a call that names a git directory (--git-dir in either spelling, or GIT_DIR), one line: that
# directory, then what its info entry is when the call is made: absent, link, or dir followed by one :<name> for each entry under it.
# Pure shell builtins only: the shim must not run another tool of the reporter's PATH.
shim_gd=""; shim_prev=""
for shim_a in "$@"; do
  case "$shim_a" in --git-dir=*) shim_gd="${shim_a#--git-dir=}" ;; esac
  [ "$shim_prev" != --git-dir ] || shim_gd="$shim_a"
  shim_prev="$shim_a"
done
[ -n "$shim_gd" ] || shim_gd="${GIT_DIR:-}"
if [ -n "$shim_gd" ]; then
  shim_info=absent
  if [ -L "$shim_gd/info" ]; then shim_info=link
  elif [ -d "$shim_gd/info" ]; then
    shim_info=dir
    for shim_e in "$shim_gd/info"/* "$shim_gd/info"/.[!.]*; do
      { [ -e "$shim_e" ] || [ -L "$shim_e" ]; } || continue
      shim_info="$shim_info:${shim_e##*/}"
    done
  fi
  printf '%s\t%s\n' "$shim_gd" "$shim_info" >> "$RR726_FIXTURE/git-view.txt"
fi
case "${RR_GIT_MODE:-}" in
  wtfail) case " $* " in *" worktree list "*) echo "git: fixture failure" >&2; exit 1 ;; esac ;;
  wtpartial) case " $* " in *" worktree list "*) "$RR_REAL_GIT" "$@" | tr '\0' '\n' | head -n 1; exit 1 ;; esac ;;
  reffail) case " $* " in *" for-each-ref "*) echo "git: fixture failure" >&2; exit 1 ;; esac ;;
  viewfail)
    if [ -n "${GIT_DIR:-}" ]; then echo "git: fixture failure" >&2; exit 1; fi
    case " $* " in *" --git-dir="* | *" --git-dir "*) echo "git: fixture failure" >&2; exit 1 ;; esac ;;
  scopeglobal)
    if [ -n "$shim_gd" ]; then   # a call on a view only (shim_gd: --git-dir in either spelling, or GIT_DIR), as viewfail judges it
      case " $* " in
        *" --show-scope "*)
          "$RR_REAL_GIT" "$@" || exit $?
          case " $* " in
            *" -z "* | *" --null "*) printf 'global\tuser.name\noutside-the-view\0' ;;
            *) printf 'global\tuser.name=outside-the-view\n' ;;
          esac
          exit 0 ;;
      esac
    fi ;;
  scopefail)
    if [ -n "$shim_gd" ]; then case " $* " in *" --show-scope "*) echo "git: fixture failure" >&2; exit 1 ;; esac; fi ;;   # a call on a view only
esac
exec "$RR_REAL_GIT" "$@"

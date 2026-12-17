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
#   capture   (#1065, A108 addendum 8 amendment 1 J14) acts on ONE read of the account's values, after git has run, and on no other call: the
#             call asks for scopes (--show-scope), names no git directory other than by -C (the complement of the selector of the two scope
#             modes: a call on a view names one) and ends with the key RR_CAPTURE_KEY. RR_CAPTURE_ACTION says what is done to the file that
#             takes git's output, <TMPDIR>/role-resources.*/acct.v (the reporter's box; the case-local TMPDIR holds one, and a glob that does
#             not name exactly one file is logged as noglob and nothing is done to any file). Git has run, and ended as it does, in each
#             of the first five: the failure is after it.
#               unlink      the file is removed (the read-open fails, nothing else changes: ENOENT, for every user)
#               dir         the file is removed and a directory stands in its place (the read-open succeeds and the read fails)
#               empty       the file is replaced by an empty regular file (the loop sees the end of the file at once)
#               short       the file is replaced by one record of scope local and no other: local NUL x NUL (no end record)
#               mode        chmod 0200 (the read-open fails for a user that is not root: the world of Review round 8)
#               status=<n>  git is not run: it prints nothing and ends with status <n>
#               label=<w>   git runs, then one more record is written after its own: <w> NUL x NUL
#             Each call that acted adds one line to $RR726_FIXTURE/capture-calls.txt, tab separated: the action, the key, the file (or -), git's
#             status and whether the file held bytes before the action. Built-ins and `command -p` only (the reporter's PATH holds the other
#             fakes), as above. The first lines below are written before any mode is looked at, so every other mode and call is as before.
#   inventory (#1065, A108 addendum 8 amendment 6 J50) acts on the call that asks git for the names of its repository-local variables, `rev-parse
#             --local-env-vars` (both words among the arguments, in that order, whatever else precedes them), and on no other call. It is the
#             one call that J47 point 1 makes before any repository is read; the case counts it in git-ctx.txt like every call. RR_INV_ACTION says what
#             the call does:
#               extra=<NAME>  git runs and ends as it does, then one more line is printed after its own: <NAME> (a valid name that this git does not list)
#               bad=<text>    the same, with <text> as the one more line (a record that is no variable name)
#               fail          git is not run: it prints nothing on standard output and ends with status 1
#               failout       git runs, and its own list is printed, then the call ends with status 1 (a list that is not whole)
#               empty         git is not run: it prints nothing and ends with status 0
#             A call that names no action runs the real git unchanged, as does every other call in this mode.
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
  inventory)   # the call that lists git's repository-local variable names: `rev-parse` and `--local-env-vars` among its arguments (two tests: the words may touch)
    case " $* " in
      *" rev-parse "*)
        case " $* " in
          *" --local-env-vars "*)
            inv_act="${RR_INV_ACTION:-}"
            case "$inv_act" in
              extra=* | bad=*) "$RR_REAL_GIT" "$@" || exit $?; printf '%s\n' "${inv_act#*=}"; exit 0 ;;   # git's own list first, then one more record
              fail) echo "git: fixture failure" >&2; exit 1 ;;
              failout) "$RR_REAL_GIT" "$@"; exit 1 ;;
              empty) exit 0 ;;
            esac ;;
        esac ;;
    esac ;;
  capture)
    if [ -z "$shim_gd" ]; then   # no git directory other than by -C: not a call on a view
      case " $* " in
        *" --show-scope "*)
          cap_key=''
          for cap_a in "$@"; do cap_key="$cap_a"; done   # the key is the last argument of a read of the account's values
          if [ -n "${RR_CAPTURE_KEY:-}" ] && [ "$cap_key" = "$RR_CAPTURE_KEY" ]; then
            cap_act="${RR_CAPTURE_ACTION:-}"
            case "$cap_act" in
              status=*)   # git is not run: it prints nothing and ends with that status
                printf '%s\t%s\t-\t%s\tno\n' "$cap_act" "$cap_key" "${cap_act#status=}" >> "$RR726_FIXTURE/capture-calls.txt"
                exit "${cap_act#status=}" ;;
            esac
            "$RR_REAL_GIT" "$@"; cap_rc=$?   # git runs and ends as it does; its output is in the file that this call writes to
            cap_f=''; cap_n=0
            for cap_p in "${TMPDIR:-/tmp}"/role-resources.*/acct.v; do
              if [ -e "$cap_p" ] || [ -L "$cap_p" ]; then cap_n=$((cap_n + 1)); cap_f="$cap_p"; fi
            done
            cap_had=no; [ ! -s "$cap_f" ] || cap_had=yes   # whether git wrote anything
            case "$cap_act" in
              label=*) printf '%s\0x\0' "${cap_act#label=}"; cap_f=- ;;   # one more record after git's own, into the same file
              unlink|dir|empty|short|mode)
                if [ "$cap_n" != 1 ]; then cap_act="noglob:$cap_n:$cap_act"; cap_f=-
                else
                  case "$cap_act" in   # each action is checked, so that a log line that says it acted is true
                    unlink) command -p rm -f "$cap_f"; { [ ! -e "$cap_f" ] && [ ! -L "$cap_f" ]; } || cap_act="failed:$cap_act" ;;
                    dir) command -p rm -f "$cap_f"; command -p mkdir "$cap_f"; [ -d "$cap_f" ] || cap_act="failed:$cap_act" ;;
                    empty) command -p rm -f "$cap_f"; : > "$cap_f"; { [ -f "$cap_f" ] && [ ! -s "$cap_f" ]; } || cap_act="failed:$cap_act" ;;
                    short) command -p rm -f "$cap_f"; printf 'local\0x\0' > "$cap_f"; [ -s "$cap_f" ] || cap_act="failed:$cap_act" ;;
                    mode) command -p chmod 0200 "$cap_f" || cap_act="failed:$cap_act" ;;
                  esac
                fi ;;
              *) cap_act="unknown:$cap_act"; cap_f=- ;;
            esac
            printf '%s\t%s\t%s\t%s\t%s\n' "$cap_act" "$cap_key" "$cap_f" "$cap_rc" "$cap_had" >> "$RR726_FIXTURE/capture-calls.txt"
            exit "$cap_rc"
          fi ;;
      esac
    fi ;;
esac
exec "$RR_REAL_GIT" "$@"

#!/usr/bin/env bash
# S1134 — a clone is due only when its own git, run in the clone's own folder with the settings that git reads there, finds it clean: an untracked or edited file keeps it (`dirty`); a file that the clone's own `core.excludesFile`, an include of its configuration, the account's global configuration, the account's default ignore file or a command-line setting ignores does not; a status that ends with anything but 0 and empty output keeps it (`unverifiable:git`) and takes every due of the run with it; a setting whose absolute path means another file in the reporter's working directory than in the clone's (`/proc/self/cwd/...`) does not hide an untracked file; and a candidate that gains the difference after its first due verdict is stopped by the fresh recheck, with no move (#1065 AC1, AC4, AC6, AC12; A108 addendum 9 falsifier 78, Review finding `cleanup-absolute-process-config-hides-untracked-work`, deferred low `cleanup-status-premise-exit-unasserted`)
# Covers: F89, F90
#
# A108 addendum 9 retires the view, the account capture and the closed configuration: the reference is the account's own `git status --porcelain=v1` run in the clone's folder
# with the HOME of the reporter's run; the reporter runs that call itself, with `-z`, and only exit 0 with empty output passes. Every arm asserts its premise (the exit status AND the
# output of the owner's git, never only printed). Every fixture isolates HOME, XDG_CONFIG_HOME and GIT_CONFIG_*; the host's own git configuration cannot reach an arm.
#   Own  (one run, an empty account): clean (due); untracked scratch.md (keep dirty) and a tracked edit (keep dirty), both controls that are green now; the clone's own core.excludesFile that lists
#        scratch.md (due; red now: the view drops the clone's own file); a clone whose configuration includes a file that sets core.excludesFile (due; red now: `unread:config`).
#   Acct (three runs, one account each): the account's global configuration names an ignore file; the account's default ignore file ($HOME/.config/git/ignore) lists the file; a command-line
#        setting (GIT_CONFIG_COUNT) names it. Each has an untracked file that the setting ignores (due) and one that it does not (keep dirty).
#   Place (red now): GIT_CONFIG_GLOBAL=place.cfg, a relative place that names a file in the reporter's checkout and none in the candidates: git's own answer in the candidate is `?? scratch.md`
#        (dirty) and clean for a clean clone (due); the closures of the view era keep both for `unverifiable:git`, which addendum 9 retires. The portable form of the process-dependent path.
#   Fail (one run, a mixed world): the fake git (RR_GIT_MODE=statusfail) makes the status of one candidate end with 128 and then with 1, nothing on standard output: that candidate is kept
#        `unverifiable:git`, the run is incomplete, and the clean candidate beside it has no due line either.
#   Late (the adapter rr_cleaner, a green control now): a candidate that is due in the first report and gains an untracked file before the fresh recheck is kept, and the Trash is not called; the
#        same candidate without the late file is moved once.
#   Proc (falsifier 78; Linux only: it needs /proc/self/cwd, so it is reported unrun elsewhere): GIT_CONFIG_GLOBAL=/proc/self/cwd/.git/ignore.cfg, a file in the reporter's working directory that
#        ignores scratch.md and one that the candidate lacks. The two reference reads: git with the candidate's index and the reporter's work tree holding the same scratch.md prints nothing
#        (exit 0), git in the candidate prints `?? scratch.md` (exit 0). The candidate is kept `dirty`. Paired: an ordinary clean clone is due, and a clone whose own configuration ignores the file is due.
#   Late+Place, Late+Proc (Review round 16, `cleanup-proc-discrepancy-missing-from-recheck`, falsifier 78; green now, they close a gap of the test): the process-relative difference carried through the
#        action's recheck. A candidate that is due in the first report gains scratch.md between the reports (the adapter's hook), under GIT_CONFIG_GLOBAL=place.cfg (Place, portable) or
#        /proc/self/cwd/.git/ignore.cfg (Proc, Linux only, reported unrun elsewhere), a setting that ignores the file in the reporter's working directory and not in the candidate. Premises taken at that
#        moment: the reference read in the reporter's place exits 0 with nothing, git in the candidate exits 0 with `?? scratch.md`. The fresh report keeps the candidate `dirty`, the Trash is called for
#        the control (an ordinary clean clone) only, and the candidate stays with its file.
# Not asserted: the exact words of the keep beyond the reason token; which git call decides.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_CONFIG_PARAMETERS GIT_CONFIG GIT_CONFIG_NOSYSTEM GIT_ATTR_NOSYSTEM GIT_ATTR_SOURCE
export GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1   # the host's system files never reach an arm
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1134 — role-resources.sh is missing or not executable at the repository root"
GITV="$("$G" --version)"; GITV="${GITV#git version }"
unset RR_GIT_MODE RR_INV_ACTION RR_FAIL_PATH RR_STATUS_RC

# --- helpers -------------------------------------------------------------------------------------------------------------------------------------
NI=3700; ISSA=(); SCN=''; A_HOME=''
arm_begin() { # name -> a scan directory and an empty home directory of its own, and no clone yet
  ISSA=(); SCN="$W/scan-$1"; rm -rf "$SCN"; mkdir -p "$SCN"; A_HOME="$W/acct/$1"; rm -rf "$A_HOME"; mkdir -p "$A_HOME"
}
mk() { # name -> a clone of the fixture origin in the scan directory, recorded for a merged item: $p
  NI=$((NI + 1)); ISSA+=("$NI")
  rr_issue "$NI" open; rr_pr "$((NI + 1000))" closed yes "feature/$NI-x" main
  p="$(rr_clone_in "$SCN" "$1")"
  rr_record "$NI" clone "$p" item
}
flat() { printf '%s' "${1:-<nothing>}" | tr '\n' '|'; }
own() { # clone [NAME=value]... -> $own_rc, $own_out (standard output), $own_err: the account's own git status in the clone, in the reporter's environment plus the variables given
  local c="$1"; local -a e
  shift
  e=("HOME=$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0 "$@")
  own_out="$(env -u XDG_CONFIG_HOME -u GIT_CONFIG_GLOBAL "${e[@]}" "$G" -C "$c" status --porcelain=v1 2>"$FIX/own-err")"; own_rc=$?
  own_err="$(cat "$FIX/own-err")"
}
premise() { # arm clone want-output [NAME=value]... -> the owner's git in the clone ends with 0 and prints exactly want-output (one line, or empty): printed and asserted; returns 1 when the premise is broken
  local arm="$1" c="$2" want="$3"; shift 3
  own "$c" "$@"
  echo "S1134 premise ($arm): git $GITV; the account's own git status in $(basename "$c") exits $own_rc and prints '$(flat "$own_out")'"
  if [ "$own_rc" != 0 ] || [ "$own_out" != "$want" ]; then
    fail "S1134 — premise broken ($arm): the account's own git status in $(basename "$c") exits $own_rc and prints '$(flat "$own_out")', not 0 and '$(flat "$want")' (standard error: '$(flat "$own_err")'): the arm proves nothing about the reporter"
    return 1
  fi
  return 0
}
run_arm() { # [NAME=value]... -> the reporter runs once over the clones of the arm with those variables exported for this run only (and the arm's home): $out $err $rc
  local kv
  for kv in "$@"; do
    # shellcheck disable=SC2163
    export "$kv"
  done
  rr_ctx_reset
  RR_HOME="$A_HOME"
  rr_run --session "$RR_SESSION" --scan "$SCN" "${ISSA[@]}" </dev/null
  RR_HOME=''
  for kv in "$@"; do unset "${kv%%=*}"; done
  export GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1
}
verdict() { # arm clone due|<reason> -> the verdict line of the clone: due, or keep with that reason
  local arm="$1" c="$2" want="$3"
  rr_one "$c" "S1134 $arm" || return 0
  case "$want" in
    due) case "$line" in due\ *) ;; *) fail "S1134 $arm: expected due, got: ${line//"$W"/…}" ;; esac ;;
    *) case "$line" in
         keep\ *) rr_has_reason "$line" "$want" || fail "S1134 $arm: expected keep ... $want, got: ${line//"$W"/…}" ;;
         *) fail "S1134 $arm: expected keep ... $want, got: ${line//"$W"/…}" ;;
       esac ;;
  esac
}
quiet() { # desc -> no git write, no gh write, no read the fake gh does not serve, nothing left in the case-local temporary directory
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1134 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1134 $1"; expect_no_unsupported "S1134 $1"
  leak_dir_empty "$LEAK" "S1134 $1"
}

# --- Own: the clone's own settings (an empty account) -----------------------------------------------------------------------------------------------
arm_begin own
printf 'scratch.md\n' > "$W/own-ignore"
printf '[core]\n\texcludesFile = %s\n' "$W/own-ignore" > "$W/own-include.cfg"
mk own-clean; c_clean="$p"
mk own-untracked; c_unt="$p"; echo x > "$p/scratch.md"
mk own-edited; c_edit="$p"; echo e >> "$p/f"
mk own-excl; c_excl="$p"; echo x > "$p/scratch.md"; "$G" config --file "$p/.git/config" core.excludesFile "$W/own-ignore"
mk own-incl; c_incl="$p"; echo x > "$p/scratch.md"; "$G" config --file "$p/.git/config" include.path "$W/own-include.cfg"
mk own-other; c_other="$p"; echo x > "$p/other.md"; "$G" config --file "$p/.git/config" core.excludesFile "$W/own-ignore"
ok=1
premise "Own clean" "$c_clean" '' || ok=0
premise "Own untracked" "$c_unt" '?? scratch.md' || ok=0
premise "Own edited" "$c_edit" ' M f' || ok=0
premise "Own clone-own core.excludesFile" "$c_excl" '' || ok=0
premise "Own include" "$c_incl" '' || ok=0
premise "Own an untracked file that the clone's own file does not list" "$c_other" '?? other.md' || ok=0
if [ "$ok" = 1 ]; then
  run_arm
  expect_rc 0 "S1134 Own"; expect_result complete "S1134 Own"
  verdict "Own clean control, green now" "$c_clean" due
  verdict "Own untracked control, green now (an untracked file keeps the clone)" "$c_unt" dirty
  verdict "Own edited control, green now (a tracked edit keeps the clone)" "$c_edit" dirty
  verdict "Own clone-own core.excludesFile (red now: the view drops the clone's own file, so the ignored file reads as untracked)" "$c_excl" due
  verdict "Own include (red now: a clone whose configuration includes a file is kept unread:config)" "$c_incl" due
  verdict "Own control, green now (the clone's own ignore file does not list this file)" "$c_other" dirty
  quiet "Own"
fi

# --- Acct: the account's own settings (one account a run) -------------------------------------------------------------------------------------------
acct_arm() { # name how -> a run with an account whose settings ignore scratch.md ($how: global | xdg | command) and two clones: one holds scratch.md (due), one holds other.md (keep dirty)
  local arm="$1" how="$2" ign="$W/acct-ignore-$1" cmd=()
  arm_begin "$arm"; printf 'scratch.md\n' > "$ign"
  case "$how" in
    global) printf '[core]\n\texcludesFile = %s\n' "$ign" > "$A_HOME/.gitconfig" ;;
    xdg) mkdir -p "$A_HOME/.config/git"; cp "$ign" "$A_HOME/.config/git/ignore" ;;
    command) cmd=(GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.excludesFile "GIT_CONFIG_VALUE_0=$ign") ;;
  esac
  mk "$arm-ign"; a_ign="$p"; echo x > "$p/scratch.md"
  mk "$arm-keep"; a_keep="$p"; echo x > "$p/other.md"
  local ok=1
  premise "Acct $arm: the setting ignores the file" "$a_ign" '' ${cmd[@]+"${cmd[@]}"} || ok=0
  premise "Acct $arm: an untracked file that the setting does not ignore" "$a_keep" '?? other.md' ${cmd[@]+"${cmd[@]}"} || ok=0
  [ "$ok" = 1 ] || return 0
  run_arm ${cmd[@]+"${cmd[@]}"}
  expect_rc 0 "S1134 Acct $arm"; expect_result complete "S1134 Acct $arm"
  verdict "Acct $arm control, green now: the account's own setting ignores the file, so its own git reads the clone clean" "$a_ign" due
  verdict "Acct $arm control, green now: a file that the setting does not ignore keeps the clone" "$a_keep" dirty
  quiet "Acct $arm"
}
acct_arm global global
acct_arm xdg xdg
acct_arm command command

# --- Place: a setting that names its file relative to the directory git runs in (the portable form of falsifier 78) --------------------------------------
# GIT_CONFIG_GLOBAL=place.cfg names a file in the reporter's checkout (the working directory of the run) that ignores scratch.md; the candidate holds no such file, so its own git, run in the
# candidate, finds no global file and reads scratch.md as untracked. The closures that A108 addendum 9 retires ("config path spelling closures go away") would keep both clones for
# `unverifiable:git`; git's own answer is `dirty` for the one and `due` for the clean one. Red now.
arm_begin place
printf 'scratch.md\n' > "$W/place-ignore"
printf '[core]\n\texcludesFile = %s\n' "$W/place-ignore" > "$MAIN/place.cfg"
mk place-dirty; pl_dirty="$p"; echo x > "$p/scratch.md"
mk place-clean; pl_clean="$p"
ok=1
premise "Place: the candidate's own git finds no global file at the relative place" "$pl_dirty" '?? scratch.md' GIT_CONFIG_GLOBAL=place.cfg || ok=0
premise "Place: a clean clone" "$pl_clean" '' GIT_CONFIG_GLOBAL=place.cfg || ok=0
if [ "$ok" = 1 ]; then
  run_arm GIT_CONFIG_GLOBAL=place.cfg
  expect_rc 0 "S1134 Place"; expect_result complete "S1134 Place (red now: a relative place closes every read)"
  verdict "Place (red now: the closure keeps the clone for unverifiable:git, git's own answer is an untracked file)" "$pl_dirty" dirty
  verdict "Place (red now: the closure keeps the clean clone too, git's own answer is clean)" "$pl_clean" due
  quiet "Place"
fi
rm -f "$MAIN/place.cfg"

# --- Fail: a status that ends with anything but 0 and empty output keeps the clone and takes every due of the run with it ------------------------------
for src in 128 1; do
  arm_begin "fail$src"
  mk "f$src-bad"; f_bad="$p"
  mk "f$src-ok"; f_ok="$p"
  # premise: the seam. The fake git's status call at the bad clone ends with $src and prints nothing; at the other clone it is the real git (exit 0, nothing printed).
  shim_out="$(env RR_GIT_MODE=statusfail "RR_FAIL_PATH=$f_bad" "RR_STATUS_RC=$src" "$W/bin/git" -C "$f_bad" status --porcelain=v1 -z 2>/dev/null)"; shim_rc=$?
  shim_ok="$(env RR_GIT_MODE=statusfail "RR_FAIL_PATH=$f_bad" "RR_STATUS_RC=$src" "$W/bin/git" -C "$f_ok" status --porcelain=v1 -z 2>/dev/null)"; shim_ok_rc=$?
  echo "S1134 premise (Fail $src): the status of the bad clone through the fake git exits $shim_rc and prints ${#shim_out} bytes; the status of the other clone exits $shim_ok_rc and prints ${#shim_ok} bytes"
  if [ "$shim_rc" != "$src" ] || [ -n "$shim_out" ] || [ "$shim_ok_rc" != 0 ] || [ -n "$shim_ok" ]; then
    fail "S1134 — premise broken (Fail $src): the fake git's status must exit $src with nothing at the bad clone (got $shim_rc, ${#shim_out} bytes) and 0 with nothing at the other (got $shim_ok_rc, ${#shim_ok} bytes)"
    continue
  fi
  run_arm RR_GIT_MODE=statusfail "RR_FAIL_PATH=$f_bad" "RR_STATUS_RC=$src"
  expect_rc 0 "S1134 Fail $src"
  expect_result incomplete "S1134 Fail $src: a status that fails ends the run incomplete (control, green now)"
  verdict "Fail $src: the clone whose status ends with $src and prints nothing is kept" "$f_bad" unverifiable:git
  expect_no_due "S1134 Fail $src: no clone of an incomplete run is due, the clean one beside the failing one included (control, green now)"
  rr_one "$f_ok" "S1134 Fail $src" || true
  case "$line" in due\ *) fail "S1134 Fail $src: the clean clone beside the failing one is due: ${line//"$W"/…}" ;; esac
  quiet "Fail $src"
done

# --- Late: the fresh recheck stops the move (the adapter rr_cleaner; green controls now) -------------------------------------------------------------
rr_issue 3790 open; rr_pr 3791 closed yes feature/3790-x main
l_gone="$(rr_clone late-control)"; rr_record 3790 clone "$l_gone" item S-current
l_late="$(rr_clone late-stopped)"; rr_record 3790 clone "$l_late" item S-current
RR_HOME="$W/acct/late"; mkdir -p "$RR_HOME"
CLN_BETWEEN='[ "$p" != "'"$l_late"'" ] || echo x > "$p/scratch.md"' rr_cleaner S-current 3790
echo "S1134 information (Late): removed '${CLN_REMOVED# }', kept '${CLN_KEPT# }', Trash calls $(rr_trash_n)"
case " $CLN_REMOVED " in *" $l_gone "*) ;; *) fail "S1134 Late control, green now: the clone without a late file is not moved" ;; esac
case " $CLN_REMOVED " in *" $l_late "*) fail "S1134 Late: a candidate that gained an untracked file after its first due verdict was moved" ;; esac
[ -e "$l_late/scratch.md" ] || fail "S1134 Late: the late file is gone with the candidate"
[ "$(rr_trash_n)" = 1 ] || fail "S1134 Late: the Trash command was called $(rr_trash_n) times, not once (only the candidate that stayed clean is moved)"
RR_HOME=''

# --- Proc: an absolute path that means another file in the candidate than in the reporter's working directory (falsifier 78) ----------------------------
if [ "$(uname -s)" = Linux ] && [ -d /proc/self/cwd ]; then
  arm_begin proc
  printf 'scratch.md\n' > "$W/proc-ignore"
  printf '[core]\n\texcludesFile = %s\n' "$W/proc-ignore" > "$MAIN/.git/ignore.cfg"
  mk proc-clean; pr_clean="$p"
  mk proc-dirty; pr_dirty="$p"; echo x > "$p/scratch.md"
  mk proc-own; pr_own="$p"; echo x > "$p/scratch.md"; "$G" config --file "$p/.git/config" core.excludesFile "$W/proc-ignore"
  # status changes to --work-tree before reading configuration. Naming the candidate
  # there would resolve /proc/self/cwd in the candidate for BOTH reference reads.
  # The reporter has the same tracked f; copy the untracked file too, and use the
  # candidate's index against this work tree so only the config location differs.
  cp "$pr_dirty/scratch.md" "$MAIN/scratch.md"
  cfg=GIT_CONFIG_GLOBAL=/proc/self/cwd/.git/ignore.cfg
  ref_rep="$(cd "$MAIN" && env HOME="$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0 "$cfg" "$G" "--git-dir=$pr_dirty/.git" "--work-tree=$MAIN" status --porcelain=v1 2>&1)"; x_rep=$?
  rm -f "$MAIN/scratch.md"
  own "$pr_dirty" "$cfg"; x_can=$own_rc; ref_can="$own_out"
  echo "S1134 premise (Proc): git $GITV; $cfg; the reference read in the reporter's working directory exits $x_rep and prints '$(flat "$ref_rep")'; in the candidate it exits $x_can and prints '$(flat "$ref_can")'"
  if [ "$x_rep" = 0 ] && [ -z "$ref_rep" ] && [ "$x_can" = 0 ] && [ "$ref_can" = '?? scratch.md' ]; then
    premise "Proc own settings" "$pr_own" '' "$cfg" && premise "Proc clean" "$pr_clean" '' "$cfg" && {
      run_arm "$cfg"
      expect_rc 0 "S1134 Proc"; expect_result complete "S1134 Proc"
      verdict "Proc (red now: the reporter's working directory, not the candidate's, resolves the path, so the untracked file reads as ignored)" "$pr_dirty" dirty
      verdict "Proc control: an ordinary clean clone is due" "$pr_clean" due
      verdict "Proc control: a clone whose own settings ignore the file is due" "$pr_own" due
      quiet "Proc"
    }
  else
    fail "S1134 — premise broken (Proc): the two reference reads must exit 0 with nothing and 0 with '?? scratch.md' (got $x_rep '$(flat "$ref_rep")' and $x_can '$(flat "$ref_can")'): the arm proves nothing about the reporter"
  fi
  rm -f "$MAIN/.git/ignore.cfg"
else
  echo "S1134 Proc arm: unrun ($(uname -s) has no /proc/self/cwd; the arm needs a process-dependent absolute path). The in-folder controls above ran."
fi

# --- Late + Place/Proc (Review round 16, cleanup-proc-discrepancy-missing-from-recheck, W1.1; falsifier 78): the process-relative difference carries through the action recheck ----------
# The Late arm adds an ordinary untracked file between the two reports, and the Proc arm carries the process-relative setting through ONE report. Falsifier 78 needs both together: a candidate that is due
# in the first report and whose untracked file appears while the setting names a file by a place that means one file in the reporter's working directory and another in the candidate, must be kept
# dirty by the fresh report that the action rechecks with, and the Trash is not called for it. The adapter (rr_cleaner) evaluates the hook between its two reports, so the file appears exactly there.
# Premises, taken at that moment and asserted: the reference read in the reporter's place (the candidate's index, the reporter's work tree, the reporter's working directory) exits 0 and prints nothing,
# and the account's own git in the candidate exits 0 and prints `?? scratch.md`; the candidate is due in the first report. The control beside it, an ordinary clean clone, is moved once.
# Two forms: Place (portable: GIT_CONFIG_GLOBAL=place.cfg, a file of the reporter's checkout) runs wherever the case runs; Proc (GIT_CONFIG_GLOBAL=/proc/self/cwd/.git/ignore.cfg) needs /proc/self/cwd and
# is reported unrun elsewhere. Both are green against the present reporter (it reads in the candidate's own folder): they close the gap in the test, which the Late arm alone left open.
RR_CASE=S1134
lt_cfg=''; lt_cand=''; lt_ref_rep=''; lt_x_rep=''; lt_ref_can=''; lt_x_can=''
lt_read() { # the two reference reads at the moment the candidate has scratch.md: the reporter's place (the candidate's index against the reporter's work tree), and the account's own git in the candidate
  cp "$lt_cand/scratch.md" "$MAIN/scratch.md"
  lt_ref_rep="$(cd "$MAIN" && env HOME="$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0 "$lt_cfg" "$G" "--git-dir=$lt_cand/.git" "--work-tree=$MAIN" status --porcelain=v1 2>&1)"; lt_x_rep=$?
  rm -f "$MAIN/scratch.md"
  own "$lt_cand" "$lt_cfg"; lt_x_can=$own_rc; lt_ref_can="$own_out"
}
lt_hook() { [ "$p" != "$lt_cand" ] || { echo x > "$p/scratch.md"; lt_read; }; }   # $p is the candidate of the adapter's loop
late_arm() { # name NAME=value cfgfile -> a cleanup run over a candidate that gains scratch.md between the reports and a control, with the setting that names cfgfile by a place that differs between the reporter and the candidate
  local name="$1" cfg="$2" cfgfile="$3" ign="$W/late-ignore-$1" ok=1 n0 ni_c ni_k save_scratch="$SCRATCH" lt_ctl
  arm_begin "late-$name"; SCRATCH="$SCN"
  # the ignore file lists place.cfg as well: in the reporter's place the setting file itself (Place: a file of the checkout's work tree) must not read as an untracked file of the reference read
  printf 'scratch.md\nplace.cfg\n' > "$ign"; printf '[core]\n\texcludesFile = %s\n' "$ign" > "$cfgfile"
  mk "late-$name-cand"; lt_cand="$p"; ni_c="$NI"
  mk "late-$name-ctl"; lt_ctl="$p"; ni_k="$NI"
  lt_cfg="$cfg"; lt_ref_rep=''; lt_x_rep=''; lt_ref_can=''; lt_x_can=''
  premise "Late $name: the candidate is clean before the file appears" "$lt_cand" '' "$cfg" || ok=0
  premise "Late $name: the control is clean" "$lt_ctl" '' "$cfg" || ok=0
  if [ "$ok" = 1 ]; then
    rr_cap lc "$lt_ctl" clone
    RR_HOME="$A_HOME"; n0="$(rr_trash_n)"
    export "$cfg"
    CLN_BETWEEN=lt_hook rr_cleaner "$RR_SESSION" "$ni_c" "$ni_k"
    unset "${cfg%%=*}"
    RR_HOME=''
    echo "S1134 information (Late $name): removed '${CLN_REMOVED# }', kept '${CLN_KEPT# }', Trash calls since the mark $(( $(rr_trash_n) - n0 ))"
    echo "S1134 premise (Late $name): git $GITV; $cfg; the reference read in the reporter's working directory exits $lt_x_rep and prints '$(flat "$lt_ref_rep")'; in the candidate it exits $lt_x_can and prints '$(flat "$lt_ref_can")'"
    if [ "$lt_x_rep" = 0 ] && [ -z "$lt_ref_rep" ] && [ "$lt_x_can" = 0 ] && [ "$lt_ref_can" = '?? scratch.md' ]; then
      out="$CLN_BEFORE"
      verdict "Late $name: the candidate is due in the first report (the premise of the arm)" "$lt_cand" due
      case " $CLN_REMOVED " in *" $lt_cand "*) fail "S1134 Late $name: a candidate that gained an untracked file, under a setting that hides it from the reporter's place, was moved after its first due verdict" ;; esac
      case " $CLN_KEPT " in *" $lt_cand "*) ;; *) fail "S1134 Late $name: the candidate is not in the cleaner's kept set: '$CLN_KEPT'" ;; esac
      [ -e "$lt_cand/scratch.md" ] || fail "S1134 Late $name: the late file is gone with the candidate"
      out="$CLN_AFTER"
      verdict "Late $name: the fresh report keeps the candidate dirty" "$lt_cand" dirty
      rr_one_since "$n0" "$src_lc" "Late $name: the Trash was called once, for the control, and never for the candidate"
      case " $CLN_REMOVED " in *" $lt_ctl "*) ;; *) fail "S1134 Late $name control, green now: the clean clone beside the candidate is not moved" ;; esac
    else
      fail "S1134 — premise broken (Late $name): the reference read in the reporter's place must exit 0 with nothing and the account's own git in the candidate 0 with '?? scratch.md' (got $lt_x_rep '$(flat "$lt_ref_rep")' and $lt_x_can '$(flat "$lt_ref_can")'): the arm proves nothing about the action's recheck"
    fi
  fi
  rm -f "$cfgfile"; SCRATCH="$save_scratch"
}
late_arm place GIT_CONFIG_GLOBAL=place.cfg "$MAIN/place.cfg"
if [ "$(uname -s)" = Linux ] && [ -d /proc/self/cwd ]; then
  late_arm proc GIT_CONFIG_GLOBAL=/proc/self/cwd/.git/ignore.cfg "$MAIN/.git/ignore.cfg"
else
  echo "S1134 Late+Proc arm: unrun ($(uname -s) has no /proc/self/cwd; the arm needs a process-dependent absolute path). The Late+Place arm above ran."
fi

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1134 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1134"
leak_dir_empty "$LEAK" "S1134"
echo "S1134: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done

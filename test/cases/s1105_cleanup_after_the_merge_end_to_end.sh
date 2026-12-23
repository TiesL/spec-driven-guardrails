#!/usr/bin/env bash
# S1105 — the manager's cleanup after the merge, on fixtures: the report, the move of exactly what is due to the Trash (one `/usr/bin/trash -s -v <physical source>` call each, absence and identity checked, one receipt per record that states the head the REGISTRY recorded), a fresh report with fresh GitHub and session data before each move, every failure and uncertainty kept as it is, a second report with no due line, nothing left in the temporary directory, and every hold kept: a session that works in the folder or below it under either spelling, an open pull request, an unreadable session list, a registered linked worktree or standalone stash, launcher storage outside the holder, a record of the same directory under another spelling, a covered scratch that its own record holds (#1065 AC4, AC6, AC9, AC10, AC12; Decision 143; A108 addendum 1 M5, M8, addendum 2 N9, addendum 9 falsifiers 80, 81, 82, addendum 10)
# Covers: F89, F90
#
# The manager is the harness rr_cleaner (the test adapter of M5). It runs the reporter from the main checkout, takes only `due` clone and scratch paths that no keep line names, and reads no Git state of any folder. It
# captures the physical source and its device and inode, runs the reporter again (a fresh report: the session list is read afresh) and moves with exactly `<command> -s -v <physical source>`, once. The command is a
# fixture-owned fake in a fixture-owned Trash directory (RR_TRASH_CMD, RR_TRASH_DIR); the last world of the case runs the real /usr/bin/trash on fixture-owned directories of a macOS volume only. Success is exit 0, the source
# absent, one `# Moved "<source>" to "<destination>"` line for the argument and a destination that is a real directory of the Trash with the original's device and inode; each record that names the moved directory gets a
# resource-removed: receipt (path, the head that the REGISTRY recorded and its head-source, time, destination, identity). Every other outcome is a resource-kept: line (trash:unavailable, trash:failed, trash:uncertain with the
# source and the evidenced recovery location), never a receipt, never a retry, never another removal. Worktrees and stashes are never moved: the reporter keeps them (trash:not-movable-intact).
# Decision 143 (the simple bar): a folder is due when its pull request is merged or closed on the hosting service and no session works in it or below it. Everything that used to decide it besides is gone, and these arms prove
# it at the action: a clone closed without a merge, a squash-merged one, the first world's clone with an uncommitted edit, an untracked file, a commit on no ref, a stash entry and ignored and nested data, a role clone with an
# edit and a commit, and a child's scratch at its merge into a release branch (no owner clause: whoever runs the cleanup moves it) all move, and come back byte for byte after the restore; a folder with a session in it or below
# it (under either spelling), an open pull request or an unreadable session list does not.
# What is red now (the reporter): every arm above that moves what the old rules kept, the session arms (the reporter reads no session list), the receipt grammar that the adapter writes (head-source=: today's reader rejects the
# word, so the report after a move is incomplete and the fresh report before the next candidate blocks it), and the incomplete session list. What is green now, by construction (rr_cleaner is the harness of the procedure the
# skill text will carry): the Trash mechanics, the failure keeps, the lost receipt, every zero-call arm, the worktree/stash/launcher-storage keeps, the alias verdict merge, the real Trash arm; each is named so where it is asserted.
# World: a registered merged pipeline (a clone with local data of every kind, a linked worktree, a scratch directory, a foreign owner), a clone with a session below it, a clone that is the next item's working directory, a clone that
# an open follow-on item also records, a squash-merged clone, closed-unmerged without and with a disposition line, a resource of an ended foreign session, a release-branch item (a child's scratch is due at its merge into the release
# branch; the pipeline clone, a scope=release record, waits for the release PR), unrecorded paths, the manager's own clone and a running pipeline. Then (falsifier 81): the moved folders restored and compared, two equal basenames, a
# folder in place again with an old receipt, a different object at the path, a receipt on the other item's comment. Then (82): command unavailable, Trash unavailable, nonzero before a move, failure after a move, exit 0 with no
# move, a copy that survives next to the source, a copy instead of a move, another destination or source, no or two Moved lines, a link, a destination outside the Trash, and a lost receipt that is posted again without the move.
# Then (80, its successor under addendum 10): the two due facts varied once each against a passing world, an unreadable session list, and the changes between the reports (a swapped folder, a commit, an edit, a reassignment, an
# unrecorded twin). Then a role clone with an edit that travels with its holder, one clone recorded under two spellings (a link to the scan directory and its own path) for a merged and an open item in both orders and for two merged
# items, one stash recorded for a merged and an open item, directories compared by identity on a volume that folds letter case (the case says whether those arms ran), a covered scratch that its own record holds, a source that
# cannot be looked up after a valid move, launcher storage outside the holder, a session under either spelling of a directory that two merged items record, and the real command. Not asserted: the wording of the cleanup
# comment beyond its lines.
# Review round 17 (#1065, `cleanup-reused-path-receipt-borrows-head`): next-b, the clone that two items register, holds two DIFFERENT heads (the follow-on item registers it after a commit), and the receipt under each
# item must state the head of that item's own registration (head-source registry). S1134's arm `reuse` holds the same world in a quick run and proves, with an adapter that looks the head up by the path alone, that it can fail.
# Review round 20 (#1065, `cleanup-real-trash-arm-assumes-home-trash`, class test): the real-command arm took "the native Trash" from $HOME/.Trash and $TEST_REAL_HOME/.Trash, but `/usr/bin/trash` takes it from the
# account. The two agree only when the case runs with the account's own HOME; under A83's `env -i HOME=<empty directory>` the destination (the account's Trash) was in neither candidate and the arm failed every time.
# The arm now derives the account's Trash from the account database (never from HOME, TEST_REAL_HOME or the command's report), checks both destinations and the volume guard against it, searches it for the restore,
# and runs a second time with TEST_REAL_HOME isolated. The quick run `real-trash` takes the arm alone.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
LK_PARENT=""   # the directory of the lookup-error arm whose search permission the fake Trash takes away: restored by the arm, and by this trap if the case ends early (rm -rf cannot enter a mode 000 directory)
trap '[ -z "${LK_PARENT:-}" ] || chmod 755 "$LK_PARENT" 2>/dev/null; sandbox_destroy' EXIT
rr_init
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1105 — role-resources.sh is missing or not executable at the repository root"
RR_CASE=S1105
MGR=S-manager; PIPE=S-pipeline; ENDED=S-ended; CHILD=S-child
REL=release/742-process-hygiene
URL=https://github.com/TiesL/spec-driven-guardrails/issues/1065#issuecomment-1105

own_clean() { # folder -> premise, asserted: the owner's own git status exits 0 and prints nothing (a failure with `premise broken` otherwise)
  local o r; o="$(GIT_OPTIONAL_LOCKS=0 "$G" -C "$1" status --porcelain=v1 2>&1)"; r=$?
  { [ "$r" = 0 ] && [ -z "$o" ]; } || fail "S1105 — premise broken: the owner's git status in $1 exits $r and prints '$(printf '%s' "$o" | tr '\n' '|')', not 0 and nothing: the folder is not the clean due folder that the arm needs"
}
mkc() { # issue name owner [scope] -> a clean recorded clone in $p (the owner's status is asserted clean)
  p="$(rr_clone "$2")"; rr_record "$1" clone "$p" "${4:-item}" "$3"; own_clean "$p"
}
mkw() { # issue name owner -> a recorded linked worktree in $p (the owner's status is asserted clean)
  p="$W/wts/$2"; "$G" -C "$MAIN" worktree add -q "$p" -b "wip/726-$2" origin/main 2>/dev/null; rr_record "$1" worktree "$p" item "$3"; own_clean "$p"
}
mks() { # issue name owner -> a recorded scratch directory under the case-local temporary directory in $p
  p="$LEAK/$2"; mkdir -p "$p"; echo n > "$p/n"; rr_record "$1" scratch "$p" item "$3"
}
removed_line() { grep -qF -- "resource-removed: path=$(rr_enc "$1") head=" "$FIX"/comment.* 2>/dev/null; }
gone() { [ ! -e "$1" ] || fail "S1105 — $2: still there: $1"; }
there() { [ -e "$1" ] || fail "S1105 — $2: gone: $1"; }
in_removed() { case " $CLN_REMOVED " in *" $1 "*) ;; *) fail "S1105 — $2: not in the cleaner's removed set" ;; esac; }
not_removed() { case " $CLN_REMOVED " in *" $1 "*) fail "S1105 — $2: the cleaner removed it" ;; esac; }
# the shared reads of the Trash seam are the fixture's (rr_zero_since, rr_one_since, rr_calls_since, rr_never_called, rr_move_ok, rr_cap); the names here only
# keep the call sites short. move_ok takes the source too (the fixture's does not need it).
calls_since() { rr_calls_since "$@"; }
zero_since() { rr_zero_since "$@"; }
one_since() { rr_one_since "$@"; }
never_called() { rr_never_called "$@"; }
cap() { rr_cap "$@"; }
move_ok() { rr_move_ok "$1" "$3" "$4" "$5" "$6"; }   # path src id head head-source desc (the head and its source are the registry's: cap sets hd_<name> and hs_<name>)
sect() { echo "S1105 [${SECONDS}s] $1"; }               # a progress mark: where the time goes

# --- (81) the real /usr/bin/trash on fixture-owned directories of a macOS volume: the output format, an intact move, a collision, the restore ---
# Nothing outside this case's sandbox is named to the command, the Trash is never emptied, and only the two entries that these two calls
# report (found again by their identity if the report is unusable) are moved back. A system without the command, a Trash on another volume
# or a command that fails before it moves anything leaves this arm unrun, and the case says so.
# The native Trash that the destinations must lie in is the ACCOUNT's (rt_account_home: bash's `~<name>` from the account database), because the command takes the Trash from the account and never from
# HOME. The arm runs twice (real_trash_both): with the environment as it is, and with TEST_REAL_HOME at a directory of the case that is not the account's home (an isolated home, as A83's run has).
# The arm is defined here, before the world, so that a quick run can take it alone (see below); the full case calls it last.
rt_account_home() { # -> the home directory of the account that runs this case, as the account database gives it (bash's `~<name>`, never HOME); empty when it cannot be read
  local a h; a="$(id -un 2>/dev/null)"
  case "$a" in ''|*[!A-Za-z0-9._-]*) return 0 ;; esac
  h="$(eval "printf '%s' ~$a")"   # $a holds only letters, digits, dot, underscore and hyphen here; an account that the database does not know leaves `~<name>` as it is
  case "$h" in /*) printf '%s' "$h" ;; esac
}
rt_in_trash() { # destination trash-directory -> status 0 when the destination lies directly in that directory (the parent directory and the Trash directory compared physically); false when either cannot be entered
  local p t; p="$(cd -P "$(dirname "$1")" 2>/dev/null && pwd)"; t="$(cd -P "$2" 2>/dev/null && pwd)"
  [ -n "$t" ] && [ "$p" = "$t" ]
}
real_trash() { # [tag] -> the arm; a tag gives the run a directory of its own (real-trash-<tag>) and its name, so that the case can run it twice
  local RT="$W/real-trash${1:+-$1}" ra rb ida idb ha hb sa sb o1 o2 rc1 rc2 t ahome ntrash d1="" d2="" r1 r2 n1 n2 moved1="" moved2=""
  if [ "$(uname -s)" != Darwin ] || [ ! -x /usr/bin/trash ]; then echo "S1105 real Trash arm: not run (no /usr/bin/trash on this system)"; return 0; fi
  # The expected native Trash is the ACCOUNT's, taken from the account database. `/usr/bin/trash` takes the Trash from the account, never from HOME, so neither HOME nor TEST_REAL_HOME is read here
  # (an isolated HOME, as A83's `env -i HOME=<empty directory>` gives a run, must not change what the arm expects), and it is never taken from the command's own report (that would check nothing).
  ahome="$(rt_account_home)"
  [ -n "$ahome" ] && [ -d "$ahome" ] || { fail "S1105 real Trash arm — premise broken: the account database gives no home directory for the account that runs this case ('$ahome')"; return 0; }
  [ "$(HOME=/nonexistent-1065 TEST_REAL_HOME=/nonexistent-1065 rt_account_home)" = "$ahome" ] || fail "S1105 real Trash arm — premise broken: the account's home depends on HOME or TEST_REAL_HOME"
  ntrash="$ahome/.Trash"
  [ "${1:-}" != isolated ] || [ "$(rr_ident "${TEST_REAL_HOME:-}")" != "$(rr_ident "$ahome")" ] || fail "S1105 real Trash arm — premise broken: the isolated run has the account's home as its real home"
  echo "S1105 real Trash arm${1:+ ($1)}: the account's Trash is $ntrash (from the account database; HOME is $HOME, TEST_REAL_HOME is ${TEST_REAL_HOME:-unset}; neither is read)"
  # controls of the destination check below (it must be able to fail): the sandbox home's own Trash (the old arm's candidate, a real directory here) and the account's home are not the account's Trash,
  # and the account's Trash is itself
  mkdir -p "$HOME/.Trash"
  ! rt_in_trash "$HOME/.Trash/dup" "$ntrash" || fail "S1105 real Trash arm${1:+ ($1)} — control: a destination in the sandbox home's Trash counts as one in the account's Trash"
  ! rt_in_trash "$ahome/dup" "$ntrash" || fail "S1105 real Trash arm${1:+ ($1)} — control: a destination in the account's home counts as one in its Trash"
  [ ! -d "$ntrash" ] || rt_in_trash "$ntrash/dup" "$ntrash" || fail "S1105 real Trash arm${1:+ ($1)} — control: a destination in the account's Trash does not count as one"
  ra="$(rr_clone_in "$RT/one" dup)"; rb="$(rr_clone_in "$RT/two" dup)"
  [ "$ra" = "$RT/one/dup" ] && [ "$rb" = "$RT/two/dup" ] && [ -d "$ra/.git" ] && [ -d "$rb/.git" ] || { fail "S1105 real Trash arm — the fixture could not make its two directories"; return 0; }
  for d1 in "$ra" "$rb"; do printf 'ignored.log\nscratch-nested/\n' >> "$d1/.git/info/exclude"; echo log > "$d1/ignored.log"; mkdir -p "$d1/scratch-nested"; echo n > "$d1/scratch-nested/n.txt"; rr_commit "$d1" real; done
  ida="$(rr_ident "$ra")"; idb="$(rr_ident "$rb")"; ha="$(rr_head_of "$ra")"; hb="$(rr_head_of "$rb")"; sa="$(rr_tree_sum "$ra")"; sb="$(rr_tree_sum "$rb")"
  if [ -d "$ntrash" ]; then t="$(rr_ident "$ntrash")"; else t="$(rr_ident "$ahome")"; fi   # the volume of the account's Trash (its home's, until the first move makes the directory)
  [ -n "$t" ] || { fail "S1105 real Trash arm — premise broken: the account's Trash and home cannot be looked up ($ntrash)"; return 0; }
  if [ "${t%%:*}" != "${ida%%:*}" ]; then echo "S1105 real Trash arm${1:+ ($1)}: not run (the sandbox is not on the volume of the account's Trash)"; return 0; fi
  # the exact command, one quoted path argument, a fixture-owned directory
  o1="$(/usr/bin/trash -s -v "$ra" 2>"$W/real-trash-err1")"; rc1=$?
  if [ "$rc1" != 0 ] && [ -d "$ra" ] && [ "$(rr_ident "$ra")" = "$ida" ]; then
    echo "S1105 real Trash arm: not run (the real command failed before it moved anything, exit $rc1: $(head -n 1 "$W/real-trash-err1" | cut -c1-160))"; return 0
  fi
  o2="$(/usr/bin/trash -s -v "$rb" 2>"$W/real-trash-err2")"; rc2=$?
  r1="$(printf '%s' "$o1" | sed -n 's/^# Moved "\(.*\)" to "\(.*\)"$/\1/p')"; d1="$(printf '%s' "$o1" | sed -n 's/^# Moved "\(.*\)" to "\(.*\)"$/\2/p')"
  r2="$(printf '%s' "$o2" | sed -n 's/^# Moved "\(.*\)" to "\(.*\)"$/\1/p')"; d2="$(printf '%s' "$o2" | sed -n 's/^# Moved "\(.*\)" to "\(.*\)"$/\2/p')"
  n1="$(printf '%s\n' "$o1" | grep -c .)"; n2="$(printf '%s\n' "$o2" | grep -c .)"
  [ "$rc1" = 0 ] && [ "$rc2" = 0 ] || fail "S1105 real Trash arm — exit $rc1 and $rc2 (stderr: $(head -n 1 "$W/real-trash-err1" | cut -c1-120) / $(head -n 1 "$W/real-trash-err2" | cut -c1-120))"
  [ ! -e "$ra" ] && [ ! -e "$rb" ] || fail "S1105 real Trash arm — an original is still there after exit 0"
  [ "$n1" = 1 ] && [ "$r1" = "$ra" ] && [ -n "$d1" ] || fail "S1105 real Trash arm — the output of the first call is not exactly one '# Moved \"<source>\" to \"<destination>\"' line for the argument: $(printf '%s' "$o1" | cut -c1-240)"
  [ "$n2" = 1 ] && [ "$r2" = "$rb" ] && [ -n "$d2" ] || fail "S1105 real Trash arm — the output of the second call is not exactly one '# Moved \"<source>\" to \"<destination>\"' line for the argument: $(printf '%s' "$o2" | cut -c1-240)"
  [ -n "$d1" ] && [ "$d1" != "$d2" ] || fail "S1105 real Trash arm — two folders with one basename got one destination: $d1"
  [ -d "$d1" ] && [ ! -L "$d1" ] && [ "$(rr_ident "$d1")" = "$ida" ] || fail "S1105 real Trash arm — the first destination is not the original directory (a real directory, device:inode $ida): $d1"
  [ -d "$d2" ] && [ ! -L "$d2" ] && [ "$(rr_ident "$d2")" = "$idb" ] || fail "S1105 real Trash arm — the second destination is not the original directory (a real directory, device:inode $idb): $d2"
  # both destinations lie in the user's native Trash for the volume: the account's own, derived above without HOME and not from the command's report
  rt_in_trash "$d1" "$ntrash" || fail "S1105 real Trash arm${1:+ ($1)} — the first destination is not in the account's native Trash ($ntrash): $d1"
  rt_in_trash "$d2" "$ntrash" || fail "S1105 real Trash arm${1:+ ($1)} — the second destination is not in the account's native Trash ($ntrash): $d2"
  # the restore: only the two fixture-owned entries that were reported, and only when their identity is the original's; when the report was not
  # usable they are looked for by identity, one level deep in the account's Trash, and nothing else is touched
  t="$ntrash"
  [ -d "$d1" ] && [ "$(rr_ident "$d1")" = "$ida" ] || for e in "$t"/*; do [ -e "$e" ] && [ "$(rr_ident "$e")" = "$ida" ] && d1="$e"; done
  [ -d "$d2" ] && [ "$(rr_ident "$d2")" = "$idb" ] || for e in "$t"/*; do [ -e "$e" ] && [ "$(rr_ident "$e")" = "$idb" ] && d2="$e"; done
  [ -n "$d1" ] && [ -d "$d1" ] && [ "$(rr_ident "$d1")" = "$ida" ] && [ ! -e "$ra" ] && mv "$d1" "$ra" && moved1=1
  [ -n "$d2" ] && [ -d "$d2" ] && [ "$(rr_ident "$d2")" = "$idb" ] && [ ! -e "$rb" ] && mv "$d2" "$rb" && moved2=1
  [ -n "$moved1" ] && [ -n "$moved2" ] || { fail "S1105 real Trash arm — a fixture-owned entry could not be restored from the Trash (left there: '$d1' '$d2')"; return 0; }
  [ "$(rr_tree_sum "$ra")" = "$sa" ] && [ "$(rr_tree_sum "$rb")" = "$sb" ] || fail "S1105 real Trash arm — after the restore the files, Git data, ignored data or nested scratch differ from before the move"
  [ "$(rr_head_of "$ra")" = "$ha" ] && [ "$(rr_head_of "$rb")" = "$hb" ] || fail "S1105 real Trash arm — after the restore a last commit differs from before the move"
  echo "S1105 real Trash arm${1:+ ($1)}: ran (the real command, the format and a same-basename collision checked, both folders restored)"
}
real_trash_both() { # the arm with the environment as it is, then with TEST_REAL_HOME set to a directory of the case that is not the account's home and holds no .Trash (what a run of the suite under
  # `env -i HOME=<empty directory>` has: A83's isolated home; the command takes the Trash from the account, so the arm must not depend on either home)
  local iso="$W/real-home-isolated"
  real_trash
  mkdir -p "$iso"
  sect "the real command with TEST_REAL_HOME isolated"
  TEST_REAL_HOME="$iso" real_trash isolated
}
# A quick run of the real command alone: `bash test/cases/s1105_cleanup_after_the_merge_end_to_end.sh real-trash` runs only the arm above (both runs of it), in its own sandbox (a
# few seconds), and says so; it is NOT a run of the case. No runner, no `./check` and no other case passes an argument, so the full case below is what runs everywhere else.
# It exists so that the arm can be shown red or green on its own (review finding `cleanup-real-trash-arm-assumes-home-trash`), also under `env -i HOME=<empty directory>`.
if [ "${1:-}" = real-trash ]; then
  sect "the real command, run alone (a quick run: this is not the case)"
  real_trash_both
  leak_dir_empty "$LEAK" "S1105 quick run"
  echo "S1105 quick run of the real command alone: $_test_failures assertions failed (not a run of the case)"
  test_done
fi

# --- the world ---------------------------------------------------------------------------------------------------
rr_issue 1501 open; rr_pr 151 closed yes feature/1501-x main               # registered and merged, a human merged it
mkc 1501 p1 "$PIPE"; p1="$p"; mkw 1501 p1-wt "$PIPE"; p1w="$p"; mks 1501 p1-scr "$PIPE"; p1s="$p"
# every kind of local data inside p1, made after its registration: ignored files, a nested scratch directory, a stash entry, a commit on no ref, an uncommitted tracked edit and an untracked file.
# None of it is checked any more (Decision 143), all of it travels with the folder, and all of it must come back byte for byte
printf 'ignored.log\nscratch-nested/\n' >> "$p1/.git/info/exclude"; echo log > "$p1/ignored.log"; mkdir -p "$p1/scratch-nested/deeper"; echo n > "$p1/scratch-nested/deeper/n.txt"
echo s >> "$p1/f"; "$G" -C "$p1" stash -q; rr_commit "$p1" local-only; echo edit >> "$p1/f"; echo note > "$p1/untracked-note.txt"
rr_issue 1502 open; rr_pr 152 closed yes feature/1502-x main               # merged, a session still works below the clone
mkc 1502 held "$PIPE"; held="$p"; mkdir -p "$held/sub/deeper"
rr_issue 1503 open; rr_pr 153 closed yes feature/1503-x main               # merged, and the clone is the next item's working directory
mkc 1503 next-a "$PIPE"; next_a="$p"
mkc 1503 next-b "$PIPE"; next_b="$p"
rr_issue 1513 open; rr_pr 163 open no feature/1513-x main                  # the follow-on item of next-b, open
rr_commit "$next_b" follow-on-registration                                  # next-b moved on by a commit before the follow-on item registered it: the two registrations hold two heads (review round 17, cleanup-reused-path-receipt-borrows-head)
rr_record 1513 clone "$next_b" item "$PIPE"
rr_issue 1504 open; rr_pr 154 closed yes feature/1504-x main               # squash merged, branches deleted
mkc 1504 squash "$PIPE"; squash="$p"; reg_sq="$(rr_field "$(rr_record_of "$squash")" head)"; rr_commit "$squash" c1; rr_commit "$squash" c2; rr_pr_head "$squash" 154
rr_issue 1505 closed; rr_pr 155 closed no feature/1505-x main              # closed without a merge, no disposition
mkc 1505 cu-bare "$PIPE"; cu_bare="$p"
rr_issue 1514 closed; rr_pr 164 closed no feature/1514-x main              # closed without a merge, a disposition line (it changes nothing)
mkc 1514 cu-disp "$PIPE"; cu_disp="$p"
rr_log 1514 "resource-disposition: path=$cu_disp disposition=discard decision=$URL"
rr_issue 1506 open; rr_pr 156 closed yes fix/1506-x main                   # a foreign session that has ended
mkc 1506 ended "$ENDED"; ended="$p"
rr_issue 742 open; rr_pr 200 open no "$REL" main                           # a release-branch item: the release PR is open
rr_issue 1511 open; rr_pr 161 closed yes feature/1511-x "$REL"
mks 1511 child-scr "$CHILD"; child_scr="$p"
mkc 742 pipe-rel "$PIPE" release; pipe_rel="$p"
unrec="$(rr_clone unrec)"; mkdir -p "$SCRATCH/orch-diff-zz1"; echo x > "$SCRATCH/orch-diff-zz1/arm.txt"
ALL="1501 1502 1503 1513 1504 1505 1514 1506 1511 742"
[ "$(rr_head_of "$squash")" != "$reg_sq" ] || fail "S1105 premise — the squash clone has no commit after its record, so its pre-move HEAD cannot differ from the registered SHA"
[ "$(rr_head_of "$p1")" != "$(rr_field "$(rr_record_of "$p1")" head)" ] || fail "S1105 premise — the first clone has no commit after its record, so its pre-move HEAD cannot differ from the registered SHA"

# --- the child's merge into the release branch: due at once, and whoever runs the cleanup moves it (no owner clause) ----
sect "the child's merge into the release branch"
cap child "$child_scr" scratch
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1511 742
out="$CLN_BEFORE"
expect_due "$child_scr" "S1105 a child's scratch is due at its merge into the release branch, from the manager's session too: the owner clause is gone (red now: active:owner-unverified)"
expect_keep "$pipe_rel" not-due "S1105 the pipeline clone is a scope=release record: not due while the release PR is open"
in_removed "$child_scr" "the child's scratch at its merge into the release branch (red now: kept for its owner)"
[ "$CLN_REMOVED" = " $child_scr" ] || fail "S1105 — the manager moved something else at a child's merge into a release branch: '$CLN_REMOVED'"
gone "$child_scr" "the child's scratch after the run"
one_since "$n0" "$src_child" "S1105 the child's scratch: one Trash call, on its physical source"
move_ok "$child_scr" "$src_child" "$id_child" "$hd_child" "$hs_child" "the child's scratch (a scratch receipt carries head=none head-source=none)"
there "$pipe_rel" "the pipeline clone while the release PR is open"; never_called "$pipe_rel" "the pipeline clone while the release PR is open"

# --- the manager's first pass, the merge into main read from the hosting service ---------------------------------------
sect "the manager's first pass"
cap p1 "$p1" clone; cap p1s "$p1s" scratch; cap sq "$squash" clone; cap cb "$cu_bare" clone; cap cd "$cu_disp" clone; cap en "$ended" clone
sum_p1="$(rr_tree_sum "$p1")"; head_p1="$(rr_head_of "$p1")"
[ "$hd_p1" != "$head_p1" ] && [ "$hs_p1" = registry ] || fail "S1105 premise — the registered head of the first clone ($hd_p1, $hs_p1) must differ from the head it holds ($head_p1)"
rr_session_add "$held/sub/deeper" "$next_a"   # a session works below the first clone, one in the second (the next item's working directory)
n0="$(rr_trash_n)"
rr_cleaner "$MGR" $ALL
out="$CLN_BEFORE"
expect_rc 0 "S1105 first report"
expect_result complete "S1105 the first report is complete"
expect_due "$p1" "S1105 registered and merged: the clone is due from the manager's session, with an uncommitted edit, an untracked file, a commit on no ref, a stash entry and ignored data (red now: dirty, local-commits, stash)"
expect_keep_only "$p1w" trash:not-movable-intact "S1105 (81) a registered linked worktree keeps its Git data outside its folder: kept trash:not-movable-intact, never due (green now: the base head keeps it so)"
expect_due "$p1s" "S1105 registered and merged: the scratch directory is due"
expect_due "$squash" "S1105 a squash-merged clone with commits on no ref is due (AC14; red now: local-commits)"
expect_due "$cu_bare" "S1105 closed without a merge and no disposition: due like a merged one (red now: closed-unmerged)"
expect_due "$cu_disp" "S1105 closed without a merge, with a disposition line: due, the line changes nothing"
expect_due "$ended" "S1105 a resource of an ended foreign session, merged into main, is due"
expect_keep "$held" active:session "S1105 a session works below the clone: kept, the session list holds a descendant (red now: no session list is read)"
expect_keep "$next_a" active:session "S1105 the clone is the next item's working directory: kept by the session list, not by the manager's own memory (red now)"
# (#1065, A108 addendum 3 rule I, one verdict per resource, the strictest) the open follow-on item keeps next-b, so no due line names it,
# although the merged item's record alone would make it due, and the clone is spelled the same in both records
l="$(rr_verdict "$next_b")"
case "$l" in *"keep $next_b item=#1513 reason="*not-due*) ;; *) fail "S1105 — next-b has no keep ... not-due line for the follow-on item: $l" ;; esac
if grep -q '^due ' <<<"$l"; then fail "S1105 — next-b has a due line although the open follow-on item keeps it (one verdict per resource, the strictest): $(grep '^due ' <<<"$l" | head -n 1)"; fi
expect_keep "$pipe_rel" not-due "S1105 the release PR is still open"
expect_unrecorded "$unrec" "S1105 an unrecorded clone is only reported"
expect_unrecorded "$SCRATCH/orch-diff-zz1" "S1105 an unrecorded directory is only reported"

for q in "$p1" "$p1s" "$squash" "$cu_bare" "$cu_disp" "$ended"; do in_removed "$q" "a due resource"; gone "$q" "a due resource"; done
for q in "$held" "$next_a" "$next_b" "$pipe_rel" "$unrec" "$SCRATCH/orch-diff-zz1" "$p1w"; do not_removed "$q" "a held, kept or unrecorded resource"; there "$q" "a held, kept or unrecorded resource"; never_called "$q" "a held, kept or unrecorded resource"; done
# (81) exactly one call a due resource, each with exactly -s -v <physical source>, and each receipt pins path, the REGISTERED head and its source, time, destination and identity
want="$(printf '%s\n' "-s -v $src_p1" "-s -v $src_p1s" "-s -v $src_sq" "-s -v $src_cb" "-s -v $src_cd" "-s -v $src_en" | LC_ALL=C sort)"
have="$(calls_since "$n0" | LC_ALL=C sort)"
[ "$want" = "$have" ] || fail "S1105 (81) — the first pass made other Trash calls than one -s -v <physical source> for each of the six due paths. wanted: $(tr '\n' '|' <<<"$want") got: $(tr '\n' '|' <<<"$have")"
move_ok "$p1" "$src_p1" "$id_p1" "$hd_p1" "$hs_p1" "a merged clone with local data of every kind: head= is the registered head, never the folder's last commit ($head_p1)"
move_ok "$p1s" "$src_p1s" "$id_p1s" "$hd_p1s" "$hs_p1s" "a scratch directory (head=none head-source=none)"
move_ok "$squash" "$src_sq" "$id_sq" "$hd_sq" "$hs_sq" "a squash-merged clone: head= is the registered SHA ($reg_sq), not its last commit when it moved"
move_ok "$cu_bare" "$src_cb" "$id_cb" "$hd_cb" "$hs_cb" "a closed-unmerged clone with no disposition"
move_ok "$cu_disp" "$src_cd" "$id_cd" "$hd_cd" "$hs_cd" "a closed-unmerged clone with a disposition line"
move_ok "$ended" "$src_en" "$id_en" "$hd_en" "$hs_en" "a resource of an ended foreign session"
all="$(cat "$FIX"/comment.*)"
grep -qF -- "resource-kept: path=$held reason=" <<<"$all" || fail "S1105 — the cleanup comment lacks the resource-kept line of the clone that is waiting"
rr_git_bad="$(rr_git_write_calls "$FIX/git-calls.txt")"
[ -z "$rr_git_bad" ] || fail "S1105 — the reporter or the cleaner ran a git write or fetch: $(printf '%s' "$rr_git_bad" | head -n 2 | tr '\n' '|')"
[ -d "$MAIN/.git/worktrees/p1-wt" ] && [ -d "$p1w" ] || fail "S1105 (81) — the linked worktree or its administrative data under the main checkout was changed"
wt_list="$("$G" -C "$MAIN" worktree list --porcelain)"
grep -qF -- "worktree $p1w" <<<"$wt_list" || fail "S1105 (81) — the main checkout no longer lists the linked worktree"
# the second report: no due line at all (the two clones with a session in them are kept by the reporter, next-b by its follow-on item, the worktree for being no intact move)
out="$CLN_AFTER"
expect_result complete "S1105 the second report is complete (red now: the receipts of addendum 10 are not read)"
expect_keep_only "$p1w" trash:not-movable-intact "S1105 (81) the second report still keeps the worktree trash:not-movable-intact"
expect_no_due "S1105 the second report (red now)"
expect_no_witness "S1105"

# --- (81) restore the first moved clone: every file, Git datum, the uncommitted, untracked, stashed, ignored and local data, the nested scratch and the last commit come back ------
sect "the restore of the first moved clone"
dest_p1="$(rr_dec "$(rr_field "$(rr_receipt "$p1" | head -n 1)" trash)")"
if [ -d "$dest_p1" ] && [ ! -e "$p1" ]; then
  mv "$dest_p1" "$p1" || fail "S1105 (81) — the fixture could not put the moved clone back"
  [ "$(rr_tree_sum "$p1")" = "$sum_p1" ] || fail "S1105 (81) — after the restore the files, Git data (the stash included), the uncommitted edit, the untracked file, the ignored and local data or the nested scratch differ from before the move"
  [ "$(rr_head_of "$p1")" = "$head_p1" ] || fail "S1105 (81) — after the restore the last commit (a commit on no ref) differs from before the move"
  [ "$(rr_ident "$p1")" = "$id_p1" ] || fail "S1105 (81) — the restored folder is not the original object (device:inode)"
  grep -q edit "$p1/f" && [ -f "$p1/untracked-note.txt" ] && [ -f "$p1/ignored.log" ] && [ -f "$p1/scratch-nested/deeper/n.txt" ] || fail "S1105 (81) — after the restore the uncommitted edit, the untracked file, the ignored file or the nested scratch is not there"
  [ "$("$G" -C "$p1" stash list | wc -l | tr -d ' ')" = 1 ] || fail "S1105 (81) — after the restore the stash entry of the clone is not there"
  # a folder that stands in its place again is judged again, whatever receipt names its path (an apparent receipt for a folder in place falsifies the contract)
  rr_run --session "$MGR" --scan "$SCRATCH" 1501
  expect_due "$p1" "S1105 (81) a restored folder is judged again: the old receipt names its path, and the reporter prints its verdict (red now: the receipt hides it)"
  rm -rf "$p1"
  # a different object at the path is a folder in place too
  p1b="$(rr_clone p1)"; rr_commit "$p1b" other-object; rr_push_ref "$p1b" wip/726-p1
  rr_run --session "$MGR" --scan "$SCRATCH" 1501
  expect_due "$p1b" "S1105 (81) a different object at a path that a receipt names is judged again too (red now: the receipt hides it)"
  rm -rf "$p1b"
  rr_run --session "$MGR" --scan "$SCRATCH" 1501
  expect_no_line "$p1" "S1105 (81) control, green now: with the folder gone, the receipt of its own item explains the missing path"
else
  fail "S1105 (81) — the destination of the first receipt is not a directory or the original is still there: $dest_p1"
fi

# --- the sessions end, the follow-on merges, the release merges into main: the second pass moves the rest ----------------
sect "the second pass"
rr_session_clear
rr_pr_state 163 closed yes
rr_pr_state 200 closed yes
cap held "$held" clone; cap na "$next_a" clone; cap nb "$next_b" clone 1503; cap nc "$next_b" clone 1513; cap pr "$pipe_rel" clone   # next-b: the head of each of its two registrations
n0="$(rr_trash_n)"
rr_cleaner "$MGR" $ALL
out="$CLN_BEFORE"
expect_due "$held" "S1105 once the session below it is over the clone is due (red now: the receipts of the first pass are not read, so this report is incomplete and prints no due line)"
expect_due "$next_a" "S1105 once no session works in it the clone is due"
expect_due "$pipe_rel" "S1105 the pipeline clone is due once the release PR merged into main"
for q in "$held" "$next_a" "$next_b" "$pipe_rel"; do in_removed "$q" "the second pass"; gone "$q" "the second pass"; done
want="$(printf '%s\n' "-s -v $src_held" "-s -v $src_na" "-s -v $src_nb" "-s -v $src_pr" | LC_ALL=C sort)"
have="$(calls_since "$n0" | LC_ALL=C sort)"
[ "$want" = "$have" ] || fail "S1105 (81) — the second pass made other Trash calls than one for each of the four due paths (next-b once, though two records name it). wanted: $(tr '\n' '|' <<<"$want") got: $(tr '\n' '|' <<<"$have")"
move_ok "$held" "$src_held" "$id_held" "$hd_held" "$hs_held" "the clone whose session ended"
move_ok "$next_a" "$src_na" "$id_na" "$hd_na" "$hs_na" "the clone that is no longer the next item's working directory"
move_ok "$pipe_rel" "$src_pr" "$id_pr" "$hd_pr" "$hs_pr" "the pipeline clone after the release merge"
[ "$(rr_receipt "$next_b" | grep -c .)" = 2 ] || fail "S1105 (81) — next-b is a record of two items: expected one receipt for each record of the moved folder, got $(rr_receipt "$next_b" | grep -c .)"
# review round 17 (cleanup-reused-path-receipt-borrows-head): the two registrations of next-b hold two DIFFERENT heads (the follow-on item registered it after a commit), so each receipt can only be right
# when it states the head of ITS OWN registration: one that borrowed the first registration's head for both would fail the second line below
{ [ "${#hd_nb}" = 40 ] && [ "${#hd_nc}" = 40 ] && [ "$hd_nb" != "$hd_nc" ] && [ "$hs_nb" = registry ] && [ "$hs_nc" = registry ]; } || fail "S1105 premise — the two registrations of next-b must hold two different full heads from the registry: #1503 '$hd_nb' ($hs_nb), #1513 '$hd_nc' ($hs_nc)"
grep -qF -- "resource-removed: path=$next_b head=$hd_nb head-source=$hs_nb " "$FIX"/comment.1503.* 2>/dev/null || fail "S1105 (81) — the cleanup comment of #1503 has no receipt for next-b with the head and head-source that ITS registration recorded ($hd_nb, $hs_nb)"
grep -qF -- "resource-removed: path=$next_b head=$hd_nc head-source=$hs_nc " "$FIX"/comment.1513.* 2>/dev/null || fail "S1105 (81) — the cleanup comment of #1513 has no receipt for next-b with the head and head-source that ITS registration recorded ($hd_nc, $hs_nc), not the first registration's ($hd_nb)"
out="$CLN_AFTER"
expect_result complete "S1105 the report after the second pass"
expect_no_due "S1105 the report after the second pass (the worktree's own verdict is a keep, asserted above)"
left="$(ls "$SCRATCH" | tr '\n' ' ')"
[ "$left" = "orch-diff-zz1 unrec " ] || fail "S1105 — the scan directory holds '$left', expected only the two unrecorded paths"
[ "$(ls -A "$W/wts" | tr '\n' ' ')" = "p1-wt " ] || fail "S1105 (81) — the worktree directory holds '$(ls -A "$W/wts" | tr '\n' ' ')', expected only the linked worktree, kept"
leak_dir_empty "$LEAK" "S1105 after the moves"

# --- (81) two equal basenames: each destination is the folder that moved, whatever the Trash called it ---------------------
sect "two equal basenames"
SCRATCH="$W/scan-dup"; mkdir -p "$SCRATCH"   # each section below has a scan directory of its own: a report is as slow as the clones it has to read
rr_issue 1590 open; rr_pr 290 closed yes feature/1590-x main; rr_issue 1591 open; rr_pr 291 closed yes feature/1591-x main
da="$(rr_clone_in "$SCRATCH" dup)"; rr_record 1590 clone "$da" item "$PIPE"
db="$(rr_clone_in "$LEAK" dup)"; rr_record 1591 clone "$db" item "$PIPE"
printf 'ignored.log\n' >> "$da/.git/info/exclude"; echo log > "$da/ignored.log"; printf 'ignored.log\n' >> "$db/.git/info/exclude"; echo log > "$db/ignored.log"
cap da "$da" clone; cap db "$db" clone; sum_da="$(rr_tree_sum "$da")"; sum_db="$(rr_tree_sum "$db")"
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1590 1591
in_removed "$da" "two clones with one basename: the first"; in_removed "$db" "two clones with one basename: the second"
[ "$(( $(rr_trash_n) - n0 ))" = 2 ] || fail "S1105 (81) — two due clones with the same basename: expected two Trash calls, got $(( $(rr_trash_n) - n0 )): $(calls_since "$n0" | tr '\n' '|')"
move_ok "$da" "$src_da" "$id_da" "$hd_da" "$hs_da" "the first of two equal basenames"
move_ok "$db" "$src_db" "$id_db" "$hd_db" "$hs_db" "the second of two equal basenames"
ta="$(rr_dec "$(rr_field "$(rr_receipt "$da" | head -n 1)" trash)")"; tb="$(rr_dec "$(rr_field "$(rr_receipt "$db" | head -n 1)" trash)")"
[ -n "$ta" ] && [ "$ta" != "$tb" ] || fail "S1105 (81) — two folders with one basename got one destination in their receipts: $ta"
[ "$(rr_ident "$ta")" = "$id_da" ] && [ "$(rr_ident "$tb")" = "$id_db" ] || fail "S1105 (81) — a receipt's destination is the other folder's (the destination follows the identity, never the basename)"
if [ -d "$ta" ] && [ -d "$tb" ]; then
  mv "$ta" "$da" && mv "$tb" "$db" || fail "S1105 (81) — the fixture could not put the two folders back"
  [ "$(rr_tree_sum "$da")" = "$sum_da" ] && [ "$(rr_tree_sum "$db")" = "$sum_db" ] || fail "S1105 (81) — after the restore the files, Git data or ignored data of a clone differ from before the move"
  [ "$(rr_head_of "$da")" = "$hd_da" ] && [ "$(rr_head_of "$db")" = "$hd_db" ] || fail "S1105 (81) — after the restore a last commit differs from before the move"
else fail "S1105 (81) — a receipt of the two equal basenames names no directory of the Trash: nothing can be put back"; fi
rr_run --session "$MGR" --scan "$SCRATCH" 1590 1591
expect_due "$da" "S1105 (81) the first restored folder is judged again (red now: its receipt hides it)"
expect_due "$db" "S1105 (81) the second restored folder is judged again (red now: its receipt hides it)"
rm -rf "$da" "$db"
leak_dir_empty "$LEAK" "S1105 after the two-basenames world"

# --- the stash and the worktree: a keep, never a move (81) -----------------------------------------------------------------
sect "the stash and the worktree"
SCRATCH="$W/scan-st"; mkdir -p "$SCRATCH"
echo s >> "$MAIN/f"; "$G" -C "$MAIN" stash -q
st3="$("$G" -C "$MAIN" rev-parse 'stash@{0}')"
rr_issue 1562 open; rr_pr 202 closed yes feature/1562-x main
rr_record 1562 stash "$st3" item "$PIPE"; rr_log 1562 "resource-disposition: path=$st3 disposition=archive:archive/1562-stash decision=$URL"
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1562
out="$CLN_BEFORE"
expect_result complete "S1105 (81) the report of the stash world"
expect_keep "$st3" trash:not-movable-intact "S1105 (81) a standalone stash SHA, merged, is kept trash:not-movable-intact, never due (green now: the base head keeps it so; a disposition line is not read under Decision 143 and changes nothing)"
zero_since "$n0" "S1105 (81) a stash SHA and a linked worktree: zero move attempts"
[ "$("$G" -C "$MAIN" stash list | wc -l | tr -d ' ')" = 1 ] || fail "S1105 (81) — the stash list of the main checkout changed"
[ -d "$p1w" ] || fail "S1105 (81) — the worktree is gone"
"$G" -C "$MAIN" stash drop -q 'stash@{0}'   # the fixture's own stash, not the cleaner's (the later worlds use a clean main checkout)

# --- a path that is gone and has no receipt is missing evidence; a receipt of another item does not explain it (red now) ----
sect "missing evidence and receipts"
SCRATCH="$W/scan-rcp"; mkdir -p "$SCRATCH"
rr_issue 1510 open; rr_pr 160 closed yes feature/1510-x main               # a person removed the clone by hand
mkc 1510 hand "$PIPE"; hand="$p"; rm -r "$hand"
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1510
out="$CLN_BEFORE"
expect_result incomplete "S1105 a recorded clone that is gone and has no receipt makes the report incomplete"
expect_keep "$hand" unverifiable "S1105 control, green now: a missing folder with no receipt is missing evidence (an unverifiable: reason; addendum 10: a missing path alone is a keep), never a due path"
removed_line "$hand" && fail "S1105 — the cleaner wrote a resource-removed line for a folder it did not move: $(rr_receipt "$hand" | head -n 1)"
zero_since "$n0" "S1105 a folder that is gone"
# three folders moved to the Trash by hand, each with a well-formed receipt that sits somewhere else: (a) only in the comment of another item,
# (b) in the comment of its own item but for another path, (c) in the comment of its own item for the exact path
rr_issue 1610 open; rr_pr 610 closed yes feature/1610-x main; rr_issue 1611 open; rr_pr 611 closed yes feature/1611-x main
rr_issue 1612 open; rr_pr 612 closed yes feature/1612-x main; rr_issue 1613 open; rr_pr 613 closed yes feature/1613-x main
mkc 1610 rs-a "$PIPE"; rsa="$p"; rsa_h="$(rr_head_of "$rsa")"; rsa_id="$(rr_ident "$rsa")"; mv "$rsa" "$RR_TRASH_DIR/rs-a"
mkc 1612 rs-b "$PIPE"; rsb="$p"; rsb_h="$(rr_head_of "$rsb")"; rsb_id="$(rr_ident "$rsb")"; mv "$rsb" "$RR_TRASH_DIR/rs-b"
mkc 1613 rs-c "$PIPE"; rsc="$p"; rsc_h="$(rr_head_of "$rsc")"; rsc_id="$(rr_ident "$rsc")"; mv "$rsc" "$RR_TRASH_DIR/rs-c"
# (the receipts written here use the older grammar, no head-source=: the matching by item and exact path is the rule under test, and S1104 holds the grammar of addendum 10)
rr_cleanup_comment 1611 "$MGR" "$(rr_receipt_line "$(rr_enc "$rsa")" "$rsa_h" - "$(rr_enc "$RR_TRASH_DIR/rs-a")" "$rsa_id")"
rr_cleanup_comment 1612 "$MGR" "$(rr_receipt_line "$(rr_enc "$rsb-x")" "$rsb_h" - "$(rr_enc "$RR_TRASH_DIR/rs-b")" "$rsb_id")"
rr_cleanup_comment 1613 "$MGR" "$(rr_receipt_line "$(rr_enc "$rsc")" "$rsc_h" - "$(rr_enc "$RR_TRASH_DIR/rs-c")" "$rsc_id")"
rr_run --session "$MGR" --scan "$SCRATCH" 1610 1611
expect_keep "$rsa" unverifiable "S1105 (82) a receipt in the comment of another item does not explain a missing folder: it explains the registration of its own item only (green now: the base head matches by item)"
expect_result incomplete "S1105 (82) the report with a receipt on the wrong item is incomplete (green now)"
rr_run --session "$MGR" --scan "$SCRATCH" 1612
expect_keep "$rsb" unverifiable "S1105 (82) control, green now: a receipt of the right item for another path does not explain it"
expect_result incomplete "S1105 (82) control, green now: and the report is incomplete"
rr_run --session "$MGR" --scan "$SCRATCH" 1613
expect_no_line "$rsc" "S1105 (82) control, green now: the receipt of its own item and exact path explains the missing folder"
expect_result complete "S1105 (82) control, green now: and the report is complete"
rm -rf "$RR_TRASH_DIR/rs-a" "$RR_TRASH_DIR/rs-b" "$RR_TRASH_DIR/rs-c"   # the fixture's own entries

# --- (82) every outcome of the move that is not a verified move ---------------------------------------------------------------
sect "the failure worlds"
SCRATCH="$W/scan-fm"; mkdir -p "$SCRATCH"
FM_N=0
fm_arm() { # mode token present|missing none|same|copy desc -> a merged clean clone cleaned with that Trash mode (the caller may set RR_TRASH_CMD or RR_TRASH_DIR for the call)
  local mode="$1" token="$2" srcstate="$3" recov="$4" d="S1105 (82) $5" fm_i fm_p fm_src fm_id fm_sum fm_h tl0 n0 kl rec rid ncalls expect_calls=1
  FM_N=$((FM_N + 1)); fm_i=$((1700 + FM_N))
  rr_issue "$fm_i" open; rr_pr $((900 + FM_N)) closed yes "feature/$fm_i-x" main
  mkc "$fm_i" "fm$FM_N" "$PIPE"; fm_p="$p"
  fm_src="$(rr_phys "$fm_p")"; fm_id="$(rr_ident "$fm_p")"; fm_h="$(rr_head_of "$fm_p")"; fm_sum="$(rr_tree_sum "$fm_p")"
  tl0="$(ls -A "$RR_TRASH_DIR" 2>/dev/null)"; n0="$(rr_trash_n)"
  RR_TRASH_MODE="$mode" rr_cleaner "$MGR" "$fm_i"
  case "$token" in trash:unavailable) expect_calls=0 ;; esac
  ncalls=$(( $(rr_trash_n) - n0 ))
  [ "$ncalls" = "$expect_calls" ] || fail "$d — $ncalls Trash call(s), expected $expect_calls: $(calls_since "$n0" | tr '\n' '|')"
  if [ "$expect_calls" = 1 ]; then [ "$(calls_since "$n0")" = "-s -v $fm_src" ] || fail "$d — the call was not exactly -s -v <physical source>: $(calls_since "$n0") (source $fm_src)"; fi
  case "$token" in trash:unavailable|trash:failed) [ "$(ls -A "$RR_TRASH_DIR" 2>/dev/null)" = "$tl0" ] || fail "$d — the Trash holds an entry that this attempt made, though nothing moved" ;; esac
  kl="$(cat "$FIX"/comment.$fm_i.* 2>/dev/null | grep -F -- "resource-kept: path=$(rr_enc "$fm_p") reason=$token" | head -n 1)"
  [ -n "$kl" ] || fail "$d — the cleanup comment has no resource-kept line with reason $token for the folder"
  [ -z "$(rr_receipt "$fm_p")" ] || fail "$d — a resource-removed line names a folder that was not verifiably moved: $(rr_receipt "$fm_p" | head -n 1)"
  [ -z "$CLN_REMOVED" ] || fail "$d — the cleaner counted a verified move: $CLN_REMOVED"
  case "$srcstate" in
    present)
      [ -d "$fm_p" ] && [ "$(rr_ident "$fm_p")" = "$fm_id" ] && [ "$(rr_tree_sum "$fm_p")" = "$fm_sum" ] || fail "$d — the source is not in place and unchanged"
      ;;
    missing) [ ! -e "$fm_p" ] || fail "$d — the source is still there" ;;
  esac
  case "$token" in
    trash:uncertain)
      [ "$(rr_field "$kl" source)" = "$srcstate" ] || fail "$d — the keep says source=$(rr_field "$kl" source), the source is $srcstate"
      rec="$(rr_dec "$(rr_field "$kl" recovery)")"; rid="$(rr_field "$kl" identity)"
      case "$recov" in
        none) [ "$(rr_field "$kl" recovery)" = none ] || fail "$d — the keep names a recovery location where none exists: $(rr_field "$kl" recovery)" ;;
        same|copy)
          if [ -e "$rec" ]; then
            [ "$rid" = "$(rr_ident "$rec")" ] || fail "$d — the keep's identity= $rid is not the identity of the recovery location $rec ($(rr_ident "$rec"))"
            [ "$(rr_tree_sum "$rec")" = "$fm_sum" ] || fail "$d — the surviving copy at the recovery location is not intact"
            if [ "$recov" = same ]; then [ "$rid" = "$fm_id" ] || fail "$d — the recovery location is not the original object"; else [ "$rid" != "$fm_id" ] || fail "$d — the recovery location should be a copy, it is the original"; fi
          else fail "$d — the keep names a recovery location that does not exist: $rec"; fi
          ;;
      esac
      ;;
  esac
  # the second report: a surviving source is still due (the keep explains it); a missing one is missing evidence; neither is a verified move
  out="$CLN_AFTER"
  case "$srcstate" in
    present) expect_result complete "$d second report"; grep -qxF -- "due $fm_p item=#$fm_i" <<<"$out" || fail "$d — the second report does not list the surviving folder as due (a true keep explains it): $(grep -F "$fm_p" <<<"$out" | head -n 1)" ;;
    missing) expect_result incomplete "$d second report"; expect_keep "$fm_p" unverifiable "$d second report: a missing folder with no receipt is missing evidence" ;;
  esac
  rr_git_bad="$(rr_git_write_calls "$FIX/git-calls.txt")"
  [ -z "$rr_git_bad" ] || fail "$d — a git write or fetch followed: $(printf '%s' "$rr_git_bad" | head -n 2 | tr '\n' '|')"
  # no automatic retry of what is uncertain: a second pass makes no call on that source (a missing source is an incomplete report, no due line at all)
  if [ "$token" = trash:uncertain ] && [ "$srcstate" = present ]; then
    n0="$(rr_trash_n)"; RR_TRASH_MODE="$mode" rr_cleaner "$MGR" "$fm_i"; zero_since "$n0" "$d: a second pass after an uncertain attempt (no automatic retry)"
  fi
  rm -rf "$fm_p"   # the fixture's own folder, if it survived: the next report reads only the clones of its own world
}
RR_TRASH_CMD="$W/no-such-trash" fm_arm ok trash:unavailable present none "the command is unavailable: kept trash:unavailable before any call"
RR_TRASH_DIR="$W/no-such-trash-dir" fm_arm ok trash:unavailable present none "the Trash is unavailable: kept trash:unavailable before any call"
fm_arm fail trash:failed present none "the command fails before any move: a known no-move failure"
fm_arm failafter trash:uncertain missing same "the command fails after it moved the folder: uncertain, source missing, the Trash entry is the evidenced recovery location"
fm_arm nomove trash:uncertain present none "exit 0 with a Moved line and no move: uncertain, source present, no recovery location"
fm_arm copy trash:uncertain missing copy "exit 0 with a copy instead of the move: uncertain, the copy is another object and stays"
fm_arm copykeep trash:uncertain present copy "exit 0 with a copy next to the surviving source: uncertain, both survive"
fm_arm other trash:uncertain missing same "the reported destination is not where the folder is: uncertain, the real entry is found by identity"
fm_arm srcother trash:uncertain missing same "the reported source is not the argument: uncertain"
fm_arm garbled trash:uncertain missing same "no Moved line, exit 0, the folder gone: uncertain"
fm_arm two trash:uncertain missing same "two Moved lines: no one unambiguous location, uncertain"
fm_arm symlink trash:uncertain missing same "the destination is a link, no real directory: uncertain"
fm_arm outside trash:uncertain missing same "the destination is outside the Trash: uncertain"
# the Trash of the case ends the arms with every surviving copy still in it: nothing was deleted or emptied
[ -n "$(ls -A "$RR_TRASH_DIR")" ] || fail "S1105 (82) — the fixture's Trash is empty after the arms that leave copies in it"
# a lost receipt: the move happened, the comment write failed: the receipt is retained and posted again, never the move
rr_issue 1750 open; rr_pr 950 closed yes feature/1750-x main
mkc 1750 lost "$PIPE"; lost="$p"; cap lost "$lost" clone
n0="$(rr_trash_n)"
CLN_POST_FAIL=1 rr_cleaner "$MGR" 1750
one_since "$n0" "$src_lost" "S1105 (82) a lost receipt: the move itself is one call"
[ ! -e "$lost" ] || fail "S1105 (82) — the folder is still there after a verified move"
case " $CLN_LOGFAIL " in *" $lost "*) ;; *) fail "S1105 (82) — the logging failure is not reported for the moved folder" ;; esac
[ -z "$(rr_receipt "$lost")" ] || fail "S1105 (82) — a receipt reached the comments although the write failed"
[ -n "$CLN_PENDING" ] || fail "S1105 (82) — the receipt was not retained after the failed comment write"
out="$CLN_AFTER"
expect_result incomplete "S1105 (82) until the receipt is durable, the second report treats the moved folder as missing evidence"
expect_keep "$lost" unverifiable "S1105 (82) a moved folder whose receipt was not posted is missing evidence, not an absence"
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1750
zero_since "$n0" "S1105 (82) a pass over the missing folder makes no call"
rr_cleaner_post
rr_cleaner "$MGR" 1750
out="$CLN_AFTER"
zero_since "$n0" "S1105 (82) posting the same receipt again is not a second move"
move_ok "$lost" "$src_lost" "$id_lost" "$hd_lost" "$hs_lost" "the receipt posted after the failed write (the same receipt, with the registered head and its source)"
expect_result complete "S1105 (82) with the receipt durable the report is complete"
expect_no_line "$lost" "S1105 (82) and the receipt explains the missing folder"
leak_dir_empty "$LEAK" "S1105 after the failure worlds"

# --- (80), and its successor under addendum 10: the two due facts varied once each against a passing world, and the changes between the two reports ---------------------
# The passing world is a clone of a merged item that no session works in. An open pull request and a session below the folder keep it (zero Trash calls); a pull request closed without a merge, a session in a directory
# whose name only begins like the folder's, and a commit or an edit made between the two reports change nothing: the folder moves once, and its receipt states the REGISTERED head. A folder swapped for another
# instance between the reports and one reassigned to an open item between the reports are keeps with zero calls (the fresh report and the identity check at the action).
sect "the (80) worlds"
SCRATCH="$W/scan-z"; mkdir -p "$SCRATCH"
Z_N=0
z_new() { # name -> a recorded clone of a merged item, clean and unheld (the passing world): $zp, $zi, $zid, $zsrc, the registered head $zh and its source $zhs, and the call mark $zn0
  Z_N=$((Z_N + 1)); zi=$((1800 + Z_N)); rr_issue "$zi" open; rr_pr $((1000 + Z_N)) closed yes "feature/$zi-x" main
  mkc "$zi" "$1" "$PIPE"; zp="$p"; zid="$(rr_ident "$zp")"; zsrc="$(rr_phys "$zp")"
  cap zc "$zp" clone; zh="$hd_zc"; zhs="$hs_zc"; zn0="$(rr_trash_n)"
}
z_zero() { # desc -> no Trash call since z_new, and the folder is in place with its identity (then the fixture's own folder goes: the next report reads only its own world)
  zero_since "$zn0" "S1105 (80) $1"
  [ -d "$zp" ] && [ "$(rr_ident "$zp")" = "$zid" ] || fail "S1105 (80) — $1: the folder is not in place with its identity"
  rm -rf "$zp"
}
z_moved() { # desc -> the passing world moves once, on its physical source, and the receipt states the head that the registry recorded
  one_since "$zn0" "$zsrc" "S1105 (80) control — $1"
  move_ok "$zp" "$zsrc" "$zid" "$zh" "$zhs" "S1105 (80) control — $1"
}
z_new z-open; rr_pr_state $((1000 + Z_N)) open no
rr_cleaner "$MGR" "$zi"; out="$CLN_BEFORE"
expect_keep "$zp" not-due "S1105 (80) an open item"; z_zero "an open item: not due"
z_new z-closed; rr_pr_state $((1000 + Z_N)) closed no; rr_issue "$zi" closed
rr_cleaner "$MGR" "$zi"; out="$CLN_BEFORE"
expect_due "$zp" "S1105 (80) a pull request closed without a merge is due like a merged one: no disposition is asked for (red now: closed-unmerged)"; z_moved "a closed item without a disposition"
z_new z-cwd; mkdir -p "$zp/sub/deeper"
rr_session_add "$zp/sub/deeper"; rr_cleaner "$MGR" "$zi"; out="$CLN_BEFORE"; rr_session_clear
expect_keep "$zp" active:session "S1105 (80) a session whose working directory is a descendant of the folder (red now: no session list is read)"; z_zero "a session working directory in a descendant"
z_new z-near; mkdir -p "$zp-sibling"
rr_session_add "$zp-sibling"; rr_cleaner "$MGR" "$zi"; rr_session_clear
z_moved "a session in a directory whose name only begins like the folder's does not hold it, so the folder moves (the control of the descendant arm)"
rm -rf "$zp-sibling"
z_new z-swap
CLN_BETWEEN='mv "$p" "$p.old" && "$G" clone -q "$ORIGIN" "$p" 2>/dev/null && "$G" -C "$p" checkout -q -b wip/726-z-swap' rr_cleaner "$MGR" "$zi"
zero_since "$zn0" "S1105 (80) a folder replaced by another instance between the reports (changed identity)"
[ -d "$zp/.git" ] && [ "$(rr_ident "$zp")" != "$zid" ] || fail "S1105 (80) premise — the swap did not put another instance at the path"
rm -rf "$zp" "$zp.old"
z_new z-head
CLN_BETWEEN='rr_commit "$p" late' rr_cleaner "$MGR" "$zi"
z_moved "a commit made between the two reports changes nothing: the folder still moves, and the receipt states the registered head, not the new one (red now: the fresh report keeps a clone with a commit on no ref)"
z_new z-keep
CLN_BETWEEN='echo late > "$p/late.txt"' rr_cleaner "$MGR" "$zi"
z_moved "an uncommitted file that appears between the two reports changes nothing: it travels with the folder (red now: the fresh report keeps a dirty clone)"
zd="$(rr_dec "$(rr_field "$(rr_receipt "$zp" | head -n 1)" trash)")"
[ -f "$zd/late.txt" ] || fail "S1105 (80) — the file made between the two reports did not travel with the folder: $zd/late.txt"
rr_issue 1899 open; rr_pr 1099 open no feature/1899-x main; rr_log 1899 "# no records yet"
z_new z-reassign
CLN_BETWEEN='rr_record 1899 clone "$p" item "$PIPE"' rr_cleaner "$MGR" "$zi" 1899; z_zero "a folder reassigned to an open item between the reports"
z_new z-twin; zsrc="$(rr_phys "$zp")"; cp -R "$zp" "$SCRATCH/z-twin-copy"
rr_cleaner "$MGR" "$zi"; out="$CLN_BEFORE"
expect_unrecorded "$SCRATCH/z-twin-copy" "S1105 (80) an unrecorded twin of a due clone is only reported"
one_since "$zn0" "$zsrc" "S1105 (80) the recorded clone moves, its unrecorded twin does not: one call, on the recorded source"
never_called "$SCRATCH/z-twin-copy" "an unrecorded twin"; there "$SCRATCH/z-twin-copy" "an unrecorded twin"
rm -rf "$SCRATCH/z-twin-copy"
leak_dir_empty "$LEAK" "S1105 after the (80) worlds"

# --- an incomplete report moves nothing; the same world complete moves it ----------------------------------------------------
sect "the incomplete report, the manager's own clone and the role clones"
SCRATCH="$W/scan-inc"; mkdir -p "$SCRATCH"
rr_issue 1520 open; rr_pr 170 closed yes feature/1520-x main
mkc 1520 inc "$PIPE"; inc="$p"; mks 1520 inc-scr "$PIPE"; inc_s="$p"
n0="$(rr_trash_n)"
for sm in missing malformed-relative; do   # a session list that is not there, and one with a line that is no absolute path: the fact "no session works in it" cannot be established
  RR_SESSIONS_MODE="$sm" rr_cleaner "$MGR" 1520
  out="$CLN_BEFORE"
  expect_result incomplete "S1105 an unusable session list ($sm) makes the report incomplete (red now: the reporter reads no session list)"
  expect_keep "$inc" unverifiable:sessions "S1105 an unusable session list ($sm): the clone is a keep, never due"
  expect_keep "$inc_s" unverifiable:sessions "S1105 an incomplete run prints no due line, not even for a scratch directory ($sm)"
  [ -z "$CLN_REMOVED" ] || fail "S1105 — an incomplete report ($sm) moved something: $CLN_REMOVED"
  zero_since "$n0" "S1105 (80) an incomplete report ($sm)"
  there "$inc" "an incomplete report ($sm)"; there "$inc_s" "an incomplete report ($sm)"
done
rr_cleaner "$MGR" 1520
in_removed "$inc" "the same world with a working session list"; in_removed "$inc_s" "the same world with a working session list"
leak_dir_empty "$LEAK" "S1105 after the incomplete-report world"

# --- the manager's own clone and a running pipeline are untouched -------------------------------------------------------
SCRATCH="$W/scan-self"; mkdir -p "$SCRATCH"
rr_issue 1530 open; rr_pr 180 closed yes feature/1530-x main
rr_issue 1531 open; rr_pr 181 open no feature/1531-x main
mgr="$(rr_clone mgr)"; rr_record 1530 clone "$mgr" item "$PIPE"
runp="$(rr_clone runp)"; rr_record 1531 clone "$runp" item "$PIPE"
n0="$(rr_trash_n)"
CLN_CWD="$mgr" rr_cleaner "$MGR" 1530 1531
out="$CLN_BEFORE"
expect_keep "$mgr" self "S1105 the clone the manager runs in is kept, never due"
expect_keep "$runp" not-due "S1105 a running pipeline (its PR is open) is kept"
[ -z "$CLN_REMOVED" ] || fail "S1105 — the manager moved the clone it runs in or a running pipeline: $CLN_REMOVED"
zero_since "$n0" "S1105 (80) the manager's own clone and a running pipeline"
there "$mgr" "the manager's own clone"; there "$runp" "a running pipeline's clone"

# --- A108 addendum 2 (N9), under addendum 10: a role clone travels with the pipeline clone that holds it, whatever work it holds (S1114 proves it on the real launcher) ---
SCRATCH="$W/scan-role"; mkdir -p "$SCRATCH"
rr_issue 1540 open; rr_pr 190 closed yes feature/1540-x main
mkc 1540 rc-clean "$PIPE"; rc_clean="$p"; rcl_clean="$(rr_role_clone "$rc_clean" 1540 Developer)"
rr_issue 1541 open; rr_pr 191 closed yes feature/1541-x main
mkc 1541 rc-dirty "$PIPE"; rc_dirty="$p"; rcl_dirty="$(rr_role_clone "$rc_dirty" 1541 Developer)"
rr_role_edit "$rcl_dirty"; rr_role_commit "$rcl_dirty"; rr_role_untracked "$rcl_dirty"   # an uncommitted edit, a commit that only this role clone holds, and an untracked file
[ -d "$rcl_clean/.git" ] && [ -d "$rcl_dirty/.git" ] || fail "S1105 — the fixture could not make the role clones"
cap rc "$rc_clean" clone; cap rd "$rc_dirty" clone
sum_rc="$(rr_tree_sum "$rc_clean")"; sum_rd="$(rr_tree_sum "$rc_dirty")"; rel_rd="${rcl_dirty#"$rc_dirty"/}"
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1540 1541
out="$CLN_BEFORE"
expect_due "$rc_clean" "S1105 a merged clone whose role clone is clean is due"
expect_due "$rc_dirty" "S1105 a merged clone whose role clone holds an edit, a commit and an untracked file is due too: its contents travel with it (red now: role-clone:dirty)"
in_removed "$rc_clean" "a due clone moves whole, its role clone with it"
gone "$rc_clean" "a due clone moves whole, its role clone with it"
gone "$rcl_clean" "the role clone of a moved clone"
in_removed "$rc_dirty" "a due clone moves whole, its edited role clone with it (red now: kept for the role clone's work)"
gone "$rc_dirty" "a due clone moves whole, its edited role clone with it"
gone "$rcl_dirty" "the edited role clone of a moved clone"
want="$(printf '%s\n' "-s -v $src_rc" "-s -v $src_rd" | LC_ALL=C sort)"
have="$(calls_since "$n0" | LC_ALL=C sort)"
[ "$want" = "$have" ] || fail "S1105 — a role clone makes no Trash call of its own: it travels inside its clone. wanted: $(tr '\n' '|' <<<"$want") got: $(tr '\n' '|' <<<"$have")"
move_ok "$rc_clean" "$src_rc" "$id_rc" "$hd_rc" "$hs_rc" "a clone with a clean launcher-made role clone"
move_ok "$rc_dirty" "$src_rd" "$id_rd" "$hd_rd" "$hs_rd" "a clone with an edited launcher-made role clone"
rcd="$(rr_dec "$(rr_field "$(rr_receipt "$rc_clean" | head -n 1)" trash)")"
rdd="$(rr_dec "$(rr_field "$(rr_receipt "$rc_dirty" | head -n 1)" trash)")"
if [ -d "$rcd" ] && [ -d "$rdd" ]; then
  [ "$(rr_tree_sum "$rcd")" = "$sum_rc" ] || fail "S1105 (81) — the moved clone's role clone, its run directories and Git data differ from before the move"
  [ "$(rr_tree_sum "$rdd")" = "$sum_rd" ] || fail "S1105 (81) — the moved clone's edited role clone, its run directories and Git data differ from before the move"
  grep -q edit "$rdd/$rel_rd/f" && [ -f "$rdd/$rel_rd/role-note.txt" ] || fail "S1105 (81) — the role clone's edit or untracked file did not travel inside the moved holder: $rdd/$rel_rd"
else fail "S1105 (81) — a receipt of the two holders names no directory of the Trash: the contents of their role clones cannot be compared"; fi
out="$CLN_AFTER"
expect_result complete "S1105 the report after the role-clone pass"
expect_no_due "S1105 the report after the role-clone pass"
rr_git_bad="$(rr_git_write_calls "$FIX/git-calls.txt")"
[ -z "$rr_git_bad" ] || fail "S1105 — a role clone was read through a git write or fetch: $(printf '%s' "$rr_git_bad" | head -n 2 | tr '\n' '|')"
expect_no_witness "S1105 role clones"

# --- review r1 finding 2: two records of one directory under two spellings give one verdict, the strictest ---------------
# $W/alias-scratch is a link to the scan directory (as /tmp is to /private/tmp): the same clone is recorded by its link spelling
# for a merged item (due) and by its own spelling for an open follow-on item (keep), and the other way round.
sect "the alias, stash and letter-case worlds"
SCRATCH="$W/scan-alias"; mkdir -p "$SCRATCH"
ln -s "$SCRATCH" "$W/alias-scratch"
canon_of() { # path -> its physical path; a directory that is gone is read through its parent, so a verdict can be judged after a move
  local d b
  if [ -d "$1" ] && ( cd -P "$1" 2>/dev/null && pwd ); then return 0; fi
  d="$(dirname "$1")"; b="$(basename "$1")"
  ( cd -P "$d" 2>/dev/null && printf '%s/%s\n' "$(pwd)" "$b" ) || printf '%s\n' "$1"
}
due_vs_keep() { # desc -> a failure when a due line of $out names a directory that a keep line also names, under any spelling
  local l q k cq ck
  while IFS= read -r l; do
    q="${l#due }"; q="${q%% item=#*}"; cq="$(canon_of "$q")"
    while IFS= read -r k; do
      k="${k#keep }"; k="${k%% item=#*}"; ck="$(canon_of "$k")"
      [ "$cq" != "$ck" ] || fail "S1105 — $1: a due line names $q and a keep line names $k, the same directory"
    done < <(grep '^keep ' <<<"$out")
  done < <(grep '^due ' <<<"$out")
}
keep_for_dir() { # dir token desc -> a failure unless some keep line of $out names this directory, under any spelling, with that reason
  local k kp cdir; cdir="$(canon_of "$1")"
  while IFS= read -r k; do
    kp="${k#keep }"; kp="${kp%% item=#*}"
    if [ "$(canon_of "$kp")" = "$cdir" ] && rr_has_reason "$k" "$2"; then return 0; fi
  done < <(grep '^keep ' <<<"$out")
  fail "$3 — no keep line with reason $2 names $1 under any spelling"
}
AL="$W/alias-scratch"
# Each world has its own pass: a move through one spelling leaves the other record of that directory unreadable, which
# would end the next report incomplete and hide a move that the same bug makes in the next world.
# (a) due by the link spelling (merged item), kept by the directory's own spelling (open follow-on item)
rr_issue 1550 open; rr_pr 192 closed yes feature/1550-x main; rr_issue 1551 open; rr_pr 193 open no feature/1551-x main
pa1="$(rr_clone pa1)"; rr_record 1550 clone "$AL/pa1" item "$PIPE"; rr_record 1551 clone "$pa1" item "$PIPE"
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1550 1551
out="$CLN_BEFORE"
expect_result complete "S1105 the report of the alias world (a)"
keep_for_dir "$pa1" not-due "S1105 (a) the open follow-on item holds the clone (recorded by its own spelling; the merged item by the link)"
due_vs_keep "(a) a record of the merged item by the link and a record of the open follow-on item"
there "$pa1" "(a) a clone that the open follow-on item holds, recorded under two spellings"
not_removed "$pa1" "(a) a clone that the open follow-on item holds"; not_removed "$AL/pa1" "(a) a clone that the open follow-on item holds"
zero_since "$n0" "S1105 (80) (a) a keep under another spelling of the same directory"
# (b) due by the directory's own spelling, kept by the link spelling
rr_issue 1552 open; rr_pr 194 closed yes feature/1552-x main; rr_issue 1553 open; rr_pr 195 open no feature/1553-x main
pa2="$(rr_clone pa2)"; rr_record 1552 clone "$pa2" item "$PIPE"; rr_record 1553 clone "$AL/pa2" item "$PIPE"
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1552 1553
out="$CLN_BEFORE"
expect_result complete "S1105 the report of the alias world (b)"
keep_for_dir "$pa2" not-due "S1105 (b) the open follow-on item holds the clone (recorded by the link; the merged item by its own spelling)"
due_vs_keep "(b) a record of the merged item and a record of the open follow-on item by the link"
there "$pa2" "(b) a clone that the open follow-on item holds, recorded under two spellings"
not_removed "$pa2" "(b) a clone that the open follow-on item holds"; not_removed "$AL/pa2" "(b) a clone that the open follow-on item holds"
zero_since "$n0" "S1105 (80) (b) a keep under another spelling of the same directory"
# (c) control: both records are due, whatever the spelling; the clone moves once, and each record spelling gets its receipt
rr_issue 1554 open; rr_pr 196 closed yes feature/1554-x main; rr_issue 1555 open; rr_pr 197 closed yes feature/1555-x main
pa3="$(rr_clone pa3)"; rr_record 1554 clone "$AL/pa3" item "$PIPE"; rr_record 1555 clone "$pa3" item "$PIPE"
cap pa3 "$pa3" clone
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1554 1555
gone "$pa3" "(c) control: two records of one directory that are both due move it"
case " $CLN_REMOVED " in *" $pa3 "*|*" $AL/pa3 "*) ;; *) fail "S1105 — (c) control: the clone that both records call due is not in the cleaner's removed set" ;; esac
one_since "$n0" "$src_pa3" "S1105 (c) two records of one directory: one Trash call (deduplicated by identity)"
rcl="$(rr_receipt "$AL/pa3" | head -n 1)"; rcp="$(rr_receipt "$pa3" | head -n 1)"
[ -n "$rcl" ] && [ -n "$rcp" ] || fail "S1105 (c) — each record spelling needs its receipt: link spelling '${rcl:+yes}', own spelling '${rcp:+yes}'"
[ "$(rr_field "$rcl" source)" = "$(rr_enc "$src_pa3")" ] || fail "S1105 (c) — the receipt of the alias spelling lacks source=<encoded physical source>: $rcl"
[ "$(rr_field "$rcl" trash)" = "$(rr_field "$rcp" trash)" ] || fail "S1105 (c) — the two receipts of one move name two destinations"

# --- A108 addendum 3, rule I (P4): one verdict per resource, the strictest, the same spelling included; a stash is compared by SHA -------
# (d) one stash recorded twice: the merged item's record has a valid disposition (due on its own), the open follow-on item's record
# keeps it. The two records spell it the same, so no spelling helps the reader: only the rule does. (Green now: the strictest verdict
# of the two records is a keep, and a standalone stash is never due in any case, see the stash and worktree world above.)
echo s >> "$MAIN/f"; "$G" -C "$MAIN" stash -q
st="$("$G" -C "$MAIN" rev-parse 'stash@{0}')"
rr_issue 1560 open; rr_pr 198 closed yes feature/1560-x main; rr_issue 1561 open; rr_pr 199 open no feature/1561-x main
rr_record 1560 stash "$st" item "$PIPE"; rr_record 1561 stash "$st" item "$PIPE"
rr_log 1560 "resource-disposition: path=$st disposition=archive:archive/1560-stash decision=$URL"
n0="$(rr_trash_n)"
rr_run --session "$MGR" 1560 1561
expect_result complete "S1105 (d) the report of the stash world"
l="$(rr_verdict "$st")"
case "$l" in *"keep $st item=#1561 reason="*not-due*) ;; *) fail "S1105 — (d) the stash has no keep ... not-due line for the open follow-on item: $l" ;; esac
if grep -q '^due ' <<<"$l"; then fail "S1105 — (d) a stash that the open follow-on item keeps has a due line (one verdict per resource, the strictest): $(grep '^due ' <<<"$l" | head -n 1)"; fi
[ "$("$G" -C "$MAIN" stash list | wc -l | tr -d ' ')" = 1 ] || fail "S1105 — (d) the reporter changed the stash list"
zero_since "$n0" "S1105 (d) a report makes no Trash call"

# --- the same rule on a volume that folds letter case (P4: device and inode, never spelling) --------------------------------------
# `Name` and `name` are one directory there. Every arm below spells one directory in two cases; they own a scan directory and need
# such a volume, so they say whether they ran. The records spell the directory's letter case; the report prints the recorded spelling.
dir_lines() { # dir -> the due, keep and unrecorded lines of $out whose path is that directory, under any spelling (same device and inode)
  local l p
  while IFS= read -r l; do
    p="${l#* }"; p="${p%% *}"
    if [ -d "$p" ] && [ "$p" -ef "$1" ]; then printf '%s\n' "$l"; fi
  done < <(grep -E '^(due|keep|unrecorded) ' <<<"$out")
}
due_vs_keep_ef() { # desc -> a failure when a due line of $out names a directory that a keep line also names, whatever the spelling
  local l q k
  while IFS= read -r l; do
    q="${l#due }"; q="${q%% item=#*}"
    while IFS= read -r k; do
      k="${k#keep }"; k="${k%% item=#*}"
      if [ -d "$q" ] && [ -d "$k" ] && [ "$q" -ef "$k" ]; then fail "S1105 — $1: a due line names $q and a keep line names $k, the same directory"; fi
    done < <(grep '^keep ' <<<"$out")
  done < <(grep '^due ' <<<"$out")
}
rejected_record() { # path desc -> no verdict line names that path and stderr names that record: it did not validate
  [ -z "$(rr_verdict "$1")" ] || fail "S1105 — $2: a verdict line names $1: $(rr_verdict "$1" | head -n 1)"
  grep -qF -- "path=$1 " <<<"$err" || fail "S1105 — $2: stderr does not name the record path=$1 (stderr: $(printf '%s' "$err" | head -n 2))"
}
if rr_case_folds "$W"; then
  echo "S1105 case arms: ran"
  CF="$W/scan-case"; mkdir -p "$CF"
  # (1) verdict merge: the merged item's record spells the clone in the other case, the open follow-on item's record in its own
  rr_issue 1570 open; rr_pr 210 closed yes feature/1570-x main; rr_issue 1571 open; rr_pr 211 open no feature/1571-x main
  cf1="$(rr_clone_in "$CF" cf1)"
  rr_record 1570 clone "$CF/CF1" item "$PIPE"; rr_record 1571 clone "$cf1" item "$PIPE"
  rr_run --session "$MGR" --scan "$CF" 1570 1571   # the report first, while the directory is there to be compared; then the manager's pass
  expect_result complete "S1105 case arm 1: the report of the world with two spellings in two cases"
  keep_seen=0
  while IFS= read -r l; do
    case "$l" in keep\ *) rr_has_reason "$l" not-due && keep_seen=1 ;; esac
  done < <(dir_lines "$cf1")
  [ "$keep_seen" = 1 ] || fail "S1105 — case arm 1: no keep ... not-due line names the clone that the open follow-on item holds, under either spelling"
  due_vs_keep_ef "case arm 1 (a record of the merged item spelled in the other case and a record of the open follow-on item)"
  n0="$(rr_trash_n)"
  SCRATCH="$CF" rr_cleaner "$MGR" 1570 1571
  there "$cf1" "case arm 1: a clone that the open follow-on item holds, recorded in two cases"
  not_removed "$CF/CF1" "case arm 1: a clone that the open follow-on item holds"; not_removed "$cf1" "case arm 1: a clone that the open follow-on item holds"
  zero_since "$n0" "S1105 (80) case arm 1: a keep under another spelling in another letter case"
  # (2) self record: the clone the reporter runs in, recorded in the other case, is kept with reason self and listed once
  rr_issue 1572 open; rr_pr 212 closed yes feature/1572-x main
  cfs="$(rr_clone_in "$CF" cfself)"
  rr_record 1572 clone "$CF/CFSELF" item "$PIPE"
  rr_run --cwd "$cfs" --session "$MGR" --scan "$CF" 1572
  expect_result complete "S1105 case arm 2: the report of a run in a clone that is recorded in the other case"
  l="$(dir_lines "$cfs")"
  if [ "$(grep -c . <<<"$l")" != 1 ]; then
    fail "S1105 — case arm 2: expected one line for the clone the reporter runs in, under any spelling, got: $(tr '\n' '|' <<<"$l")"
  else
    case "$l" in
      keep\ *) rr_has_reason "$l" self || fail "S1105 — case arm 2: the record of the clone the reporter runs in, spelled in the other case, lacks reason=self: $l" ;;
      *) fail "S1105 — case arm 2: expected keep ... reason=self for the clone the reporter runs in, got: $l" ;;
    esac
  fi
  # (3) containment: a record that equals, contains or lies inside the checkout or a linked worktree of it is rejected, spelled in the other case
  rr_issue 1573 open; rr_pr 213 closed yes feature/1573-x main
  mkdir -p "$CF/cfnest"
  cfk="$(rr_clone_in "$CF/cfnest" inner)"; mkdir "$cfk/scratch-in"
  "$G" -C "$cfk" worktree add -q "$CF/cfwt" -b wip/726-cfwt HEAD 2>/dev/null || fail "S1105 — case arm 3: the fixture could not add a linked worktree"
  rr_record 1573 scratch "$CF/CFNEST/INNER" item "$PIPE"
  rr_record 1573 scratch "$CF/CFNEST" item "$PIPE"
  rr_record 1573 scratch "$CF/CFNEST/INNER/scratch-in" item "$PIPE"
  rr_record 1573 scratch "$CF/CFWT" item "$PIPE"
  rr_run --cwd "$cfk" --session "$MGR" --scan "$CF" 1573
  rejected_record "$CF/CFNEST/INNER" "S1105 case arm 3: a record of the checkout itself, spelled in the other case, is rejected"
  rejected_record "$CF/CFNEST" "S1105 case arm 3: a record of a directory that contains the checkout, spelled in the other case, is rejected"
  rejected_record "$CF/CFNEST/INNER/scratch-in" "S1105 case arm 3: a record of a directory inside the checkout, spelled in the other case, is rejected"
  rejected_record "$CF/CFWT" "S1105 case arm 3: a record of a linked worktree of the checkout, spelled in the other case, is rejected"
  expect_result incomplete "S1105 case arm 3: a rejected record ends the run incomplete"
  # (4) a session directory in the other case, and (5) recorded against scanned in the other case
  rr_issue 1575 open; rr_pr 215 closed yes feature/1575-x main
  rr_issue 1576 open; rr_pr 216 closed yes feature/1576-x main
  rr_issue 1577 open; rr_pr 217 closed yes feature/1577-x main
  cfl="$(rr_clone_in "$CF" cfl)"; rr_record 1575 clone "$cfl" item "$PIPE"
  cfl2="$(rr_clone_in "$CF" cfl2)"; mkdir "$cfl2/sub"; rr_record 1576 clone "$cfl2" item "$PIPE"
  cfs5="$(rr_clone_in "$CF" cfseen)"; rr_record 1577 clone "$CF/CFSEEN" item "$PIPE"
  rr_session_add "$CF/CFL" "$CF/CFL2/sub"
  rr_run --session "$MGR" --scan "$CF" 1575 1576 1577
  rr_session_clear
  expect_result complete "S1105 case arms 4 and 5: the report of the session and scan world"
  expect_keep "$cfl" active:session "S1105 case arm 4: a session whose directory is the clone, spelled in the other case, keeps it (red now: no session list is read)"
  expect_keep "$cfl2" active:session "S1105 case arm 4: a session whose directory lies inside the clone, spelled in the other case, keeps it (red now)"
  l="$(dir_lines "$cfs5")"
  if [ "$(grep -c . <<<"$l")" != 1 ]; then
    fail "S1105 — case arm 5: expected the recorded clone listed once, under any spelling, got: $(tr '\n' '|' <<<"$l")"
  else
    case "$l" in due\ *) ;; *) fail "S1105 — case arm 5: the one line that lists the recorded clone is not its verdict: $l" ;; esac
  fi
else
  echo "S1105 case arms: skipped (case-sensitive volume)"
fi

# --- covered scratch (A108 addendum 9, "Cleanup action", kept by addendum 10): scratch registered inside a due clone travels with it only when nothing holds that scratch ---
# "A keep under any spelling or for a separately registered descendant prevents carrying it away. Covered launcher scratch travels with its holder", and each affected registration gets a receipt "using each verified
# destination and identity". The holder is a clone of a merged item; the scratch is a Git-ignored directory inside it with a record of its own. World 1: the scratch belongs to an open follow-on item (an open pull request),
# so the report keeps it (not-due) while the holder reads due: the cleaner makes no Trash call and both folders stay in place (green now). World 2 (the hold cleared): the scratch's item merged too, both read due, one call
# moves the holder and each registration gets its receipt with its own registered head and source (red now only through the receipt grammar: the report after the move cannot read head-source=).
sect "covered scratch: a held descendant and a cleared hold"
hd_world() { # name holder-item scratch-item merged|open -> $hold_p (a clean clone, recorded for the merged holder item) and $cov_p (a Git-ignored scratch directory inside it, recorded for the scratch item); a scan directory of its own
  local name="$1" hi="$2" si="$3" st="$4"
  SCRATCH="$W/scan-$name"; mkdir -p "$SCRATCH"
  rr_issue "$hi" open; rr_pr $((hi - 1600)) closed yes "feature/$hi-x" main
  rr_issue "$si" open
  if [ "$st" = merged ]; then rr_pr $((si - 1600)) closed yes "feature/$si-x" main
  else rr_pr $((si - 1600)) open no "feature/$si-x" main; fi   # open: an open pull request, so the scratch's own item keeps it (not-due)
  mkc "$hi" "$name" "$PIPE"; hold_p="$p"
  printf 'keepme/\n' >> "$hold_p/.git/info/exclude"; mkdir -p "$hold_p/keepme/sub"; echo n > "$hold_p/keepme/sub/n.txt"
  cov_p="$hold_p/keepme"
  rr_record "$si" scratch "$cov_p" item "$PIPE"
  own_clean "$hold_p"   # the scratch is ignored, so the holder is still the clean due folder the arm needs
}
hd_world hd1 1900 1901 open; hold1="$hold_p"; cov1="$cov_p"
cap hx1 "$hold1" clone; cap cx1 "$cov1" scratch
case "$src_cx1" in "$src_hx1"/*) ;; *) fail "S1105 premise (held descendant) — the scratch's physical path is not inside the holder's: $src_cx1 / $src_hx1" ;; esac
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1900 1901
out="$CLN_BEFORE"
expect_rc 0 "S1105 held descendant (world 1)"
expect_result complete "S1105 held descendant (premise): the first report is complete and gives both verdicts"
expect_due "$hold1" "S1105 held descendant (premise): the holder's own record reads due"
l="$(rr_verdict "$cov1")"
case "$l" in "keep $cov1 item=#1901 reason="*not-due*) ;; *) fail "S1105 held descendant (premise) — the scratch of the open follow-on item has no keep ... not-due line: ${l//"$W"/…}" ;; esac
zero_since "$n0" "S1105 held descendant (green now): a holder whose covered scratch is held by its own open item is not moved"
[ -d "$hold1" ] && [ "$(rr_ident "$hold1")" = "$id_hx1" ] || fail "S1105 held descendant — the holder was moved: it is not in place with its identity: $hold1"
[ -d "$cov1" ] && [ "$(rr_ident "$cov1")" = "$id_cx1" ] && [ -f "$cov1/sub/n.txt" ] || fail "S1105 held descendant — the held scratch travelled with its holder: it is not in place with its identity and content: $cov1"
[ -z "$CLN_REMOVED" ] || fail "S1105 held descendant — the cleaner counted a verified move: $CLN_REMOVED"
case " $CLN_KEPT " in *" $hold1 "*) ;; *) fail "S1105 held descendant — the holder is not in the cleaner's kept set: '$CLN_KEPT'" ;; esac
grep -qF -- "resource-kept: path=$(rr_enc "$hold1") reason=covered-path-held" "$FIX"/comment.1900.* 2>/dev/null || fail "S1105 held descendant — the cleanup comment of #1900 has no resource-kept line with reason=covered-path-held for the holder: $hold1"
[ -z "$(rr_receipt "$hold1")$(rr_receipt "$cov1")" ] || fail "S1105 held descendant — a receipt names a folder that did not move: $(rr_receipt "$hold1" | head -n 1)$(rr_receipt "$cov1" | head -n 1)"
rm -rf "$hold1"
# world 2: the scratch's item merged too: both read due; the holder moves once and each of the two registrations is accounted for
hd_world hd2 1902 1903 merged; hold2="$hold_p"; cov2="$cov_p"
cap hx2 "$hold2" clone; cap cx2 "$cov2" scratch
case "$src_cx2" in "$src_hx2"/*) ;; *) fail "S1105 premise (cleared hold) — the scratch's physical path is not inside the holder's: $src_cx2 / $src_hx2" ;; esac
n0="$(rr_trash_n)"
rr_cleaner "$MGR" 1902 1903
out="$CLN_BEFORE"
expect_result complete "S1105 cleared hold (premise): the first report is complete"
expect_due "$hold2" "S1105 cleared hold (premise): the holder reads due"
expect_due "$cov2" "S1105 cleared hold (premise): the scratch of the merged item reads due too"
one_since "$n0" "$src_hx2" "S1105 cleared hold: one call moves the holder, the covered scratch travels inside it and is no second call"
in_removed "$hold2" "the holder whose covered scratch has no hold"
move_ok "$hold2" "$src_hx2" "$id_hx2" "$hd_hx2" "$hs_hx2" "the holder of a covered scratch"
dest_h2="$(rr_dec "$(rr_field "$(rr_receipt "$hold2" | head -n 1)" trash)")"
[ -f "$dest_h2/keepme/sub/n.txt" ] || fail "S1105 cleared hold — the scratch's content is not inside the holder's destination: $dest_h2/keepme/sub/n.txt"
rr_move_covered "$cov2" "$id_cx2" "$hd_cx2" "$hs_cx2" "$dest_h2" keepme "the scratch registration covered by the move (its own registered head and source: none and none for scratch)"
out="$CLN_AFTER"
expect_result complete "S1105 cleared hold (red now: the receipts of addendum 10 are not read, so each moved folder is missing evidence): the report after the move is complete"
expect_no_line "$hold2" "S1105 cleared hold: the holder's receipt explains its missing folder"
expect_no_line "$cov2" "S1105 cleared hold: the covered scratch's own receipt explains its missing folder"
rm -rf "$dest_h2"   # the fixture's own Trash entry

# --- Review round 15 (cleanup-fixture-source-lookup-error-counts-as-absence, W1.1): a source that cannot be looked up is not shown absent -------------------------------
# A108 addendum 9, "Cleanup action" point 3: "Count success only on command exit 0, verified absence of the original directory entry, ...". "Treat permission/lookup errors separately from confirmed
# absence", and point 4: record `trash:uncertain`, "whether the source is present, missing or unknown, and any evidenced recovery location and identity". The fake Trash mode lookuperr makes a real,
# valid, same-identity move and then takes the search permission away from the source's parent: `[ ! -e source ]` and `[ ! -L source ]` are both true although nothing was shown. Red now: the adapter
# counts that as success, writes a receipt and has no word for a source of unknown state. The arm needs a user that chmod 000 binds (not root); it says whether it ran.
sect "a source lookup error after a valid move"
lk_arm() {
  local d="S1105 lookup error" lkc lk_src lk_id lk_h lk_sum n0 kl rec rid
  if [ "$(id -u)" = 0 ]; then echo "S1105 lookup-error arm: not run (running as root: chmod 000 does not make a directory unsearchable)"; return 0; fi
  SCRATCH="$W/scan-lk"; mkdir -p "$SCRATCH"; LK_PARENT="$SCRATCH/lk-parent"; mkdir -p "$LK_PARENT"
  rr_issue 1950 open; rr_pr 350 closed yes feature/1950-x main
  lkc="$(rr_clone_in "$LK_PARENT" lkc)"; rr_record 1950 clone "$lkc" item "$PIPE"; own_clean "$lkc"
  lk_src="$(rr_phys "$lkc")"; lk_id="$(rr_ident "$lkc")"; lk_h="$(rr_head_of "$lkc")"; lk_sum="$(rr_tree_sum "$lkc")"
  # premise, asserted: with the parent unsearchable the entry tests as absent in both of the adapter's old tests while its state is unknown; with the mode back it is there
  chmod 000 "$LK_PARENT" || { fail "$d — the fixture could not take the search permission away from $LK_PARENT"; return 0; }
  if [ ! -e "$lkc" ] && [ ! -L "$lkc" ] && [ "$(rr_state "$lkc")" = unknown ]; then echo "S1105 premise (lookup error): with its parent unsearchable the entry tests as absent ([ -e ] and [ -L ] both false) while its state is unknown"
  else chmod 755 "$LK_PARENT"; fail "$d — premise broken: with the parent unsearchable the entry is not 'absent by both tests and unknown by lstat' (state: $(rr_state "$lkc")); the arm proves nothing"; return 0; fi
  chmod 755 "$LK_PARENT"
  [ "$(rr_state "$lkc")" = present ] || { fail "$d — premise broken: with the mode restored the entry is not present"; return 0; }
  n0="$(rr_trash_n)"
  RR_TRASH_MODE=lookuperr rr_cleaner "$MGR" 1950
  chmod 755 "$LK_PARENT" 2>/dev/null   # restored first: every read below, and the sandbox removal, need the directory searchable
  rr_one_since "$n0" "$lk_src" "$d: the call is exactly -s -v <physical source>"
  kl="$(cat "$FIX"/comment.1950.* 2>/dev/null | grep -F -- "resource-kept: path=$(rr_enc "$lkc") reason=trash:uncertain" | head -n 1)"
  [ -n "$kl" ] || fail "$d (Review round 15, red now: a lookup error counts as absence) — the cleanup comment has no resource-kept line with reason=trash:uncertain for $lkc"
  if [ -n "$kl" ]; then
    [ "$(rr_field "$kl" source)" = unknown ] || fail "$d (red now) — the keep says source=$(rr_field "$kl" source), the source's state was unknown (its parent could not be searched)"
    rec="$(rr_dec "$(rr_field "$kl" recovery)")"; rid="$(rr_field "$kl" identity)"
    if [ -n "$rec" ] && [ "$rec" != none ] && [ -d "$rec" ]; then
      [ "$rid" = "$lk_id" ] && [ "$(rr_ident "$rec")" = "$lk_id" ] || fail "$d — the keep's recovery location $rec (identity $rid, found $(rr_ident "$rec")) is not the original object $lk_id"
      [ "$(rr_tree_sum "$rec")" = "$lk_sum" ] || fail "$d — the folder at the recovery location is not intact"
    else fail "$d — the keep names no existing recovery location: '$(rr_field "$kl" recovery)'"; fi
  fi
  [ -z "$(rr_receipt "$lkc")" ] || fail "$d (red now: the lookup error was counted as absence) — a resource-removed line names a folder whose absence was never shown: $(rr_receipt "$lkc" | head -n 1)"
  [ -z "$CLN_REMOVED" ] || fail "$d (red now) — the cleaner counted a verified move: $CLN_REMOVED"
  case " $CLN_UNCERTAIN " in *" $lkc "*) ;; *) fail "$d (red now) — the folder is not in the cleaner's uncertain set: '$CLN_UNCERTAIN'" ;; esac
  # the second report cannot read the folder either, so it stays incomplete and names the folder missing evidence (no receipt explains it)
  out="$CLN_AFTER"
  expect_result incomplete "$d (red now: the receipt explains the folder): with no receipt the second report is incomplete"
  expect_keep "$lkc" unverifiable "$d (red now) second report: a folder with no receipt that cannot be read is missing evidence (an unverifiable: reason)"
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "$d — a git write or fetch followed: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  rm -rf "$LK_PARENT"; LK_PARENT=""
}
lk_arm
[ -z "${LK_PARENT:-}" ] || { chmod 755 "$LK_PARENT" 2>/dev/null; rm -rf "$LK_PARENT"; LK_PARENT=""; }
leak_dir_empty "$LEAK" "S1105 after the covered-scratch and lookup-error worlds"

# --- Review round 16 (cleanup-external-role-storage-counts-as-intact, W1.1): a holder whose launcher clones lie outside it is kept, never moved ----------------------------------
# A108 addendum 9 amendment 2, "Launcher storage": the launcher's role clones live at <git dir>/sdg-runs/<issue>/<run>/clone, created by `mkdir -p`, which follows a link at the sdg-runs root, at <run> and so on. When
# the layout resolves outside the holder, a Trash move carries the link and leaves the role clone, and its work, behind; the report must say `trash:not-movable-intact`, and "an eligible-looking holder whose launcher
# layout resolves outside it ... with zero Trash calls and no success receipt". S1114 section 5 pins the four positions on the reporter; this is the action: two holders, one with a link at the sdg-runs root
# and one with a link at <run>, each a merged, clean, recorded clone whose external role clone has an edit. Red now: the report says due (the walk skips the link, Rule L accepts the name), the adapter moves both
# holders and writes a receipt for each, and the role clones with their edits stay behind. Green now (controls, asserted): the external storage and its edit stay in place.
sect "launcher storage outside the holder"
SCRATCH="$W/scan-ext"; mkdir -p "$SCRATCH"
ex_world() { # position(root|run) issue pr -> $ex_p (a merged, clean, recorded clone whose launcher role clone is made and then moved outside it), $ex_ext (the physical external directory), $ex_cl (the physical external role clone, edited); the premises asserted
  local pos="$1" rc run iss gd ok=1
  rr_issue "$2" open; rr_pr "$3" closed yes "feature/$2-x" main
  mkc "$2" "ext-$pos" "$PIPE"; ex_p="$p"
  rc="$(rr_role_clone "$ex_p" "$2" Developer)" || { fail "S1105 — the fixture could not make a role clone for ext-$pos"; return 1; }
  gd="$(rr_phys "$ex_p/.git")"; run="$(dirname "$rc")"; iss="$(dirname "$run")"
  ex_ext="$W/outside-s1105-$pos"
  case "$pos" in
    root) mv "$gd/sdg-runs" "$ex_ext" && ln -s "$ex_ext" "$gd/sdg-runs"; ex_cl="$ex_ext/$(basename "$iss")/$(basename "$run")/clone" ;;
    run)  mv "$run" "$ex_ext" && ln -s "$ex_ext" "$run"; ex_cl="$ex_ext/clone" ;;
  esac
  rr_role_edit "$ex_cl"
  ex_ext="$(rr_phys "$ex_ext")"; ex_cl="$(rr_phys "$ex_cl")"
  case "$ex_ext/" in "$(rr_phys "$ex_p")"/*) fail "S1105 premise (launcher storage outside the holder, $pos) — the external storage lies inside the holder: $ex_ext"; ok=0 ;; esac
  [ "$(rr_phys "$rc")" = "$ex_cl" ] || { fail "S1105 premise (launcher storage outside the holder, $pos) — the launcher's path of the role clone does not lead to the external role clone: '$(rr_phys "$rc")'"; ok=0; }
  [ -n "$("$G" -C "$ex_cl" status --porcelain 2>/dev/null)" ] || { fail "S1105 premise (launcher storage outside the holder, $pos) — the external role clone has no unsaved work"; ok=0; }
  [ "$ok" = 1 ]
}
if ex_world root 1960 360; then ex_r="$ex_p"; ex_r_ext="$ex_ext"; ex_r_cl="$ex_cl"; else ex_r=''; fi
if ex_world run 1961 361; then ex_n="$ex_p"; ex_n_ext="$ex_ext"; ex_n_cl="$ex_cl"; else ex_n=''; fi
if [ -n "$ex_r" ] && [ -n "$ex_n" ]; then
  n0="$(rr_trash_n)"
  rr_cleaner "$MGR" 1960 1961
  out="$CLN_BEFORE"
  expect_rc 0 "S1105 launcher storage outside the holder"
  expect_keep "$ex_r" trash:not-movable-intact "S1105 (Review round 16, red now: the report says due) — a link at the sdg-runs root leaves the launcher's role clones outside the holder: kept trash:not-movable-intact"
  expect_keep "$ex_n" trash:not-movable-intact "S1105 (Review round 16, red now: the report says due) — a link at <run> leaves the launcher's role clone outside the holder: kept trash:not-movable-intact"
  zero_since "$n0" "S1105 launcher storage outside the holder (Review round 16, red now: the adapter moves both holders): zero Trash calls"
  [ -z "$CLN_REMOVED" ] || fail "S1105 launcher storage outside the holder (red now) — the cleaner counted a verified move: $CLN_REMOVED"
  [ -z "$(rr_receipt "$ex_r")$(rr_receipt "$ex_n")" ] || fail "S1105 launcher storage outside the holder (red now: a receipt says the holder moved intact) — $(rr_receipt "$ex_r" | head -n 1)$(rr_receipt "$ex_n" | head -n 1)"
  [ -d "$ex_r" ] && [ -d "$ex_n" ] || fail "S1105 launcher storage outside the holder (red now: the holder was moved) — a holder is no longer in place"
  for q in "$ex_r_cl" "$ex_n_cl"; do grep -q edit "$q/f" 2>/dev/null || fail "S1105 launcher storage outside the holder — the external role clone or its edit is gone: $q"; done
  [ -d "$ex_r_ext" ] && [ -d "$ex_n_ext" ] || fail "S1105 launcher storage outside the holder — the external storage is gone"
  for q in "$ex_r" "$ex_n"; do   # the fake Trash's own entries of a red run, so that the worlds below see the Trash as they found it
    d="$(rr_dec "$(rr_field "$(rr_receipt "$q" | head -n 1)" trash)")"; [ -z "$d" ] || rm -rf "$d"
  done
fi
leak_dir_empty "$LEAK" "S1105 after the launcher-storage world"

# --- Decision 143, addendum 10 ("replace assignment with live descendant session use under either spelling"): a session that works in the directory holds it, whatever spelling the session and the records use -------------
# One clean directory, two merged items, one record by the link spelling ($AL/<name>, a link to the scan directory) and one by its own. Before the session starts both records read due. A session whose working directory is
# named by ONE spelling (the directory's own, the link, or a descendant reached through the link) holds the directory for BOTH registrations: each reads keep active:session, the cleaner makes no Trash call, the directory
# stays in place and no receipt names either spelling. With the session list empty the same directory is due again and moves once, one receipt for each spelling. Red now: the reporter reads no session list, so both
# records stay due and the adapter moves the directory.
sect "a session in a directory recorded under two spellings"
SCRATCH="$W/scan-alias"
as_world() { # issue-a issue-b pr-a pr-b name -> $as_a (the link spelling, item issue-a), $as_b (the directory's own spelling, item issue-b), a directory $as_b/sub inside it
  local ia="$1" ib="$2" name="$5"
  rr_issue "$ia" open; rr_pr "$3" closed yes "feature/$ia-x" main; rr_issue "$ib" open; rr_pr "$4" closed yes "feature/$ib-x" main
  as_b="$(rr_clone "$name")"; as_a="$AL/$name"
  rr_record "$ia" clone "$as_a" item "$PIPE"; rr_record "$ib" clone "$as_b" item "$PIPE"; own_clean "$as_b"
  mkdir -p "$as_b/sub"
}
as_n=0
for how in own link link-below; do
  as_n=$((as_n + 1)); ia=$((1960 + as_n * 2)); ib=$((ia + 1)); pa=$((360 + as_n * 2)); pb=$((pa + 1)); nm="as-$how"
  as_world "$ia" "$ib" "$pa" "$pb" "$nm"
  { [ "$as_a" -ef "$as_b" ] && [ "$(rr_ident "$as_a")" = "$(rr_ident "$as_b")" ] && [ "$as_a" != "$as_b" ]; } || fail "S1105 premise (session, $nm) — the two spellings are not one directory under two names: $as_a / $as_b"
  case "$how" in own) sess="$as_b" ;; link) sess="$as_a" ;; *) sess="$as_a/sub" ;; esac
  rr_run --session "$MGR" --scan "$SCRATCH" "$ia" "$ib"
  expect_result complete "S1105 session premise ($nm): the report before the session starts"
  expect_due "$as_a" "S1105 session premise ($nm): the record by the link spelling reads due before the session starts"
  expect_due "$as_b" "S1105 session premise ($nm): the record by the directory's own spelling reads due before the session starts"
  cap asb "$as_b" clone
  rr_session_add "$sess"
  n0="$(rr_trash_n)"
  rr_cleaner "$MGR" "$ia" "$ib"
  rr_session_clear
  out="$CLN_BEFORE"
  expect_result complete "S1105 session ($nm): the report with the session"
  expect_keep "$as_a" active:session "S1105 session ($nm): a session in $sess holds the registration by the link spelling (red now: no session list is read)"
  expect_keep "$as_b" active:session "S1105 session ($nm): and the registration by the directory's own spelling (red now)"
  zero_since "$n0" "S1105 session ($nm): the directory that a session works in is not moved, whichever spelling the session or the record has (red now: the adapter moves it)"
  [ -z "$CLN_REMOVED" ] || fail "S1105 session ($nm, red now) — the cleaner counted a verified move of a directory that a session works in: $CLN_REMOVED"
  there "$as_b" "a directory that a session works in, recorded under two spellings"
  [ -z "$(rr_receipt "$as_a")$(rr_receipt "$as_b")" ] || fail "S1105 session ($nm, red now) — a receipt names a directory that a session works in: $(rr_receipt "$as_a" | head -n 1)$(rr_receipt "$as_b" | head -n 1)"
  # the session is over: the same directory is due again and moves once, one receipt for each registration spelling
  n0="$(rr_trash_n)"
  rr_cleaner "$MGR" "$ia" "$ib"
  one_since "$n0" "$src_asb" "S1105 session ($nm): with the session list empty the directory moves once"
  move_ok "$as_b" "$src_asb" "$id_asb" "$hd_asb" "$hs_asb" "the directory after the session ended ($nm)"
  [ -n "$(rr_receipt "$as_a")" ] || fail "S1105 session ($nm) — the registration by the link spelling has no receipt after the move"
  for q in "$as_a" "$as_b"; do   # a red run's own Trash entry, so that the worlds below see the Trash as they found it
    d="$(rr_dec "$(rr_field "$(rr_receipt "$q" | head -n 1)" trash)")"; [ -z "$d" ] || rm -rf "$d"
  done
done
leak_dir_empty "$LEAK" "S1105 after the session world"

# --- (81) the real /usr/bin/trash on fixture-owned directories of a macOS volume: the arm `real_trash` is defined near the top of this file (the quick run takes it alone) ---
sect "the real command"
real_trash_both

leak_dir_empty "$LEAK" "S1105"
echo "S1105: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done

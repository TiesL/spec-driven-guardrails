#!/usr/bin/env bash
# S1135 — a view never reads a clone clean that the account's own `git status` shows as changed, for a reason that no key of the view can carry: an index entry with the skip-worktree bit keeps the clone (`unread:skip-worktree`; a role clone gives its holder `role-clone:unread`; an unrecorded clone's evidence lists the word), an account's `attr.tree` (scope system, global or command, in any form) closes every view (`unverifiable:git`, a role clone `unverifiable:role-clone`, the run `incomplete`, a line of advice on standard error), the account's `core.ignorecase` crosses where the clone's own configuration gives none, and the legacy `GIT_CONFIG` decides no value that crosses (#1065 AC1, AC4, AC6, AC10, AC12; A108 addendum 7 Z2, Z7; Review round 5 findings `cleanup-view-hides-present-skip-worktree-changes`, `cleanup-view-misses-account-attribute-selection-keys`, `cleanup-account-values-read-through-git-config-env`)
# Covers: F89, F90
#
# The reference is the account's own git: `git status --porcelain --untracked-files=normal --ignore-submodules=all` run in the clone with the HOME,
# XDG_CONFIG_HOME and GIT_CONFIG_* of the reporter's run (and GIT_CONFIG or GIT_ATTR_SOURCE, in the arms that set them on purpose and nowhere else).
# Every arm prints a premise line, what that status prints. A Skip arm and a Tree arm print it as information only: their verdict is a keep or a
# closure that holds whatever this git does (Z7: red whatever this git does). A Case arm and a GIT_CONFIG arm fail with `premise broken` when the status is
# not what the arm needs, since without it the arm shows only that a clone reads dirty, not that its owner's git would. Every fixture isolates HOME,
# XDG_CONFIG_HOME and GIT_CONFIG_*: the host's own git configuration cannot reach an arm. One reporter run per account configuration.
#   Skip arms (Z2 point 1; one clone each, otherwise due: a merged item, the reporter's own session; expected `keep ... unread:skip-worktree`, no due line):
#     Skip 1  the finding's case: an old-style sparse clone (its own config sets core.sparseCheckout=true, info/sparse-checkout excludes docs/, `git read-tree -mu HEAD`
#             sets the bit) with docs/x.md present and changed; the premise prints ` M docs/x.md` where this git clears the bit of a present file;
#     Skip 2  the account's key: the bit set by `git update-index --skip-worktree`, core.sparseCheckout=true only in the account's global file (sibling without the bit: due);
#     Skip 3  the bit set by hand, sparse checkout nowhere, docs/x.md present and changed (kept by design, a false keep, W2 item 1);
#     Skip 4  the bit set and nothing present: by hand (docs/x.md removed) and by an old-style sparse clone with nothing written back (kept by design);
#     Skip 5  a role clone, made the launcher's way, with the bit: its holder reads role-clone:unread; an unrecorded clone under --scan with the bit: its evidence lists the word;
#     controls, green: core.sparseCheckout=true in the clone's config and no entry with the bit (due); a plain clone (due, S1131 run 0); a clone made by `git sparse-checkout
#             set` stays `keep ... unread:git-dir` (S1130, rule L: config.worktree is on no list; it may read the new word as well, the order is not asserted).
#   Tree arms (Z2 point 2; oracle-free: the verdict does not depend on what any git does with the key, so the arms run on a git that lacks it). One world each:
#     a recorded clone with a CRLF-only change on a branch whose tracked .gitattributes holds `*.txt text`, a recorded clone with a role clone, an unrecorded clone;
#     Tree 1  the account sets attr.tree (to refs/remotes/origin/main, whose tree holds no attributes) in its global file, in a system file (GIT_CONFIG_SYSTEM), in scope
#             command (GIT_CONFIG_COUNT) and as an empty value: both recorded clones read `keep ... unverifiable:git` (the holder also `unverifiable:role-clone`), the
#             unrecorded clone's evidence lists unverifiable:git, the run is incomplete with no due line, standard error names attr.tree; an unrecorded clone alone ends
#             nothing: the run is complete (the line of advice is no note, and a note ends a run incomplete); the variant "a key with no value" is dropped where the
#             account's own git dies on it (git 2.4x: `fatal: bad config variable 'attr.tree'` from every command that reads the configuration, `git rev-parse` too, so the
#             reporter ends at `not inside a git checkout` before it reads anything, nothing is judged and nothing is removed) and it runs, as one more form, where it does not;
#     Tree 2  controls, green: the same account without the key; the key only in the reporter checkout's own local configuration; GIT_ATTR_SOURCE alone (naming HEAD, which
#             resolves in every fixture clone): all due, complete.
#   Case arms (Z2 point 3; the conversion fixture of S1134: blob LF, crlf.txt CRLF only; HOME/.config/git/attributes holds `* text eol=lf` and `*.TXT -text`; the clone's own
#   config gives no core.ignorecase: the fixture unsets what git clone wrote on a case-insensitive volume, so the arms run on both kinds of volume):
#     Case 1  the account sets core.ignorecase=true in its global file, in a system file and in scope command; premise ` M crlf.txt` (its git matches *.TXT and converts nothing),
#             expected `keep ... dirty` (a view that matches case-sensitively converts, finds the file equal to its blob and reads due);
#     Case 2  controls, green: the clone's own core.ignorecase=false against the account's true, in scope global and in scope system (its owner's git reads false: nothing
#             printed, due; a build that overrides the clone's own value is red); the account silent, with the reporter checkout's own configuration silent and with it holding
#             core.ignorecase=true; the account's false. In scope command the sibling has no premise: git lets a command-line value win over the clone's own, so its owner's git
#             matches *.TXT too and prints ` M crlf.txt`; that arm prints information only (the account's status and the verdict of this run), see the report.
#   GIT_CONFIG arms (finding `cleanup-account-values-read-through-git-config-env`, class code; the legacy variable is read by `git config` alone and by no other command):
#     GC 1    red: GIT_CONFIG names an empty file; the account's global file sets core.excludesFile (a file that does not name scratch.md) and core.autocrlf=true, and
#             HOME/.config/git/ignore names scratch.md: the account's own git reads no default ignore file and converts, so scratch.md is `?? ` (keep ... dirty) and the
#             CRLF-only file is clean (due); a reporter that reads through GIT_CONFIG reads neither key, names the default file (a false due) and converts nothing (a false keep);
#     GC 2    controls, GREEN AT THIS HEAD: GIT_CONFIG names a file that sets core.excludesFile (to a file that names scratch.md) and core.autocrlf=true, and the account's own files are
#             silent: the account's own git reads none of it, so both clones read keep ... dirty. They are green because `git config --local` is refused while GIT_CONFIG is set (the
#             case prints its exit status), so acct_read's check of the reporter checkout's scope turns the value into "no value" before it crosses; they go red under a reader that
#             takes the value of the GIT_CONFIG file as the account's (git gives that file the scope `command`).
# Not asserted: a row of Z3 that is called monotone; assume-unchanged (R13); the order of the reasons beyond the tokens; the wording of the advice on standard error beyond the
# key it names; a clone's own attr.tree (R19) and a clone's own core.ignorecase that is not a boolean; a linked worktree of the reporter's own checkout (read in place); whether
# this git clears the skip-worktree bit of a present file under `status`, whether it knows attr.tree and GIT_ATTR_SOURCE (information, the verdicts do not depend on it).
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_CONFIG GIT_CONFIG_NOSYSTEM GIT_ATTR_NOSYSTEM GIT_ATTR_SOURCE
export GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1   # the host's system files never reach an arm; an arm that needs a system file names its own
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1135 — role-resources.sh is missing or not executable at the repository root"
rr_index_witness_works "S1135 oracle"   # control: on this git a status with no optional lock leaves a stale index as it is, so an oracle run changes nothing the reporter reads

# --- helpers -------------------------------------------------------------------------------------------------------------------------------------
NI=3600; ISSA=(); SCN=''
begin_run() { # name -> a scan directory of its own for this run, and no item yet
  ISSA=(); SCN="$W/scan-$1"; rm -rf "$SCN"; mkdir -p "$SCN"
}
mkrec() { # name branch [git clone option...] -> a clone of that published branch in the scan directory, recorded for a merged item (its PR is item+1000): $p
  local name="$1" br="$2"; shift 2
  NI=$((NI + 1)); ISSA+=("$NI")
  rr_issue "$NI" open; rr_pr "$((NI + 1000))" closed yes "feature/$NI-x" main
  p="$SCN/$name"
  "$G" clone -q "$@" -b "$br" "$ORIGIN" "$p" 2>/dev/null || fail "S1135 — the fixture could not clone $br for $name"
  rr_record "$NI" clone "$p" item
}
mkunrec() { # name branch -> a clone of that published branch in the scan directory that nobody records: $p
  p="$SCN/$1"
  "$G" clone -q -b "$2" "$ORIGIN" "$p" 2>/dev/null || fail "S1135 — the fixture could not clone $2 for $1"
}
mkrole() { # holder-clone issue -> a role clone of it, made the launcher's way (a clone under the holder's git directory): $rcl
  rcl="$(rr_role_clone "$1" "$2" Developer)"
  [ -d "$rcl/.git" ] || fail "S1135 — the fixture could not make a role clone of $(basename "$1")"
}
crlf_prep() { # clone -> its crlf.txt has CRLF endings in the work tree and in the size that the index records, and no other file differs; no setting of the clone names a conversion
  # The file is written with CRLF endings and added under core.autocrlf=true (the blob stays the LF blob; the index records the size of the CRLF file, as after a clone
  # with that setting), then touched: same size, other modification time, so git must compare the content. Every other tracked file keeps its LF endings (as S1134).
  printf 'a\r\nb\r\n' > "$1/crlf.txt"
  "$G" -C "$1" -c core.autocrlf=true add crlf.txt >/dev/null 2>&1 || fail "S1135 — the fixture could not add the CRLF work-tree file"
  [ -z "$("$G" -C "$1" diff --cached --name-only)" ] || fail "S1135 — the fixture changed the index of $(basename "$1"): the CRLF file is not the blob that the branch holds"
  touch -t 200001010000 "$1/crlf.txt"
}
mkcrlf() { # name [branch] -> a recorded clone of the conversion branch (or the one given) with the CRLF file of crlf_prep: $p
  mkrec "$1" "${2:-wip/726-s-conv}"
  crlf_prep "$p"
}
mkplain() { # name -> a recorded clone of the plain branch with an untracked scratch.md: $p
  mkrec "$1" wip/726-s-plain
  echo x > "$p/scratch.md"
}
bit_of() { # clone path -> the tag that git ls-files -t gives the index entry of path: S for the skip-worktree bit, H for none; read with sparse checkout off, so that no sparse key clears the bit in memory
  local t; t="$("$G" -C "$1" -c core.sparseCheckout=false ls-files -t -- "$2" 2>/dev/null)"
  printf '%s' "${t%% *}"
}
set_bit() { # clone path -> the skip-worktree bit of that entry, set by hand
  "$G" -C "$1" update-index --skip-worktree "$2" || fail "S1135 — the fixture could not set the skip-worktree bit of $2 in $(basename "$1")"
}
want_bit() { # clone path tag desc -> a fixture failure unless the index of the clone holds that tag for the entry (S: the bit)
  [ "$(bit_of "$1" "$2")" = "$3" ] || fail "S1135 — fixture: $4: the index of $(basename "$1") gives $2 the tag '$(bit_of "$1" "$2")', not '$3'"
}
skip_old() { # name [written] -> a recorded clone made the old way: its own config sets core.sparseCheckout=true, info/sparse-checkout excludes docs/, `git read-tree -mu HEAD` applies it; docs/x.md is written back with new content when a second word is given: $p
  local c
  mkrec "$1" wip/726-s-skip; c="$p"
  "$G" -C "$c" config core.sparseCheckout true
  printf '/*\n!/docs/\n' > "$c/.git/info/sparse-checkout"
  "$G" -C "$c" read-tree -mu HEAD >/dev/null 2>&1 || fail "S1135 — the fixture could not apply the sparse patterns of $1 (git read-tree -mu HEAD)"
  want_bit "$c" docs/x.md S "$1 after git read-tree -mu HEAD"
  [ ! -e "$c/docs/x.md" ] || fail "S1135 — fixture: docs/x.md of $1 is still in the work tree after the sparse patterns were applied"
  if [ -n "${2:-}" ]; then mkdir -p "$c/docs" && echo changed > "$c/docs/x.md" || fail "S1135 — the fixture could not write docs/x.md of $1"; fi
}
skip_hand() { # name yes|no -> a recorded clone with the bit set by hand on docs/x.md and sparse checkout nowhere; docs/x.md is changed (yes) or removed (no): $p
  local c
  mkrec "$1" wip/726-s-skip; c="$p"
  set_bit "$c" docs/x.md
  if [ "$2" = yes ]; then echo changed > "$c/docs/x.md"; else rm -f "$c/docs/x.md"; fi
  want_bit "$c" docs/x.md S "$1 after git update-index --skip-worktree"
}
bits_intact() { # desc clone... -> a fixture failure unless every clone still holds the bit after the run: the report and the oracle write no index
  local d="$1" c; shift
  for c in "$@"; do want_bit "$c" docs/x.md S "$d: after the run"; done
}

A_HOME=''; A_XDG=''; A_SYS=/dev/null; A_CNT=''; A_GCFG=''; A_ATS=''
acct() { # name -> a new account: an empty home directory, no XDG_CONFIG_HOME, a closed system file, no command-line value, no GIT_CONFIG and no GIT_ATTR_SOURCE
  A_HOME="$W/acct/$1"; rm -rf "$A_HOME"; mkdir -p "$A_HOME"; A_XDG=''; A_SYS=/dev/null; A_CNT=''; A_GCFG=''; A_ATS=''
}
acfg() { "$G" config --file "$A_HOME/.gitconfig" "$@"; }   # the account's global file
acct_vars() { # -> the variables that the reporter's run and the account's own git share in this arm, one NAME=value a line (the home is RR_HOME for the reporter)
  printf 'GIT_CONFIG_SYSTEM=%s\n' "$A_SYS"
  [ -z "$A_XDG" ] || printf 'XDG_CONFIG_HOME=%s\n' "$A_XDG"
  [ -z "$A_CNT" ] || printf 'GIT_CONFIG_COUNT=1\nGIT_CONFIG_KEY_0=%s\nGIT_CONFIG_VALUE_0=%s\n' "${A_CNT%%=*}" "${A_CNT#*=}"
  [ -z "$A_GCFG" ] || printf 'GIT_CONFIG=%s\n' "$A_GCFG"   # the legacy variable: set on purpose, in the GIT_CONFIG arms only
  [ -z "$A_ATS" ] || printf 'GIT_ATTR_SOURCE=%s\n' "$A_ATS"
}
run_acct() { # scan issue... -> the reporter runs once with the home and the variables of this arm: $out $err $rc
  local scan="$1" kv; shift
  RR_HOME="$A_HOME"
  # each line of acct_vars is NAME=value: the string itself is what export takes
  # shellcheck disable=SC2163
  while IFS= read -r kv; do export "$kv"; done < <(acct_vars)
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$scan" "$@"
  unset XDG_CONFIG_HOME GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_CONFIG GIT_ATTR_SOURCE
  export GIT_CONFIG_SYSTEM=/dev/null
  RR_HOME=''
}
own_status() { # clone -> what the account's own `git status --porcelain` prints in the clone, in the reporter's environment (no optional lock: the index stays as it is)
  local kv; local -a e
  e=("HOME=$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0)
  while IFS= read -r kv; do e+=("$kv"); done < <(acct_vars)
  env "${e[@]}" "$G" -C "$1" status --porcelain --untracked-files=normal --ignore-submodules=all 2>&1
}
flat() { printf '%s' "${1:-<nothing>}" | tr '\n' '|'; }   # a status on one line
quiet() { # desc -> the ends every run must meet: no git write, no gh write, no read the fake gh does not serve
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1135 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1135 $1"; expect_no_unsupported "S1135 $1"
}
run_ok() { # arm -> the reporter runs over the items and the scan directory of begin_run, in the arm environment; it ends complete
  local arm="$1"
  run_acct "$SCN" "${ISSA[@]}"
  expect_rc 0 "S1135 $arm"
  expect_result complete "S1135 $arm"
  quiet "$arm"
}
info_status() { # arm clone -> the premise line, as information only
  local got; got="$(own_status "$2")"
  echo "S1135 premise ($1): the account's own git status in $(basename "$2") prints '$(flat "$got")'"
}
info_line() { # arm clone -> information only: what the account's own git prints in the clone, and the verdict that this run gave it (a failure only when the clone has no verdict line)
  local got l; got="$(own_status "$2")"
  rr_one "$2" "S1135 $1" || return 0
  l="${line//"$W"/…}"
  echo "S1135 information ($1): the account's own git status in $(basename "$2") prints '$(flat "$got")', and the report says: ${l%% item=*}"
}
judge() { # arm clone want premise desc -> the premise line, then the verdict: want is due, dirty (keep ... dirty) or keep:<reason> (keep with that reason); premise INFO asserts nothing about it
  local arm="$1" c="$2" want="$3" prem="$4" desc="$5" got tok
  got="$(own_status "$c")"
  echo "S1135 premise ($arm): the account's own git status in $(basename "$c") prints '$(flat "$got")'"
  if [ "$prem" != INFO ] && [ "$got" != "$prem" ]; then
    fail "S1135 — premise broken ($arm): the account's own git status in $(basename "$c") prints '$(flat "$got")', not '$(flat "$prem")': the arm proves nothing about the view"
    return 0
  fi
  rr_one "$c" "S1135 $arm" || return 0
  case "$want" in
    due) case "$line" in due\ *) ;; *) fail "S1135 $arm: $desc — expected due, got: ${line//"$W"/…}" ;; esac ;;
    *)
      tok="$want"; case "$want" in keep:*) tok="${want#keep:}" ;; esac
      case "$line" in
        keep\ *) rr_has_reason "$line" "$tok" || fail "S1135 $arm: $desc — expected keep ... $tok, got: ${line//"$W"/…}" ;;
        *) fail "S1135 $arm: $desc — expected keep ... $tok, got: ${line//"$W"/…}" ;;
      esac ;;
  esac
}
evidence_of() { printf '%s\n' "$out" | awk -v p="$1" '$1 == "evidence" && $2 == p'; }
ev_is() { # path reasons desc -> a failure unless the evidence line of the unrecorded clone ends in exactly these reasons
  local l; l="$(evidence_of "$1")"
  case "$l" in *" reasons=$2") ;; *) fail "S1135 — $3: the evidence of $1 is '${l//"$W"/…}', expected reasons=$2" ;; esac
}
ev_has() { # path token desc -> a failure unless the evidence line of the unrecorded clone lists the token among its reasons
  local l r; l="$(evidence_of "$1")"
  if [ -z "$l" ]; then fail "S1135 — $3: no evidence line for $1"; return 0; fi
  r="$(printf '%s' "$l" | sed -n 's/.* reasons=\([^ ]*\).*/\1/p' | tr ',' '\n')"
  grep -Fxq -- "$2" <<<"$r" || fail "S1135 — $3: the reasons of ${1//"$W"/…} lack $2: ${l//"$W"/…}"
}

# --- the data: published branches ----------------------------------------------------------------------------------------------------------------
# plain: the base (one tracked file, f). skip: docs/x.md, docs/y.md and other/z.md. conv: crlf.txt (LF endings in the blob). tree: crlf.txt and a tracked .gitattributes
# that holds `*.txt text`, so that a view that reads the work tree's attributes converts a CRLF file and reads it clean, while another tree's attributes do not.
SEED="$(rr_clone_in "$W/seedx" s)"
BASE_SHA="$(rr_head "$SEED")"
seed_branch() { "$G" -C "$SEED" checkout -q "$BASE_SHA" 2>/dev/null && "$G" -C "$SEED" checkout -q -B "$1" 2>/dev/null; }   # a new branch off the base commit, checked out
if rr_push_ref "$SEED" wip/726-s-plain "$BASE_SHA" \
    && seed_branch b-skip && mkdir -p "$SEED/docs" "$SEED/other" && printf 'x\n' > "$SEED/docs/x.md" && printf 'y\n' > "$SEED/docs/y.md" && printf 'z\n' > "$SEED/other/z.md" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "docs and other" && rr_push_ref "$SEED" wip/726-s-skip \
    && seed_branch b-conv && printf 'a\nb\n' > "$SEED/crlf.txt" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "conversion data" && rr_push_ref "$SEED" wip/726-s-conv \
    && seed_branch b-tree && printf 'a\nb\n' > "$SEED/crlf.txt" && printf '*.txt text\n' > "$SEED/.gitattributes" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "conversion data and a text rule" && rr_push_ref "$SEED" wip/726-s-tree; then :
else fail "S1135 — the fixture could not publish the branches"; fi

# --- Skip arms, run 1: an account that says nothing about sparse checkout --------------------------------------------------------------------------
# Z2 point 1: an index entry with the skip-worktree bit keeps the clone, whatever the work tree holds and whatever any setting says. Red whatever this git does.
acct sk; mkdir -p "$A_HOME"
begin_run sk
skip_old sk1 written; k1="$p"                          # Skip 1: the old way, the file present and changed
skip_hand sk3 yes; k3="$p"                             # Skip 3: by hand, sparse nowhere, the file present and changed
skip_hand sk4a no; k4a="$p"                            # Skip 4: by hand, nothing present
skip_old sk4b; k4b="$p"                                # Skip 4: an old-style sparse clone with nothing written back
mkrec sk5-holder wip/726-s-skip; k5h="$p"; mkrole "$k5h" "$NI"; k5r="$rcl"; set_bit "$k5r" docs/x.md   # Skip 5: a role clone with the bit; its holder has none
want_bit "$k5r" docs/x.md S "the role clone of sk5-holder"; want_bit "$k5h" docs/x.md H "the holder of the role clone"
mkunrec sk5-un wip/726-s-skip; k5u="$p"; set_bit "$k5u" docs/x.md                                          # Skip 5: an unrecorded clone with the bit
want_bit "$k5u" docs/x.md S "the unrecorded clone sk5-un"
mkrec ctl-nobit wip/726-s-skip; c1="$p"; "$G" -C "$c1" config core.sparseCheckout true; printf '/*\n' > "$c1/.git/info/sparse-checkout"   # control: the key, no bit
want_bit "$c1" docs/x.md H "the control with the key and no bit"
mkrec ctl-plain wip/726-s-skip; c2="$p"                                                                   # control: a plain clone
mkrec ctl-cone wip/726-s-skip; c3="$p"; "$G" -C "$c3" sparse-checkout set other >/dev/null 2>&1 || fail "S1135 — the fixture could not run git sparse-checkout set in ctl-cone"
want_bit "$c3" docs/x.md S "the clone that git sparse-checkout set made"
if [ -e "$c3/.git/config.worktree" ]; then echo "S1135 information: git sparse-checkout set wrote .git/config.worktree (an entry on no list of rule L: unread:git-dir)"
else echo "S1135 information: git sparse-checkout set wrote no .git/config.worktree on this git"; fi
run_ok "Skip 1-5, controls"
judge "Skip 1 (old-style sparse clone, file present and changed)" "$k1" keep:unread:skip-worktree INFO "the view of a clone with a skip-worktree entry reads clean (its sparse key is not in the view), the account's own git can show the change"
judge "Skip 3 (the bit by hand, sparse nowhere, file present and changed)" "$k3" keep:unread:skip-worktree INFO "kept by design, whatever the work tree holds and whatever any setting says"
judge "Skip 4 (the bit by hand, nothing present)" "$k4a" keep:unread:skip-worktree INFO "kept by design: a clean clone with a skip-worktree entry"
judge "Skip 4 (an old-style sparse clone, nothing present)" "$k4b" keep:unread:skip-worktree INFO "kept by design: the clean old-style sparse clone is one reading, not two, with its modern twin"
judge "Skip 5 (the holder of a role clone with the bit)" "$k5h" keep:role-clone:unread '' "a role clone with a skip-worktree entry is unread: its holder reads role-clone:unread"
ev_has "$k5u" unread:skip-worktree "S1135 Skip 5: the evidence line of an unrecorded clone with a skip-worktree entry lists the word"
judge "Skip control (core.sparseCheckout=true in the clone's config, no entry with the bit)" "$c1" due '' "the key without a bit keeps nothing: it reads due"
judge "Skip control (a plain clone)" "$c2" due '' "a plain clone reads due (S1131 run 0)"
judge "Skip control (git sparse-checkout set)" "$c3" keep:unread:git-dir INFO "a clone that git sparse-checkout set made stays kept by rule L (S1130); it may read unread:skip-worktree as well"
bits_intact "Skip run 1" "$k1" "$k3" "$k5r" "$k5u" "$c3"

# --- Skip 2: the account's own key --------------------------------------------------------------------------------------------------------------
# The bit is set by hand, and core.sparseCheckout=true is only in the account's global file: the clone's own config says nothing about sparse checkout.
acct sk2; acfg core.sparseCheckout true
begin_run sk2
skip_hand sk2 yes; k2="$p"
mkrec sk2-ctl wip/726-s-skip; c1="$p"; want_bit "$c1" docs/x.md H "the control of Skip 2 (no entry with the bit)"
run_ok "Skip 2"
judge "Skip 2 (the account's global core.sparseCheckout=true, the bit by hand, file present and changed)" "$k2" keep:unread:skip-worktree INFO "the key is only in the account's file, so the view carries none: the bit stays and the view reads clean"
judge "Skip 2 control (the account's key, no bit)" "$c1" due '' "the account's core.sparseCheckout=true alone keeps nothing: the clone has no entry with the bit"
bits_intact "Skip 2" "$k2"

# --- Tree 1: an account that sets attr.tree closes every view ------------------------------------------------------------------------------------
# One world per way of setting the key. The recorded clone TR has a CRLF-only change on the branch whose tracked .gitattributes holds `*.txt text`: its work tree's attributes convert it
# clean, and where this git knows attr.tree the account's own git reads the attributes of another tree (refs/remotes/origin/main holds none), converts nothing and shows ` M crlf.txt`.
AT=refs/remotes/origin/main
tree_world() { # name -> a scan directory with a recorded clone with the CRLF-only change (TR), a recorded clone with a role clone (TH) and an unrecorded clone (TU)
  begin_run "$1"
  mkrec "$1-rec" wip/726-s-tree; TR="$p"; crlf_prep "$TR"
  mkrec "$1-holder" wip/726-s-plain; TH="$p"; mkrole "$TH" "$NI"
  mkunrec "$1-un" wip/726-s-plain; TU="$p"
}
tree_closed() { # arm -> every view is closed in this run: nothing is read through a view, and no due line is printed (rule O)
  run_acct "$SCN" "${ISSA[@]}"
  expect_rc 0 "S1135 $1"
  expect_result incomplete "S1135 $1: an account that sets attr.tree closes the views, so a recorded clone ends the run incomplete"
  expect_keep "$TR" unverifiable:git "S1135 $1: a recorded clone is not read through a view in a run whose account sets attr.tree"
  expect_keep "$TH" unverifiable:git "S1135 $1: the holder of a role clone is not read through a view either"
  expect_keep "$TH" unverifiable:role-clone "S1135 $1: its role clone is not read"
  ev_has "$TU" unverifiable:git "S1135 $1: the evidence line of an unrecorded clone"
  expect_no_due "S1135 $1"
  grep -qF 'attr.tree' <<< "$err" || fail "S1135 $1: standard error does not name attr.tree: a line of advice says why every clone is unverifiable (stderr: $(printf '%s' "$err" | head -n 2))"
  quiet "$1"
}
tree_open() { # arm -> nothing is closed in this run: the clones read as they do for any account that does not set the key
  run_acct "$SCN" "${ISSA[@]}"
  expect_rc 0 "S1135 $1"
  expect_result complete "S1135 $1"
  expect_due "$TH" "S1135 $1: the holder of a role clone"
  ev_is "$TU" none "S1135 $1: the unrecorded clone"
  quiet "$1"
  judge "$1" "$TR" due '' "the recorded clone with the CRLF-only change reads due: its work tree's attributes convert it, as they do for its owner"
}
acct t1g; acfg attr.tree "$AT"
tree_world t1g; info_status "Tree 1 (global)" "$TR"; tree_closed "Tree 1 (global file)"
acct t1s; A_SYS="$A_HOME/system.cfg"; "$G" config --file "$A_SYS" attr.tree "$AT"
tree_world t1s; tree_closed "Tree 1 (scope system, GIT_CONFIG_SYSTEM)"
acct t1c; A_CNT="attr.tree=$AT"
tree_world t1c; tree_closed "Tree 1 (scope command, GIT_CONFIG_COUNT)"
acct t1e; acfg attr.tree ""
tree_world t1e; tree_closed "Tree 1 (an empty value)"
acct t1n; printf '[attr]\n\ttree\n' > "$A_HOME/.gitconfig"
tree_world t1n
# A key with no value is one more form, where the account's own git survives it. Where git dies on it (git_config_string refuses a missing value, and every command that reads the
# configuration reports `bad config variable`), the account has no git to compare with, and the reporter ends at `not inside a git checkout` before it reads a clone: the variant is dropped.
if got="$(own_status "$TR")"; then tree_closed "Tree 1 (a key with no value)"
elif grep -qF 'attr.tree' <<< "$got"; then echo "S1135 variant dropped (Tree 1, a key with no value): the account's own git dies on it ('$(flat "${got%%$'\n'*}")'), so no clone is read for it and none is removed"
else fail "S1135 — fixture: the account's own git status failed in the Tree 1 world with a key with no value, and its message does not name attr.tree: '$(flat "$got")'"; fi
# an unrecorded clone alone ends nothing: the line of advice is no note (a note ends a run incomplete); an open item without a record gives the run its one issue
acct t1u; acfg attr.tree "$AT"
begin_run t1u; ISSA=(3699); rr_issue 3699 open; mkunrec t1u-un wip/726-s-plain; TU="$p"
run_acct "$SCN" "${ISSA[@]}"
expect_rc 0 "S1135 Tree 1 (an unrecorded clone alone)"
expect_result complete "S1135 Tree 1 (an unrecorded clone alone): no recorded resource, so nothing ends the run incomplete (the advice on standard error is no note)"
ev_has "$TU" unverifiable:git "S1135 Tree 1 (an unrecorded clone alone): its evidence line"
grep -qF 'attr.tree' <<< "$err" || fail "S1135 Tree 1 (an unrecorded clone alone): standard error does not name attr.tree (stderr: $(printf '%s' "$err" | head -n 2))"
quiet "Tree 1 (an unrecorded clone alone)"

# --- Tree 2: controls, nothing is closed ---------------------------------------------------------------------------------------------------------
acct t2n
tree_world t2n; tree_open "Tree 2 control (the same account without the key)"
acct t2l; "$G" -C "$MAIN" config attr.tree "$AT"
tree_world t2l; tree_open "Tree 2 control (the key only in the reporter checkout's own local configuration)"
"$G" -C "$MAIN" config --unset attr.tree
acct t2a; A_ATS=HEAD
tree_world t2a; tree_open "Tree 2 control (GIT_ATTR_SOURCE alone, naming HEAD)"

# --- Case 1 and Case 2: the account's core.ignorecase ---------------------------------------------------------------------------------------------
# The account's attributes file holds `* text eol=lf` and `*.TXT -text`. With core.ignorecase=true its own git matches *.TXT for crlf.txt, applies -text and converts nothing: ` M crlf.txt`.
# A view that matches case-sensitively matches `*` only, converts the CRLF file and reads it equal to its blob. The clone's own config gives no core.ignorecase unless an arm says so.
case_attrs() { mkdir -p "$A_HOME/.config/git"; printf '* text eol=lf\n*.TXT -text\n' > "$A_HOME/.config/git/attributes"; }
mkconv() { # name [value] -> a recorded clone of the conversion branch with the CRLF-only file whose own config gives no core.ignorecase (git clone writes it on a case-insensitive volume), or the value given: $p
  local c
  mkcrlf "$1"; c="$p"
  "$G" config --file "$c/.git/config" --unset core.ignorecase 2>/dev/null   # status 5 where git clone wrote none
  [ -z "${2:-}" ] || "$G" config --file "$c/.git/config" core.ignorecase "$2"
  [ "$("$G" config --file "$c/.git/config" --get core.ignorecase 2>/dev/null)" = "${2:-}" ] || fail "S1135 — fixture: the own config of $1 does not give core.ignorecase '${2:-}' (unset)"
}
for sc in global system command; do
  acct "c1$sc"; case_attrs
  case "$sc" in
    global) acfg core.ignorecase true ;;
    system) A_SYS="$A_HOME/system.cfg"; "$G" config --file "$A_SYS" core.ignorecase true ;;
    command) A_CNT="core.ignorecase=true" ;;
  esac
  begin_run "c1$sc"; mkconv "c1$sc-silent"; c1="$p"; mkconv "c1$sc-false" false; c2="$p"
  run_ok "Case 1 ($sc)"
  judge "Case 1 (scope $sc)" "$c1" dirty ' M crlf.txt' "the account's core.ignorecase=true ($sc) is the only reason why its own git matches *.TXT and converts nothing: the view must read the pattern as it does"
  if [ "$sc" = command ]; then   # git's order of the scopes puts a command-line value after the clone's own: its owner's git reads true, so there is no premise to hold (a note for the report, no assertion)
    info_line "Case 2, scope command (the clone's own core.ignorecase=false against the account's true: no control, git lets the command-line value win)" "$c2"
  else
    judge "Case 2 control (the clone's own core.ignorecase=false against the account's true, scope $sc)" "$c2" due '' "the clone's own value wins: its owner's git reads false, matches *, converts and reads the file clean"
  fi
done
mc_orig="$("$G" -C "$MAIN" config --local --get core.ignorecase 2>/dev/null)"   # what the reporter checkout's own config holds: git clone wrote true on a case-insensitive volume
acct c2n; case_attrs
"$G" -C "$MAIN" config --unset core.ignorecase 2>/dev/null   # status 5 where the checkout's own config gives none (a case-sensitive volume)
[ -z "$("$G" -C "$MAIN" config --local --get core.ignorecase 2>/dev/null)" ] || fail "S1135 — fixture: the reporter checkout's own config still gives core.ignorecase"
begin_run c2n; mkconv c2n-silent; c1="$p"
run_ok "Case 2 (the account silent)"
judge "Case 2 control (the account silent, the reporter checkout's own configuration silent)" "$c1" due '' "no scope of the account sets the key: its owner's git reads the default, false"
acct c2s; case_attrs
"$G" -C "$MAIN" config core.ignorecase true   # on a case-sensitive volume too: the checkout's own value is never the account's
begin_run c2s; mkconv c2s-silent; c1="$p"
run_ok "Case 2 (the key only in the reporter checkout's own configuration)"
judge "Case 2 control (the account silent, core.ignorecase=true in the reporter checkout's own configuration)" "$c1" due '' "the reporter checkout's local scope is no clone owner's: the account's value is none"
if [ -n "$mc_orig" ]; then "$G" -C "$MAIN" config core.ignorecase "$mc_orig"; else "$G" -C "$MAIN" config --unset core.ignorecase; fi
acct c2f; case_attrs; acfg core.ignorecase false
begin_run c2f; mkconv c2f-silent; c1="$p"
run_ok "Case 2 (the account's false)"
judge "Case 2 control (the account's core.ignorecase=false)" "$c1" due '' "false is the account's value, and the default"

# --- the GIT_CONFIG arms: the account's values are read as its own git reads them ----------------------------------------------------------------
# `git config` with no location option reads the file that GIT_CONFIG names and no other (legacy; every other git command ignores the variable). The account's own status therefore reads its
# global file, and the reporter must read the same four values, not the ones of the file that GIT_CONFIG names.
acct gc1; mkdir -p "$A_HOME/.config/git"; echo scratch.md > "$A_HOME/.config/git/ignore"   # git's default ignore file names scratch.md ...
echo other.txt > "$A_HOME/acct-ignore"; acfg core.excludesFile "$A_HOME/acct-ignore"; acfg core.autocrlf true   # ... but the key is set, so the account's own git reads no default
: > "$A_HOME/empty-config"; A_GCFG="$A_HOME/empty-config"
begin_run gc1; mkplain gc1-ign; c1="$p"; mkcrlf gc1-crlf; c2="$p"
run_ok "GC 1"
judge "GC 1 (GIT_CONFIG names an empty file; the account's core.excludesFile names another file)" "$c1" dirty '?? scratch.md' "a reader that asks git config with GIT_CONFIG set reads no core.excludesFile, names the default ignore file and reads the untracked file as ignored"
judge "GC 1 (GIT_CONFIG names an empty file; the account's core.autocrlf=true)" "$c2" due '' "a reader that asks git config with GIT_CONFIG set reads no core.autocrlf, converts nothing and reads the CRLF-only file as modified"
acct gc2; echo scratch.md > "$A_HOME/gc-ignore"
"$G" config --file "$A_HOME/gc-config" core.excludesFile "$A_HOME/gc-ignore"; "$G" config --file "$A_HOME/gc-config" core.autocrlf true; A_GCFG="$A_HOME/gc-config"
# Direction 2 is green at this head, and this is why: acct_read asks `config --local --includes --get-all` after it has read a value, and git refuses that call while GIT_CONFIG names a
# file (a location option and the variable are two files), so the reader takes the value for "no value" and nothing crosses. The status of that call is printed, for the report.
gi="$(env GIT_CONFIG="$A_GCFG" "$G" -C "$MAIN" config --local --includes --get-all core.excludesFile 2>&1)"; grc=$?
echo "S1135 information: git config --local --includes --get-all exits $grc while GIT_CONFIG names a file (its first line: '${gi%%$'\n'*}')"
begin_run gc2; mkplain gc2-ign; c1="$p"; mkcrlf gc2-crlf; c2="$p"
run_ok "GC 2"
judge "GC 2 control, green at this head (GIT_CONFIG names a file that sets core.excludesFile; the account's own files are silent)" "$c1" dirty '?? scratch.md' "the account's own git never reads the file that GIT_CONFIG names: scratch.md is untracked for it"
judge "GC 2 control, green at this head (GIT_CONFIG names a file that sets core.autocrlf=true; the account's own files are silent)" "$c2" dirty ' M crlf.txt' "the account's own git never reads the file that GIT_CONFIG names: the CRLF-only file is modified for it"

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1135 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1135"
leak_dir_empty "$LEAK" "S1135"
echo "S1135: the case ran for $SECONDS seconds"
test_done

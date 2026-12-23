#!/usr/bin/env bash
# S736 — role-resources.sh: the ownership record is read from the Pipeline log (paginated), an unrecorded resource is reported and never due, usage and exit codes; a record whose path or fields do not validate is rejected, never due (#726 AC1, AC2, AC6; A68, A68 Addendum 1 #779, Addendum 2 #787)
# Covers: F78
#
# A108 addendum 9 (#1065; the disposition table keeps S736's record, activity and error pins): a registered linked worktree is never due, so the two
# green counterparts that read a clean linked worktree now expect the keep trash:not-movable-intact; every other pin stands.
# A108 addendum 10 (#1065, Decision 143; the handoff has the older S736-S742 consumers updated where they assert superseded behavior): the record, path,
# item, rejection, exit-code and incomplete-run pins stand. A standalone stash record is kept trash:not-movable-intact and nothing else (C2 HOME control:
# the home rule does not reject it, and its keep no longer names a stash reason, red now). The lsof settings of the E1 and E2 arms are inert: no
# process is read, and what each arm pins is the rejection of a record whose canonical path holds a newline.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init

[ -x "$RR_SCRIPT" ] || fail "S736 — role-resources.sh is missing or not executable at the repository root"

# --- recorded vs unrecorded ----------------------------------------------------
rec="$(rr_clone rec)"; unrec="$(rr_clone unrec)"; decoy="$(rr_clone decoy-comment)"
wt="$W/wts/wt-unrec"; "$RR_REAL_GIT" -C "$MAIN" worktree add -q "$wt" -b wip/726-wt-unrec origin/main 2>/dev/null
rr_record 726 clone "$rec" item
rr_issue 726 open
rr_pr 7 closed yes feature/726-x release/742-process-hygiene   # item merged into the release branch
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726
expect_rc 0 "S736 a normal run is advisory (exit 0)"
expect_result complete "S736 a readable world is complete"
expect_due "$rec" "S736 the recorded clone (record on page 2 of a paginated log) is read"
grep -q 'item=#726' <<< "$line" || fail "S736 — verdict line lacks item=#726: $line"
expect_unrecorded "$unrec" "S736 a clone without a resource: line is unrecorded"
expect_unrecorded "$wt" "S736 a worktree without a resource: line is unrecorded"
expect_unrecorded "$decoy" "S736 a resource: line in a comment that is not the Pipeline log is no record"
expect_no_line "$MAIN" "S736 the main checkout is not a temporary resource"
for p in "$unrec" "$wt" "$decoy"; do
  printf '%s\n' "$out" | grep -E "^due $p( |\$)" >/dev/null && fail "S736 — an unrecorded resource is never due: $p"
done
[ -d "$unrec" ] && [ -d "$wt" ] || fail "S736 — the reporter removed an unrecorded resource"
expect_no_unsupported "S736"

# --- usage errors: exit 2, no verdicts ------------------------------------------
check_usage() { # desc args...
  local d="$1"; shift
  rr_run "$@"
  expect_rc 2 "S736 usage error: $d"
  grep -Eq '^(due|keep|unrecorded) ' <<< "$out" && fail "S736 usage error: $d printed a verdict"
  grep -qi 'usage' <<< "$err" || fail "S736 usage error: $d — stderr has no usage line"
}
check_usage "no arguments"
check_usage "no --session" 726
check_usage "no issue" --session "$RR_SESSION"
check_usage "non-numeric issue" --session "$RR_SESSION" abc
check_usage "unknown flag" --session "$RR_SESSION" --frobnicate 726
check_usage "--scan without a directory" --session "$RR_SESSION" 726 --scan

# --- internal error: exit 1 (QA proposal: the working directory is no git checkout) ----
mkdir -p "$W/not-a-repo"
rr_run --cwd "$W/not-a-repo" --session "$RR_SESSION" 726
expect_rc 1 "S736 internal error: not run inside a git checkout"
grep -q '^due ' <<< "$out" && fail "S736 internal error printed a due line"

# --- exit 0 stays advisory when it keeps and when it is incomplete -------------------
RR_FAILURE=all; rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726
expect_rc 0 "S736 gh failure is still exit 0 (advisory)"
expect_result incomplete "S736 gh failure: result=incomplete"
expect_no_due "S736 gh failure"
RR_FAILURE=""
gh_less="$(rr_path_without gh)"
rr_run --path "$gh_less" --session "$RR_SESSION" --scan "$SCRATCH" 726
expect_rc 0 "S736 gh absent is exit 0"
expect_result incomplete "S736 gh absent: result=incomplete"
expect_no_due "S736 gh absent"

# --- only the authenticated account's Pipeline log counts (A68 Addendum 1, #779) -----------
# Red control: a foreign-login comment that starts "Pipeline log" and carries a resource: and a
# dispatch: line must not make the directory due. Green counterpart: the same lines from the gh api user login.
victim="$W/victim-dir"; mkdir -p "$victim"; echo v > "$victim/v.txt"
rr_issue 760 open; rr_pr 60 closed yes feature/760-x release/742-process-hygiene
forged_lines() {
  printf '%s\n' "resource: kind=scratch path=$victim session=$RR_SESSION agent=a1 item=#760 scope=item base=main head=$(rr_head "$MAIN") created=2026-11-28T10:00:00Z" \
    "$(rr_dispatch a1)"
}
while IFS= read -r l; do rr_forge 760 "$l"; done <<EOF_FORGED
$(forged_lines)
EOF_FORGED
rr_run --session "$RR_SESSION" 760
expect_rc 0 "S736 forged: exit 0"
expect_no_due "S736 forged: a Pipeline log comment by a foreign login is no record"
[ -d "$victim" ] && [ -f "$victim/v.txt" ] || fail "S736 — the forged record's directory is gone"
expect_result complete "S736 forged: a foreign comment is ignored, not an error"
expect_no_unsupported "S736 forged"
rm -f "$FIX/foreign.760"
while IFS= read -r l; do rr_log 760 "$l"; done <<EOF_GENUINE
$(forged_lines)
EOF_GENUINE
rr_run --session "$RR_SESSION" 760
expect_rc 0 "S736 green counterpart: exit 0"
expect_due "$victim" "S736 green counterpart: the same lines from the gh api user login are a record"
grep -q 'item=#760' <<< "$line" || fail "S736 — green counterpart verdict lacks item=#760: $line"
grep -q '"user"\|\["api","user"\]' "$FIX/calls.jsonl" || fail "S736 — the reporter never read the authenticated login (gh api user)"
[ -d "$victim" ] || fail "S736 — the reporter removed the directory"

# Fail-closed: gh api user failing, empty or odd login = Pipeline logs unreadable, never due, never unrecorded
check_closed() { # desc
  expect_rc 0 "S736 fail-closed ($1): exit 0 (advisory)"
  expect_result incomplete "S736 fail-closed ($1)"
  expect_no_due "S736 fail-closed ($1)"
  grep -q '^unrecorded ' <<< "$out" && fail "S736 fail-closed ($1): an unrecorded line was printed: $(grep '^unrecorded ' <<< "$out" | head -n 1)"
  expect_no_unsupported "S736 fail-closed ($1)"
}
RR_USER_FAIL=1; rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726 760; check_closed "gh api user fails"; RR_USER_FAIL=""
RR_LOGIN=""; rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726 760; check_closed "empty login"
RR_LOGIN="bad_login"; rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726 760; check_closed "login with an underscore"
RR_LOGIN='x" or true or "y'; rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726 760; check_closed "login that would inject into the jq filter"
RR_LOGIN="orch-maintainer"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 726 760
expect_result complete "S736 fail-closed controls end: a valid login reads the logs again"

# --- A68 Addendum 2 (#787): record grammar, path rules and field rules; a record that does not validate is rejected ----
# Rejected = no stdout line naming the path, a stderr reason naming path=<path>, result=incomplete, never due.
# Every red control below is `due` at 0e39d12; its green counterpart is a valid record that stays due.
REL=release/742-process-hygiene
HM="$(rr_head "$MAIN")"
TAIL="base=main head=$HM created=2026-11-28T10:00:00Z"
rec_s() { rr_rawrec "$1" "kind=${4:-scratch} path=$2 session=${5:-$RR_SESSION} item=#$1 scope=item $TAIL"; }  # issue path [-] [kind] [session]
# F (amendment 4): a run that ends result=incomplete prints no due line, so every due control runs alone, in a complete
# run, in its own issue (solo N: issue N and a merged item PR 1000 higher).
solo() { rr_issue "$1" open; rr_pr "$(($1 + 1000))" closed yes "feature/$1-x" "$REL"; }
rr_issue 850 open; rr_pr 80 closed yes feature/850-x "$REL"
rr_issue 851 open; rr_pr 81 closed yes feature/851-x "$REL"
rr_issue 852 open; rr_pr 82 closed yes feature/852-x "$REL"
rr_issue 853 open; rr_pr 83 closed yes feature/853-x "$REL"
rr_issue 854 open; rr_pr 84 closed yes feature/854-x "$REL"

# AC1: a path with a space is never cut at the space into the shorter path next to it
mkdir -p "$W/review" "$W/review notes"; echo v > "$W/review/v.txt"
rr_rawrec 850 "kind=scratch path=$W/review notes session=$RR_SESSION item=#850 scope=item $TAIL"
rr_run --session "$RR_SESSION" 850
expect_rc 0 "S736 AC1 space in path: exit 0 (advisory)"
expect_no_due "S736 AC1 space in path"
expect_no_line "$W/review" "S736 AC1 the record 'path=$W/review notes' is not read as the shorter existing path"
expect_rejected "$W/review notes" "S736 AC1 space in path"
first_out="$out"; first_err="$err"
rr_run --session "$RR_SESSION" 850
{ [ "$out" = "$first_out" ] && [ "$err" = "$first_err" ]; } || fail "S736 AC1 — the result differs on a re-run"
[ -f "$W/review/v.txt" ] && [ -d "$W/review notes" ] || fail "S736 AC1 — the reporter removed a directory"
# green counterpart: the same record without the space is read and is due
mkdir -p "$W/review-ok"; solo 1850; rec_s 1850 "$W/review-ok"
rr_run --session "$RR_SESSION" 1850
expect_result complete "S736 AC1 green counterpart run"
expect_due "$W/review-ok" "S736 AC1 green counterpart: a record without a space is due"

# AC6: path rules. Each path exists, so at 0e39d12 each one is due.
mkdir -p "$W/hh/x/home" "$W/a" "$W/b" "$W/dot" "$W/trail" "$W/emp" "$W/g*b" "$W/d\$x" "$W/caf$(printf '\303\251')" "$MAIN/relscratch" "$W/ok-scratch"
ln -s "$MAIN" "$W/linkco"
nonwt="$(rr_clone nonwt)"
p_nonascii="$W/caf$(printf '\303\251')"
for p in "$W/hh/x/home" "$W/hh/x" "$W/hh" "$MAIN" "relscratch" "$W/a/../b" "$W/./dot" "$W/trail/" "$W/g*b" "$W/d\$x" "$p_nonascii" "$W/linkco"; do
  rec_s 851 "$p"
done
rr_rawrec 851 "kind=scratch path=$W//emp session=$RR_SESSION item=#851 scope=item $TAIL"
rec_s 851 "$nonwt" - worktree
rec_s 851 "abc123" - stash
solo 1851; rec_s 1851 "$W/ok-scratch"
RR_HOME="$W/hh/x/home" rr_run --session "$RR_SESSION" 851
expect_rc 0 "S736 AC6"
expect_rejected "$W/hh/x/home" "S736 AC6 path is \$HOME"
expect_rejected "$W/hh/x" "S736 AC6 path is an ancestor of \$HOME"
expect_rejected "$W/hh" "S736 AC6 path is a higher ancestor of \$HOME"
expect_rejected "$MAIN" "S736 AC6 path is the checkout top"
expect_rejected "relscratch" "S736 AC6 relative path that exists from the working directory"
expect_rejected "$W/a/../b" "S736 AC6 path with a .. segment"
expect_rejected "$W/./dot" "S736 AC6 path with a . segment"
expect_rejected "$W/trail/" "S736 AC6 path with a trailing slash"
expect_rejected "$W//emp" "S736 AC6 path with an empty segment"
expect_rejected "$W/g*b" "S736 AC6 path with a glob character"
expect_rejected "$W/d\$x" "S736 AC6 path with a dollar sign"
expect_rejected "$p_nonascii" "S736 AC6 path with a non-ASCII character (stderr shows unprintable bytes as ?)" "$W/caf"
expect_rejected "$W/linkco" "S736 AC6 symlink under the root that resolves to the checkout"
expect_rejected "$nonwt" "S736 AC6 a path that is no worktree of this checkout, recorded as kind=worktree"
expect_rejected "abc123" "S736 AC6 a stash path that is no 40-hex SHA"
RR_HOME="$W/hh/x/home" rr_run --session "$RR_SESSION" 1851
expect_result complete "S736 AC6 green counterpart run"
expect_due "$W/ok-scratch" "S736 AC6 green counterpart: a valid scratch path under the temporary directory is due"
[ -d "$MAIN" ] && [ -d "$W/hh/x/home" ] && [ -d "$nonwt" ] || fail "S736 AC6 — the reporter removed a directory"
# the same clone as kind=clone under the root is accepted: only the kind=worktree claim fails
rr_issue 855 open; rr_pr 85 closed yes feature/855-x "$REL"
rr_record 855 clone "$nonwt" item
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 855
expect_due "$nonwt" "S736 AC6 green counterpart: the same directory recorded as kind=clone is due"
# an ancestor of the checkout: run from a checkout one level deeper
mkdir -p "$W/deep"; "$RR_REAL_GIT" clone -q "$ORIGIN" "$W/deep/co" 2>/dev/null
rec_s 853 "$W/deep"
rr_run --cwd "$W/deep/co" --session "$RR_SESSION" 853
expect_rejected "$W/deep" "S736 AC6 path is an ancestor of the checkout"

# AC6 outside root: a clone or scratch directory lies under the temporary directory or a --scan directory
mkdir -p "$W/tmproot" "$W/outside"; rec_s 854 "$W/outside"
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" 854
expect_rejected "$W/outside" "S736 AC6 path outside the temporary directory and every --scan directory"
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" --scan "$W" 854
expect_due "$W/outside" "S736 AC6 green counterpart: the same path under a --scan directory is accepted"

# field rules: kind, scope, session, agent, unknown and repeated keys
rr_issue 856 open; rr_pr 86 closed yes feature/856-x "$REL"
for n in kind scope session agent unknown dup; do mkdir -p "$W/fld-$n"; done
rr_rawrec 856 "kind=bogus path=$W/fld-kind session=$RR_SESSION item=#856 scope=item $TAIL"
rr_rawrec 856 "kind=scratch path=$W/fld-scope session=$RR_SESSION item=#856 scope=bogus $TAIL"
rr_rawrec 856 "kind=scratch path=$W/fld-session session= item=#856 scope=item $TAIL"
rr_rawrec 856 "kind=scratch path=$W/fld-agent session=$RR_SESSION agent=a;b item=#856 scope=item $TAIL"
rr_rawrec 856 "kind=scratch path=$W/fld-unknown session=$RR_SESSION item=#856 scope=item foo=bar $TAIL"
rr_rawrec 856 "kind=scratch path=$W/fld-dup session=$RR_SESSION item=#856 item=#857 scope=item $TAIL"
mkdir -p "$W/fld-ok"; solo 1856; rr_rawrec 1856 "kind=scratch path=$W/fld-ok session=$RR_SESSION agent=a-1.2_x item=#856 scope=item $TAIL"
rr_run --session "$RR_SESSION" 856
for n in kind scope session agent unknown dup; do expect_rejected "$W/fld-$n" "S736 field rule: $n"; done
rr_run --session "$RR_SESSION" 1856
expect_result complete "S736 field rule green counterpart run"
expect_due "$W/fld-ok" "S736 field rule green counterpart: a valid record with an agent id is due"

# --- A68 Addendum 2, amendment 1 (#787): containment (C1), fail-closed helpers (C2), trailing CR (C3) ----------
# Every red control is `due` at 091c329 (a rejected record prints no due line, names path= on stderr and ends
# result=incomplete); its green counterpart is a valid record that stays due. Fixtures: a fake awk (RR_AWK_MODE),
# HOME unset (RR_HOME_UNSET), CR-bearing log lines.
RR_LSOF_MODE=other; export RR_LSOF_MODE
mkissue() { rr_issue "$1" open; rr_pr "$2" closed yes "feature/$1-x" "$REL"; }  # issue pr: the item PR merged
mkissue 860 90; mkissue 861 91; mkissue 863 93; mkissue 864 94; mkissue 865 95
mkissue 866 96; mkissue 867 97

# C1 from $MAIN: a path inside the checkout, its .git, a linked worktree with uncommitted work, the directory that holds worktrees
mkdir -p "$MAIN/sub" "$W/ok-scratch"
wt1="$W/wts/wt1"; "$RR_REAL_GIT" -C "$MAIN" worktree add -q "$wt1" -b wip/787-wt1 origin/main 2>/dev/null
echo uncommitted > "$wt1/work.txt"
wtclean="$W/wts/wt-clean-787"; "$RR_REAL_GIT" -C "$MAIN" worktree add -q "$wtclean" -b wip/787-wt-clean origin/main 2>/dev/null
for p in "$MAIN/sub" "$MAIN/.git" "$wt1" "$wt1/work.txt" "$W/wts"; do
  [ -d "$p" ] && rec_s 860 "$p"
done
rec_s 860 "$wt1/sub"
solo 1860; rec_s 1860 "$W/ok-scratch"; rec_s 1860 "$wtclean" - worktree
rr_run --session "$RR_SESSION" 860
expect_rc 0 "S736 C1"
expect_rejected "$MAIN/sub" "S736 C1 scratch path inside the checkout"
expect_rejected "$MAIN/.git" "S736 C1 scratch path is the git directory of the checkout"
expect_rejected_not_due "$wt1" "S736 C1 scratch path is a linked worktree with uncommitted work"
expect_rejected_not_due "$W/wts" "S736 C1 scratch path is the directory that holds the worktrees"
rr_run --session "$RR_SESSION" 1860
expect_result complete "S736 C1 green counterpart run"
expect_due "$W/ok-scratch" "S736 C1 green counterpart: an unrelated scratch directory under the temporary directory is due"
expect_keep_only "$wtclean" trash:not-movable-intact "S736 C1 green counterpart (A108 addendum 9): a clean linked worktree recorded as kind=worktree, run from the main checkout, is valid and read, and is never due: its Git data lives outside its folder (red now: due)"
[ -f "$wt1/work.txt" ] && [ -d "$MAIN/.git" ] || fail "S736 C1 — the reporter removed a file or directory"

# C1 from a linked worktree L: the main checkout is no kind=worktree resource, a path inside it is no scratch directory
mkdir -p "$MAIN/skills"
L="$W/wts/wt-run-787"; "$RR_REAL_GIT" -C "$MAIN" worktree add -q "$L" -b wip/787-wt-run origin/main 2>/dev/null
rec_s 861 "$MAIN" - worktree
rec_s 861 "$MAIN/skills"
rec_s 861 "$L" - worktree
solo 1861; rec_s 1861 "$wtclean" - worktree
rr_run --cwd "$L" --session "$RR_SESSION" 861
expect_rc 0 "S736 C1 from a linked worktree"
expect_rejected_not_due "$MAIN" "S736 C1 kind=worktree names the main checkout, run from a linked worktree"
expect_rejected "$MAIN/skills" "S736 C1 scratch path inside the main checkout, run from a linked worktree"
expect_rejected_not_due "$L" "S736 C1 kind=worktree names the current worktree"
rr_run --cwd "$L" --session "$RR_SESSION" 1861
expect_result complete "S736 C1 from a linked worktree, green counterpart run"
expect_keep_only "$wtclean" trash:not-movable-intact "S736 C1 green counterpart (A108 addendum 9): another linked worktree recorded as kind=worktree, run from a linked worktree, is valid and read, and is never due (red now: due)"

# C2 words_bad: a failing grammar check is an offence, never a pass (fake awk exits 2 with no output)
mkdir -p "$W/rv787/review" "$W/rv787/review notes"
rr_rawrec 863 "kind=scratch path=$W/rv787/review notes session=$RR_SESSION item=#863 scope=item $TAIL"
RR_AWK_MODE=words-record; export RR_AWK_MODE
rr_run --session "$RR_SESSION" 863
unset RR_AWK_MODE
expect_rc 0 "S736 C2 words_bad fails"
expect_no_line "$W/rv787/review" "S736 C2 the grammar check fails: 'path=$W/rv787/review notes' is not read as the shorter existing path"
expect_rejected "$W/rv787/review notes" "S736 C2 the grammar check fails: the record is rejected"
rr_run --session "$RR_SESSION" 863
expect_no_line "$W/rv787/review" "S736 C2 words_bad control: with a working awk the spaced path is rejected the same way"
expect_rejected "$W/rv787/review notes" "S736 C2 words_bad control: rejected with a working awk"

# C2 norm: an existing directory that cannot be canonicalised is rejected, not compared as raw text
if [ "$(id -u)" = 0 ]; then
  echo "    note: S736 C2 norm control skipped, running as root (mode 600 does not block root)" >&2
else
  mkdir -p "$W/hh787" "$W/ok-target"; mkdir "$W/hh787/nox"; chmod 600 "$W/hh787/nox"
  ln -s "$W/hh787" "$W/l"; ln -s "$W/ok-target" "$W/ln-ok"
  rec_s 864 "$W/l/nox"
  solo 1864; rec_s 1864 "$W/ln-ok"
  RR_HOME="$W/hh787" rr_run --session "$RR_SESSION" 864
  chmod 700 "$W/hh787/nox"
  expect_rc 0 "S736 C2 norm"
  expect_rejected "$W/l/nox" "S736 C2 norm: a symlinked path into \$HOME that cannot be canonicalised is rejected"
  RR_HOME="$W/hh787" rr_run --session "$RR_SESSION" 1864
  expect_result complete "S736 C2 norm control run"
  expect_due "$W/ln-ok" "S736 C2 norm control: a symlink to a normal directory under the root is due"
fi

# C2 $HOME: unset, empty or relative means the home exclusion cannot be applied: reject every clone, scratch and worktree record, with a note
mkdir -p "$W/home-scratch"; rec_s 865 "$W/home-scratch"
sc="$(rr_clone stashco)"; echo local >> "$sc/f"; "$RR_REAL_GIT" -C "$sc" stash -q
sha="$("$RR_REAL_GIT" -C "$sc" stash list --format=%H | head -n 1)"
rr_issue 866 open; rr_pr 101 closed yes feature/866-x "$REL"
rr_rawrec 866 "kind=stash path=$sha session=$RR_SESSION item=#866 scope=item $TAIL"
RR_HOME_UNSET=1; export RR_HOME_UNSET
rr_run --session "$RR_SESSION" 865
expect_rc 0 "S736 C2 HOME unset"
expect_rejected "$W/home-scratch" "S736 C2 HOME unset: a valid scratch record is rejected"
grep -qi 'home' <<< "$err" || fail "S736 C2 HOME unset: the stderr note does not name the home directory (stderr: $(printf '%s' "$err" | head -n 2))"
rr_run --cwd "$sc" --session "$RR_SESSION" 866
unset RR_HOME_UNSET
expect_keep_only "$sha" trash:not-movable-intact "S736 C2 HOME unset control: a stash record is not rejected for the home rule; it is kept trash:not-movable-intact and nothing else (red now: stash)"
RR_HOME=rel rr_run --session "$RR_SESSION" 865
expect_rejected "$W/home-scratch" "S736 C2 HOME=rel: a valid scratch record is rejected"
grep -qi 'home' <<< "$err" || fail "S736 C2 HOME=rel: the stderr note does not name the home directory (stderr: $(printf '%s' "$err" | head -n 2))"
RR_HOME="$W/hh" rr_run --session "$RR_SESSION" 865
expect_due "$W/home-scratch" "S736 C2 HOME green counterpart: with an absolute existing home the same record is due"

# C3 trailing CR: one CR at the end of a record line (a log edited in the browser) is stripped before the grammar applies
CR=$'\r'
mkdir -p "$W/cr-rec" "$W/cr-two" "$W/cr-mid" "$W/cr-plain"
solo 1867
rr_rawrec 1867 "kind=scratch path=$W/cr-rec session=$RR_SESSION item=#1867 scope=item $TAIL$CR"
rr_rawrec 867 "kind=scratch path=$W/cr-two session=$RR_SESSION item=#867 scope=item $TAIL$CR$CR"
rr_rawrec 867 "kind=scratch path=$W/cr-mid session=$RR_SESSION item=#867 scope=item$CR base=main head=$HM created=2026-11-28T10:00:00Z"
rr_rawrec 1867 "kind=scratch path=$W/cr-plain session=$RR_SESSION item=#1867 scope=item $TAIL"
rr_run --session "$RR_SESSION" 867
expect_rc 0 "S736 C3"
expect_rejected "$W/cr-two" "S736 C3 control: a record line ending in two CRs is still rejected"
expect_rejected "$W/cr-mid" "S736 C3 control: a CR in the middle of a record line is still rejected"
rr_run --session "$RR_SESSION" 1867
expect_result complete "S736 C3 green counterpart run"
expect_due "$W/cr-rec" "S736 C3 a record line ending in one CR is read like the same line without it"
expect_due "$W/cr-plain" "S736 C3 green counterpart: the same record without CR is due"
[ "$(rr_verdict "$W/cr-rec" | sed "s#$W/cr-rec#P#")" = "$(rr_verdict "$W/cr-plain" | sed "s#$W/cr-plain#P#")" ] \
  || fail "S736 C3 — the verdict with a trailing CR differs from the one without"

# --- A68 Addendum 2, amendment 2 (#787 E1-E3): every compared path is exact ---------------------------------------------
# Every red control is `due` at 0120097 (a rejected record prints no due line, names path= on stderr and ends
# result=incomplete); its green counterpart is a valid record that stays due.
LF=$'\n'
RR_LSOF_MODE=other; export RR_LSOF_MODE
mkissue 870 110; mkissue 871 111; mkissue 872 112

# E1/E2 newline worktree: a dirty linked worktree whose path holds a newline; a symlinked parent gives a record path
# that has none. At 0120097 the line-oriented list splits the protected entry, so the record is due.
oddp="$W/wts/odd${LF}name"; mkdir -p "$oddp"
wtodd="$oddp/wt"; "$RR_REAL_GIT" -C "$MAIN" worktree add -q "$wtodd" -b wip/787-odd origin/main 2>/dev/null
echo uncommitted > "$wtodd/work.txt"
ln -s "$oddp" "$W/safe-parent"
mkdir -p "$W/ok-scratch870"
rec_s 870 "$W/safe-parent/wt"
solo 1870; rec_s 1870 "$W/ok-scratch870"
rr_run --session "$RR_SESSION" 870
expect_rc 0 "S736 E1 newline worktree"
expect_rejected_not_due "$W/safe-parent/wt" "S736 E1 a record path that resolves into a dirty worktree whose path holds a newline"
grep -q 'worktree list' <<< "$err" || fail "S736 E1 newline worktree: no note about the unusable worktree list (stderr: $(printf '%s' "$err" | head -n 2))"
[ -f "$wtodd/work.txt" ] || fail "S736 E1 — the reporter removed a file"
"$RR_REAL_GIT" -C "$MAIN" worktree remove --force "$wtodd" 2>/dev/null
rr_run --session "$RR_SESSION" 1870
expect_result complete "S736 E1 control run"
expect_due "$W/ok-scratch870" "S736 E1 control: once the newline worktree is removed an unrelated scratch record is due again"

# E2 record path: a symlink resolves into a directory whose name holds a newline; the process cwd is inside it.
# No worktree is involved. At 0120097 the canonical path splits across lines, cwd_under cannot match and the record is due.
mkdir -p "$W/a${LF}b/sub" "$W/plain871/sub"
ln -s "$W/a${LF}b" "$W/l2"
rec_s 871 "$W/l2/sub"
solo 1871; rec_s 1871 "$W/plain871/sub"
RR_LSOF_MODE=hit; RR_LSOF_HIT="$W/a${LF}b/sub"; export RR_LSOF_MODE RR_LSOF_HIT
rr_run --session "$RR_SESSION" 871
RR_LSOF_MODE=other; unset RR_LSOF_HIT
expect_rc 0 "S736 E2 record path"
expect_rejected "$W/l2/sub" "S736 E2 a record path whose canonical form holds a newline"
rr_run --session "$RR_SESSION" 1871
expect_result complete "S736 E2 green counterpart run"
expect_due "$W/plain871/sub" "S736 E2 green counterpart: a scratch path without a control character is due"

# E3 CDPATH: a relative --scan directory is canonicalised by `cd -P`, which searches an exported CDPATH and prints the hit.
# $MAIN/cdpfoo is a symlink to a directory outside the checkout; $C/cdpfoo is another directory of that name on CDPATH.
# At 0120097 $C/cdpfoo becomes a root, so a record under it is due.
C="$W/cdpdir"; mkdir -p "$C/cdpfoo/x" "$W/real-cdpfoo/x" "$W/tmproot"
ln -s "$W/real-cdpfoo" "$MAIN/cdpfoo"
rec_s 872 "$C/cdpfoo/x"
solo 1872; rec_s 1872 "$W/real-cdpfoo/x"
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" --scan cdpfoo 872
expect_rc 0 "S736 E3 no CDPATH"
expect_rejected "$C/cdpfoo/x" "S736 E3 green counterpart: a directory of the same name elsewhere is no root"
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" --scan cdpfoo 1872
expect_result complete "S736 E3 green counterpart run"
expect_due "$W/real-cdpfoo/x" "S736 E3 green counterpart: a relative --scan directory is a root; a record under it is due"
CDPATH="$C"; export CDPATH
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" --scan cdpfoo 872
unset CDPATH
expect_rc 0 "S736 E3 CDPATH"
expect_rejected "$C/cdpfoo/x" "S736 E3 an exported CDPATH does not widen the relative --scan root"
CDPATH="$C"; export CDPATH
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" --scan cdpfoo 1872
unset CDPATH
expect_result complete "S736 E3 control run"
expect_due "$W/real-cdpfoo/x" "S736 E3 control: with CDPATH set the --scan directory is still the one that exists here"
rm -f "$MAIN/cdpfoo"

# --- A68 Addendum 2, amendment 2 (#787 E2): a trailing newline is no exception ---------------------------------------------
# Command substitution strips every trailing newline from a captured path, so a name that ends in LF reaches the
# comparisons as the newline-free name of its sibling, and has_ctl never sees the byte. Each control below makes the two
# names exist side by side. Every red control is `due` (or exit 0) at 01aceaa; its green counterpart stays green there.
mkissue 873 113; mkissue 874 114; mkissue 875 115; mkissue 876 116; mkissue 877 117; mkissue 878 118

# T1 --scan root: a symlink to a directory named root<LF>; its newline-free sibling root must not become a root.
mkdir -p "$W/tmproot" "$W/rootT${LF}" "$W/rootT/victim"
ln -s "$W/rootT${LF}" "$W/scan-link"
rec_s 873 "$W/rootT/victim"
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" 873
expect_rejected "$W/rootT/victim" "S736 T1 control: without --scan the sibling is under no root"
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" --scan "$W/rootT" 873
expect_due "$W/rootT/victim" "S736 T1 control: an ordinary --scan of the sibling makes the record due"
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" --scan "$W/scan-link" 873
expect_rc 0 "S736 T1 scan root"
expect_rejected "$W/rootT/victim" "S736 T1 a --scan symlink to a directory whose name ends in a newline does not authorise its newline-free sibling"
grep -qi 'scan' <<< "$err" || fail "S736 T1 — no note about the dropped --scan root (stderr: $(printf '%s' "$err" | head -n 2))"

# T1b TMPDIR: the same, through the temporary directory.
mkdir -p "$W/tmpT${LF}" "$W/tmpT/victim"
solo 1873; rec_s 1873 "$W/tmpT/victim"
RR_TMPDIR="$W/tmpT${LF}" rr_run --session "$RR_SESSION" 873 1873
expect_rc 0 "S736 T1b TMPDIR"
expect_rejected "$W/tmpT/victim" "S736 T1b a TMPDIR whose name ends in a newline does not authorise its newline-free sibling"
RR_TMPDIR="$W/tmpT" rr_run --session "$RR_SESSION" 1873
expect_result complete "S736 T1b control run"
expect_due "$W/tmpT/victim" "S736 T1b control: an ordinary TMPDIR of the sibling makes the record due"

# T2 checkout top: run from a checkout whose name ends in a newline; a sibling checkout has the name without it.
# `git rev-parse --show-toplevel` is then captured without its newline and names the sibling.
"$RR_REAL_GIT" clone -q "$ORIGIN" "$W/coT${LF}" 2>/dev/null; "$RR_REAL_GIT" clone -q "$ORIGIN" "$W/coT" 2>/dev/null
"$RR_REAL_GIT" clone -q "$ORIGIN" "$W/coT-ok" 2>/dev/null
mkdir -p "$W/ok-scratch874"; rec_s 874 "$W/ok-scratch874"
rr_run --cwd "$W/coT${LF}" --session "$RR_SESSION" 874
expect_rc 1 "S736 T2 a checkout whose name ends in a newline is a top that cannot be canonicalised"
expect_no_due "S736 T2 checkout top with a trailing newline"
grep -qi 'checkout' <<< "$err" || fail "S736 T2 — no note about the checkout path (stderr: $(printf '%s' "$err" | head -n 2))"
rr_run --cwd "$W/coT-ok" --session "$RR_SESSION" 874
expect_rc 0 "S736 T2 control"
expect_due "$W/ok-scratch874" "S736 T2 control: from an ordinary checkout the same record is due"

# T3 worktree entry: the entry is a clean symlink path (read whole from the -z list) whose canonical form ends in a newline;
# the newline-free sibling is a plain directory. The canonical entry has a control character: the list is unusable.
wtl="$W/wts/wl${LF}"; "$RR_REAL_GIT" -C "$MAIN" worktree add -q "$wtl" -b wip/787-wl origin/main 2>/dev/null
mkdir -p "$W/wts/wl"; ln -s "$wtl" "$W/wlink"
for gd in "$MAIN"/.git/worktrees/*; do
  [ "$(cat "$gd/gitdir")" = "$wtl/.git" ] && { printf '%s\n' "$W/wlink/.git" > "$gd/gitdir"; wtl_admin="$gd"; }
done
[ -n "${wtl_admin:-}" ] || fail "S736 T3 — fixture: the admin directory of the newline worktree was not found"
mkdir -p "$W/ok-scratch875"; rec_s 875 "$W/ok-scratch875"
rr_run --session "$RR_SESSION" 875
expect_rc 0 "S736 T3 worktree entry"
expect_rejected "$W/ok-scratch875" "S736 T3 a worktree entry whose canonical form ends in a newline leaves the protected set unusable"
grep -q 'worktree list' <<< "$err" || fail "S736 T3 — no note about the unusable worktree list (stderr: $(printf '%s' "$err" | head -n 2))"
rm -rf "$wtl_admin"
rr_run --session "$RR_SESSION" 875
expect_due "$W/ok-scratch875" "S736 T3 control: once that worktree entry is gone the same record is due"

# T4 record path: a symlink whose canonical form ends in a newline; the sibling without it is a valid scratch directory.
mkdir -p "$W/scrT${LF}" "$W/scrT"
ln -s "$W/scrT${LF}" "$W/lnk-scrT"
rec_s 876 "$W/lnk-scrT"
solo 1876; rec_s 1876 "$W/scrT"
rr_run --session "$RR_SESSION" 876
expect_rc 0 "S736 T4 record path"
expect_rejected "$W/lnk-scrT" "S736 T4 a record path whose canonical form ends in a newline"
rr_run --session "$RR_SESSION" 1876
expect_result complete "S736 T4 green counterpart run"
expect_due "$W/scrT" "S736 T4 green counterpart: the newline-free sibling recorded as itself is due"

# T5 HOME: a HOME whose canonical form ends in a newline is an unusable HOME (C2): every clone, scratch and worktree record is rejected.
mkdir -p "$W/homeT${LF}" "$W/homeT"; ln -s "$W/homeT${LF}" "$W/home-link"
mkdir -p "$W/ok-scratch877"; rec_s 877 "$W/ok-scratch877"
RR_HOME="$W/homeT${LF}" rr_run --session "$RR_SESSION" 877
expect_rc 0 "S736 T5 HOME with a trailing newline"
expect_rejected "$W/ok-scratch877" "S736 T5 a HOME whose name ends in a newline is unusable"
grep -qi 'home' <<< "$err" || fail "S736 T5 — no note about the home directory (stderr: $(printf '%s' "$err" | head -n 2))"
RR_HOME="$W/home-link" rr_run --session "$RR_SESSION" 877
expect_rejected "$W/ok-scratch877" "S736 T5 a HOME symlink whose canonical form ends in a newline is unusable"
RR_HOME="$W/homeT" rr_run --session "$RR_SESSION" 877
expect_due "$W/ok-scratch877" "S736 T5 control: the newline-free sibling as HOME leaves the record due"

# T6 unrecorded scan entry: a --scan symlink to a clone named cl<LF> must not be taken for the checkout (or any recorded path)
# named cl. It is reported as unrecorded, as any scanned clone of this origin.
"$RR_REAL_GIT" clone -q "$ORIGIN" "$W/clT${LF}" 2>/dev/null; "$RR_REAL_GIT" clone -q "$ORIGIN" "$W/clT" 2>/dev/null
"$RR_REAL_GIT" clone -q "$ORIGIN" "$W/clT2" 2>/dev/null
mkdir -p "$W/scanT"; ln -s "$W/clT${LF}" "$W/scanT/lk"; ln -s "$W/clT2" "$W/scanT/lk2"
rr_run --cwd "$W/clT" --session "$RR_SESSION" --scan "$W/scanT" 878
expect_rc 0 "S736 T6 unrecorded scan entry"
expect_unrecorded "$W/scanT/lk2" "S736 T6 control: a scanned clone behind a plain symlink is reported as unrecorded"
expect_unrecorded "$W/scanT/lk" "S736 T6 a scanned clone behind a symlink whose canonical form ends in a newline is not mistaken for the checkout named without it"

# --- A68 Addendum 2, amendment 3 (#787 E4): the reporter's own inputs are paths too ----------------------------------------
# --scan values were joined with LF and split again, and a TMPDIR was captured after norm's non-directory branch, so an LF
# in either arrived as the newline-free (or split-off) sibling. Each case: both directories exist side by side; the record
# names a victim under the sibling only. Red at 170de85 means `due` plus result=complete; green means the record is rejected,
# stderr names the path, and result=incomplete. Each case has a control that is due at 170de85 and after.
mkissue 879 119; mkissue 882 122; mkissue 883 123

# A3-1 --scan argument that is an existing directory named rootP<LF>: the join/split turns it into the root rootP.
mkdir -p "$W/rootP${LF}" "$W/rootP/victim"
rec_s 879 "$W/rootP/victim"
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" --scan "$W/rootP" 879
expect_due "$W/rootP/victim" "S736 A3-1 control: an ordinary --scan of the sibling makes the record due"
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" --scan "$W/rootP${LF}" 879
expect_rc 0 "S736 A3-1 scan argument"
expect_rejected "$W/rootP/victim" "S736 A3-1 a --scan argument whose name ends in a newline does not authorise its newline-free sibling"
grep -qi 'scan' <<< "$err" || fail "S736 A3-1 — no note about the dropped --scan root (stderr: $(printf '%s' "$err" | head -n 2))"

# A3-2 one --scan argument with an embedded LF: it must not split into the root out and the root suffix.
mkdir -p "$W/out${LF}suffix" "$W/out/victim"
rec_s 882 "$W/out/victim"
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" --scan "$W/out" 882
expect_due "$W/out/victim" "S736 A3-2 control: an ordinary --scan of the prefix makes the record due"
RR_TMPDIR="$W/tmproot" rr_run --session "$RR_SESSION" --scan "$W/out${LF}suffix" 882
expect_rc 0 "S736 A3-2 scan argument"
expect_rejected "$W/out/victim" "S736 A3-2 a --scan argument with an embedded newline is not split into a root that authorises its prefix"
grep -qi 'scan' <<< "$err" || fail "S736 A3-2 — no note about the dropped --scan root (stderr: $(printf '%s' "$err" | head -n 2))"

# A3-3 TMPDIR that ends in LF and does not exist: norm's non-directory branch printed it, and the capture stripped the LF.
# The seam is reachable only where `mktemp -d` falls back when TMPDIR does not exist (macOS /usr/bin/mktemp does; some
# mktemp builds fail instead). Probe it with the PATH the reporter gets; where it fails, the reporter has to fail safely.
mkdir -p "$W/nx/victim"
rec_s 883 "$W/nx/victim"
RR_TMPDIR="$W/nx" rr_run --session "$RR_SESSION" 883
expect_due "$W/nx/victim" "S736 A3-3 control: an ordinary TMPDIR of the sibling makes the record due"
probe="$(TMPDIR="$W/nx${LF}" PATH="$RR_PATH" mktemp -d 2>/dev/null)"; probe_rc=$?
[ "$probe_rc" = 0 ] && [ -d "$probe" ] && rmdir "$probe" 2>/dev/null
RR_TMPDIR="$W/nx${LF}" rr_run --session "$RR_SESSION" 883
if [ "$probe_rc" = 0 ]; then
  echo "S736 A3-3: mktemp -d falls back for a nonexistent TMPDIR here; asserting the record is rejected"
  expect_rc 0 "S736 A3-3 TMPDIR"
  expect_rejected "$W/nx/victim" "S736 A3-3 a nonexistent TMPDIR whose name ends in a newline does not authorise its newline-free sibling"
else
  echo "S736 A3-3: mktemp -d fails for a nonexistent TMPDIR here (rc=$probe_rc); asserting the reporter fails safely"
  expect_no_due "S736 A3-3 (mktemp fails) a nonexistent TMPDIR"
  grep -qF -- "$W/nx/victim" <<< "$out" && fail "S736 A3-3 (mktemp fails) — a stdout line names $W/nx/victim: $(grep -F -- "$W/nx/victim" <<< "$out" | head -n 1)"
  if [ "$rc" = 0 ]; then expect_result incomplete "S736 A3-3 (mktemp fails) exit 0 needs result=incomplete"; fi
fi

# --- A68 Addendum 2, amendment 4 (#787 F): a run that ends result=incomplete prints no due line -------------------------------
# A resource that would be due is held as `keep <path> item=#n reason=unverifiable:run`. The universal check is expect_result
# incomplete, which fails on any stdout line that starts "due ". Red at 5532709 = `due` printed next to result=incomplete.
LF=$'\n'
RR_LSOF_MODE=other; export RR_LSOF_MODE
mkissue 885 125; mkissue 886 126

# A4-2 cross-record: one rejected record in the run holds a valid, due-eligible record of another issue.
mkdir -p "$W/f2-ok" "$W/f2-ok-c" "$W/review notes"
rec_s 885 "$W/f2-ok"
rec_s 885 "$W/review notes"
rr_run --session "$RR_SESSION" 885
expect_rc 0 "S736 A4-2"
expect_rejected "$W/review notes" "S736 A4-2 the rejected record"
expect_keep "$W/f2-ok" unverifiable:run "S736 A4-2 a valid due-eligible record next to a rejected one is held, never due"
solo 1885; rec_s 1885 "$W/f2-ok"
rr_run --session "$RR_SESSION" 1885
expect_result complete "S736 A4-2 control run"
expect_due "$W/f2-ok" "S736 A4-2 control: without the bad record the same valid record is due, result=complete"

# A4-3 per-resource unverifiable: one absent path (unverifiable:missing) holds the eligible scratch record of the same item
# (the accepted cost of F: one unverifiable resource makes the whole run incomplete).
mkdir -p "$W/f3-ok"
gone=0123456789abcdef0123456789abcdef01234567   # a stash SHA no stash list holds
rec_s 886 "$gone" - stash
rec_s 886 "$W/f3-ok"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 886
expect_rc 0 "S736 A4-3"
expect_keep "$gone" unverifiable:missing "S736 A4-3 an absent path is kept, unverifiable:missing"
expect_result incomplete "S736 A4-3 an unverifiable resource makes the run incomplete"
expect_keep "$W/f3-ok" unverifiable:run "S736 A4-3 the eligible record of the same item is held (the accepted cost)"

# A4-4 exit 1: an internal error prints no due line even when a due-eligible record exists in the issue (green before and after)
rr_run --cwd "$W/not-a-repo" --session "$RR_SESSION" 1885
expect_rc 1 "S736 A4-4 internal error with a due-eligible record"
expect_no_due "S736 A4-4 exit 1"

# F1 an unrecorded scan entry must not forge a verdict line. A clone of this origin under a --scan root whose directory name
# holds LF and then "due skills item=#<n>" was printed raw by step 5, so stdout carried a line starting with "due ", which
# the contract's removal step would read as a due resource. Green: the entry is dropped with a note and result=incomplete,
# or printed with control characters replaced; either way no line starts with "due " (no resource is recorded here).
mkissue 884 124
mkdir -p "$W/scanF"
"$RR_REAL_GIT" clone -q "$ORIGIN" "$W/scanF/plain" 2>/dev/null
"$RR_REAL_GIT" clone -q "$ORIGIN" "$W/scanF/x${LF}due skills item=#884" 2>/dev/null
rr_run --session "$RR_SESSION" --scan "$W/scanF" 884
expect_rc 0 "S736 F1 unrecorded scan entry with a forged line in its name"
expect_unrecorded "$W/scanF/plain" "S736 F1 control: a plain scanned clone of the same origin is still reported as unrecorded"
expect_no_due "S736 F1 an LF in a scanned clone's name must not forge a due line"
if grep -q '^unrecorded .*due skills' <<< "$out"; then   # printed: control characters must be replaced
  grep -qx 'unrecorded .*x.due skills item=#884' <<< "$out" || fail "S736 F1 — the entry was printed with its control character"
else
  grep -qi 'control' <<< "$err" || fail "S736 F1 — no note about the dropped entry (stderr: $(printf '%s' "$err" | head -n 2))"
  expect_result incomplete "S736 F1 a dropped entry"
fi

test_done

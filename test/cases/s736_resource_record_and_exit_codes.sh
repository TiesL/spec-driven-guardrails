#!/usr/bin/env bash
# S736 — role-resources.sh: the ownership record is read from the Pipeline log (paginated), an unrecorded resource is reported and never due, usage and exit codes; a record whose path or fields do not validate is rejected, never due (#726 AC1, AC2, AC6; A68, A68 Addendum 1 #779, Addendum 2 #787)
# Covers: F78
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
mkdir -p "$W/review-ok"; rec_s 850 "$W/review-ok"
rr_run --session "$RR_SESSION" 850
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
rec_s 851 "$W/ok-scratch"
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
mkdir -p "$W/fld-ok"; rr_rawrec 856 "kind=scratch path=$W/fld-ok session=$RR_SESSION agent=a-1.2_x item=#856 scope=item $TAIL"
rr_run --session "$RR_SESSION" 856
for n in kind scope session agent unknown dup; do expect_rejected "$W/fld-$n" "S736 field rule: $n"; done
expect_due "$W/fld-ok" "S736 field rule green counterpart: a valid record with an agent id is due"

test_done

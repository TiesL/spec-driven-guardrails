#!/usr/bin/env bash
# S740 — role-resources.sh is read-only and the leftover report lists merged, closed and unrecorded resources without removing any; write-injection controls prove the witnesses can fail (#726 AC2, AC6; D1, D4; A68, A68 Addendum 1 #779; A68 Addendum 2 #787 AC7)
# Covers: F78
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
G="$RR_REAL_GIT"
REL=release/742-process-hygiene

# --- controls first: the witnesses are able to fail (green on any head) --------------------
rr_world
c_out="$(PATH="$RR_PATH" gh api -X POST repos/Fixture/repo-726/issues/1/comments -f body=x 2>&1)"; c_rc=$?
{ [ "$c_rc" = 97 ] && [ -s "$FIX/witness.jsonl" ]; } || fail "S740 control — fake gh did not witness an API POST (rc=$c_rc)"
for w in "pr close 5" "issue comment 1 --body x" "api repos/Fixture/repo-726/git/refs -f ref=refs/heads/x"; do
  : > "$FIX/witness.jsonl"
  # shellcheck disable=SC2086
  PATH="$RR_PATH" gh $w >/dev/null 2>&1; c_rc=$?
  { [ "$c_rc" = 97 ] && [ -s "$FIX/witness.jsonl" ]; } || fail "S740 control — fake gh did not witness: gh $w (rc=$c_rc)"
done
: > "$FIX/witness.jsonl"; : > "$FIX/calls.jsonl"
rr_world
PATH="$RR_PATH" gh api --method GET repos/Fixture/repo-726/issues/1/comments >/dev/null 2>&1 || true
[ ! -s "$FIX/witness.jsonl" ] || fail "S740 control — fake gh witnessed a GET as a write"
PATH="$RR_PATH" gh api user --jq .login > "$W/login.txt" 2>/dev/null || fail "S740 control — fake gh refused gh api user (a GET)"
[ "$(cat "$W/login.txt")" = "$RR_LOGIN" ] || fail "S740 control — gh api user did not print the world's login: $(cat "$W/login.txt")"
[ ! -s "$FIX/witness.jsonl" ] || fail "S740 control — fake gh witnessed gh api user as a write"
[ ! -s "$FIX/unsupported.jsonl" ] || fail "S740 control — fake gh does not serve gh api user: $(head -n 1 "$FIX/unsupported.jsonl")"
PATH="$RR_PATH" gh api -X POST user -f name=x >/dev/null 2>&1; c_rc=$?
{ [ "$c_rc" = 97 ] && [ -s "$FIX/witness.jsonl" ]; } || fail "S740 control — fake gh did not witness a write to the user endpoint (rc=$c_rc)"
: > "$FIX/witness.jsonl"
printf 'status --porcelain\nrev-list HEAD --branches\nls-remote origin\nworktree list --porcelain\nstash list\n-C /x remote get-url origin\nconfig --get remote.origin.url\n' > "$W/ok-git.txt"
[ -z "$(rr_git_write_calls "$W/ok-git.txt")" ] || fail "S740 control — git denylist flagged a read: $(rr_git_write_calls "$W/ok-git.txt")"
for bad in "fetch origin" "-C /x push origin x" "stash drop stash@{0}" "worktree remove /x" "branch -D x" "update-ref -d refs/heads/x" "reset --hard" "clean -fd" "checkout -b x" "gc" "config user.name x"; do
  printf '%s\n' "$bad" > "$W/bad-git.txt"
  [ -n "$(rr_git_write_calls "$W/bad-git.txt")" ] || fail "S740 control — git denylist missed: git $bad"
done
: > "$FIX/git-calls.txt"; : > "$FIX/calls.jsonl"

# --- the bundle: merged, closed, open, unrecorded, kept ---------------------------------
rr_issue 901 closed; rr_pr 51 closed yes feature/901-x "$REL"
rr_issue 902 closed; rr_pr 52 closed no feature/902-x "$REL"
rr_issue 903 open;   rr_pr 53 open no feature/903-x "$REL"
due_clone="$(rr_clone merged-clean)";   rr_record 901 clone "$due_clone" item
dirty_clone="$(rr_clone merged-dirty)"; rr_record 901 clone "$dirty_clone" item; echo d >> "$dirty_clone/f"
rr_commit "$dirty_clone" unpushed
closed_clone="$(rr_clone closed-unmerged)"; rr_record 902 clone "$closed_clone" item
open_clone="$(rr_clone still-open)";    rr_record 903 clone "$open_clone" item
unrec_clone="$(rr_clone no-record)"
mkdir -p "$W/extra"; "$G" clone -q "$ORIGIN" "$W/extra/unrec-second" 2>/dev/null; unrec_second="$W/extra/unrec-second"
stash_clone="$(rr_clone with-stash)"; echo s >> "$stash_clone/f"; "$G" -C "$stash_clone" stash -q; rr_record 901 clone "$stash_clone" item
wt="$W/wts/wt-unrec"; "$G" -C "$MAIN" worktree add -q "$wt" -b wip/726-wt-unrec origin/main 2>/dev/null
scr="$W/notes"; mkdir -p "$scr"; echo n > "$scr/n"; rr_record 901 scratch "$scr" item

before="$(rr_snapshot)"
[ -n "$before" ] || fail "S740 — empty snapshot"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" --scan "$W/extra" 901 902 903
after="$(rr_snapshot)"
expect_rc 0 "S740"
expect_result complete "S740"
expect_no_unsupported "S740"

# leftover report (AC6): merged/closed work items and unrecorded resources, each with its verdict
expect_due "$due_clone" "S740 report lists a resource whose work item is merged"
expect_due "$scr" "S740 report lists a scratch directory whose work item is merged"
expect_keep "$dirty_clone" dirty "S740 report lists a kept resource with its reason (dirty)"
rr_has_reason "$line" local-commits || fail "S740 — the dirty clone also has an unpushed commit; both reasons are listed: $line"
expect_keep "$stash_clone" stash "S740 report lists the unrecorded stash reason"
expect_keep "$closed_clone" closed-unmerged "S740 report lists a closed-unmerged work item"
expect_keep "$open_clone" not-due "S740 report lists a resource whose work item is open (not due)"
expect_unrecorded "$unrec_clone" "S740 report lists a resource without a record (--scan dir 1)"
expect_unrecorded "$unrec_second" "S740 report lists a resource without a record (second --scan dir)"
expect_unrecorded "$wt" "S740 report lists an unrecorded worktree"

# nothing changed: tree, refs, stash lists, worktree list, git-dir file names
if [ "$before" != "$after" ]; then
  fail "S740 — the reporter changed the fixture world: $(diff <(printf '%s\n' "$before") <(printf '%s\n' "$after") | head -n 6 | tr '\n' '|')"
fi
for p in "$due_clone" "$dirty_clone" "$closed_clone" "$open_clone" "$unrec_clone" "$unrec_second" "$stash_clone" "$wt" "$scr"; do
  [ -e "$p" ] || fail "S740 — the reporter removed $p"
done
[ "$("$G" -C "$stash_clone" stash list | wc -l | tr -d ' ')" = 1 ] || fail "S740 — a stash entry changed"
# witnesses: no gh write, no git write or fetch; reads did happen
expect_no_witness "S740"
[ -s "$FIX/calls.jsonl" ] || fail "S740 — the reporter made no gh read (the Pipeline log must be read through gh)"
grep -q '"api", "user"' "$FIX/calls.jsonl" || fail "S740 — the reporter never read the authenticated login (gh api user, a GET)"
[ -s "$FIX/git-calls.txt" ] || fail "S740 — the reporter ran no git command"
bad="$(rr_git_write_calls "$FIX/git-calls.txt")"
[ -z "$bad" ] || fail "S740 — git write or fetch call: $(printf '%s' "$bad" | head -n 3 | tr '\n' '|')"
grep -q 'ls-remote' "$FIX/git-calls.txt" || fail "S740 — local-commits compares against git ls-remote origin tips; none was run"
grep -Eq -- '--force|(^| )-f( |$)' "$FIX/git-calls.txt" && fail "S740 — a force flag reached git"

# the lock search runs through the fake find on PATH; with it failing the reporter still changes nothing (#787 AC7)
[ -s "$FIX/find-calls.txt" ] || fail "S740 — the lock search did not run through the PATH find (the witness cannot see it)"
: > "$FIX/witness.jsonl"; : > "$FIX/git-calls.txt"
before_f="$(rr_snapshot)"
RR_FIND_MODE=fail rr_run --session "$RR_SESSION" --scan "$SCRATCH" --scan "$W/extra" 901 902 903
after_f="$(rr_snapshot)"
expect_rc 0 "S740 failing find"
[ "$before_f" = "$after_f" ] || fail "S740 — the reporter changed the fixture world with a failing find"
expect_no_witness "S740 failing find"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S740 failing find — git write or fetch call"

# --- positive write-injection control on the real script (green head only) -----------------
if [ -x "$RR_SCRIPT" ]; then
  inj="$(sandbox_copy_repo injected)"; cp "$RR_SCRIPT" "$inj/role-resources.sh"
  # three writes at the top of the script: a gh comment, a git fetch and a ref update in the checkout
  python3 -I - "$inj/role-resources.sh" <<'PY'
import sys
p = sys.argv[1]
lines = open(p).read().split('\n')
lines[1:1] = ['gh issue comment 901 --body injected >/dev/null 2>&1 || true',
              'git fetch origin >/dev/null 2>&1 || true',
              'git update-ref refs/heads/injected HEAD >/dev/null 2>&1 || true']
open(p, 'w').write('\n'.join(lines))
PY
  : > "$FIX/witness.jsonl"; : > "$FIX/git-calls.txt"
  before_i="$(rr_snapshot)"
  ( cd "$MAIN" && PATH="$RR_PATH" "$inj/role-resources.sh" --session "$RR_SESSION" --scan "$SCRATCH" 901 >/dev/null 2>&1 )
  after_i="$(rr_snapshot)"
  [ -s "$FIX/witness.jsonl" ] || fail "S740 injection control — the gh write witness did not fire"
  [ -n "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S740 injection control — the git write witness did not fire"
  [ "$before_i" != "$after_i" ] || fail "S740 injection control — the snapshot did not detect a changed ref"
else
  fail "S740 injection control — role-resources.sh is missing, no injected copy can run"
fi

test_done

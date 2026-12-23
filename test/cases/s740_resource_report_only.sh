#!/usr/bin/env bash
# S740 — role-resources.sh is read-only and the leftover report lists merged, closed and unrecorded resources without removing any, the launcher-made role clones inside a clone included (no byte of them changes, no Git runs in them and the clone that holds them is due); write-injection controls prove the witnesses can fail (#726 AC2, AC6; D1, D4; A68, A68 Addendum 1 #779; A68 Addendum 2 #787 AC7; #1065 AC11, A108 addendum 2 N9, addendum 10)
# Covers: F78, F89
#
# A108 addendum 10 (#1065, Decision 143, the simple bar; the handoff has the older S736-S742 consumers updated where they assert superseded behavior): the
# read-only witnesses, the byte and index witnesses and the write-injection controls stand unchanged. What the report lists changes with the bar: a clone
# with an uncommitted edit, a commit on no remote tip, a stash entry or a PR closed without a merge is due like a clean merged one (red where the current
# build still keeps it for dirty, local-commits, stash or closed-unmerged); no remote tip is read (no ls-remote); no lock search runs through find; and the
# launcher-made role clones are not read at all (no role-clone:dirty, role-clone:lock or unverifiable:role-clone keep): the clone that holds them is due
# and not one byte of them, nor the stale index of the holder, changes. The role clone whose .git is a gitfile is left to S1114 and S1130, which pin the
# storage that an intact move cannot carry.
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
# (#1065, A108 addendum 2 N9) options in front of the subcommand, --git-dir= and --work-tree= among them, are read away before it is judged
printf -- '--git-dir=/x --work-tree=/y status --porcelain --untracked-files=normal\n--git-dir=/x --work-tree=/y -c core.fsmonitor=false stash list --format=%%H\n' > "$W/ok-git2.txt"
[ -z "$(rr_git_write_calls "$W/ok-git2.txt")" ] || fail "S740 control — git denylist flagged a read through --git-dir=: $(rr_git_write_calls "$W/ok-git2.txt")"
printf -- '--git-dir=/x fetch origin\n--git-dir=/x --work-tree=/y -c core.fsmonitor=false push origin x\n' > "$W/bad-git2.txt"
[ "$(rr_git_write_calls "$W/bad-git2.txt" | wc -l | tr -d ' ')" = 2 ] || fail "S740 control — git denylist missed a write through --git-dir=: $(rr_git_write_calls "$W/bad-git2.txt" | tr '\n' '|')"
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
expect_due "$dirty_clone" "S740 (Decision 143) report lists a merged clone with an uncommitted edit and an unpushed commit as due: both travel with the folder (red now: dirty, local-commits)"
expect_due "$stash_clone" "S740 (Decision 143) report lists a merged clone with a stash entry as due: the stash travels with the folder (red now: stash)"
expect_due "$closed_clone" "S740 (Decision 143) report lists a work item whose PR closed without a merge as due (red now: closed-unmerged)"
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
grep -q 'ls-remote' "$FIX/git-calls.txt" && fail "S740 (Decision 143) — a remote tip was read ($(grep 'ls-remote' "$FIX/git-calls.txt" | head -n 1)): no commit is compared against an advertised tip (red now: ls-remote runs)"
grep -Eq -- '--force|(^| )-f( |$)' "$FIX/git-calls.txt" && fail "S740 — a force flag reached git"
# (#1065, A108 addendum 10) a clone of this world is not read by Git at all: no git call takes one as its own directory (-C <clone>,
# --git-dir=<clone> or <clone>/.git), whether it is recorded or only listed. The linked worktree $wt belongs to the reporter's own
# repository (the protected-worktree read); every other call names the checkout the reporter runs from.
for q in "$due_clone" "$dirty_clone" "$closed_clone" "$open_clone" "$unrec_clone" "$unrec_second" "$stash_clone"; do
  if grep -qF -e "-C $q" -e "--git-dir=$q" -e "--git-dir $q" "$FIX/git-calls.txt"; then
    fail "S740 — a git call took a clone as its own directory (its own configuration would run): $(grep -F -e "-C $q" -e "--git-dir=$q" -e "--git-dir $q" "$FIX/git-calls.txt" | head -n 1)"
  fi
done

# no lock search runs (A108 addendum 10: a lock is no due fact); with find failing the reporter still changes nothing (#787 AC7)
if [ -s "$FIX/find-calls.txt" ] && grep -qi 'lock' "$FIX/find-calls.txt"; then
  fail "S740 (Decision 143) — a lock search ran through find ($(grep -i 'lock' "$FIX/find-calls.txt" | head -n 1)) (red now: the lock search runs)"
fi
: > "$FIX/witness.jsonl"; : > "$FIX/git-calls.txt"
before_f="$(rr_snapshot)"
RR_FIND_MODE=fail rr_run --session "$RR_SESSION" --scan "$SCRATCH" --scan "$W/extra" 901 902 903
after_f="$(rr_snapshot)"
expect_rc 0 "S740 failing find"
[ "$before_f" = "$after_f" ] || fail "S740 — the reporter changed the fixture world with a failing find"
expect_no_witness "S740 failing find"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S740 failing find — git write or fetch call"

# --- A108 addendum 2 (N9), reshaped by addendum 10: the role clones inside a recorded clone are not read, and nothing in them changes ---------
# One more recorded clone of a merged item, in a scan directory of its own (rr_snapshot runs git status in the others, which would
# refresh a stale index before the reporter does). It holds three launcher-made role clones: clean, edited, and with a lock of its own
# in .git. The cached stat data of the clone and of the clean role clone is stale: a Git run in either would rewrite its index, so the
# index and byte witnesses below can fail. (The fourth role clone of the old arm, whose .git is a gitfile, is left to S1114 and S1130.)
SC5="$W/scan-1065"; mkdir -p "$SC5" "$W/tmp1065"
rr_issue 904 closed; rr_pr 54 closed yes feature/904-x "$REL"
hold="$(rr_clone_in "$SC5" holder)"; rr_record 904 clone "$hold" item
rl1="$(rr_role_clone "$hold" 904 Developer)"
rl2="$(rr_role_clone "$hold" 904 Reviewer)";  rr_role_edit "$rl2"
rl3="$(rr_role_clone "$hold" 904 QA)";        rr_role_lock "$rl3" index.lock
[ -d "$rl1/.git" ] && [ -d "$rl2/.git" ] && [ -d "$rl3/.git" ] || fail "S740 — the fixture could not make the role clones"
rr_stale "$hold"; rr_stale "$rl1"
rr_index_witness_works "S740"   # control: a plain git status rewrites a stale index, so the index witness below can fail
roles=("$rl1" "$rl2" "$rl3")
sums_of() { local q; for q in "${roles[@]}"; do printf '== %s\n' "$q"; rr_tree_sum "$q"; done; }
sums_before="$(sums_of)"; sig_hold="$(rr_index_sig "$hold")"
: > "$FIX/git-calls.txt"; : > "$FIX/witness.jsonl"
RR_TMPDIR="$W/tmp1065" rr_run --session "$RR_SESSION" --scan "$SC5" 904
expect_rc 0 "S740 role clones"
expect_no_unsupported "S740 role clones"
expect_result complete "S740 role clones, control, green now: the world is readable"
expect_due "$hold" "S740 role clones (Decision 143): the clone that holds an edited role clone and a role clone with a lock of its own is due; the role clones travel with it (red now: role-clone:dirty, role-clone:lock)"
[ "$(sums_of)" = "$sums_before" ] || fail "S740 role clones — the reporter changed a file under a role clone: $(diff <(printf '%s\n' "$sums_before") <(sums_of) | head -n 4 | tr '\n' '|')"
[ "$(rr_index_sig "$hold")" = "$sig_hold" ] || fail "S740 role clones — the reporter rewrote the stale .git/index of the clone that holds them"
[ ! -e "$hold/.git/index.lock" ] || fail "S740 role clones — the reporter left an index.lock in the clone that holds them"
expect_no_witness "S740 role clones"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S740 role clones — git write or fetch call: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 3 | tr '\n' '|')"
for q in "${roles[@]}"; do   # a role clone is never git's -C directory nor its --git-dir: its own configuration must not run
  if grep -qF -e "-C $q" -e "--git-dir=$q" "$FIX/git-calls.txt"; then
    fail "S740 role clones — a git call took a role clone as its own directory: $(grep -F -e "-C $q" -e "--git-dir=$q" "$FIX/git-calls.txt" | head -n 1)"
  fi
done
: > "$FIX/git-calls.txt"; : > "$FIX/witness.jsonl"
RR_FIND_MODE=fail RR_TMPDIR="$W/tmp1065" rr_run --session "$RR_SESSION" --scan "$SC5" 904
expect_rc 0 "S740 role clones, failing find"
[ "$(sums_of)" = "$sums_before" ] || fail "S740 role clones — a failing find: the reporter changed a file under a role clone"
[ "$(rr_index_sig "$hold")" = "$sig_hold" ] || fail "S740 role clones — a failing find: the reporter rewrote the stale .git/index"
expect_no_witness "S740 role clones, failing find"
[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S740 role clones, failing find — git write or fetch call"
leak_dir_empty "$W/tmp1065" "S740 role clones"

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

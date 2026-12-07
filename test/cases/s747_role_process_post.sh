#!/usr/bin/env bash
# S747 — `post` posts the report unaltered, or posts nothing; the launcher never commits or pushes (#716; AC6)
# Covers: F75
#
# Seam: `role-process.sh post <run>` against a stub `gh` that records every
# call and serves a read-back of each comment it recorded (with mutation modes),
# and a `git` shim that records every call; runs come from `launch` with stub
# children. Oversize cases use the Codex path, where report.md is the child's
# -o file byte for byte. A planted write call proves the gh witness and the
# git witness are not vacuous. Red on this head: role-process.sh does not exist.

# shellcheck disable=SC2154,SC2034
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/route-child-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/route-child-helpers.sh"
# shellcheck source=../fixtures/agent-dispatch-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/agent-dispatch-helpers.sh"
# shellcheck source=../fixtures/role-process-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-process-helpers.sh"

sandbox_create
trap 'rp_cleanup; sandbox_destroy' EXIT
rp_init

mkrun() { rp_launch "$1" "$2" "$3"; rp_until 20 test -e "$RP_RUN/exit"; }
posted_count() { [ -f "$RP/state/comments.log" ] && wc -l <"$RP/state/comments.log" | tr -d ' ' || echo 0; }
sha_of() { rp_sha256 "$1"; }

# nothing <name> <run> <regex>: post refuses, names the reason, posts nothing.
nothing() {
  local name="$1" run="$2" re="$3" before loglines
  before="$(posted_count)"
  loglines="$(wc -l <"$RP/log/gh.log" | tr -d ' ')"
  rp_run post "$run"
  [ "$rp_st" = 1 ] || fail "S747/$name-exit — post must refuse with exit 1, got $rp_st ($rp_all)"
  grep -qiE -- "$re" <<<"$rp_all" || fail "S747/$name-reason — the refusal does not name the reason /$re/: $rp_all"
  [ "$(posted_count)" = "$before" ] || fail "S747/$name-posts-nothing — a comment was posted"
  grep -qE '^(issue|pr)	comment' <<<"$(tail -n +"$((loglines + 1))" "$RP/log/gh.log")" && fail "S747/$name-no-comment-call — gh was asked to comment"
}

head_start="$(git -C "$RP_PROJ" rev-parse HEAD)"

# --- the well-formed report, to an issue --------------------------------------------------------------
res_ok="$(rp_report QA "$RP_CLAUDE_MODEL")"
rp_env_set "STUB_RESULT=$res_ok"
mkrun QA claude "issue:$RP_WORK_ITEM"
run_ok="$RP_RUN"
rp_wait "$run_ok"
[ "$rp_l1" = "done" ] || fail "S747/setup-done — the setup run is '$rp_l1'"
phase1_witness="$(rp_gh_witness 0)"
[ -z "$phase1_witness" ] || fail "S747/launch-and-wait-gh-read-only — launch and wait made a gh call outside issue view, pr view, pr diff, pr checks: $phase1_witness"
rp_run post "$run_ok"
[ "$rp_st" = 0 ] || fail "S747/post-exit — post of a well-formed report exited $rp_st: $rp_all"
url="$(grep -Eo 'https://[^ ]*issuecomment-[0-9]+' <<<"$rp_out" | head -n 1)"
[ -n "$url" ] || fail "S747/post-prints-url — no comment URL in the output: $rp_out"
grep -q "$(sha_of "$run_ok/report.md")" <<<"$rp_out" || fail "S747/post-prints-sha256 — the report's SHA-256 is not in the output"
[ "$(posted_count)" = 1 ] || fail "S747/posts-exactly-one-comment — comments posted: $(posted_count)"
cid="$(sed -n '1p' "$RP/state/comments.log" | cut -f3)"
[ -n "$cid" ] && cmp -s "$RP/state/comment-$cid.body" "$run_ok/report.md" || fail "S747/posted-byte-for-byte — the comment body is not report.md byte for byte"
grep -q "^issue	comment	$RP_WORK_ITEM	" <<<"$(grep -m1 'comment' "$RP/log/gh.log")" || fail "S747/posts-to-the-launch-target — no 'gh issue comment $RP_WORK_ITEM' call: $(grep 'comment' "$RP/log/gh.log" | head -n 1)"
grep -q -- '--body-file' <<<"$(grep -m1 'comment' "$RP/log/gh.log")" || fail "S747/posts-with-body-file — the comment call has no --body-file"
grep -q -- 'report.md' <<<"$(grep -m1 'comment' "$RP/log/gh.log")" || fail "S747/posts-the-run-report — --body-file does not name report.md"
grep -q "comments/$cid" <<<"$(grep -E '^api	' "$RP/log/gh.log")" || fail "S747/reads-the-comment-back — no gh api GET of comments/$cid"
w="$(rp_gh_witness 1)"
[ -z "$w" ] || fail "S747/gh-only-comment-and-get — gh calls beyond the comment verb and a GET read-back: $w"
# the report equals the child's result (the supervisor only extracts it)
python3 -I - "$run_ok/report.md" "$res_ok" <<'PY' || fail "S747/report-is-the-result — report.md differs from the child's final result beyond a trailing newline"
import sys
a = open(sys.argv[1], "rb").read().rstrip(b"\n")
b = open(sys.argv[2], "rb").read().rstrip(b"\n")
sys.exit(0 if a == b else 1)
PY
# twice is refused
nothing posted-twice "$run_ok" 'already|posted|twice'
# a PR comment for a Reviewer run aimed at the PR
rp_env_set "STUB_RESULT=$(rp_report Reviewer "$RP_CLAUDE_MODEL")"
mkrun Reviewer claude "pr:42"
rp_run post "$RP_RUN"
[ "$rp_st" = 0 ] || fail "S747/review-to-pr-exit — post of a Review run aimed at the PR exited $rp_st: $rp_all"
grep -q "^pr	comment	42	" <<<"$(grep -E '^(issue|pr)	comment' "$RP/log/gh.log" | tail -n 1)" || fail "S747/review-posts-pr-comment — no 'gh pr comment 42' call"
# --- Review run aimed at an issue: refused ---------------------------------------------------------------------
: >"$RP/log/gh.log"
mkrun Reviewer claude "issue:$RP_WORK_ITEM"
nothing review-aimed-at-issue "$RP_RUN" 'PR|pull|Review'

# --- wrong shapes ----------------------------------------------------------------------------------------------------------
printf 'Heading first.\n%s\nbody\n' "$("$TEST_REPO_ROOT/skills/pre-merge-review/model-record-emit.sh" --role QA --model "$RP_CLAUDE_MODEL")" >"$RP/prompts/first-line-wrong.md"
rp_env_set "STUB_RESULT=$RP/prompts/first-line-wrong.md"
mkrun QA claude "issue:$RP_WORK_ITEM"
nothing wrong-first-line "$RP_RUN" 'marker|first line|model-record'
printf '%s\nbody\n' "$("$TEST_REPO_ROOT/skills/pre-merge-review/model-record-emit.sh" --role Architect --model "$RP_CLAUDE_MODEL")" >"$RP/prompts/other-stage.md"
rp_env_set "STUB_RESULT=$RP/prompts/other-stage.md"
mkrun QA claude "issue:$RP_WORK_ITEM"
nothing other-stage-marker "$RP_RUN" 'stage|marker|model-record'
m="$("$TEST_REPO_ROOT/skills/pre-merge-review/model-record-emit.sh" --role QA --model "$RP_CLAUDE_MODEL")"
printf '%s\nbody\n%s\nmore\n' "$m" "$m" >"$RP/prompts/two-markers.md"
rp_env_set "STUB_RESULT=$RP/prompts/two-markers.md"
mkrun QA claude "issue:$RP_WORK_ITEM"
nothing two-model-record-lines "$RP_RUN" 'two|more than one|once|second|duplicate|model-record|marker'

# not postable: failed run, Reviewer whose tree changed, a run that is running
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
rp_env_set "STUB_EXIT=1"
mkrun QA claude "issue:$RP_WORK_ITEM"
nothing failed-run "$RP_RUN" 'done|failed|state|exit'
rp_env_del STUB_EXIT
rp_env_set "STUB_RESULT=$(rp_report Reviewer "$RP_CLAUDE_MODEL")"
rp_env_set "STUB_TOUCH=changed.txt"
mkrun Reviewer claude "pr:42"
nothing tree-changed-nothing-postable "$RP_RUN" 'tree|changed|done|failed'
rm -f "$RP_PROJ/changed.txt"
rp_env_del STUB_TOUCH
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
rp_env_set "STUB_HOLD=$RP/hold-release"
pre="$(rp_claude_calls)"
rp_launch QA claude "issue:$RP_WORK_ITEM"
rp_until 10 rp_have_claude_call "$((pre + 1))"
nothing still-running "$RP_RUN" 'running|done|state'
: >"$RP/hold-release"
rp_env_del STUB_HOLD

# --- size: 65,536 characters pass (counted as characters, not bytes), 65,537 do not -----------------------------------
mkbig() { # <chars> <out>
  python3 -I - "$1" "$2" "$("$TEST_REPO_ROOT/skills/pre-merge-review/model-record-emit.sh" --role Developer --model "$RP_CODEX_MODEL")" <<'PY'
import sys
n, out, line = int(sys.argv[1]), sys.argv[2], sys.argv[3]
head = line + "\n"
with open(out, "w", encoding="utf-8", newline="") as f:
    f.write(head + "é" * (n - len(head)))
PY
}
mkbig 65536 "$RP/prompts/big-ok.md"
rp_env_set "STUB_RESULT=$RP/prompts/big-ok.md"
mkrun Developer codex "issue:$RP_WORK_ITEM"
cmp -s "$RP_RUN/report.md" "$RP/prompts/big-ok.md" || fail "S747/codex-report-is-the-o-file — a Codex report.md is not the -o file byte for byte"
rp_run post "$RP_RUN"
[ "$rp_st" = 0 ] || fail "S747/size-65536-chars-posts — exactly 65,536 characters (131k bytes) must post, got exit $rp_st: $rp_all"
last="$(tail -n 1 "$RP/state/comments.log" | cut -f3)"
cmp -s "$RP/state/comment-$last.body" "$RP/prompts/big-ok.md" || fail "S747/size-65536-byte-for-byte — the big comment is not the report byte for byte"
mkbig 65537 "$RP/prompts/big-bad.md"
rp_env_set "STUB_RESULT=$RP/prompts/big-bad.md"
mkrun Developer codex "issue:$RP_WORK_ITEM"
nothing size-65537-chars "$RP_RUN" '65|size|limit|long|character'

# --- read-back: mismatch posts an error, a trailing-newline difference does not --------------------------------------------
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"
rp_env_set "GH_READBACK=mutate"
mkrun Developer codex "issue:$RP_WORK_ITEM"
: >"$RP/log/gh.log"
rp_run post "$RP_RUN"
[ "$rp_st" = 1 ] || fail "S747/readback-mismatch-exit — a read-back that differs must exit 1, got $rp_st"
[ "$(grep -Eo '[0-9a-f]{64}' <<<"$rp_all" | sort -u | wc -l | tr -d ' ')" -ge 2 ] || fail "S747/readback-mismatch-prints-both-hashes — fewer than two distinct SHA-256 values printed: $rp_all"
grep -Eiq 'delete|edit|patch|-X|--method' "$RP/log/gh.log" && fail "S747/readback-mismatch-no-repair — the launcher edited or deleted the comment"
rp_env_set "GH_READBACK=strip-newline"
mkrun Developer codex "issue:$RP_WORK_ITEM"
rp_run post "$RP_RUN"
[ "$rp_st" = 0 ] || fail "S747/readback-newline-normalized — a read-back that lacks only the trailing newline must pass, got exit $rp_st: $rp_all"
rp_env_del GH_READBACK

# --- a run's meta is the child's to reach, so post re-checks it (A69 "Violated when: a child writes into its run directory") ---
# tamper <run> <key> <value>: rewrite (or, with no value argument, delete) one meta line, as a child with Write could.
tamper() {
  python3 -I - "$1/meta" "$2" "${3-}" "$#" <<'PY2'
import sys
path, key, val, argc = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
lines = [l for l in open(path).read().split("\n") if l and not l.startswith(key + "=")]
if argc == 3:
    lines.append(key + "=" + val)
open(path, "w").write("\n".join(lines) + "\n")
PY2
}
TAMPER_RE='meta|target|tamper|integrity|modified|mismatch|malformed|invalid|role|stage'
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
for t in 'issue:99999' 'repo:1' 'issue:12x' 'issue:' 'issue:1 --web' 'pr' 'pr:4:2'; do
  : >"$RP/log/gh.log"
  mkrun QA claude "issue:$RP_WORK_ITEM"
  tamper "$RP_RUN" target "$t"
  nothing "meta-target-$(printf '%s' "$t" | tr -c 'A-Za-z0-9\n' _)" "$RP_RUN" "$TAMPER_RE"
  [ ! -s "$RP/log/gh.log" ] || fail "S747/meta-target-$(printf '%s' "$t" | tr -c 'A-Za-z0-9\n' _)-nothing-sent-to-gh — gh was called on a tampered target: $(head -n 1 "$RP/log/gh.log" | tr '\t' ' ')"
done
# N1: the effort is sealed in the digest, so post refuses a run whose effort was edited or removed after the launch
mkrun QA claude "issue:$RP_WORK_ITEM"
tamper "$RP_RUN" effort low
nothing meta-effort-edited "$RP_RUN" "$TAMPER_RE|effort"
mkrun QA claude "issue:$RP_WORK_ITEM"
tamper "$RP_RUN" effort
nothing meta-effort-removed "$RP_RUN" "$TAMPER_RE|effort"
# a role that does not belong to the stage, and a stage that does not belong to the role
mkrun QA claude "issue:$RP_WORK_ITEM"
tamper "$RP_RUN" role Developer
nothing meta-role-not-of-stage "$RP_RUN" "$TAMPER_RE"
rp_env_set "STUB_RESULT=$(rp_report Reviewer "$RP_CLAUDE_MODEL")"
mkrun Reviewer claude "pr:42"
tamper "$RP_RUN" role QA
nothing meta-reviewer-run-relabelled "$RP_RUN" "$TAMPER_RE"
rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
# a cleared posted= does not make a posted run postable again
mkrun QA claude "issue:$RP_WORK_ITEM"
rp_run post "$RP_RUN"
[ "$rp_st" = 0 ] || fail "S747/meta-posted-setup — the first post exited $rp_st: $rp_all"
tamper "$RP_RUN" posted
nothing meta-posted-cleared "$RP_RUN" "meta|tamper|integrity|modified|already|twice"
# control: an untouched run aimed at another work item still posts there (launch allows it)
: >"$RP/log/gh.log"
mkrun QA claude "issue:99999"
rp_run post "$RP_RUN"
[ "$rp_st" = 0 ] || fail "S747/control-other-issue-target-posts — an untampered issue:99999 run must post, got exit $rp_st: $rp_all"
grep -q "^issue	comment	99999	" <<<"$(grep -E '^(issue|pr)	comment' "$RP/log/gh.log" | tail -n 1)" || fail "S747/control-other-issue-target-posts-there — no 'gh issue comment 99999' call"
# control: the tamper helper really rewrites meta (a refusal above is not an artefact of a broken helper)
mkrun QA claude "issue:$RP_WORK_ITEM"
tamper "$RP_RUN" target 'repo:1'
grep -qx 'target=repo:1' "$RP_RUN/meta" || fail "S747/control-tamper-rewrites-meta — the tamper helper did not rewrite target"
tamper "$RP_RUN" target "issue:$RP_WORK_ITEM"
rp_run post "$RP_RUN"
[ "$rp_st" = 0 ] || fail "S747/control-restored-meta-posts — a run whose meta is restored must post, got exit $rp_st: $rp_all"

# --- the launcher never commits or pushes ------------------------------------------------------------------------------------
gw="$(rp_git_witness)"
[ -z "$gw" ] || fail "S747/no-git-write-calls — the launcher ran a history-writing or pushing git command: $gw"
[ "$(git -C "$RP_PROJ" rev-parse HEAD)" = "$head_start" ] || fail "S747/head-unchanged — HEAD moved"
[ "$(git -C "$RP/remote.git" for-each-ref)" = "$RP_REMOTE_REFS_BEFORE" ] || fail "S747/remote-unchanged — the remote's refs changed"
if rp_src_code >"$RP/src.txt"; then
  grep -Eq 'git[[:space:]]+(-C[[:space:]]+[^[:space:]]+[[:space:]]+)?(commit|push|add|merge|reset|tag|rebase)' "$RP/src.txt" && fail "S747/source-no-commit-or-push — the launcher source holds a commit, push or add command"
  grep -Eq 'gh[[:space:]]+(issue|pr)[[:space:]]+(edit|close|reopen|create|merge|review|ready|delete)' "$RP/src.txt" && fail "S747/source-no-gh-write — the launcher source holds a gh write verb"
else
  fail "S747/source-exists — role-process.sh does not exist"
fi

# --- controls: the witnesses see a planted write ---------------------------------------------------------------------------------
printf 'issue\tedit\t716\t--body\tx\n' >"$RP/planted-gh.log"
[ -n "$(rp_gh_witness 1 "$RP/planted-gh.log")" ] || fail "S747/control-gh-witness-sees-edit — the gh witness missed a planted 'gh issue edit'"
printf 'api\trepos/o/r/issues/1\t-X\tPATCH\n' >"$RP/planted-gh.log"
[ -n "$(rp_gh_witness 1 "$RP/planted-gh.log")" ] || fail "S747/control-gh-witness-sees-api-write — the gh witness missed a planted api PATCH"
printf 'api\trepos/o/r/issues/comments/1\n' >"$RP/planted-gh.log"
[ -z "$(rp_gh_witness 1 "$RP/planted-gh.log")" ] || fail "S747/control-gh-witness-allows-get — the gh witness flags a plain api GET"
cp "$RP/log/git.log" "$RP/git.log.keep"
printf 'push\torigin\tHEAD\n' >>"$RP/log/git.log"
[ -n "$(rp_git_witness)" ] || fail "S747/control-git-witness-sees-push — the git witness missed a planted push"
cp "$RP/git.log.keep" "$RP/log/git.log"
# the Codex fetch-out is the one fetch the witness lets through (A69 addendum 3); any other fetch is still seen
printf 'fetch\tfile:///x/run/clone\trefs/heads/b:refs/remotes/codex-role/716/1-Test-aa\n' >"$RP/log/git.log"
[ -z "$(rp_git_witness)" ] || fail "S747/control-git-witness-allows-the-codex-fetch-out — the witness flags the role clone's fetch into refs/remotes/codex-role"
printf 'fetch\torigin\n' >"$RP/log/git.log"
[ -n "$(rp_git_witness)" ] || fail "S747/control-git-witness-sees-other-fetch — the witness missed a planted fetch from origin"
printf 'fetch\tfile:///x/run/clone\trefs/heads/b:refs/heads/main\n' >"$RP/log/git.log"
[ -n "$(rp_git_witness)" ] || fail "S747/control-git-witness-sees-fetch-into-a-branch — the witness missed a fetch of the role clone into a local branch"
cp "$RP/git.log.keep" "$RP/log/git.log"

test_done

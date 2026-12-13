#!/usr/bin/env bash
# S1104 — the registry is every Pipeline log comment of the authenticated login (the orchestrator's and the cleanup session's, never an edit), a foreign author counts for nothing, and a resource the registry lacks is reported unrecorded with evidence and never due (#1065 AC5, AC6; A108 D1, addendum 1 M8)
# Covers: F90
#
# Green by design at the base head except the last assertion of the missing-record row (the evidence line is new).
# The cleaner is the test adapter of the manager's duty (rr_cleaner in the fixture library); it only appends comments.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
G="$RR_REAL_GIT"
R="$TEST_REPO_ROOT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1104 — role-resources.sh is missing or not executable at the repository root"
MGR=S-manager

recline() { # issue path -> a record line, as the orchestrator writes it (owner: the cleaner's session)
  printf 'resource: kind=clone path=%s session=%s item=#%s scope=item base=main head=%s created=2026-11-28T10:00:00Z' "$2" "$MGR" "$1" "$(rr_head "$2")"
}

# the world: two records in two comments of the same login, a forged record, a clone nobody recorded
rr_issue 1401 open; rr_pr 141 closed yes feature/1401-x main
r1="$(rr_clone r1)"; rr_log 1401 "$(recline 1401 "$r1")"
r2="$(rr_clone r2)"; rr_comment 1401 "Pipeline log" "$(recline 1401 "$r2")"
rr_issue 1402 open; rr_pr 142 closed yes feature/1402-x main
f1="$(rr_clone f1)"; rr_forge 1402 "$(recline 1402 "$f1")"
m1="$(rr_clone m1)"
rr_issue 1403 open; rr_pr 143 closed yes feature/1403-x main
h1="$(rr_clone h1)"; rr_log 1403 "$(recline 1403 "$h1")"

# --- both comments of the login are read; the foreign one and the missing record are unrecorded, never due -------------
rr_run --session "$MGR" --scan "$SCRATCH" 1401 1402
expect_rc 0 "S1104"
expect_result complete "S1104"
expect_no_unsupported "S1104"
expect_due "$r1" "S1104 a record in the first Pipeline log comment is read"
expect_due "$r2" "S1104 a record in a second Pipeline log comment of the same login is read"
expect_unrecorded "$f1" "S1104 a record in a comment of another login counts for nothing: the clone is unrecorded"
expect_unrecorded "$m1" "S1104 a clone without a record is unrecorded, never due"
[ "$(grep -c '^due ' <<<"$out")" = 2 ] || fail "S1104 — expected exactly the two registered clones due: $(grep '^due ' <<<"$out" | tr '\n' '|')"
ev="$(rr_attached "$m1" evidence)"
case "$ev" in "evidence $m1 kind=clone group="*" reasons="*) ;; *) fail "S1104 — a resource the registry lacks must show up in the report with its evidence (AC5): got '$ev'" ;; esac

# --- a path removed by hand: the run is incomplete until a cleanup comment says so ---------------------------------------
rm -r "$h1"
rr_run --session "$MGR" --scan "$SCRATCH" 1403
expect_result incomplete "S1104 a recorded path that is gone makes the report incomplete (the premise of the hand-removed line)"
rr_cleanup_comment 1403 "$MGR" "resource-removed: path=$h1 head=unknown report=missing"
rr_run --session "$MGR" --scan "$SCRATCH" 1403
expect_result complete "S1104 a cleanup comment with head=unknown report=missing keeps the run complete"
expect_no_line "$h1" "S1104 and the hand-removed path has no verdict line"

# --- the cleaner only appends: the comments it did not create are byte-identical afterwards -----------------------------
sum_before="$(cksum "$FIX"/lines.* "$FIX"/foreign.* 2>/dev/null)"
n_before="$(ls "$FIX" | grep -c '^comment\.')"
: > "$FIX/witness.jsonl"
rr_cleaner "$MGR" 1401 1402
sum_after="$(cksum "$FIX"/lines.* "$FIX"/foreign.* 2>/dev/null)"
n_after="$(ls "$FIX" | grep -c '^comment\.')"
[ "$sum_before" = "$sum_after" ] || fail "S1104 — the cleaner changed a comment it did not create"
[ "$n_after" -gt "$n_before" ] || fail "S1104 — the cleaner wrote no new comment ($n_before before, $n_after after)"
expect_no_witness "S1104 the cleaner"
for q in "$r1" "$r2"; do
  case " $CLN_REMOVED " in *" $q "*) ;; *) fail "S1104 — the cleaner did not remove the registered clone $q: removed '$CLN_REMOVED'" ;; esac
done
[ ! -e "$r1" ] && [ ! -e "$r2" ] || fail "S1104 — a registered clone is still there"
[ -d "$f1" ] && [ -d "$m1" ] || fail "S1104 — the cleaner removed an unrecorded clone"
grep -q '^due ' <<<"$CLN_AFTER" && fail "S1104 — the report after the cleanup still has a due line: $(grep '^due ' <<<"$CLN_AFTER" | head -n 1)"
grep -q '^result=complete$' <<<"$CLN_AFTER" || fail "S1104 — the report after the cleanup is not complete"
# the cleanup comments, with their copied reports and keep lines, are read as nothing but their removed lines
rr_run --session "$MGR" --scan "$SCRATCH" 1401 1402
expect_result complete "S1104 the report reads past the cleanup comments"
n_unrec="$(grep -c '^unrecorded ' <<<"$out")"
[ "$n_unrec" = 2 ] || fail "S1104 — the unrecorded set changed after the cleanup comments: $(grep '^unrecorded ' <<<"$out" | tr '\n' '|')"

# --- S742's control, for the new comment: pipeline-log-fields.sh does not read a cleanup comment as a dispatch line ----------
fakebin="$(fake_gh_bin 'cat "$RR_COMMENT_BODY"')"
body="$SANDBOX/body.txt"
{ printf 'Pipeline log\n\n'; cat "$FIX/lines.1401"; for f in "$FIX"/comment.*; do printf '\n'; cat "$f"; done; } > "$body"
grep -q '^Pipeline log (cleanup, session ' "$body" || fail "S1104 control — the combined body holds no cleanup comment"
plf="$(PATH="$fakebin:$PATH" RR_COMMENT_BODY="$body" "$R/pipeline-log-fields.sh" 1401 2>&1)"; plf_rc=$?
[ "$plf_rc" = 0 ] || fail "S1104 — pipeline-log-fields.sh exited $plf_rc on a log with cleanup comments"
case "$plf" in *missing*|*"over the limit"*) fail "S1104 — a cleanup comment line is read as a dispatch line: $plf" ;; esac
printf '%s\n' 'dispatch: agent=a-9 role=QA stage=Test model=claude-sonnet-5-5' >> "$body"
plf="$(PATH="$fakebin:$PATH" RR_COMMENT_BODY="$body" "$R/pipeline-log-fields.sh" 1401 2>&1)"
case "$plf" in *missing*) ;; *) fail "S1104 control — a dispatch line without continued= was not reported next to the cleanup comments; the checker is not looking: $plf" ;; esac

leak_dir_empty "$LEAK" "S1104"
test_done

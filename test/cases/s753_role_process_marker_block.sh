#!/usr/bin/env bash
# S753 — The launcher hands the role its exact marker command, appended to the brief on stdin (#716; D10 fix (a), D11, A69 addendum 2)
# Covers: F75
#
# Seam: `role-process.sh launch` and `resume` as processes with PATH stubs; the
# stub child's recorded stdin and argv. The expected block is built in the
# fixture (rp_marker_block) from the profile file and the addendum's fixed
# text, never from the launcher. Red on 4bfa2f1: the child's stdin is the
# brief alone, and nothing refuses a profile without exactly one emit row or a
# guardrails path that needs quoting.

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

[ -x "$RP_SCRIPT" ] || fail "S753/exists — role-process.sh is missing or not executable in the clone"

ROLES="Product Architect QA Developer Reviewer"
target_of() { if [ "$1" = Reviewer ]; then printf 'pr:42'; else printf 'issue:%s' "$RP_WORK_ITEM"; fi; }

# --- launch: stdin is the brief, then the block, for both runtimes and all five roles -----------
for runtime in claude codex; do
  model="$RP_CLAUDE_MODEL"
  [ "$runtime" = codex ] && model="$RP_CODEX_MODEL"
  for role in $ROLES; do
    rp_reset_logs
    rp_env_set "STUB_RESULT=$(rp_report "$role" "$model")"
    rp_launch "$role" "$runtime" "$(target_of "$role")"
    tag="S753/launch-$runtime-$role"
    [ "$rp_st" = 0 ] || { fail "$tag-exit — launch exited $rp_st: $rp_all"; continue; }
    rp_until 20 test -e "$RP_RUN/exit"
    in="$RP/stub/$runtime.1.stdin"
    sha_before="$(rp_sha256 "$RP_PROMPT")"
    if [ "$runtime" = codex ]; then mode=codex; else mode=""; fi
    d="$(rp_stdin_eq "$role" "$RP_PROMPT" "$in" "$tag-stdin-is-brief-then-block" "$mode")"
    [ -z "$d" ] || fail "$d"
    if [ "$runtime" = claude ]; then
      cmp -s "$RP_RUN/prompt.md" "$in" || fail "$tag-prompt-md-is-stdin — prompt.md is not the text the child received"
    else
      # the marker block comes before the Codex inputs block
      b="$(grep -n '^## Your model-record command (added by the launcher)$' "$in" 2>/dev/null | head -n 1 | cut -d: -f1)"
      i="$(grep -n '^## Inputs (exported by the launcher)$' "$in" 2>/dev/null | head -n 1 | cut -d: -f1)"
      [ -n "$b" ] && [ -n "$i" ] && [ "$b" -lt "$i" ] || fail "$tag-block-before-inputs — marker block at line '${b:-none}', inputs block at line '${i:-none}'"
    fi
    [ "$(rp_sha256 "$RP_PROMPT")" = "$sha_before" ] || fail "$tag-brief-file-unchanged — the orchestrator's brief file was changed"
    [ "$(grep -c '^ROLE SESSION:' "$in" 2>/dev/null)" = 1 ] || fail "$tag-one-role-line — the block adds a ROLE SESSION line"
  done
done

# --- the command in the block is accepted by exactly one --allowedTools argument ------------------------
for role in $ROLES; do
  rp_reset_logs
  rp_env_set "STUB_RESULT=$(rp_report "$role" "$RP_CLAUDE_MODEL")"
  rp_launch "$role" claude "$(target_of "$role")"
  rp_until 20 test -e "$RP_RUN/exit"
  tag="S753/prefix-$role"
  # the indented command line under the block's header, as the role reads it
  c="$(sed -n '/^## Your model-record command (added by the launcher)$/,$p' "$RP/stub/claude.1.stdin" 2>/dev/null | sed -n 's/^    //p' | head -n 1)"
  [ -n "$c" ] || { fail "$tag-command-present — no indented command line under the marker block header in the child's stdin"; continue; }
  case "$c" in
    "$RP_SDG"/skills/pre-merge-review/model-record-emit.sh\ --role\ "$role"\ --stage\ "$(rp_role_stage "$role")"\ --launch-effort\ "$RP_EFFORT") ;;
    *) fail "$tag-command-form — the block's command is '$c', not <guardrails>/skills/pre-merge-review/model-record-emit.sh --role $role --stage $(rp_role_stage "$role") --launch-effort $RP_EFFORT (N1)" ;;
  esac
  full="$c --model $RP_CLAUDE_MODEL"
  n=0
  while IFS= read -r arg; do
    case "$arg" in
      'Bash('*' *)')
        p="${arg#Bash(}"
        p="${p% \*)}"
        case "$full" in "$p "*) n=$((n + 1)) ;; esac
        ;;
    esac
  done <"$RP/stub/claude.1.argv"
  [ "$n" = 1 ] || fail "$tag-matches-one-allow-argument — '$full' starts with the prefix of $n --allowedTools arguments, not exactly 1"
done

# --- N1: the block's command carries the run's effort as --launch-effort, on launch and on resume ----
for lab in low xhigh max; do
  RP_EFFORT="$lab"
  rp_reset_logs
  rp_env_set "STUB_RESULT=$(rp_report QA "$RP_CLAUDE_MODEL")"
  rp_launch QA claude "issue:$RP_WORK_ITEM"
  rp_until 20 test -e "$RP_RUN/exit"
  c="$(sed -n '/^## Your model-record command (added by the launcher)$/,$p' "$RP/stub/claude.1.stdin" 2>/dev/null | sed -n 's/^    //p' | head -n 1)"
  case "$c" in
    *" --role QA --stage Test --launch-effort $lab") ;;
    *) fail "S753/launch-effort-$lab-claude — the block's command must end in '--role QA --stage Test --launch-effort $lab', got '$c'" ;;
  esac
  [ "$(grep -c -- '--launch-effort' "$RP/stub/claude.1.stdin")" = 1 ] || fail "S753/launch-effort-$lab-once — the child's stdin must name --launch-effort once"
  old="$RP_RUN"
  RP_EFFORT=high   # a resume has no --effort: the block still carries the old run's effort
  printf 'Please continue.\n' >"$RP/prompts/cont-eff.md"
  rp_run resume "$old" "$RP/prompts/cont-eff.md"
  [ "$rp_st" = 0 ] || { fail "S753/resume-effort-$lab-exit — resume exited $rp_st: $rp_all"; continue; }
  rp_until 10 rp_have_claude_call 2 || { fail "S753/resume-effort-$lab-child-started — no resumed child"; continue; }
  c="$(sed -n '/^## Your model-record command (added by the launcher)$/,$p' "$RP/stub/claude.2.stdin" 2>/dev/null | sed -n 's/^    //p' | head -n 1)"
  case "$c" in
    *" --role QA --stage Test --launch-effort $lab") ;;
    *) fail "S753/resume-effort-$lab — the resumed block's command must carry the old run's '--launch-effort $lab', got '$c'" ;;
  esac
done
RP_EFFORT=max
rp_reset_logs
rp_env_set "STUB_RESULT=$(rp_report Developer "$RP_CODEX_MODEL")"
rp_launch Developer codex "issue:$RP_WORK_ITEM"
rp_until 20 test -e "$RP_RUN/exit"
c="$(sed -n '/^## Your model-record command (added by the launcher)$/,/^## Inputs/p' "$RP/stub/codex.1.stdin" 2>/dev/null | sed -n 's/^    //p' | head -n 1)"
case "$c" in
  *" --role Developer --stage Implementation --launch-effort max") ;;
  *) fail "S753/launch-effort-codex — the Codex block's command must end in '--launch-effort max', got '$c'" ;;
esac
RP_EFFORT=high

# --- resume: the continuation, then the block, with role and stage from the old run ------------------
printf 'Please continue: add the missing case.\n' >"$RP/prompts/cont.md"
for role in Product Architect QA Developer; do
  rp_reset_logs
  rp_env_set "STUB_RESULT=$(rp_report "$role" "$RP_CLAUDE_MODEL")"
  rp_launch "$role" claude "$(target_of "$role")"
  rp_until 20 test -e "$RP_RUN/exit"
  old="$RP_RUN"
  sha_before="$(rp_sha256 "$RP/prompts/cont.md")"
  rp_run resume "$old" "$RP/prompts/cont.md"
  tag="S753/resume-$role"
  [ "$rp_st" = 0 ] || { fail "$tag-exit — resume exited $rp_st: $rp_all"; continue; }
  new="$(printf '%s\n' "$rp_out" | sed -n 's/^run=//p' | head -n 1)"
  rp_until 10 rp_have_claude_call 2 || { fail "$tag-child-started — no resumed child"; continue; }
  d="$(rp_stdin_eq "$role" "$RP/prompts/cont.md" "$RP/stub/claude.2.stdin" "$tag-stdin-is-continuation-then-block")"
  [ -z "$d" ] || fail "$d"
  cmp -s "$new/prompt.md" "$RP/stub/claude.2.stdin" || fail "$tag-prompt-md-is-stdin — the resumed prompt.md is not the text the child received"
  [ "$(rp_sha256 "$RP/prompts/cont.md")" = "$sha_before" ] || fail "$tag-continuation-file-unchanged — the continuation file was changed"
done
# (a Reviewer run is never resumed, OR12, and a Codex run stays fresh: neither has a resume to check)

# --- refusals: no emit row, two emit rows, a path that needs quoting -------------------------------------
PROF="$RP_SDG/skills/role-contracts/process-profiles.tsv"
cp "$PROF" "$RP/profile.orig"
refuses() { # <name> <role> <runtime> <reason regex>
  local name="$1" role="$2" runtime="$3" re="$4" calls dirs
  calls="$(( $(rp_claude_calls) + $(rp_codex_calls) ))"
  dirs="$(rp_run_dirs)"
  rp_launch "$role" "$runtime" "$(target_of "$role")"
  [ "$rp_st" = 1 ] || fail "S753/$name-exit — launch must be refused with exit 1, got $rp_st: $rp_all"
  grep -qiE -- "$re" <<<"$rp_all" || fail "S753/$name-reason — the refusal does not name the reason /$re/: $rp_all"
  grep -q '^run=' <<<"$rp_out" && fail "S753/$name-no-run-line — a refused launch printed a run= line"
  [ "$(( $(rp_claude_calls) + $(rp_codex_calls) ))" = "$calls" ] || fail "S753/$name-nothing-started — a child started on a refused launch"
  [ "$(rp_run_dirs)" = "$dirs" ] || fail "S753/$name-no-run-dir — a refused launch left a run directory"
}
EMIT_RE='marker-command|model-record|emit'

# zero emit rows for QA
python3 -I - "$RP/profile.orig" "$PROF" <<'PY'
import sys
rows = open(sys.argv[1]).read().split("\n")
drop = "QA\tclaude\tallow\tBash({SDG}/skills/pre-merge-review/model-record-emit.sh *)"
open(sys.argv[2], "w").write("\n".join(r for r in rows if r != drop))
PY
cmp -s "$PROF" "$RP/profile.orig" && fail "S753/fixture-zero-rows — the zero-row profile copy equals the original"
refuses zero-emit-rows-claude QA claude "$EMIT_RE"
refuses zero-emit-rows-codex QA codex "$EMIT_RE"
# the other roles still launch: only the QA row is gone
rp_launch Developer claude "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S753/zero-rows-only-that-role — a Developer launch was refused for QA's missing row: $rp_all"
rp_until 20 test -e "$RP_RUN/exit"

# two emit rows for QA
python3 -I - "$RP/profile.orig" "$PROF" <<'PY'
import sys
rows = open(sys.argv[1]).read().split("\n")
row = "QA\tclaude\tallow\tBash({SDG}/skills/pre-merge-review/model-record-emit.sh *)"
out = []
for r in rows:
    out.append(r)
    if r == row:
        out.append("QA\tclaude\tallow\tBash({SDG}/skills/pre-merge-review/./model-record-emit.sh *)")
open(sys.argv[2], "w").write("\n".join(out))
PY
cmp -s "$PROF" "$RP/profile.orig" && fail "S753/fixture-two-rows — the two-row profile copy equals the original"
refuses two-emit-rows-claude QA claude "$EMIT_RE"
cp "$RP/profile.orig" "$PROF"

# a guardrails path with a space
ln -s "$RP_SDG" "$RP/sdg with space"
rp_env_set "SPEC_DRIVEN_GUARDRAILS_DIR=$RP/sdg with space"
refuses path-with-space-claude QA claude 'quot|space|path'
refuses path-with-space-codex Developer codex 'quot|space|path'
rp_env_set "SPEC_DRIVEN_GUARDRAILS_DIR=$RP_SDG"
# control: the same clone at the plain path launches
rp_launch QA claude "issue:$RP_WORK_ITEM"
[ "$rp_st" = 0 ] || fail "S753/control-plain-path-launches — a launch from the plain path was refused: $rp_all"
rp_until 20 test -e "$RP_RUN/exit"

# --- the profile file is the 4bfa2f1 bytes less the X1 rows, plus --ephemeral for four roles (D4 + D16) ---------------------------------------------
# #1076 (D179, A119): the approved D16 bytes stay pinned (the sha256 below is the D16 file's, unchanged), now through
# a rebuild. The only bytes the file may carry beyond the D16 file are the comment block (S748 pins its wording: the
# D16 header with D179 named next to #716 D4) and the nine D179 rows (Developer and QA: git fetch origin, git merge
# origin/main, git merge origin/release/*, the deny row git merge * *; QA also shasum *; S748 pins those rows too).
# d16_rebuilt <file>: "<sha256 of the D16 header followed by every line that is neither a comment nor one of the nine
# D179 rows> <how many D179 rows were dropped>". On the D16 file itself this is the file's own hash.
d16_rebuilt() {
  python3 -I - "$1" <<'PY'
import hashlib, sys
d16_header = (
    "# skills/role-contracts/process-profiles.tsv: the permission profile of every\n"
    "# process-launched role child, read only by role-process.sh (#716, A69).\n"
    "# Columns: role, runtime, kind (mode, allow, deny or flag), item. {SDG} is the\n"
    "# resolved $SPEC_DRIVEN_GUARDRAILS_DIR. These are exactly the items the\n"
    "# maintainer approved (#716 D4); any change needs that approval again.\n"
    "# docs/model-routing.md repeats the rows between its process-profiles markers.\n")
d179 = {"%s\tclaude\t%s\t%s\n" % (role, kind, item) for role in ("Developer", "QA") for kind, item in (
    ("allow", "Bash(git fetch origin)"), ("allow", "Bash(git merge origin/main)"),
    ("allow", "Bash(git merge origin/release/*)"), ("deny", "Bash(git merge * *)"))}
d179.add("QA\tclaude\tallow\tBash(shasum *)\n")
keep, dropped = [], 0
for line in open(sys.argv[1], "rb").read().decode("utf-8").splitlines(keepends=True):
    if line.startswith("#"):
        continue
    if line in d179:
        dropped += 1
        continue
    keep.append(line)
print(hashlib.sha256((d16_header + "".join(keep)).encode("utf-8")).hexdigest(), dropped)
PY
}
PINNED=03faedbed36dc76556b361dad3337f15cd25e05921a12a1f9537264f7a5274a8
TSV_REAL="$TEST_REPO_ROOT/skills/role-contracts/process-profiles.tsv"
read -r d16_sha d16_dropped <<<"$(d16_rebuilt "$TSV_REAL")"
[ "$d16_sha" = "$PINNED" ] \
  || fail "S753/profile-unchanged — process-profiles.tsv, less its comment block and the nine D179 rows, differs from the approved D16 bytes (sha256 $PINNED, now $d16_sha)"
case "$d16_dropped" in 0|9) ;; *) fail "S753/profile-d179-rows — $d16_dropped D179 rows are present; the profile carries all nine or none" ;; esac
# controls: a comment line and the D179 rows are the only additions that leave the pin unchanged; any other byte is seen
{ printf '# a comment line\n'; for r in Developer QA; do
    printf '%s\tclaude\tallow\tBash(git fetch origin)\n%s\tclaude\tallow\tBash(git merge origin/main)\n' "$r" "$r"
    printf '%s\tclaude\tallow\tBash(git merge origin/release/*)\n%s\tclaude\tdeny\tBash(git merge * *)\n' "$r" "$r"
  done; printf 'QA\tclaude\tallow\tBash(shasum *)\n'; cat "$TSV_REAL"; } >"$SANDBOX/d16-plus-d179.tsv"
read -r c_sha c_dropped <<<"$(d16_rebuilt "$SANDBOX/d16-plus-d179.tsv")"
[ "$c_sha" = "$d16_sha" ] && [ "$c_dropped" = $((d16_dropped + 9)) ] \
  || fail "S753/profile-pin-control-d179 — the nine D179 rows and a comment line change the pin ($c_sha, dropped $c_dropped)"
{ cat "$TSV_REAL"; printf 'QA\tclaude\tallow\tBash(git fetch *)\n'; } >"$SANDBOX/d16-plus-row.tsv"
read -r c_sha _ <<<"$(d16_rebuilt "$SANDBOX/d16-plus-row.tsv")"
[ "$c_sha" != "$d16_sha" ] || fail "S753/profile-pin-control-row — the pin does not see an added data row"
{ cat "$TSV_REAL"; printf 'QA\tclaude\tallow\tBash(shasum -a 256 *)\n'; } >"$SANDBOX/d16-plus-widened.tsv"
read -r c_sha _ <<<"$(d16_rebuilt "$SANDBOX/d16-plus-widened.tsv")"
[ "$c_sha" != "$d16_sha" ] || fail "S753/profile-pin-control-widened — the pin does not see a shasum row other than the D179 one"
{ cat "$TSV_REAL"; printf 'Reviewer\tclaude\tallow\tBash(git merge origin/main)\n'; } >"$SANDBOX/d16-plus-reviewer.tsv"
read -r c_sha _ <<<"$(d16_rebuilt "$SANDBOX/d16-plus-reviewer.tsv")"
[ "$c_sha" != "$d16_sha" ] || fail "S753/profile-pin-control-role — the pin does not see a D179 row for another role"
{ cat "$TSV_REAL"; printf 'Developer\tclaude\tallow\tBash(shasum *)\n'; } >"$SANDBOX/d16-plus-dev-shasum.tsv"
read -r c_sha _ <<<"$(d16_rebuilt "$SANDBOX/d16-plus-dev-shasum.tsv")"
[ "$c_sha" != "$d16_sha" ] || fail "S753/profile-pin-control-dev-shasum — the pin does not see a shasum row for Developer"
{ cat "$TSV_REAL"; printf 'x'; } >"$SANDBOX/d16-plus-byte.tsv"
read -r c_sha _ <<<"$(d16_rebuilt "$SANDBOX/d16-plus-byte.tsv")"
[ "$c_sha" != "$d16_sha" ] || fail "S753/profile-pin-control-byte — the pin does not see a one-byte change"

test_done

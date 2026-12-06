#!/usr/bin/env bash
# S748 — One permission profile, exactly the approved list, never a forbidden flag (#716; AC7, file and launcher half)
# Covers: F75
#
# Seam: skills/role-contracts/process-profiles.tsv read by
# test/fixtures/role-process-profile.py (the approved A69 list, maintainer
# decision D4, written out row by row), and the argv each stub child receives
# from `role-process.sh launch` for every role and both runtimes. Planted
# profile files (an extra allow, a dropped marker-emit allow, a Reviewer Edit
# allow, a bypass flag, a widened push, danger-full-access, acceptEdits, a
# dropped deny) must each turn the checker red against the approved baseline.
# The Codex rows of the baseline are one `--ephemeral` row per role and no `-s` row
# (A69 addendum 3 drops X1; maintainer decision D16, #716 M1 option (a)). The Codex
# mutants plant a `-s danger-full-access` row or a returning `-s workspace-write` row and drop an
# `--ephemeral` row (the Reviewer's, or a non-Reviewer's). Each mutant is checked not to equal the baseline.
# The docs half of AC7 is S752. Red on this head: the profile file and
# role-process.sh do not exist.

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

PF="$TEST_REPO_ROOT/test/fixtures/role-process-profile.py"
TSV="$TEST_REPO_ROOT/skills/role-contracts/process-profiles.tsv"

# --- the file, row for row ------------------------------------------------------------------------------
if [ -f "$TSV" ]; then
  out="$(python3 -I "$PF" check "$TSV")"
  [ -z "$out" ] || fail "S748/profile-file-is-the-approved-list — $(printf '%s' "$out" | head -n 5 | tr '\n' ';')"
else
  fail "S748/profile-file-exists — skills/role-contracts/process-profiles.tsv does not exist"
fi
for forbidden in -dangerously-skip-permissions bypassPermissions setting-sources -settings -bare -restricted add-dir mcp-config danger-full-access dangerously-bypass; do
  if [ -f "$TSV" ]; then
    grep -q -- "$forbidden" "$TSV" && fail "S748/profile-never-$forbidden — the profile file holds $forbidden"
  fi
done
if [ -f "$TSV" ]; then
  emit_name=model-record-emit.sh
  for role in Product Architect QA Developer Reviewer; do
    grep -q "^$role	claude	allow	Bash({SDG}/skills/pre-merge-review/$emit_name \*)\$" "$TSV" || fail "S748/profile-$role-has-model-record-emit — no model-record-emit.sh allow for $role"
  done
  grep -Eq '	allow	Bash\(gh (api|issue (create|edit|comment|close|reopen|delete)|pr (create|edit|comment|review|merge|close|reopen|ready|checkout))' "$TSV" && fail "S748/profile-no-gh-write-allow — an allow row holds a gh write verb or gh api"
  grep -q '^Reviewer	claude	allow	\(Edit\|Write\)$' "$TSV" && fail "S748/profile-reviewer-no-edit-allow — the Reviewer has an Edit or Write allow"
fi

# --- the checker itself: baseline green, each planted file red --------------------------------------------------------
python3 -I "$PF" expected >"$RP/prof-ok.tsv"
python3 -I "$PF" check "$RP/prof-ok.tsv" >/dev/null || fail "S748/control-baseline-passes — the approved baseline fails its own checker"
mutant() { # <name> <python expr transforming the text `t`>
  python3 -I - "$RP/prof-ok.tsv" "$RP/prof-$1.tsv" "$2" <<'PY'
import sys
t = open(sys.argv[1]).read()
exec(sys.argv[3])
open(sys.argv[2], "w").write(t)
PY
  cmp -s "$RP/prof-ok.tsv" "$RP/prof-$1.tsv" && fail "S748/control-mutant-$1-is-vacuous — the planted profile equals the baseline"
  python3 -I "$PF" check "$RP/prof-$1.tsv" >/dev/null && fail "S748/control-mutant-$1 — the checker passes a planted profile ($1)"
}
mutant extra-gh-api-allow 't += "Developer\tclaude\tallow\tBash(gh api *)\n"'
mutant dropped-model-record-emit 't = t.replace("QA\tclaude\tallow\tBash({SDG}/skills/pre-merge-review/model-record-emit.sh *)\n", "")'
mutant reviewer-edit-allow 't += "Reviewer\tclaude\tallow\tEdit\n"'
mutant bypass-flag 't += "Product\tclaude\tflag\t--dangerously-skip-permissions\n"'
mutant widened-push 't = t.replace("Developer\tclaude\tallow\tBash(git push origin *)", "Developer\tclaude\tallow\tBash(git push *)")'
mutant danger-full-access 't += "QA\tcodex\tflag\t-s danger-full-access\n"'
mutant workspace-write-row-returns 't += "Product\tcodex\tflag\t-s workspace-write\n"'
mutant accept-edits 't = t.replace("Architect\tclaude\tmode\tdontAsk", "Architect\tclaude\tmode\tacceptEdits")'
mutant dropped-deny 't = t.replace("Reviewer\tclaude\tdeny\tBash(gh api *)\n", "")'
mutant dropped-ephemeral 't = t.replace("Reviewer\tcodex\tflag\t--ephemeral\n", "")'
mutant dropped-ephemeral-non-reviewer 't = t.replace("Developer\tcodex\tflag\t--ephemeral\n", "")'

# --- the argv each child gets ------------------------------------------------------------------------------------------------
rp_env_set "STUB_NOSTREAM=1"
nc=0
nx=0
for role in Product Architect QA Developer Reviewer; do
  target="issue:$RP_WORK_ITEM"
  [ "$role" = Reviewer ] && target="pr:42"
  rp_launch "$role" claude "$target"
  nc=$((nc + 1))
  rp_until 10 rp_have_claude_call "$nc" || fail "S748/$role-claude-started — no Claude child for $role"
  a="$RP/stub/claude.$nc.argv"
  if [ -f "$a" ]; then
    out="$(python3 -I "$PF" argv "$role" claude "$RP_SDG" "$a")"
    [ -z "$out" ] || fail "S748/$role-claude-argv-is-the-profile — $(printf '%s' "$out" | head -n 4 | tr '\n' ';')"
    for bad in --dangerously-skip-permissions bypassPermissions --setting-sources --settings --bare --restricted --add-dir --mcp-config --continue --fork-session; do
      grep -qx -- "$bad" "$a" && fail "S748/$role-claude-never-$bad — the Claude child got $bad"
    done
  else
    fail "S748/$role-claude-argv-recorded — no argv recorded for the $role Claude child"
  fi
  rp_launch "$role" codex "$target"
  nx=$((nx + 1))
  rp_until 10 rp_have_codex_call "$nx" || fail "S748/$role-codex-started — no Codex child for $role"
  a="$RP/stub/codex.$nx.argv"
  if [ -f "$a" ]; then
    # A69 addendum 3: the argv is codex-role-launch.sh's inserted set (-s workspace-write, --ignore-rules,
    # one --add-dir) followed by the caller's words, which are the profile file's own Codex rows. The content
    # of those rows is pinned above (decision D16); this checks the argv is built from the file, and only so.
    out="$(python3 -I "$PF" codex-argv "$role" "$RP_SDG" "$a" "$(rp_real "$RP_RUN/clone/.git")" "$RP_CODEX_MODEL" "$RP_RUN/report.md")"
    [ -z "$out" ] || fail "S748/$role-codex-argv-is-the-profile — $(printf '%s' "$out" | head -n 4 | tr '\n' ';')"
    for bad in --dangerously-bypass-approvals-and-sandbox --dangerously-bypass-hook-trust danger-full-access --worktree --ignore-user-config --last fork --full-auto --yolo -C --cd --sandbox resume; do
      grep -qx -- "$bad" "$a" && fail "S748/$role-codex-never-$bad — the Codex child got $bad"
    done
  else
    fail "S748/$role-codex-argv-recorded — no argv recorded for the $role Codex child"
  fi
done

# --- the launcher's source never carries a never-passed flag (comments excluded) -----------------------------------
if rp_src_code >"$RP/src.txt"; then
  for bad in -dangerously-skip-permissions bypassPermissions -setting-sources -bare -restricted -add-dir -mcp-config -fork-session -dangerously-bypass-approvals-and-sandbox -dangerously-bypass-hook-trust danger-full-access -worktree -ignore-rules -ignore-user-config; do
    grep -q -- "-$bad\|$bad" "$RP/src.txt" && fail "S748/source-never-$bad — the launcher source holds $bad outside a comment"
  done
  grep -Eq -- '(^|[^A-Za-z0-9-])--settings([^A-Za-z0-9-]|$)' "$RP/src.txt" && fail "S748/source-never---settings — the launcher source holds --settings"
  grep -Eq -- '(^|[^A-Za-z0-9-])--(continue|last)([^A-Za-z0-9-]|$)' "$RP/src.txt" && fail "S748/source-never-continue-or-last — the launcher source holds --continue or --last"
else
  fail "S748/source-exists — role-process.sh does not exist"
fi

test_done

#!/usr/bin/env bash
# S744 — The brief is checked with the agent-dispatch core before anything starts, and the check fails closed (#716; AC3)
# Covers: F75
#
# Seam: `role-process.sh launch` with briefs that break OR8, OR14, OR30 and
# OR31, with the core's own rule line (ad_core_line, the S312 seam) as the
# expected text; a planted rule line in the clone's ORCHESTRATOR.md proves the
# launcher reads the core and the file, not a copy. Fail-closed controls: a
# brief with no role prefix and a brief the core can only pass with a
# fail-open note. Red on this head: role-process.sh does not exist.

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


# refuse <name> <prompt-file> <target> <ID>... : exit 1, each rule line quoted,
# nothing started, no run directory.
refuse() {
  local name="$1" file="$2" target="$3" id line
  shift 3
  rp_reset_logs
  rm -rf "$RP_PROJ/.git/sdg-runs"
  rp_run launch --runtime claude --model "$RP_CLAUDE_MODEL" --effort "$RP_EFFORT" --target "$target" "$file"
  [ "$rp_st" = 1 ] || fail "S744/$name-exit — a refused brief must exit 1, got $rp_st ($rp_all)"
  for id in "$@"; do
    line="$(ad_core_line "$id" "$RP_SDG/skills/role-contracts/ORCHESTRATOR.md")"
    [ -n "$line" ] || { fail "S744/$name-no-core-line — no core line for $id"; continue; }
    grep -qxF -- "$line" <<<"$rp_all" || fail "S744/$name-quotes-$id — the $id rule line is not printed unchanged"
  done
  [ "$(rp_claude_calls)" = 0 ] || fail "S744/$name-nothing-started — a child started for a refused brief"
  [ "$(rp_run_dirs)" = 0 ] || fail "S744/$name-no-run-dir — a run directory exists for a refused brief"
}

mk() { printf '%s' "$2" >"$RP/prompts/$1.md"; printf '%s' "$RP/prompts/$1.md"; }

good_dev="$(ad_prompt Developer)"
refuse prefix-old "$(mk prefix-old "$(printf '%s' "$good_dev" | sed '1s/.*/ROLE SESSION: Fullstack Developer/')")" "issue:$RP_WORK_ITEM" OR8
refuse prefix-line-2 "$(mk prefix-line-2 "Context first.
$good_dev")" "issue:$RP_WORK_ITEM" OR8
refuse stage-testing "$(mk stage-testing "$(ad_prompt QA Testing)")" "issue:$RP_WORK_ITEM" OR31
refuse no-stage-command "$(mk no-stage-command "ROLE SESSION: QA

ROLE SESSION: is the prefix; marker via model-record-emit.sh, see the skill.")" "issue:$RP_WORK_ITEM" OR31
rv_base="ROLE SESSION: Reviewer

/clone/skills/pre-merge-review/model-record-emit.sh --stage Review --model <id>"
refuse reviewer-no-pr "$(mk reviewer-no-pr "$rv_base
head 0123abc4567def, finding-carryforward-gate.sh first.")" "pr:42" OR14
refuse reviewer-no-sha "$(mk reviewer-no-sha "$rv_base
PR #42, finding-carryforward-gate.sh first.")" "pr:42" OR14
refuse reviewer-no-gate "$(mk reviewer-no-gate "$rv_base
PR #42, head 0123abc4567def.")" "pr:42" OR14

# OR30: the model argument. An empty --model is not a model.
rp_reset_logs
rp_run launch --runtime claude --model "" --effort "$RP_EFFORT" --target "issue:$RP_WORK_ITEM" "$(mk or30 "$good_dev")"
{ [ "$rp_st" = 1 ] || [ "$rp_st" = 2 ]; } || fail "S744/or30-empty-model-refused — an empty --model must be refused, got $rp_st"
[ "$(rp_claude_calls)" = 0 ] || fail "S744/or30-nothing-started — a child started with an empty model"

# fail closed: no role prefix at all is a refusal, not 'not a role dispatch'
refuse not-a-role "$(mk not-a-role "Please write the report for me.")" "issue:$RP_WORK_ITEM"
# fail closed: a fail-open note from the core is a refusal
python3 -I - "$RP/prompts/big.md" <<'PY'
import sys
with open(sys.argv[1], "w") as f:
    f.write("ROLE SESSION: QA\n\nx\n\n/clone/skills/pre-merge-review/model-record-emit.sh --stage Test --model <id>\n")
    f.write("a" * (4 * 1024 * 1024 + 10) + "\n")
PY
refuse fail-open-note "$RP/prompts/big.md" "issue:$RP_WORK_ITEM"
grep -q 'agent-dispatch:' <<<"$rp_all" || fail "S744/fail-open-note-printed — the core's fail-open note is not shown to the caller"

# the check is the core and the clone's ORCHESTRATOR.md: a planted rule text shows up
python3 -I - "$RP_SDG/skills/role-contracts/ORCHESTRATOR.md" <<'PY'
import re, sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
lines = t.split("\n")
for i, l in enumerate(lines):
    if l.startswith("OR8") or " OR8" in l[:12]:
        lines[i] = l + " PLANTED-RULE-TEXT"
        break
open(p, "w", encoding="utf-8").write("\n".join(lines))
PY
refuse planted-rule-text "$(mk planted "Hello
$good_dev")" "issue:$RP_WORK_ITEM" OR8
grep -q 'PLANTED-RULE-TEXT' <<<"$rp_all" || fail "S744/reads-the-clone-file — the quoted OR8 line does not come from the clone's ORCHESTRATOR.md"
cp "$TEST_REPO_ROOT/skills/role-contracts/ORCHESTRATOR.md" "$RP_SDG/skills/role-contracts/ORCHESTRATOR.md"

# conforming briefs pass the same check, one per role
for role in Product Architect QA Developer Reviewer; do
  rp_reset_logs
  target="issue:$RP_WORK_ITEM"
  [ "$role" = Reviewer ] && target="pr:42"
  rp_launch "$role" claude "$target"
  [ "$rp_st" = 0 ] || fail "S744/conforming-$role — a conforming $role brief was refused: $rp_all"
  [ -n "$RP_RUN" ] && [ -d "$RP_RUN" ] || fail "S744/conforming-$role-run — no run directory for a conforming $role brief"
  case "$role" in
    Product) st=Discovery ;; Architect) st=Planning ;; QA) st=Test ;; Developer) st=Implementation ;; Reviewer) st=Review ;;
  esac
  grep -Eq "^[0-9]+-$st-[0-9a-f]{16}$" <<<"$(basename "$RP_RUN")" \
    || fail "S744/conforming-$role-stage — run dir name is not <seq>-$st-<16 hex digits>: '$RP_RUN'"
done

# the launcher reuses the core
if rp_src_code >"$RP/src.txt"; then
  grep -q 'agent-dispatch' "$RP/src.txt" || fail "S744/source-calls-core — the launcher never names the agent-dispatch core"
else
  fail "S744/source-exists — role-process.sh does not exist"
fi

test_done

#!/usr/bin/env bash
# S753 — The QA entry and write-spec say, for a yes project only, who writes the issue's Covers line, who applies it and when
# Covers: F13
#
# #767, AC1, AC4, A71 "Text changes". Seam: the installed skill files, read
# whitespace-normalized (Text Interface). Each clause must sit in the
# paragraph that is conditional on traceability-link-2; each is killed
# individually in a scratch copy, which must turn the check red.

# Backticks in the pinned text are literal Markdown, never expansions.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

rc="$TEST_REPO_ROOT/skills/role-contracts/SKILL.md"
ws="$TEST_REPO_ROOT/skills/write-spec/SKILL.md"
orch="$TEST_REPO_ROOT/skills/role-contracts/ORCHESTRATOR.md"

# paragraph <file> <lead> <section-start> <section-end>: the whitespace-
# normalized paragraph starting with <lead>, searched only between the
# section headings (so the QA entry's paragraph cannot come from elsewhere).
paragraph() {
  awk -v lead="$2" -v s="$3" -v e="$4" '
    index($0, s) == 1 { insec = 1; next }
    insec && index($0, e) == 1 { insec = 0 }
    !insec { next }
    index($0, lead) == 1 { on = 1 }
    on && /^[[:space:]]*$/ { exit }
    on { printf "%s ", $0 }' "$1" | tr -s '[:space:]' ' '
}

QA_LEAD='**Link 2 (only when this project'"'"'s `WORKFLOW-ADOPTION.md` answers `traceability-link-2` yes).**'
WS_LEAD='**Link 2, recorded at Test (only when this project'"'"'s `WORKFLOW-ADOPTION.md` answers `traceability-link-2` yes).**'

qa_clauses=(
  'exactly one column-0 `**Covers:**` line for the work item'"'"'s issue'
  'and every report that supersedes it'
  'keeps every token of the issue'"'"'s current `**Covers:**` line'
  'adds every scenario ID QA assigned or changed, each as a single token, with no ranges and no prose'
  'the orchestrator runs `$SPEC_DRIVEN_GUARDRAILS_DIR/covers-apply.sh <issue> <qa-report-comment>`'
  'as an OR46 (a) step'
  'before it dispatches the Developer'
  'reported and routed as the script'"'"'s `route=` says, never repaired'
)
ws_clauses=(
  'QA writes the issue'"'"'s whole `**Covers:**` line in its Test report'
  'the orchestrator applies it unchanged with `covers-apply.sh`'
  'after QA'"'"'s report and before Implementation'
  'Range-like or prose pieces get a warning from `scenario-gate.sh` and never count as coverage'
)
grammar='The token form is a fixed grammar: `^[A-Z]{1,2}[0-9]+[a-z]?$`'

# check <rc-file> <ws-file> <orch-file> -> prints the missing clauses
check() {
  local p c
  p="$(paragraph "$1" "$QA_LEAD" '## QA' '## Developer')"
  [ -n "$p" ] || echo "no conditional Link 2 paragraph in the QA entry"
  for c in "${qa_clauses[@]}"; do
    case "$p" in *"$c"*) ;; *) echo "QA entry: $c" ;; esac
  done
  p="$(paragraph "$2" "$WS_LEAD" '## Recording coverage' '## ')"
  [ -n "$p" ] || echo "no conditional Link 2 paragraph in write-spec"
  for c in "${ws_clauses[@]}"; do
    case "$p" in *"$c"*) ;; *) echo "write-spec: $c" ;; esac
  done
  grep -qF -- "$grammar" "$2" || echo "write-spec: the grammar sentence changed"
  ! grep -q 'covers-apply' "$3" || echo "ORCHESTRATOR.md mentions covers-apply"
}

missing="$(check "$rc" "$ws" "$orch")"
[ -z "$missing" ] || fail "S753 — missing or unconditional:
$missing"

# Teeth: kill each clause in a scratch copy.
sandbox_create
trap sandbox_destroy EXIT
kill_one() { # <file> <clause> <out>
  python3 -I -c '
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
words = sys.argv[2].split(" ")
pat = r"\s+".join(re.escape(w) for w in words)
new, n = re.subn(pat, "", text, count=1)
open(sys.argv[3], "w", encoding="utf-8").write(new)
sys.exit(0 if n else 1)' "$1" "$2" "$3"
}
if [ -z "$missing" ]; then
  for c in "${qa_clauses[@]}"; do
    kill_one "$rc" "$c" "$SANDBOX/rc.md" || { fail "S753 — could not kill: $c"; continue; }
    [ -n "$(check "$SANDBOX/rc.md" "$ws" "$orch")" ] || fail "S753 — killing a QA clause went unnoticed: $c"
  done
  for c in "${ws_clauses[@]}" "$grammar"; do
    kill_one "$ws" "$c" "$SANDBOX/ws.md" || { fail "S753 — could not kill: $c"; continue; }
    [ -n "$(check "$rc" "$SANDBOX/ws.md" "$orch")" ] || fail "S753 — killing a write-spec clause went unnoticed: $c"
  done
  # The condition itself: the lead without the row name.
  sed 's/answers `traceability-link-2` yes)/answers yes)/' "$rc" > "$SANDBOX/rc.md"
  [ -n "$(check "$SANDBOX/rc.md" "$ws" "$orch")" ] || fail "S753 — dropping the QA condition went unnoticed"
  { cat "$orch"; echo 'run covers-apply.sh'; } > "$SANDBOX/orch.md"
  [ -n "$(check "$rc" "$ws" "$SANDBOX/orch.md")" ] || fail "S753 — covers-apply in ORCHESTRATOR.md went unnoticed"
fi

test_done

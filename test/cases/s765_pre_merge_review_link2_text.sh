#!/usr/bin/env bash
# S765 — `pre-merge-review` says a `link2-new:` line blocks and the pre-existing lines inform, for a yes project only
# Covers: F13
#
# #767, AC5, AC6, A71 "Text changes". Seam: skills/pre-merge-review/SKILL.md
# § "Link 2", whitespace-normalized (Text Interface). Each clause is killed
# individually in a scratch copy, which must turn the check red.

# Backticks in the pinned text are literal Markdown, never expansions.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

pmr="$TEST_REPO_ROOT/skills/pre-merge-review/SKILL.md"
LEAD='**Link 2 in a project whose `WORKFLOW-ADOPTION.md` answers `traceability-link-2` yes.**'
clauses=(
  'scenario-gate.sh . <pr-number>'
  'a `link2-new:` line is a blocking finding'
  'request-changes verdict'
  'the merge guard refuses `gh pr merge` on it by itself'
  'only adding the ID to an issue'"'"'s `**Covers:**` line clears it'
  '`covers-apply.sh`'
  '`link2-pre-existing:`, `link2-unchecked:` and the warnings are informational'
)
today='Every reported line is a finding.'

# The yes paragraph: from LEAD to the next blank line, within § Link 2.
paragraph() {
  awk -v lead="$LEAD" '
    index($0, "**Link 2 — ") == 1 { insec = 1 }
    insec && index($0, "**Link 3 — ") == 1 { insec = 0 }
    !insec { next }
    index($0, lead) == 1 { on = 1 }
    on && /^[[:space:]]*$/ { exit }
    on { printf "%s ", $0 }' "$1" | tr -s '[:space:]' ' '
}
section() {
  awk 'index($0, "**Link 2 — ") == 1 { on = 1 } on && index($0, "**Link 3 — ") == 1 { exit } on { printf "%s ", $0 }' "$1" \
    | tr -s '[:space:]' ' '
}
check() {
  local p c
  p="$(paragraph "$1")"
  [ -n "$p" ] || echo "no conditional yes paragraph in § Link 2"
  for c in "${clauses[@]}"; do
    case "$p" in *"$c"*) ;; *) echo "missing: $c" ;; esac
  done
  case "$(section "$1")" in *"$today"*) ;; *) echo "today's sentence is gone" ;; esac
}

missing="$(check "$pmr")"
[ -z "$missing" ] || fail "S765 —
$missing"

sandbox_create
trap sandbox_destroy EXIT
if [ -z "$missing" ]; then
  for c in "${clauses[@]}" "$today"; do
    python3 -I -c '
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
pat = r"\s+".join(re.escape(w) for w in sys.argv[2].split(" "))
start = text.index("**Link 2 — ")  # kill inside § Link 2 only
tail, n = re.subn(pat, "", text[start:], count=1)
new = text[:start] + tail
open(sys.argv[3], "w", encoding="utf-8").write(new)
sys.exit(0 if n else 1)' "$pmr" "$c" "$SANDBOX/p.md" || { fail "S765 — could not kill: $c"; continue; }
    [ -n "$(check "$SANDBOX/p.md")" ] || fail "S765 — killing a clause went unnoticed: $c"
  done
  sed 's/answers `traceability-link-2` yes\.\*\*/answers yes.**/' "$pmr" > "$SANDBOX/p.md"
  [ -n "$(check "$SANDBOX/p.md")" ] || fail "S765 — dropping the condition went unnoticed"
fi

test_done

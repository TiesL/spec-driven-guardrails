#!/usr/bin/env bash
# S1050 — the three sentences, the rules-table cells and the two scenarios enter the S725 chain as exact count-1 pairs in backlog-981-substitutions.json (#981 AC5, AC7; A93 addendum 1, decision 4)
# Covers: F19, F38, F60, F76
#
# Seam: test/fixtures/backlog-981-substitutions.json, the AMENDMENT_CHAIN of
# test/fixtures/wip-706-substitutions.py and the bytes of SKILL.md, ORCHESTRATOR.md,
# orchestrator-rules.tsv and orchestrator-scenarios.md, through test/fixtures/d6-chain-981.py.
# The pair file changes exactly those four paths, with 1, 2, 2 and 2 pairs. The three sentence
# pairs are written out in the seam (old = the sentences of release head 0ff5ba2, new = the
# proposed sentences), never learned from the pair file or from the files, and their `new` also
# passes the scan of S1044-S1047 once put into a copy of the real tree. The chain lists #981 last
# and the S725 table is composed through it. Each real file carries its new text once and the
# old sentences nowhere. S725, S626, S659, S627, S764, S548 and S849 keep their whole-file freezes
# and move with the pair; the stamp entry of S548 is the Developer's re-pin after the paid run.
# If the maintainer changes the words, only `new` of the three sentence pairs changes, in the pair
# file and in the SAMPLE of test/fixtures/d6-texts-981.py.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

R="$TEST_REPO_ROOT"
C="$R/test/fixtures/d6-chain-981.py"
chain() { python3 -I "$C" "$@"; }

# The real tree: every problem is a failure (red until the Developer writes the accepted text).
p="$(chain check "$R" 2>&1)" || fail "S1050 — the seam could not read the tree: $p"
if [ -n "$p" ]; then
  while IFS= read -r line; do fail "S1050 — $line"; done <<<"$p"
fi

# Positive control: the real files with the pairs applied pass every check (the seam is satisfiable).
T="$SANDBOX/tree"
mkdir -p "$T/skills/role-contracts" "$T/policy" "$T/test/fixtures" "$T/test/behavior"
cp "$R"/test/fixtures/*substitutions* "$T/test/fixtures/"
cp "$R/policy/WORKFLOW.md" "$T/policy/"
for f in SKILL.md ORCHESTRATOR.md orchestrator-rules.tsv; do cp "$R/skills/role-contracts/$f" "$T/skills/role-contracts/"; done
cp "$R/test/behavior/orchestrator-scenarios.md" "$T/test/behavior/"
python3 -I - "$T" <<'PY' || fail "S1050/control — the pairs could not be applied to the copy"
import json, os, sys
root = sys.argv[1]
doc = json.load(open(os.path.join(root, "test/fixtures/backlog-981-substitutions.json"), encoding="utf-8"))
for path, pairs in doc["changes"].items():
    p = os.path.join(root, path)
    data = open(p, encoding="utf-8").read()
    for old, new in pairs:
        if new in data or (path.endswith("scenarios.md") and new[:-len("## Intended changes\n")] in data):
            continue  # a file that carries the pair already is left as it is
        assert data.count(old) == 1, (path, old[:50])
        data = data.replace(old, new, 1)
    open(p, "w", encoding="utf-8").write(data)
PY
p="$(chain check "$T" 2>&1)"
[ -z "$p" ] || fail "S1050/control — the real files with the pairs applied do not pass: $(printf '%s' "$p" | head -n 3 | tr '\n' '|')"

# Pair-file controls: each variant is reported by name, and the scan reports by itself the three
# that break a sentence; a reworded sentence with the same facts passes the scan and is still
# reported, because the pair pins the literal text.
variant() { # NAME WANT: the variant's problems hold a line that starts with WANT
  local out line
  out="$(chain variant "$R" "$1" 2>&1)"
  line="$(grep -m1 -F -- "$2" <<<"$out")"
  if [ -n "$line" ]; then
    echo "CAUGHT: S1050 pair-file variant $1 -> $(printf '%s' "$line" | cut -c1-120)"
  else
    fail "S1050/pair-$1 — not reported as '$2' (got: $(printf '%s' "$out" | head -n 2 | tr '\n' '|'))"
  fi
}
variant two-pairs pair-count
variant second-path pair-paths
variant flag-twice pair-scan/flag
variant or46-no-condition pair-scan/states
variant or48-no-exception pair-scan/limit
variant tsv-unknown-ob pair-tsv
variant scenario-no-ob106 pair-scenarios
variant shared-old-changed pair-literal/shared
variant wording-drift pair-literal/shared
grep -qF 'pair-scan' <<<"$(chain variant "$R" wording-drift 2>&1)" \
  && fail "S1050/pair-wording-drift — the scan reported a sentence that keeps every fact"

# File controls: the copy with the pairs applied, then one thing broken at a time.
mutate() { # NAME WANT PYEXPR on path p and text t of one file of the copy
  local d="$SANDBOX/m-$1" out line
  rm -rf "$d"
  cp -R "$T" "$d"
  python3 -I - "$d" "$3" "$4" <<'PY' || { fail "S1050/$1 — the plant failed"; return; }
import os, sys
root, rel, expr = sys.argv[1:4]
p = os.path.join(root, rel)
t = open(p, encoding="utf-8").read()
before = t
exec(expr)
assert t != before, "the plant changed nothing"
open(p, "w", encoding="utf-8").write(t)
PY
  out="$(chain check "$d" 2>&1)"
  line="$(grep -m1 -F -- "$2" <<<"$out")"
  if [ -n "$line" ]; then
    echo "CAUGHT: S1050 $1 -> $(printf '%s' "$line" | cut -c1-120)"
  else
    fail "S1050/$1 — not reported as '$2' (got: $(printf '%s' "$out" | head -n 2 | tr '\n' '|'))"
  fi
}
# shellcheck disable=SC2016
OLDS='D6 requires a clean exact committed head, `./check --no-tests`, every affected case named in the brief, and current OR48(1) behavior evidence.'
mutate shared-twice "SKILL.md holds the #981 text 2 times" skills/role-contracts/SKILL.md \
  "k = t.index('D6 requires'); t = t + chr(10) + t[k:t.index('evidence.', k) + 9]"
mutate shared-old-back "still holds the old sentence" skills/role-contracts/SKILL.md \
  "t = t + chr(10) + '$OLDS'"
mutate or46-byte "ORCHESTRATOR.md holds the #981 text 0 times" skills/role-contracts/ORCHESTRATOR.md \
  "t = t.replace('log full SHA, exact commands/results.', 'log full SHA, exact commands and results.', 1)"
mutate tsv-cell-missing "orchestrator-rules.tsv holds the #981 text 0 times" skills/role-contracts/orchestrator-rules.tsv \
  "t = t.replace(',OB105,OB106', '', 1)"
mutate scenario-section-gone "orchestrator-scenarios.md holds the #981 text 0 times" test/behavior/orchestrator-scenarios.md \
  "t = t.replace('## Promotion check by project state (#981)', '## Promotion check', 1)"
# The registration: the chain lists #981 last, and the table is composed through it.
mutate chain-without-981 "chain-registration" test/fixtures/wip-706-substitutions.py \
  "t = t.replace(',\n                   (981, AMENDMENTS_981))', ')', 1)"
mutate compose-refuses-981 "chain-registration" test/fixtures/wip-706-substitutions.py \
  "t = t.replace('699, 762, 981)', '699, 762)', 1)"
mutate table-not-through-981 "chain-registration" test/fixtures/wip-706-substitutions.py \
  "t = t.replace('compose(path, 981) for path', 'compose(path, 762) for path', 1)"

test_done

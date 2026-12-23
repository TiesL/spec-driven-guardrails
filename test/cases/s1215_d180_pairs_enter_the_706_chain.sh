#!/usr/bin/env bash
# S1215 — D180's four literal pairs enter the S725 chain as one link, #1076, before #1065 and so before #981 (#1076 AC10, AC16; A119 addendum 1 E13, addendum 3 part 2)
# Covers: F94
#
# Seam: test/fixtures/backlog-1076-substitutions.json, the AMENDMENT_CHAIN of
# test/fixtures/wip-706-substitutions.py and the bytes of ORCHESTRATOR.md and SKILL.md, through
# test/fixtures/d180-chain-1076.py. The pair file changes exactly two paths, with 1 pair (OR11's two
# words) and 3 pairs (the QA and Developer A4 clauses, the A12 sentence). The four pairs are written
# out in the seam from E13's JSON (never read from the pair file, the files or S849, which writes them
# out a second time), the file is `json.dumps(..., indent=2)` plus one LF like its neighbours, the
# chain lists #1076 once, as the pair file, before #1065 and so before #981 (which stays last), with no
# SKILL.md pair between #1065 and #981 (a property of the place, never a neighbour: rule C1 of A108
# addendum 10 amendment 2, A119 addendum 3 part 2), `compose`'s prefix tuple is
# not extended (S1050 plants on its anchors), the composed table gains one pair for OR11 and one for
# A12 while the QA and Developer clauses fold into earlier pairs, and each real file carries its new
# text once and the replaced text nowhere. S725, S626, S659, S627, S764, S548, S709 and S849 keep their
# whole-file freezes and move with the pair, and so do S1111's chain-freeze and S1189's
# compose/ORCHESTRATOR.md (they compare the file with the base plus the whole chain, so they are red
# from the base merge until the D180 bytes are written; their registration and place pins stay green);
# S1050 is not changed. The stamp entry of S548 is the
# Developer's re-pin after the orchestrator's behavior run, so S323, S335 and S709 stay red from the
# OR11 commit until the stamp commit (E12 item 6).
# If the maintainer changes the words, only `new` of the pairs changes, in the pair file, in the seam
# (WANT), in S849 and in S1214's seam (EDITS).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

R="$TEST_REPO_ROOT"
C="$R/test/fixtures/d180-chain-1076.py"
chain() { python3 -I "$C" "$@"; }

# The real tree: every problem is a failure (red until the Developer writes the accepted text).
p="$(chain check "$R" 2>&1)" || fail "S1215 — the seam could not read the tree: $p"
if [ -n "$p" ]; then
  while IFS= read -r line; do fail "S1215 — $line"; done <<<"$p"
fi

# Positive control: the real files with the pairs applied pass every check (the seam is satisfiable).
T="$SANDBOX/tree"
mkdir -p "$T/skills/role-contracts" "$T/test/fixtures"
cp "$R"/test/fixtures/*substitutions* "$T/test/fixtures/"
for f in SKILL.md ORCHESTRATOR.md; do cp "$R/skills/role-contracts/$f" "$T/skills/role-contracts/"; done
python3 -I - "$T" <<'PY' || fail "S1215/control — the pairs could not be applied to the copy"
import json, os, sys
root = sys.argv[1]
doc = json.load(open(os.path.join(root, "test/fixtures/backlog-1076-substitutions.json"), encoding="utf-8"))
for path, pairs in doc["changes"].items():
    p = os.path.join(root, path)
    data = open(p, encoding="utf-8").read()
    for old, new in pairs:
        if new in data:
            continue  # a file that carries the pair already is left as it is
        assert data.count(old) == 1, (path, old[:50])
        data = data.replace(old, new, 1)
    open(p, "w", encoding="utf-8").write(data)
PY
p="$(chain check "$T" 2>&1)"
[ -z "$p" ] || fail "S1215/control — the real files with the pairs applied do not pass: $(printf '%s' "$p" | head -n 3 | tr '\n' '|')"

# Pair-file controls: each variant is reported by name.
variant() { # NAME WANT: the variant's problems hold a line that starts with WANT
  local out line
  out="$(chain variant "$R" "$1" 2>&1)"
  line="$(grep -m1 -F -- "$2" <<<"$out")"
  if [ -n "$line" ]; then
    echo "CAUGHT: S1215 pair-file variant $1 -> $(printf '%s' "$line" | cut -c1-120)"
  else
    fail "S1215/pair-$1 — not reported as '$2' (got: $(printf '%s' "$out" | head -n 2 | tr '\n' '|'))"
  fi
}
variant extra-pair pair-count
variant second-path pair-paths
variant qa-pair-dropped pair-count
variant a12-pair-dropped pair-count
variant or11-new-changed pair-literal/or11
variant qa-new-changed pair-literal/qa-a4
variant dev-old-changed pair-literal/dev-a4
variant a12-new-changed pair-literal/a12
variant pairs-swapped pair-literal/qa-a4
variant a12-anchor-widened pair-literal/a12

# Format controls: the file is json.dumps(..., indent=2) plus one LF.
python3 -I - "$T/test/fixtures/backlog-1076-substitutions.json" "$SANDBOX" <<'PY' || fail "S1215/format — the plant failed"
import json, os, sys
src, out = sys.argv[1:3]
doc = json.load(open(src, encoding="utf-8"))
open(os.path.join(out, "pair-indent4.json"), "w", encoding="utf-8").write(json.dumps(doc, indent=4) + "\n")
open(os.path.join(out, "pair-no-lf.json"), "w", encoding="utf-8").write(json.dumps(doc, indent=2))
open(os.path.join(out, "pair-compact.json"), "w", encoding="utf-8").write(json.dumps(doc) + "\n")
PY
for f in pair-indent4 pair-no-lf pair-compact; do
  out="$(chain check "$T" "$SANDBOX/$f.json" 2>&1)"
  grep -q '^pair-format' <<<"$out" && echo "CAUGHT: S1215 $f -> pair-format" || fail "S1215/$f — not reported as 'pair-format' (got: $(printf '%s' "$out" | head -n 2 | tr '\n' '|'))"
done

# File controls: the copy with the pairs applied, then one thing broken at a time.
mutate() { # NAME WANT FILE PYEXPR on the file's text t
  local d="$SANDBOX/m-$1" out line
  rm -rf "$d"
  cp -R "$T" "$d"
  python3 -I - "$d" "$3" "$4" <<'PY' || { fail "S1215/$1 — the plant failed"; return; }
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
    echo "CAUGHT: S1215 $1 -> $(printf '%s' "$line" | cut -c1-120)"
  else
    fail "S1215/$1 — not reported as '$2' (got: $(printf '%s' "$out" | head -n 2 | tr '\n' '|'))"
  fi
}
OR=skills/role-contracts/ORCHESTRATOR.md
SK=skills/role-contracts/SKILL.md
CH=test/fixtures/wip-706-substitutions.py
mutate or11-twice "file-carries: $OR holds the #1076 text 2 times" $OR 't = t + "\nDispatched roles never merge a PR.\n"'
mutate or11-old-back "file-carries: $OR still holds the replaced text" $OR 't = t + "\nDispatched roles never merge.\n"'
mutate or11-pair-unapplied "file-carries: $OR holds the #1076 text 0 times" $OR 't = t.replace("never merge a PR.", "never merge.", 1)'
mutate qa-clause-gone "file-carries: $SK holds the #1076 text 0 times" $SK 't = t.replace("report, and the integration branch merged into the shared WIP branch, as the profile permits;", "report;", 1)'
mutate dev-old-back "file-carries: $SK still holds the replaced text" $SK 't = t + "\nas the vehicle for the other three.\n"'
mutate a12-twice "file-carries: $SK holds the #1076 text 2 times" $SK 'k = t.index("nothing in scope can settle.\nA base merge"); t = t + "\n" + t[k:k + 160]'
# The registration, as properties (A119 addendum 3 part 2): #1076 listed once, as the pair file, before #1065 and so before
# #981 (which stays last), no SKILL.md pair between #1065 and #981, compose's tuple and the pair file untouched. The three
# planted places are the ones A119 addendum 3 part 2 lists, each held by a merged pin there as well (the addendum's claim, not
# re-run here): #1076 after #1065 (S1111 chain-registration), #1076 between #1052 and #981 (S1189's chain-place text and
# S1111), #1076 after #981 (S1050). This case catches each on its own seam.
mutate chain-without-1076 "chain-registration" $CH 't = t.replace("                   (1076, AMENDMENTS_1076),\n", "", 1)'
mutate chain-1076-after-1065 "chain-registration: #1076 must be listed before #1065" $CH 't = t.replace("                   (1076, AMENDMENTS_1076),\n                   (1065, AMENDMENTS_1065),\n", "                   (1065, AMENDMENTS_1065),\n                   (1076, AMENDMENTS_1076),\n", 1)'
mutate chain-1076-between-1052-and-981 "chain-registration: #1076 must be listed before #1065" $CH 't = t.replace("                   (1076, AMENDMENTS_1076),\n                   (1065, AMENDMENTS_1065),\n                   (1052, AMENDMENTS_1052),\n", "                   (1065, AMENDMENTS_1065),\n                   (1052, AMENDMENTS_1052),\n                   (1076, AMENDMENTS_1076),\n", 1)'
mutate chain-1076-after-981 "chain-registration: #981 must stay last" $CH 't = t.replace("                   (1076, AMENDMENTS_1076),\n                   (1065, AMENDMENTS_1065),\n                   (1052, AMENDMENTS_1052),\n                   (981, AMENDMENTS_981))", "                   (1065, AMENDMENTS_1065),\n                   (1052, AMENDMENTS_1052),\n                   (981, AMENDMENTS_981),\n                   (1076, AMENDMENTS_1076))", 1)'
mutate compose-tuple-extended "chain-registration/compose-tuple" $CH 't = t.replace("988, 762, 981)", "988, 762, 1076, 981)", 1)'
mutate chain-loads-another-file "chain-registration" $CH 't = t.replace("backlog-1076-substitutions.json", "backlog-1052-substitutions.json", 1)'
mutate chain-entry-another-dict "chain-registration: the #1076 entry" $CH 't = t.replace("(1076, AMENDMENTS_1076)", "(1076, AMENDMENTS_1052)", 1)'

test_done

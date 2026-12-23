#!/usr/bin/env bash
# S1214 — D180's three contract wordings are exact: OR11 says a dispatched role never merges a PR, the Developer and QA write scopes name the base merge, and a conflicted base merge stays in progress for its owning role (#1076 AC13, AC14, AC15; A119 addendum 1 E14)
# Covers: F94
#
# Seam: the bytes of skills/role-contracts/ORCHESTRATOR.md (the OR11 line), SKILL.md (the QA and
# Developer "Write/action scope (A4)" paragraphs, the shared sentence "Never merge into `main`,
# release, force-push ...", the A12 paragraph and the A28 paragraph after it) and
# orchestrator-rules.tsv (the OR11 row), through test/fixtures/d180-wording-1076.py. The four edits
# of E14 are written out in the seam (never read from backlog-1076-substitutions.json or from the
# candidate), so this case trusts neither the pair file of S1215 nor the whole-file freezes of S849,
# S725, S627 and S548; those pin that nothing else moved, this one pins that the wording is there,
# once, at its place and in nobody else's scope. The positive control is the base commit's three
# files with exactly E14's edits, which the seam must accept; each variant of it is reported by name.
# If the maintainer changes the words, only EDITS in the seam and the pair file of S1215 change.
# Under list B (T1 or T2) D180 is unaffected: the wordings do not name the release rows.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

R="$TEST_REPO_ROOT"
C="$R/test/fixtures/d180-wording-1076.py"
chain() { python3 -I "$C" "$@"; }

# The real tree: every problem is a failure (red until the Developer writes the accepted text).
p="$(chain check "$R" 2>&1)" || fail "S1214 — the seam could not read the tree: $p"
if [ -n "$p" ]; then
  while IFS= read -r line; do fail "S1214 — $line"; done <<<"$p"
fi

# Positive control: the base commit's files with exactly E14's four edits pass (the seam is satisfiable).
T="$SANDBOX/tree"
mkdir -p "$T"
chain build "$R" "$T" || fail "S1214/control — the base files could not be read or an E14 anchor is not unique"
p="$(chain check "$T" 2>&1)"
[ -z "$p" ] || fail "S1214/control — the base files with E14's edits do not pass the seam: $(printf '%s' "$p" | head -n 3 | tr '\n' '|')"

# Variants of the control: one thing broken at a time, each reported under its own check name.
mutate() { # NAME WANT FILE PYEXPR on the file's text t (CL = the clause, SENT = the A12 sentence)
  local d="$SANDBOX/m-$1" out line
  rm -rf "$d"
  cp -R "$T" "$d"
  python3 -I - "$d" "$3" "$4" <<'PY' || { fail "S1214/$1 — the plant failed"; return; }
import os, sys
root, rel, expr = sys.argv[1:4]
CL = "and the integration branch merged into the shared WIP branch, as the profile permits"
SENT = "A base merge that stops on a conflict stays in progress for the owning role to finish; no role\nis given `git merge --abort`."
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
    echo "CAUGHT: S1214 $1 -> $(printf '%s' "$line" | cut -c1-120)"
  else
    fail "S1214/$1 — not reported as '$2' (got: $(printf '%s' "$out" | head -n 2 | tr '\n' '|'))"
  fi
}
OR=skills/role-contracts/ORCHESTRATOR.md
SK=skills/role-contracts/SKILL.md
TSV=skills/role-contracts/orchestrator-rules.tsv
# AC13: OR11
mutate or11-old-sentence "or11/first-sentence" $OR 't = t.replace("never merge a PR.", "never merge.", 1)'
mutate or11-other-words "or11/first-sentence" $OR 't = t.replace("never merge a PR.", "never merge a pull request.", 1)'
mutate or11-phrase-gone "or11/s333-phrase" $OR 't = t.replace("Dispatched roles never merge a PR.", "Roles do not merge a PR.", 1)'
mutate or11-rest-edited "or11/rest-of-line" $OR 't = t.replace("Autonomy without per-PR approval: #511,", "Autonomy without per-PR approval:", 1)'
mutate or11-two-lines "or11/one-line" $OR 't = t + "- OR11 Dispatched roles never merge a PR.\n"'
mutate or11-abort-in-orchestrator "or11/no-abort" $OR 't = t + "\nA role may run git merge --abort.\n"'
mutate tsv-or11-renamed "tsv/or11-row" $TSV 't = t.replace("OR11\tmerge-into-main-gate", "OR11\tmerge-gate", 1)'
mutate tsv-or11-covered-dropped "tsv/or11-covered-by" $TSV 't = t.replace("S207,S311,S333,OB9", "S207,S311,OB9", 1)'
# AC14: the two A4 clauses
mutate qa-clause-missing "skill/qa-a4" $SK 't = t.replace("report, " + CL + ";", "report;", 1)'
mutate qa-clause-other-words "skill/qa-a4" $SK 't = t.replace("report, " + CL + ";", "report, and the integration branch merged into the shared WIP branch, as the profile allows;", 1)'
mutate qa-semicolon-dropped "skill/qa-a4" $SK 't = t.replace(CL + ";\nno application code.", CL + "\nno application code.", 1)'
mutate dev-clause-missing "skill/dev-a4" $SK 't = t.replace("three; " + CL + ".", "three.", 1)'
mutate dev-clause-moved "skill/dev-a4" $SK 't = t.replace("three; " + CL + ". The Developer", "three. The Developer", 1).replace("only after D6 passes;", "only after D6 passes; " + CL + ";", 1)'
mutate product-gets-clause "skill/scope-other-roles" $SK 't = t.replace("**Write/action scope (A4):** the work-item issue body,", "**Write/action scope (A4):** " + CL + "; the work-item issue body,", 1)'
mutate architect-gets-clause "skill/scope-other-roles" $SK 't = t.replace("**Write/action scope (A4):** `ARCHITECTURE.md` decision entries", "**Write/action scope (A4):** " + CL + "; `ARCHITECTURE.md` decision entries", 1)'
mutate reviewer-gets-clause "skill/scope-other-roles" $SK 't = t.replace("**Write/action scope (A4):** read-only over", "**Write/action scope (A4):** " + CL + "; read-only over", 1)'
mutate shared-gets-clause "skill/scope-other-roles" $SK 't = t.replace("**Commit and push per logical step", CL + ". **Commit and push per logical step", 1)'
mutate evidence-line-gets-clause "skill/scope-other-roles" $SK 't = t.replace("**Evidence / gates it produces:** test strategy,", "**Evidence / gates it produces:** " + CL + "; test strategy,", 1)'
mutate shared-sentence-weakened "skill/shared-sentence" $SK 't = t.replace("`main`, release, force-push,", "`main`, force-push,", 1)'
mutate release-paragraph-reworded "skill/shared-sentence" $SK 't = t.replace("never a dispatched role.", "never a dispatched role, except for base merges.", 1)'
# AC15: the A12 sentence
mutate a12-sentence-missing "skill/a12-block" $SK 't = t.replace("\n" + SENT, "", 1)'
mutate a12-own-paragraph "skill/a12-block" $SK 't = t.replace("settle.\n" + SENT, "settle.\n\n" + SENT, 1)'
mutate a12-role-may-abort "skill/a12-block" $SK 't = t.replace("is given `git merge --abort`.", "may run `git merge --abort`.", 1)'
mutate a12-owner-is-orchestrator "skill/a12-block" $SK 't = t.replace("for the owning role to finish", "for the orchestrator to finish", 1)'
mutate a12-second-sentence "skill/a12-paragraph" $SK 't = t.replace(SENT, SENT + " A role may also abort it.", 1)'
mutate a12-after-a28 "skill/a12-block" $SK 't = t.replace("\n" + SENT, "", 1).replace("oracle edit.", "oracle edit.\n" + SENT, 1)'
mutate abort-named-elsewhere "skill/abort-count" $SK 't = t + "\nThe Reviewer may run git merge --abort.\n"'
mutate a28-oracle-sentence-dropped "skill/a28" $SK 't = t.replace("Disclosure does not authorize an oracle edit.", "", 1)'

test_done

#!/usr/bin/env bash
# S1260, S1261, S1262 — OR15 makes the orchestrator supply the six refused gate results in every Review brief and points a Claude launch at the pre-launch checks (#1131 AC3; #1134 AC8; A127 D1)
# Covers: F75
#
# Seam: the OR15 line of skills/role-contracts/ORCHESTRATOR.md and the heading it points to in
# docs/model-routing.md. The positive control is the OR15 line of the base plus A127 D1's sentence,
# written out here (never read from the candidate or the #706 pair file); each mutant of the control is
# reported under its own name. The whole-file bytes are held by the #706 chain
# (test/fixtures/backlog-1131-substitutions.json); this case pins what the rule requires.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

C="$SANDBOX/check.py"
cat > "$C" <<'PY'
import sys

# (scenario, name, text that the OR15 line must hold)
NEEDS = [
    ("S1260", "before-dispatch", "Before each Review dispatch"),
    ("S1260", "both-runtimes", "Claude or Codex Reviewer alike"),
    ("S1260", "no-widening", "the profile is not widened"),
    ("S1260", "pr-head-checkout", "from a checkout at the PR head"),
    ("S1260", "into-brief", "put the result in the brief"),
    ("S1260", "model-record-gate", "`skills/pre-merge-review/model-record-gate.sh <pr>`"),
    ("S1260", "classify-review-depth", "`classify-review-depth.sh <pr>`"),
    ("S1260", "scenario-gate", "`skills/pre-merge-review/scenario-gate.sh . <pr>`"),
    ("S1260", "pr-issue-link", "`templates/check-pr-issue-link.sh <pr>`"),
    ("S1260", "issue-structure-gate", "`skills/pre-merge-review/issue-structure-gate.sh <pr>`"),
    ("S1260", "run-view", "`gh run view <run-id> --verbose`"),
    ("S1260", "every-run", "for each workflow run of that head"),
    ("S1261", "command-as-run", "command as run"),
    ("S1261", "head-sha", "PR head SHA"),
    ("S1261", "exit-code", "exit code"),
    ("S1261", "both-streams", "all of stdout and stderr"),
    ("S1261", "on-failure", "also when it fails"),
    ("S1261", "no-summary", "never a summary"),
    ("S1261", "only-warning", "Only lines starting `warning: scenario-gate: #` may be left out"),
    ("S1261", "first-five", "after the first 5"),
    ("S1261", "count", "`<n> lines left out`"),
    ("S1261", "running-queued", "Name each job still running or queued"),
    ("S1261", "no-run", "no run for the head: say so"),
    ("S1262", "launch-route", "Claude Reviewer launched as a separate process: first do"),
    ("S1262", "pointer", '`$SPEC_DRIVEN_GUARDRAILS_DIR/docs/model-routing.md`, "Before a Claude Reviewer"'),
]
# the text OR15 had before #1131, which it keeps
KEPT = ("- OR15 Review round brief, artifacts: PR number/head SHA, diff command, issue, prior round's findings link/open "
        "`finding:` slugs, `finding-carryforward-gate.sh`. At Review start: QA artifact/comparison log; finding/resolution "
        "links if any.")


def problems(orch, doc):
    out = []
    with open(orch, encoding="utf-8") as f:
        lines = [l for l in f.read().split("\n") if l.startswith("- OR15 ")]
    if len(lines) != 1:
        return ["S1260/one-line: %d lines start with '- OR15 '" % len(lines)]
    line = lines[0]
    if not line.startswith(KEPT):
        out.append("S1260/kept-text: OR15 no longer starts with its earlier text")
    for scenario, name, text in NEEDS:
        if text not in line:
            out.append("%s/%s: OR15 lacks %s" % (scenario, name, text))
    with open(doc, encoding="utf-8") as f:
        headings = [l.strip() for l in f if l.startswith("#")]
    n = headings.count("### Before a Claude Reviewer")
    if n != 1:
        out.append("S1262/heading: docs/model-routing.md holds the heading '### Before a Claude Reviewer' %d times" % n)
    elif not ("## Launching a role: `role-process.sh`" in headings
              and "### Permission profile" in headings
              and headings.index("## Launching a role: `role-process.sh`")
              < headings.index("### Before a Claude Reviewer")
              < headings.index("### Permission profile")):
        out.append("S1262/place: the heading is not in 'Launching a role' before 'Permission profile'")
    return out


if __name__ == "__main__":
    for p in problems(sys.argv[1], sys.argv[2]):
        print(p)
PY

R="$TEST_REPO_ROOT"
OR="$R/skills/role-contracts/ORCHESTRATOR.md"
DOC="$R/docs/model-routing.md"

p="$(python3 -I "$C" "$OR" "$DOC" 2>&1)" || fail "S1260 — the checker could not read the tree: $p"
if [ -n "$p" ]; then
  while IFS= read -r line; do fail "$line"; done <<<"$p"
fi

# Positive control: A127 D1's OR15 line and a doc with the heading in place pass.
cat > "$SANDBOX/or.md" <<'MD'
- OR15 Review round brief, artifacts: PR number/head SHA, diff command, issue, prior round's findings link/open `finding:` slugs, `finding-carryforward-gate.sh`. At Review start: QA artifact/comparison log; finding/resolution links if any. Before each Review dispatch, Claude or Codex Reviewer alike (the profile is not widened for these), run each yourself from a checkout at the PR head and put the result in the brief: `skills/pre-merge-review/model-record-gate.sh <pr>`, `classify-review-depth.sh <pr>`, `skills/pre-merge-review/scenario-gate.sh . <pr>`, `templates/check-pr-issue-link.sh <pr>`, `skills/pre-merge-review/issue-structure-gate.sh <pr>` (scripts under `$SPEC_DRIVEN_GUARDRAILS_DIR`), and `gh run view <run-id> --verbose` for each workflow run of that head. Per command: command as run, PR head SHA, exit code, all of stdout and stderr, also when it fails; never a summary. Only lines starting `warning: scenario-gate: #` may be left out, after the first 5, stated as `<n> lines left out`. Name each job still running or queued; no run for the head: say so. Claude Reviewer launched as a separate process: first do `$SPEC_DRIVEN_GUARDRAILS_DIR/docs/model-routing.md`, "Before a Claude Reviewer".
MD
printf '%s\n' '## Launching a role: `role-process.sh`' '### Before a Claude Reviewer' '### Permission profile' > "$SANDBOX/doc.md"
p="$(python3 -I "$C" "$SANDBOX/or.md" "$SANDBOX/doc.md" 2>&1)"
[ -z "$p" ] || fail "S1260/control — A127's OR15 line does not pass: $(printf '%s' "$p" | head -n 3 | tr '\n' '|')"

mutate() { # NAME WANT FILE OLD NEW: one replacement in a copy of the control, reported as WANT
  local out line
  cp "$SANDBOX/or.md" "$SANDBOX/m-or.md"
  cp "$SANDBOX/doc.md" "$SANDBOX/m-doc.md"
  python3 -I - "$SANDBOX/m-$3" "$4" "$5" <<'PY' || { fail "$1 — the plant failed"; return; }
import sys
p, old, new = sys.argv[1:4]
t = open(p, encoding="utf-8").read()
assert old in t, "the plant found nothing: " + old
open(p, "w", encoding="utf-8").write(t.replace(old, new, 1))
PY
  out="$(python3 -I "$C" "$SANDBOX/m-or.md" "$SANDBOX/m-doc.md" 2>&1)"
  line="$(grep -m1 -F -- "$2" <<<"$out")"
  if [ -n "$line" ]; then
    echo "CAUGHT: $1 -> $(printf '%s' "$line" | cut -c1-100)"
  else
    fail "$1 — not reported as '$2' (got: $(printf '%s' "$out" | head -n 2 | tr '\n' '|'))"
  fi
}

mutate claude-only S1260/both-runtimes or.md "Claude or Codex Reviewer alike" "Claude Reviewer"
mutate after-dispatch S1260/before-dispatch or.md "Before each Review dispatch" "After each Review dispatch"
mutate gate-dropped S1260/model-record-gate or.md '`skills/pre-merge-review/model-record-gate.sh <pr>`, ' ''
mutate depth-dropped S1260/classify-review-depth or.md '`classify-review-depth.sh <pr>`, ' ''
mutate scenario-gate-dropped S1260/scenario-gate or.md '`skills/pre-merge-review/scenario-gate.sh . <pr>`, ' ''
mutate link-gate-dropped S1260/pr-issue-link or.md '`templates/check-pr-issue-link.sh <pr>`, ' ''
mutate structure-gate-dropped S1260/issue-structure-gate or.md '`skills/pre-merge-review/issue-structure-gate.sh <pr>`' ''
mutate run-view-terse S1260/run-view or.md ' --verbose`' '`'
mutate old-text-lost S1260/kept-text or.md 'prior round' 'earlier round'
mutate or15-twice S1260/one-line or.md '- OR15 ' '- OR15 x
- OR15 '
mutate summary-allowed S1261/no-summary or.md "never a summary" "or a summary"
mutate success-only S1261/on-failure or.md "also when it fails" "when it passes"
mutate stderr-dropped S1261/both-streams or.md "all of stdout and stderr" "all of stdout"
mutate any-warning S1261/only-warning or.md 'warning: scenario-gate: #' 'warning:'
mutate count-dropped S1261/count or.md 'stated as `<n> lines left out`' 'silently'
mutate queued-dropped S1261/running-queued or.md "Name each job still running or queued" "Ignore running jobs"
mutate pointer-dropped S1262/pointer or.md '"Before a Claude Reviewer"' '"Launching a role"'
mutate heading-gone S1262/heading doc.md '### Before a Claude Reviewer' '### Other'
mutate heading-misplaced S1262/place doc.md '### Before a Claude Reviewer
### Permission profile' '### Permission profile
### Before a Claude Reviewer'

test_done

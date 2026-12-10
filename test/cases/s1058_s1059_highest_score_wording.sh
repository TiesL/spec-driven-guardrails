#!/usr/bin/env bash
# S1058-S1059 — no live "highest row" in the named paths, and both live statements of the D2-ii rule still give an author without `launch-effort` its model's highest score (#988 AC2, AC3).
# Covers: F87
#
# Issue #988 finding 2 (`highest-row-wording-left-in-lookup-header-and-role-contract`): "highest row" can be read as the
# topmost row of a model's entries (30 on S973's #953 fixture instead of 70). Seam: the two statements read as text, the
# S240/S980 family; not the awk in ms_lookup (S973 owns behaviour) and not the sentence's byte position (S591/S725/S849).
# S1058 runs the Reviewer's falsifying command as written. S1059 cuts out each statement and checks it states the rule in
# score terms without naming the Developer's exact words, so a deleted statement, a position reading or an echo-only check
# all fail; every rule has a mutation control that must turn it red.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

R="$TEST_REPO_ROOT"

# --- S1058 (AC2): the Reviewer's command prints nothing and exits 1.
s1058_grep() { (cd "$1" && grep -rn "highest row" lib skills WORKFLOW.md CHANGES.md README.md); }
out="$(s1058_grep "$R" 2>&1)"; status=$?
if [ "$status" -ne 1 ] || [ -n "$out" ]; then
  fail "S1058 — grep -rn \"highest row\" lib skills WORKFLOW.md CHANGES.md README.md must print nothing and exit 1; exit $status, output: $(printf '%s' "$out" | head -3 | cut -c1-160 | tr '\n' '|')"
fi
# Control: the same command over a planted tree finds a "highest row" in each named path and exits 0,
# and exits 1 on the clean planted tree, so a green above is not a command that cannot match.
ctl="$(mktemp -d "${TMPDIR:-/tmp}/s1058.XXXXXX")"
mkdir -p "$ctl/lib" "$ctl/skills/x"
: > "$ctl/lib/a.sh"; : > "$ctl/skills/x/SKILL.md"; : > "$ctl/WORKFLOW.md"; : > "$ctl/CHANGES.md"; : > "$ctl/README.md"
s1058_grep "$ctl" >/dev/null 2>&1; [ $? -eq 1 ] || fail "S1058/control — the command must exit 1 on a clean planted tree"
for f in lib/a.sh skills/x/SKILL.md WORKFLOW.md CHANGES.md README.md; do
  printf 'counts at its model%shighest row.\n' "'" > "$ctl/$f"
  hit="$(s1058_grep "$ctl" 2>/dev/null)"; st=$?
  { [ "$st" -eq 0 ] && grep -Fq "$f:1:" <<<"$hit"; } || fail "S1058/control — a planted \"highest row\" in $f escaped the command (exit $st)"
  : > "$ctl/$f"
done
/bin/rm -rf "$ctl"

# --- S1059 (AC3): each statement exists once and states the rule in score terms.
s1059="$(python3 -I - "$R" <<'PY'
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
SCORE = re.compile(r'highest[ -](numeric(al)? |table )?scor', re.I)
POSITION = re.compile(r'highest row|top(most|-most)? (row|entry|line)|first (row|entry|line|listed)|topmost', re.I)
AUTHOR = re.compile(r'author without (one|(a )?`?launch-effort`?)', re.I)


def sentences(flat):
    # Split after a full stop that ends a sentence; `.` inside a name (model-scores.sh) is followed by no space.
    return [s.strip() for s in re.split(r'(?<=\.)\s+', flat) if s.strip()]


def unit_lookup(text):
    """The ms_lookup header sentence about <effort-used> in lib/model-scores.sh."""
    header = []
    for line in text.splitlines()[1:]:
        if not line.startswith('#'):
            break
        header.append(re.sub(r'^#\s?', '', line).strip())
    flat = ' '.join(header)
    # The header has list items without full stops; start the unit at the <effort-used> item.
    units = [s for s in sentences(flat) if '<effort-used>' in s and AUTHOR.search(s)]
    return [s[s.rfind('<effort-used>', 0, AUTHOR.search(s).start()):] for s in units]


def unit_panel(text):
    """The sentence naming an author without `launch-effort` in the panel's model-floor paragraph."""
    m = re.search(r'^### Temporary-decision panel\n(.*?)^### ', text, re.S | re.M)
    if not m:
        return []
    p = re.search(r'^\*\*Independent brief and model floor\.\*\*\n(.*?)(?=^\*\*|\Z)', m.group(1), re.S | re.M)
    if not p:
        return []
    flat = ' '.join(line.strip() for line in p.group(1).splitlines())
    return [s for s in sentences(flat) if AUTHOR.search(s)]


def check(name, unit, text):
    units = unit(text)
    if len(units) != 1:
        return ['%s: expected exactly one statement of the rule, found %d' % (name, len(units))]
    s = units[0]
    errors = []
    if not SCORE.search(s):
        errors.append('%s: the statement does not give the rule as the highest score: %s' % (name, s))
    bad = POSITION.search(s)
    if bad:
        errors.append('%s: the statement can be read as a row position (%r): %s' % (name, bad.group(0), s))
    return errors


def mutants(text):
    """Controls built from the live text, so they bite on main and at the head alike."""
    rule = list(re.finditer(r"counts at its model's ([^.(\n]*?)(\s*\(D2-ii\))?\.", text))
    if len(rule) != 1:
        return []
    m = rule[0]

    def sub(new):
        return text[:m.start(1)] + new + text[m.end(1):]
    line_start = text.rfind('\n', 0, m.start()) + 1
    line_end = text.find('\n', m.end()) + 1
    return [('says highest row', sub('highest row')),
            ('says first row', sub('first row')),
            ('says highest score of its topmost row', sub('highest score of its topmost row')),
            ('names no score', sub('entry')),
            ('statement line deleted', text[:line_start] + text[line_end:])]


errors = []
for name, rel, unit in (('lib/model-scores.sh', 'lib/model-scores.sh', unit_lookup),
                        ('skills/role-contracts/SKILL.md', 'skills/role-contracts/SKILL.md', unit_panel)):
    text = (root / rel).read_text()
    errors += ['S1059 — ' + e for e in check(name, unit, text)]
    ms = mutants(text)
    if len(ms) != 5:
        errors.append('S1059/control — %s: the five mutation controls could not be built from the live text' % name)
    for label, mutant in ms:
        if not check(name, unit, mutant):
            errors.append('S1059/control — %s: mutant "%s" escaped the check' % (name, label))
for e in errors:
    print(e)
PY
)" || fail "S1059 — the statement checker did not run"
while IFS= read -r line; do
  [ -n "$line" ] && fail "$line"
done <<<"$s1059"

test_done

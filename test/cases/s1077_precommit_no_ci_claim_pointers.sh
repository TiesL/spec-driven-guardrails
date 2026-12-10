#!/usr/bin/env bash
# S1077 — the check-convention skill says whether a CI workflow runs the full ./check, and no pre-commit message names CHANGES.md (#979 AC3, AC6)
# Covers: F17
#
# Seam: the text of skills/check-convention/SKILL.md (the paragraph that defines `check-commit`)
# and of hooks/pre-commit, read as files. The behaviour of the messages is S144's; the bytes of
# the hook are S725's and S593's. This case holds the two ACs those do not name: AC6 (the one
# parenthesis of the skill, "no other line of the skill changes", pinned by the whole paragraph
# typed here, so the oracle does not depend on a revision that a squash merge can orphan) and
# AC3 (no message of any state of the hook, printed or not in a given run, names CHANGES.md,
# a file only the guardrails checkout has).
# Controls: the accepted paragraph with a clean hook reports nothing. The pre-fix parenthesis,
# the pre-fix parenthesis with the word "whether" added, the accepted parenthesis twice, an
# edit to a neighbouring line, and a hook that names CHANGES.md in any of its three messages
# are each reported. A mutation that applies to nothing fails the case.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

python3 -I - "$TEST_REPO_ROOT" <<'PY'
from pathlib import Path
import sys
root = Path(sys.argv[1])

OLD_LINE = '(one line says the full `./check` runs in CI). `adopt.sh` does not scaffold\n'
NEW_LINE = '(one line says whether a CI workflow runs the full `./check`). `adopt.sh` does not scaffold\n'
BEFORE = ('Optional third name: **`check-commit`** (an executable at the project\n'
          'root) — the fast, static subset of `check`, with no tests, run by\n'
          '`pre-commit` within 30 s. `check` stays the full gate, and CI calls only\n'
          '`check`. A static failure blocks the commit, a timeout lets it through with\n'
          'a warning, and a project without `check-commit` gets no commit-time check\n')
AFTER = ('it: that would turn an opt-in into a default. The `pre-commit` hook passes\n'
         'it no arguments, so what "static" means is the project\'s own business (see\n'
         '`CHANGES.md` `ci-commit-check`).\n')
ACCEPTED = BEFORE + NEW_LINE + AFTER

def skill_problems(text):
    out = []
    if text.count(ACCEPTED) != 1:
        out.append('AC6/paragraph: the check-commit paragraph is not the accepted one, exactly once')
    if OLD_LINE.split(' `adopt.sh`')[0] in text:
        out.append('AC6/old-parenthesis: the skill still says the full ./check runs in CI')
    if text.count('(one line says') != 1:
        out.append('AC6/parenthesis-count: expected exactly one "(one line says"')
    return out

def hook_problems(text):
    return ['AC3/CHANGES.md: hooks/pre-commit names CHANGES.md'] if 'CHANGES.md' in text else []

skill = (root / 'skills/check-convention/SKILL.md').read_text()
hook = (root / 'hooks/pre-commit').read_text()
errors = ['S1077/' + p for p in skill_problems(skill) + hook_problems(hook)]

# Controls, on text built here (never on the work tree).
# Build an accepted skill from the pinned paragraph itself so the controls do not depend on the tree.
paragraph_before = BEFORE + OLD_LINE + AFTER
skill_text = skill if ACCEPTED in skill else (skill.replace(paragraph_before, ACCEPTED, 1) if paragraph_before in skill else None)
if skill_text is None:
    errors.append('S1077/control: neither the accepted nor the pre-fix paragraph is in the skill')
else:
    assert not skill_problems(skill_text), 'S1077/control: accepted skill reported: ' + str(skill_problems(skill_text))
    mutants = {
        'old parenthesis': skill_text.replace(NEW_LINE, OLD_LINE, 1),
        'old parenthesis plus whether': skill_text.replace(NEW_LINE, NEW_LINE.replace('says whether a CI workflow runs the full `./check`', 'says whether the full `./check` runs in CI'), 1),
        'parenthesis twice': skill_text + '\n' + NEW_LINE,
        'neighbour line edited': skill_text.replace('a warning, and a project', 'a warning and a project', 1),
        'following line edited': skill_text.replace('it no arguments', 'it no argument', 1),
    }
    for label, mutant in mutants.items():
        if mutant == skill_text:
            errors.append('S1077/control: mutant applies to nothing: ' + label)
        elif not skill_problems(mutant):
            errors.append('S1077/control: mutant survived: ' + label)
        else:
            print('KILLED: S1077/skill/' + label)
clean = hook if 'CHANGES.md' not in hook else hook.replace('CHANGES.md ', '')
assert not hook_problems(clean), 'S1077/control: clean hook reported'
for label, marker in (('check-only line', 'no check-commit declared'),
                      ('budget warning', 'budget and was stopped'),
                      ('check-commit block', 'check-commit failed')):
    lines = clean.split('\n')
    idx = next((i for i, l in enumerate(lines) if marker in l), None)
    if idx is None:
        errors.append('S1077/control: no hook line holds "' + marker + '"')
        continue
    lines[idx] = lines[idx].replace(marker, marker + ' (see CHANGES.md)', 1)
    mutant = '\n'.join(lines)
    if not hook_problems(mutant):
        errors.append('S1077/control: hook mutant survived: ' + label)
    else:
        print('KILLED: S1077/hook/' + label)
for e in errors:
    print('FAIL: ' + e)
sys.exit(bool(errors))
PY
[ "$?" -eq 0 ] || fail "S1077 — the check-convention parenthesis or a pre-commit message is wrong (#979 AC3, AC6)"
test_done

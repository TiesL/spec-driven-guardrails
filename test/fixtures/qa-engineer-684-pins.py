"""#684 (A72 D1-D6, addendum 1 D8/D9): QA writes the test code for its scenarios.

Scoped loaded-contract pins in the S469 pattern: every obligation has an
independent compliant witness, and removing that one witness from an otherwise
compliant text must fail the pin (deletion control) before the loaded text is
inspected. These check instruction text, not live orchestration.

Usage: qa-engineer-684-pins.py <800|801|802|803|804|806>
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
ROLES = 'skills/role-contracts/SKILL.md'
ORCH = 'skills/role-contracts/ORCHESTRATOR.md'

# Expected bytes held as literals (no commit lookup, so a shallow clone can
# neither skip nor fail these: #809). Both are the bytes committed at
# 54665251ea0e2bb6710426fbd33a0f5425c74aec.
CARVE_OUT = ('Only under a valid `skip=Test` record (OR34), the Developer may append new\n'
             '`### <ID>` entries and scenario text for test files it adds in this work item;\n'
             'existing scenario text stays byte-identical. OR19 and the A49 conflict stop still apply.')
OR40_LINE = (
    "- OR40 Low-severity finding, fix in PR or defer, by `Fix cost` (`SKILL.md`). Tagged `trivial` "
    "and passes it: fixed in PR. Any other low, or tag absent or doubtful: deferred; no own "
    "`Disposition` → bundled in one issue per PR, filed after last round. Only `code` or `test` "
    "low can be trivial; `design` or `spec` low deferred. QA names red check on reviewed sha before "
    "Developer's trivial-fix commit, A28 route. Cap: one trivial-fix commit per PR, separate from "
    "blocking-fix commit. Delta re-review = fresh Reviewer round carrying every earlier slug; new "
    "low in delta round deferred, never fixed in PR. CI red on fix commit, or T1 or T2 fails after: "
    "revert, defer finding, fresh review of new HEAD, no second trivial fix. Out-of-scope finding "
    "keeps `Disposition`, scope-expansion rules: `Disposition` `issue` → own issue immediately, "
    "never bundled. Log: per finding, fixed or deferred, why.")
OR46_LITERAL = 'before each Review compare applicable QA artifact to that head'
# #1010, #1108 (A128 D2.3, D5 item 3): the command carries one fixed `^<main tip>` term and the log line a `main=<SHA>` field after `base=<SHA>`.
PROVENANCE_LOG = ('QA test provenance: command=<exact>; artifact=<URL>; head=<SHA>; base=<SHA>; main=<SHA>; '
                  'foreign=<SHAs or none>; result=match|different|unresolved')
COMMAND = 'git log --no-merges --format=%H <PR head> ^<applicable base> ^<main tip> -- <qa_tests paths>'


def section(text, name):
    match = re.search(r'^## ' + re.escape(name) + r'[ \t]*\n(.*?)(?=^## |\Z)', text, re.M | re.S)
    return match.group(1) if match else ''


def rule(text, number):
    match = re.search(r'^- ' + number + r'\b.*(?:\n +[^\n]+)*', text, re.M)
    return match.group() if match else ''


def paragraph(text, start):
    match = re.search(r'^' + re.escape(start) + r'.*?(?=\n\n|\Z)', text, re.M | re.S)
    return match.group() if match else ''


def scoped(path, scope):
    text = (ROOT / path).read_text()
    if scope.startswith('OR'):
        return rule(text, scope)
    if scope.startswith('**'):
        return paragraph(text, scope)
    return section(text, scope)


def flat(text):
    return re.sub(r'\s+', ' ', text.replace('`', ''))


def matches(pattern, text):
    return bool(re.search(pattern, flat(text), re.I))


ABBR = '**Abbreviated workflow.**'
SHARED = '**A design defect'

# number -> [(label, path, scope, regex, independent compliant witness)]
PINS = {
800: [
    ('qa-a4-scope', ROLES, 'QA',
     r'Write/action scope \(A4\):\*\* TEST-SCENARIOS\.md entries, the test code that claims them \(the case files and the fixtures those cases need, or the project.s equivalent\) and its own report',
     "**Write/action scope (A4):** TEST-SCENARIOS.md entries, the test code that claims them (the case files and the fixtures those cases need, or the project's equivalent) and its own report."),
    ('qa-no-app-code', ROLES, 'QA', r'\bno application code\b', 'It writes no application code.'),
    ('qa-own-commit', ROLES, 'QA',
     r'commits its scenario entries together with the case files whose header claims them, in its own commit',
     'QA commits its scenario entries together with the case files whose header claims them, in its own commit.'),
    ('qa-sync-passes', ROLES, 'QA',
     r'(scenario/file sync gate|check-scenario-file-sync\.sh) passes on that commit without the Developer touching either',
     'So the scenario/file sync gate passes on that commit without the Developer touching either.'),
    ('qa-runs-red', ROLES, 'QA', r'QA runs its own new or changed cases to show red',
     'QA runs its own new or changed cases to show red.'),
    ('developer-green', ROLES, 'QA', r'the Developer runs them to green',
     'Then the Developer runs them to green.'),
    ('ci-independent', ROLES, 'QA', r'CI re-runs them independently', 'CI re-runs them independently.'),
    ('evidence-red-proof', ROLES, 'QA', r'Evidence / gates it produces:\*\*[^*]*red-proof record',
     "**Evidence / gates it produces:** QA's red-proof record."),
],
801: [
    ('developer-a4', ROLES, 'Developer',
     r'Write/action scope \(A4\):\*\* application code, docs, and test code only in files that are not QA-authored',
     '**Write/action scope (A4):** application code, docs, and test code only in files that are not QA-authored.'),
    ('developer-exclusion', ROLES, 'Developer',
     r'exclude PRD\.md, ARCHITECTURE\.md and TEST-SCENARIOS\.md',
     'Developer-authored docs edits exclude PRD.md, ARCHITECTURE.md and TEST-SCENARIOS.md.'),
    ('qa-authored-definition', ROLES, 'Developer',
     r'QA-authored test files are every path that a QA commit listed in a QA report added or changed in this work item \(the report.s qa_tests line\)',
     "QA-authored test files are every path that a QA commit listed in a QA report added or changed in this work item (the report's qa_tests line)."),
    ('developer-makes-green', ROLES, 'Developer', r'Responsibilities:\*\*[^*]*make QA.s tests pass \(green\)',
     "**Responsibilities:** make QA's tests pass (green)."),
    ('internal-seam', ROLES, 'Developer', r'internal-seam tests stay the Developer.s only where no scenario claims them',
     "Internal-seam tests stay the Developer's only where no scenario claims them."),
    ('carve-out-test-files', ROLES, 'Developer', r'under that record the Developer also writes the test files it adds',
     'Under that record the Developer also writes the test files it adds.'),
    ('abbreviated-a4', ROLES, ABBR, r'Developer scope \(A4\)', 'per the Developer scope (A4)'),
    ('abbreviated-neither', ROLES, ABBR,
     r'valid skip=Test record, neither the QA artifact and comparison nor the QA test-file provenance check applies',
     'Under the valid skip=Test record, neither the QA artifact and comparison nor the QA test-file provenance check applies.'),
],
802: [
    ('red-own-cases', ROLES, 'QA', r'runs only its own new or changed cases \(OR48 \(1\)\)',
     'QA runs only its own new or changed cases (OR48 (1)).'),
    ('red-affected-only', ROLES, 'QA', r'affected cases only', 'Affected cases only.'),
    ('red-own-head', ROLES, 'QA', r'on its own committed head', 'It runs them on its own committed head.'),
    ('red-sha', ROLES, 'QA', r'records[^.]*full QA commit SHA', 'It records the full QA commit SHA.'),
    ('red-command', ROLES, 'QA', r'records[^.]*exact command', 'It records the exact command.'),
    ('red-exit', ROLES, 'QA', r'records[^.]*exit status', 'It records the exit status.'),
    ('red-line', ROLES, 'QA', r'records[^.]*failing assertion line, quoted, not a whole log',
     'It records the failing assertion line, quoted, not a whole log.'),
    ('right-red', ROLES, 'QA',
     r'red must be for the scenario.s reason, not a syntax error, a missing fixture or local drift',
     "The red must be for the scenario's reason, not a syntax error, a missing fixture or local drift."),
    ('other-red', ROLES, 'QA', r'red for another reason is not red proof', 'A red for another reason is not red proof.'),
    ('brief-names-cases', ROLES, 'QA',
     r'Developer brief names QA.s new cases among the affected checks',
     "The Developer brief names QA's new cases among the affected checks."),
    ('red-head-checkpoints', ROLES, 'QA', r'D6 fails on a red QA head and that head only checkpoints to WIP',
     'D6 fails on a red QA head and that head only checkpoints to WIP.'),
    ('or48-brief', ORCH, 'OR48', r'Brief names required checks', 'Brief names required checks.'),
],
804: [
    ('qa-commits-line', ROLES, 'QA',
     r'exactly one qa_commits: <full SHA>\[ <full SHA>\.\.\.\] line \(every QA commit of this work item that touches test files, the commits of superseded reports included\)',
     'Exactly one qa_commits: <full SHA>[ <full SHA>...] line (every QA commit of this work item that touches test files, the commits of superseded reports included).'),
    ('qa-tests-line', ROLES, 'QA', r'exactly one qa_tests: <path>\[, <path>\.\.\.\] line',
     'Exactly one qa_tests: <path>[, <path>...] line.'),
    ('outside-fence', ROLES, 'QA', r'outside the diff fence', 'Outside the diff fence.'),
    ('command', ROLES, 'QA scenario comparison', re.escape(COMMAND), COMMAND),
    # #1010 (A128 D2.3, D5 item 3; D205 D-A2 and D-A (a')): the two sentences after the command.
    ('applicable-base-invariant', ROLES, 'QA scenario comparison',
     r'<applicable base> is the SHA the scenario comparison used, never a commit of the branch itself',
     'The <applicable base> is the SHA the scenario comparison used, never a commit of the branch itself.'),
    ('main-tip-definition', ROLES, 'QA scenario comparison',
     r'<main tip> is the full SHA of origin/main after the fetch that confirmed the PR head, always in the command',
     'The <main tip> is the full SHA of origin/main after the fetch that confirmed the PR head, always in the command.'),
    ('read-only-head', ROLES, 'QA scenario comparison', r'run, read-only, on the confirmed PR head',
     'Run, read-only, on the confirmed PR head.'),
    ('match', ROLES, 'QA scenario comparison', r'Every printed SHA in qa_commits: match',
     'Every printed SHA in qa_commits: match.'),
    ('different', ROLES, 'QA scenario comparison',
     r'Any other printed SHA: different; block Review, one finding per such commit, routed by OR17',
     'Any other printed SHA: different; block Review, one finding per such commit, routed by OR17.'),
    ('unresolved', ROLES, 'QA scenario comparison',
     r'listed SHA that is not an ancestor of the head, or a missing, duplicate or malformed qa_commits/qa_tests line: unresolved; block Review, dispatch QA',
     'A listed SHA that is not an ancestor of the head, or a missing, duplicate or malformed qa_commits/qa_tests line: unresolved; block Review, dispatch QA.'),
    ('log-line', ROLES, 'QA scenario comparison', re.escape(PROVENANCE_LOG), PROVENANCE_LOG),
    ('identity-only', ROLES, 'QA scenario comparison', r'commit identity, not authorship or test quality',
     'It compares commit identity, not authorship or test quality.'),
    ('fidelity', ROLES, 'QA scenario comparison', r'test fidelity stays the Reviewer.s',
     "Test fidelity stays the Reviewer's."),
    ('merge-residual', ROLES, 'QA scenario comparison',
     r'merge commit.s own conflict resolution in a QA path is not listed[^.]*; the A49 conflict stop routes it to QA',
     "A merge commit's own conflict resolution in a QA path is not listed; the A49 conflict stop routes it to QA."),
    ('review-both', ROLES, 'QA scenario comparison',
     r'Review requires both a logged scenario match and a logged test provenance match, or the valid skip=Test not-applicable line',
     'Review requires both a logged scenario match and a logged test provenance match, or the valid skip=Test not-applicable line.'),
    ('or46-provenance', ORCH, 'OR46',
     re.escape(OR46_LITERAL) + r', then check QA test provenance \(SKILL\.md\)',
     OR46_LITERAL + ', then check QA test provenance (SKILL.md);'),
    ('or19-qa-test-conflict', ORCH, 'OR19', r'spec/scenario/QA-test conflict', 'spec/scenario/QA-test conflict'),
    ('or19-qa-test-bytes', ORCH, 'OR19', r'specs and QA tests byte-identical at detection',
     'specs and QA tests byte-identical at detection'),
],
806: [
    ('wrong-test-stop', ROLES, 'Developer', r'QA-authored test (you find|is) wrong[^.]*stop the affected change',
     'A QA-authored test you find wrong: stop the affected change.'),
    ('wrong-test-bytes', ROLES, 'Developer', r'keep QA.s test files byte-identical at detection',
     "Keep QA's test files byte-identical at detection."),
    ('wrong-test-a12', ROLES, 'Developer', r'attempted patch under A12', 'Save your attempted patch under A12.'),
    ('wrong-test-finding', ROLES, 'Developer', r'test-class finding[^.]*QA, Developer, fresh Reviewer',
     'Report a test-class finding, routed QA, Developer, fresh Reviewer.'),
    ('wrong-test-supersede', ROLES, 'Developer',
     r'QA fixes it in a new commit and a new report superseding the prior one, adding the new SHA to qa_commits',
     'QA fixes it in a new commit and a new report superseding the prior one, adding the new SHA to qa_commits.'),
    ('wrong-test-never', ROLES, 'Developer', r'never patch(es)? a QA test, not even to unblock',
     'Never patch a QA test, not even to unblock.'),
    ('shared-bytes', ROLES, SHARED,
     r'PRD\.md, ARCHITECTURE\.md, TEST-SCENARIOS\.md and QA.s test files byte-identical at detection',
     "Keep PRD.md, ARCHITECTURE.md, TEST-SCENARIOS.md and QA's test files byte-identical at detection."),
    ('or17-test-route', ORCH, 'OR17', r'test: QA, Developer, fresh Reviewer', 'test: QA, Developer, fresh Reviewer.'),
    ('or19-qa-test', ORCH, 'OR19', r'QA-test conflict: stop affected change', 'QA-test conflict: stop affected change'),
],
}

# Sentences that must be gone from a scope: restoring one fails the pin.
ABSENT = {
800: [('QA', 'does not execute tests itself'), ('QA', 'writes no test code'),
      ('QA', 'QA writes no test code'), ('QA', 'not a fresh execution step of its own')],
801: [('Developer', 'write the actual test code per'),
      ('Developer', 'application code, test code, and docs'),
      (ABBR, 'no QA artifact or comparison applies')],
}

# S803: delivered contract files, history files deliberately excluded.
S803_FILES = ['skills/role-contracts/SKILL.md', 'skills/role-contracts/ORCHESTRATOR.md',
              'skills/tdd-seams/SKILL.md', 'skills/write-spec/SKILL.md', 'policy/WORKFLOW.md',
              'PRD.md#F60']
S803_PHRASES = ['does not execute tests itself', 'writes no test code', 'QA gains no test-code scope',
                'not a fresh execution step of its own', "same principle as QA's entry",
                "QA's scope stay unchanged"]


def pin_controls(number, rows):
    for label, path, scope, pattern, witness in rows:
        assert matches(pattern, witness), 'broken positive control: ' + label
        assert not matches(pattern, ''), 'broken deletion control: ' + label
        compliant = '\n'.join(r[4] for r in rows if r[1:3] == (path, scope))
        assert matches(pattern, compliant), 'broken complete control: ' + label
        mutant = compliant.replace(witness, '', 1)
        assert not matches(pattern, mutant), 'obligation deletion escaped: ' + label
        assert not matches(pattern, 'Keep unrelated evidence.\nContinue other work.'), label


def check_pins(number):
    failures = []
    rows = PINS.get(number, [])
    pin_controls(number, rows)
    for label, path, scope, pattern, witness in rows:
        if not matches(pattern, scoped(path, scope)):
            failures.append(f'S{number}/{label}: {path} [{scope}] must say: {witness}')
    for scope, phrase in ABSENT.get(number, []):
        compliant = '\n'.join(r[4] for r in rows if r[2] == scope)
        assert phrase.lower() not in flat(compliant).lower(), 'witness holds absent phrase: ' + phrase
        assert phrase.lower() in flat(compliant + ' ' + phrase).lower(), 'restore control: ' + phrase
        if phrase.lower() in flat(scoped(ROLES, scope)).lower():
            failures.append(f'S{number}/absent: {ROLES} [{scope}] still says: {phrase}')
    return failures


def check_801_bytes():
    developer = scoped(ROLES, 'Developer')
    mutant = CARVE_OUT[:40] + chr(ord(CARVE_OUT[40]) ^ 1) + CARVE_OUT[41:]
    assert mutant not in CARVE_OUT and CARVE_OUT not in mutant, 'carve-out byte control'
    if developer.count(CARVE_OUT) != 1:
        return ['S801/carve-out-bytes: the skip=Test carve-out sentences differ from 5466525']
    return []


def check_803():
    def scan(texts):
        hits = []
        for name, text in texts.items():
            low = flat(text).lower()
            hits += [f'S803/{name}:{p}' for p in S803_PHRASES if p.lower() in low]
        return hits
    if not S803_PHRASES:
        return ['S803/empty-list']
    texts = {}
    for name in S803_FILES:
        path, _, part = name.partition('#')
        text = (ROOT / path).read_text()
        if part:
            match = re.search(r'^### ' + part + r'\b.*?(?=^### |^## |\Z)', text, re.M | re.S)
            assert match, 'S803: PRD section missing: ' + part
            text = match.group()
        texts[name] = text
    # Falsifier: the sentence restored to the QA section is caught; the same
    # sentence in a history file (not scanned) is not.
    planted = dict(texts)
    planted[S803_FILES[0]] = texts[S803_FILES[0]].replace(
        '\n## QA\n', '\n## QA\n\nQA writes no test code.\n', 1)
    assert planted[S803_FILES[0]] != texts[S803_FILES[0]], 'S803 control anchor'
    assert any(h.startswith('S803/' + S803_FILES[0]) for h in scan(planted)), 'S803 control survived'
    history = dict(texts, **{'ARCHITECTURE.md': ''})
    assert scan(history) == scan(texts), 'S803 history control'
    return scan(texts)


def check_804_core():
    failures = []
    orch = (ROOT / ORCH).read_text()
    or40 = [line for line in orch.splitlines() if line.startswith('- OR40 ')]
    mutant = OR40_LINE.replace('QA names red check', 'QA nameS red check', 1)
    assert mutant != OR40_LINE, 'OR40 byte control'
    if or40 != [OR40_LINE]:
        failures.append('S804/or40-bytes: the OR40 line differs from 5466525')
    or46 = rule(orch, 'OR46')
    inside = OR46_LITERAL.replace('artifact', 'artifact, then check QA test provenance,', 1)
    assert OR46_LITERAL not in inside, 'OR46 literal placement control'
    if OR46_LITERAL not in or46:
        failures.append('S804/or46-literal: OR46 must keep: ' + OR46_LITERAL)
    roles = (ROOT / ROLES).read_text()
    if "assert patch.count(b'diff --git ') == 1, 'only the scenario file is allowed'" not in roles:
        failures.append('S804/scenario-only: the comparison script must accept the scenario file only')
    if 'QA provenance: result=not-applicable; skip=<record URL>; head=<SHA>' not in or46:
        failures.append('S804/skip-test-line: OR46 not-applicable line changed')
    return failures


def main(number):
    if number == 803:
        failures = check_803()
    else:
        failures = check_pins(number)
        if number == 801:
            failures += check_801_bytes()
        if number == 804:
            failures += check_804_core()
    for failure in failures:
        print('FAIL: ' + failure)
    if not failures:
        print(f'PASS: S{number} pins and controls')
    return bool(failures)


if __name__ == '__main__':
    sys.exit(main(int(sys.argv[1])))

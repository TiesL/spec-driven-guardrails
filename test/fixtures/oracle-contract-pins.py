"""A49 text seam, not a claim that an agent obeyed the instructions.

Each obligation has an independent compliant witness. Removing that obligation
must be detected before inspecting loaded text (mutation controls).
"""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[2]
ROLES = 'skills/role-contracts/SKILL.md'
ORCH = 'skills/role-contracts/ORCHESTRATOR.md'


def section(text, name):
    match = re.search(r'^## ' + re.escape(name) + r'\s*\n(.*?)(?=^## |\Z)', text, re.M | re.S)
    return match.group(1) if match else ''


def rule(text, number):
    match = re.search(r'^- ' + number + r'\b.*(?:\n +[^\n]+)*', text, re.M)
    return match.group() if match else ''


# id, path, scope, regex, independently written compliant witness.
PINS = {
465: [
    ('qa-supersede', ROLES, 'QA', r'new.*report.*supersed.*retain.*(prior|earlier)', 'Each changed handoff gets a new linked report superseding and retaining prior reports.'),
    ('qa-resume', ROLES, 'QA', r'resum.*(applicable|selected).*artifact.*(missing|unreadable|unusable).*unresolved', 'Resume selects the applicable artifact; missing or unreadable evidence leaves handoff unresolved.'),
    ('brief-provenance', ORCH, 'OR15', r'QA artifact.*comparison.*(finding|resolution)', 'Add applicable QA artifact, comparison log and finding/resolution links.'),
    ('reviewer-provenance', ROLES, 'Reviewer / Lead Developer', r'(verif|check).*provenance.*(fidelity|test)', 'Verify scenario provenance and actual test fidelity.'),
    # #684 (A72 D1): QA's scope is its scenarios plus the test code that claims them (S800's witness).
    ('qa-scope', ROLES, 'QA', r'TEST-SCENARIOS\.md entries, the test code that claims them.*no application code', "QA writes TEST-SCENARIOS.md entries, the test code that claims them and its own report; no application code."),
],
466: [
    ('no-agent-compare', ORCH, 'OR46', r'\(c\) read.only git/gh and QA comparison;', '(c) read-only git/gh and QA comparison;'),
    ('no-agent-compare-head', ORCH, 'OR46', r'before each Review compare applicable QA artifact to that head', 'Before each Review compare applicable QA artifact to that head.'),
    ('compare-command', ROLES, '', r'git apply', 'Reconstruct with git apply outside the repository.'),
    ('compare-inputs', ROLES, '', r'repository identity.*(comment ID|report ID).*(head SHA|Developer head).*(base SHA|base)', 'Inputs: repository identity, selected comment ID, full head SHA and applicable base SHA.'),
    ('compare-reconstruct', ROLES, '', r'git show.*TEST-SCENARIOS\.md.*outside.*repositor.*(both|two).*hash', 'Read git show <base>:TEST-SCENARIOS.md; apply outside the repository and verify both hashes.'),
    ('compare-status', ROLES, '', r'0.*match.*1.*different.*2.*unusable.*only 0.*Review', 'Exit 0 match, 1 different, 2 unusable evidence; only 0 permits Review.'),
    ('compare-rebase', ROLES, '', r'merged.*main.*re.apply.*new base.*whole.*byte', 'If branch merged main, re-apply to the new base and compare the whole file byte for byte.'),
    ('compare-owner', ROLES, '', r'(each|every).*hunk.*finding.*owning.*new QA artifact.*matching comparison', 'Every differing hunk needs a finding and owning-role resolution, then a new QA artifact and matching comparison before Review.'),
    ('compare-log', ROLES, '', r'QA provenance: command=.*artifact=.*base=.*base_sha256=.*qa_sha256=.*head=.*committed_sha256=.*exit=.*result=match\|different\|unresolved.*findings=.*supersedes=', 'QA provenance: command=<invocation>; artifact=<URL>; base=<SHA>; base_sha256=<hash>; qa_sha256=<hash>; head=<SHA>; committed_sha256=<hash>; exit=<status>; result=match|different|unresolved; findings=<links or none>; supersedes=<URL or none>'),
    ('compare-unknown', ROLES, '', r'(unknown|unavailable).*identit.*unavailable|unknown.*unavailable', 'Unknown identities use unavailable.'),
    # #1010, #1108 (A128 D5 item 2). Each regex is anchored on the line-shape prefix `QA provenance: command=` or on the prose it
    # pins, so the comparison script's own print (original_base=, original_base_sha256=, ... in the same section) cannot satisfy it.
    # The witnesses carry no field after `base=` (head=, committed_sha256=, ...), so none of them satisfies `compare-log` either.
    ('compare-log-script-hash', ROLES, '', r'QA provenance: command=[^;]*; script_sha256=[^;]*; artifact=', 'QA provenance: command=<exact invocation>; script_sha256=<hash>; artifact=<comment URL>;'),
    ('compare-log-original', ROLES, '', r'QA provenance: command=[^;]*(?:; script_sha256=[^;]*)?; artifact=[^;]*; original_base=[^;]*; original_base_sha256=[^;]*; original_qa_sha256=[^;]*; base=', 'QA provenance: command=<exact invocation>; artifact=<comment URL>; original_base=<SHA>; original_base_sha256=<hash>; original_qa_sha256=<hash>; base=<SHA>;'),
    ('compare-script-hash-bytes', ROLES, '', r"script_sha256 is the SHA-256 of the script text of the fence above: the lines after the python3 - \.\.\. <<'PY' line and before the closing PY line, each with its newline\. Run the fence, or a file copy of exactly those bytes; a file copy with other bytes is unresolved", "script_sha256 is the SHA-256 of the script text of the fence above: the lines after the python3 - ... <<'PY' line and before the closing PY line, each with its newline. Run the fence, or a file copy of exactly those bytes; a file copy with other bytes is unresolved, not a match."),
    ('compare-log-retroactive', ROLES, '', r'These shapes apply to lines logged after this text reached main; earlier lines stay valid in the shape of their time', 'These shapes apply to lines logged after this text reached main; earlier lines stay valid in the shape of their time.'),
],
}


def matches(pattern, text):
    return bool(re.search(pattern, re.sub(r'\s+', ' ', text.replace('`', '')), re.I))


def check(number):
    failures = []
    for label, path, scope, pattern, witness in PINS[number]:
        assert matches(pattern, witness), 'broken positive control: ' + label
        assert not matches(pattern, ''), 'broken deletion control: ' + label
        # Remove exactly one obligation from an otherwise compliant contract.
        compliant = '\n'.join(row[4] for row in PINS[number]
                              if row[1:3] == (path, scope))
        assert matches(pattern, compliant), 'broken complete control: ' + label
        mutant = compliant.replace(witness, '', 1)
        assert not matches(pattern, mutant), 'obligation deletion escaped: ' + label
        # Add unrelated compliant text around a removed obligation: unrelated
        # requirements must never mask its absence.
        assert not matches(pattern, 'Keep unrelated evidence.\nContinue other work.'), label
        text = (ROOT / path).read_text()
        if scope.startswith('OR'):
            text = rule(text, scope)
        elif scope:
            text = section(text, scope)
        if not matches(pattern, text):
            failures.append(f'S{number}/{label}: {path} must say: {witness}')
    for failure in failures:
        print('FAIL: ' + failure)
    return bool(failures)


if __name__ == '__main__':
    sys.exit(check(int(sys.argv[1])))

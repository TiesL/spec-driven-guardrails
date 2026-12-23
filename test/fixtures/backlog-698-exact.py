"""QA's exact four-pair A78 freeze on the shared #706 table base, then the A80, A77, #735, #699, #988, A92, #1076, #1065 and #981 allowances in order."""
import json
from pathlib import Path
import runpy
import subprocess
root = Path(__file__).resolve().parents[2]
path = 'skills/role-contracts/SKILL.md'
pairs = json.loads((root / 'test/fixtures/backlog-698-substitutions.json').read_text())['changes']['skills/role-contracts/SKILL.md']
table = runpy.run_path(str(root / 'test/fixtures/wip-706-substitutions.py'))
base = json.loads((root / 'test/fixtures/wip-706-substitutions.json').read_text())['base']
# Provenance only: 7e82af9dccb80f3720b72ca012b0bd29c17e7749 was the release base.
assert subprocess.run(['git', 'merge-base', '--is-ancestor', base, 'HEAD'], cwd=root).returncode == 0, 'S849: table base must be an ancestor of HEAD'
original = subprocess.check_output(['git', 'show', base + ':' + path], cwd=root)
mr = runpy.run_path(str(root / 'test/fixtures/merge-risk-646.py'))
link2 = [pair for pair in mr['ROLE_CONTRACTS_SUBSTITUTIONS'] if mr['ROLE_CONTRACTS_LINK2'] in pair[1]]
assert len(link2) == 1, 'S849: exactly one Link 2 pair'


def apply_exact(data, substitutions):
    for old, new in substitutions:
        old, new = old.encode() if isinstance(old, str) else old, new.encode() if isinstance(new, str) else new
        assert data.count(old) == 1, 'S849: pair source must occur once'
        data = data.replace(old, new, 1)
    return data


source = apply_exact(apply_exact(original, table['compose'](path, 684)), link2)
expected_698 = apply_exact(apply_exact(original, table['compose'](path, 698)), link2)
assert apply_exact(source, pairs) == expected_698, 'S849: A78 pair chain differs from composed prefix'
# #807 / A80 (accepted 2026-12-01, issue 807 comment 7302162258): the one deferred-lows filing
# paragraph after the Disposition bullet, written out here so the pin does not trust the pair file.
a80 = json.loads((root / 'test/fixtures/backlog-807-substitutions.json').read_text())['changes']
assert list(a80) == [path] and len(a80[path]) == 1, 'S849: A80 allowance is exactly one pair on SKILL.md'
a80_old = 'A finding names the defect, its class and a falsifying check,'
a80_new = ('**Filing deferred lows.** The bundle issue OR40 files carries the label `deferred-lows` and is\n'
           'a sub-issue of the open epic for its theme. With no fitting theme it goes under the open epic\n'
           'labelled both `epic` and `deferred-lows`, which holds about 10 open issues at most. A bundle that\n'
           'sweeps deferred lows starts with a triage pass that closes lows made stale by later changes.\n\n'
           + a80_old)
assert a80[path] == [[a80_old, a80_new]], 'S849: A80 pair differs from the accepted paragraph'
expected = apply_exact(expected_698, a80[path])
assert apply_exact(apply_exact(original, table['compose'](path, 807)), link2) == expected, 'S849: A80 chain differs from composed prefix'
# #695 / A77 D4: keep the QA-scope insertion literal and independent of its pair file.
a77 = json.loads((root / 'test/fixtures/backlog-695-substitutions.json').read_text())['changes']
assert len(a77[path]) == 1, 'S849: A77 allowance is exactly one QA-scope pair'
a77_old = 'Developer touching either.\n'
a77_new = (a77_old + 'In that commit QA also deletes the `**Covered by:** pending (#<issue>)` line under each `PRD.md` heading its scenarios now cover, and nothing else in `PRD.md`.\n')
assert a77[path] == [[a77_old, a77_new]], 'S849: A77 pair differs from the accepted sentence'
expected_807 = expected
expected = apply_exact(expected_807, a77[path])
assert apply_exact(apply_exact(original, table['compose'](path, 695)), link2) == expected, 'S849: A77 chain differs from composed prefix'
# #735 / A97 addendum 2 (JSON) and addendum 4 finding 5: the one model-record sentence pair of the
# role-contracts skill, written out here (copied from addendum 2's JSON, never derived from the pair
# file) so the pin does not trust the pair file.
a735 = json.loads((root / 'test/fixtures/backlog-735-substitutions.json').read_text())['changes']
a735_old = 'pasted unchanged. No\neffort is recorded (TiesL/spec-driven-guardrails#424). If your\n'
a735_new = ('pasted unchanged. It carries\n'
            '`--launch-effort <label>` only when your launcher set that effort; never add it from your own\n'
            'guess. The line after the marker records the choice from your dispatch prompt: the floor, the\n'
            'floor score, the selected table entry (model and effort, or `unrecorded`), its score and the\n'
            'cost reason (`model-choice`). If your\n')
assert a735[path] == [[a735_old, a735_new]], 'S849: A97 addendum 2 pair differs from the accepted sentence pair'
expected_695 = expected
expected = apply_exact(expected_695, a735[path])
assert apply_exact(apply_exact(original, table['compose'](path, 735)), link2) == expected, 'S849: #735 chain differs from composed prefix'
# #699 / A97 addendum 6, sections 4 and 8: the one A54 D3 panel floor pair of the role-contracts
# skill, written out here (copied from addendum 6, section 4, never derived from the pair file)
# so the pin does not trust the pair file.
a699 = json.loads((root / 'test/fixtures/backlog-699-substitutions.json').read_text())['changes']
a699_old = ('Record every exact model and reasoning level, the Artificial Analysis Intelligence Index\n'
            'entry, score and date read for the author and each member.\n'
            "Each member's index score must be at least the author's; model names alone prove\n"
            'nothing.\n'
            'Missing author/model records, missing index entries, unknown variants, absent dates or\n'
            'weaker scores leave the panel unresolved: obtain evidence or escalate.\n'
            'Members may run bounded read-only local experiments within existing permissions; record\n'
            'command, inputs, result and limits.\n'
            'Refuse writes, network mutations and denied-action retries; the brief grants no new\n'
            'permissions.\n'
            '\n'
            'Index source: https://artificialanalysis.ai/evaluations/artificial-analysis-intelligence-index.\n'
            'Cite the exact entry and date read: this third-party snapshot changes; variants\n'
            'such as `gpt-6-1-sol-xhigh` are separate entries. Do not infer scores from names.\n')
a699_new = ('Record every exact model id, its `launch-effort` (or `unrecorded`) and its score in the\n'
            'tracked score table that `model-choice` names, looked up as `model-choice` states, for the\n'
            'author and each member.\n'
            "Each member's table score must be at least the author's (`>=`); a different model is not\n"
            "required here, because `model-choice`'s strictly-higher-and-different rule is for\n"
            "ordinary Review only. An author without `launch-effort` counts at its model's highest row.\n"
            'Missing author/model records, an unmapped id, a missing or ambiguous table entry, a\n'
            'member without `launch-effort` or a weaker score leave the panel unresolved: obtain\n'
            'evidence or escalate.\n'
            'Members may run bounded read-only local experiments within existing permissions; record\n'
            'command, inputs, result and limits.\n'
            'Refuse writes, network mutations and denied-action retries; the brief grants no new\n'
            'permissions.\n'
            '\n'
            'Cite the table rows used. Do not infer a score from a name, a neighbouring row or an\n'
            'external index.\n')
assert a699[path] == [[a699_old, a699_new]], 'S849: A97 addendum 6 pair differs from the stipulated panel text'
expected_735 = expected
expected = apply_exact(expected_735, a699[path])
assert apply_exact(apply_exact(original, table['compose'](path, 699)), link2) == expected, 'S849: #699 chain differs from composed prefix'
# #988 / D988-1 (issue 988 comment 7579483713, "yes, reword it"): the one panel sentence of the #699
# text reworded, highest row to highest numeric score, written out here (copied from issue 988's
# fixed phrase, never derived from the pair file) so the pin does not trust the pair file. a699_new
# above stays the #699 text as decided; this link carries the later rewording.
a988 = json.loads((root / 'test/fixtures/backlog-988-substitutions.json').read_text())['changes']
a988_old = "An author without `launch-effort` counts at its model's highest row."
a988_new = "An author without `launch-effort` counts at its model's highest numeric score."
assert list(a988) == [path] and a988[path] == [[a988_old, a988_new]], 'S849: #988 pair differs from the accepted D988-1 rewording'
assert a988_old in a699_new and a699_new.count(a988_old) == 1, 'S849: #988 source is not one sentence of the #699 text'
expected_699 = expected
expected = apply_exact(expected_699, a988[path])
assert apply_exact(apply_exact(original, table['compose'](path, 988)), link2) == expected, 'S849: #988 chain differs from composed prefix'
# #762 / A92 D4 (addendum 3): the read-restriction and literal-path paragraphs, one count-1 pair in
# Shared after the Finding-facts paragraph, applied last. Held in its own JSON, not learned from the file.
a762 = json.loads((root / 'test/fixtures/backlog-762-substitutions.json').read_text())['changes']
assert list(a762) == [path] and len(a762[path]) == 1, 'S849: A92 allowance is exactly one pair on SKILL.md'
expected_988 = expected
expected = apply_exact(expected_988, a762[path])
assert apply_exact(apply_exact(original, table['compose'](path, 762)), link2) == expected, 'S849: A92 chain differs from composed prefix'
# #1076 / A119 addendum 1 (E13 item 4, E14; D180 option (a), "180: 1"): the three SKILL.md wordings of D180, three count-1
# pairs between #762 and #1065, written out here (copied from E13's JSON and E14's bytes, never derived from the pair file
# or from the candidate) so the pin does not trust the pair file. The QA and Developer anchors lie inside the #684 and
# #706-base pairs' `new` and fold into them in the composed table; the A12 anchor enters as a pair of its own. #1076 registers
# before #1065 and #981 (A119 addendum 3 part 2, rule C1 of A108 addendum 10 amendment 2); #981 stays last. `compose` has no
# #1076 prefix (E13 item 2), so the composed cross-check of these pairs is the `compose(path, 1065)` one below, which runs
# through #1076 and #1065.
a1076 =json.loads((root / 'test/fixtures/backlog-1076-substitutions.json').read_text())['changes']
a1076_pairs = [
    ('equivalent) and its own report;',
     'equivalent) and its own report, and the integration branch merged into the shared WIP branch, as the profile permits;'),
    ('as the vehicle for the other three.',
     'as the vehicle for the other three; and the integration branch merged into the shared WIP branch, as the profile permits.'),
    ('nothing in scope can settle.',
     'nothing in scope can settle.\nA base merge that stops on a conflict stays in progress for the owning role to finish; no role\nis given `git merge --abort`.'),
]
assert a1076[path] == [list(pair) for pair in a1076_pairs], 'S849: #1076 pairs differ from the accepted D180 wordings (A119 addendum 1 E14)'
expected_762 = expected
expected_1076 = apply_exact(expected_762, a1076_pairs)
assert expected_1076.count(b'as the profile permits') == 2, 'S849: the two A4 clauses are not both in the #1076 text'
# #1065 / A108 addendum 10 (Decision 149): one pair, the whole "Temporary role resources" subsection replaced by the accepted
# text, applied after #762 and #1076's pairs and before #981 (the twelve M7 and seven addendum 9 pairs are retired with the text
# they edited). The #1076 pairs and this one lie in disjoint regions of SKILL.md (A119 addendum 3 part 2), each count-1.
# S1110 and S1111 pin and compose the literal text. The new text is checked against the accepted-text file, which is a verbatim
# copy of the maintainer-accepted card and is read here on its own, never from the pair file.
a1065 = json.loads((root / 'test/fixtures/backlog-1065-substitutions.json').read_text())['changes']
assert list(a1065) == [path] and len(a1065[path]) == 1, 'S849: #1065 allowance is exactly one pair on SKILL.md'
accepted_1065 = (root / 'test/fixtures/temporary-role-resources-149.txt').read_text()
assert a1065[path][0][1] + '\n' == accepted_1065, 'S849: the #1065 pair differs from the accepted text of Decision 149'
expected = apply_exact(expected_1076, a1065[path])
assert apply_exact(apply_exact(original, table['compose'](path, 1065)), link2) == expected, 'S849: #1076 and #1065 chain differs from composed prefix'
# Reverse control, computed from the allowance alone (it does not read the candidate): taking the new text out
# again gives back the state before #1065, which is the state after #1076's pairs.
reversed_1065 = expected
for old, new in reversed(a1065[path]):
    assert reversed_1065.count(new.encode()) == 1, 'S849: a #1065 text must occur once in the allowed file'
    reversed_1065 = reversed_1065.replace(new.encode(), old.encode(), 1)
assert reversed_1065 == expected_1076, 'S849: #1065 reverse control escaped'
# #981 / A93 addendum 1: the Shared D6 sentence carries D6's condition, one count-1 pair applied last. The
# sentence is written out here (copied from the addendum's proposal, never derived from the pair file), so the
# pin does not trust the pair file. A changed wording changes only a981_new here and `new` in the pair file.
a981 = json.loads((root / 'test/fixtures/backlog-981-substitutions.json').read_text())['changes']
a981_old = ('D6 requires a clean exact committed head, `./check --no-tests`, every affected case named in the brief, '
            'and current OR48(1) behavior evidence.')
a981_new = ("D6 requires a clean exact committed head, the project's static check (`./check --no-tests` where the "
            "project's own `./check` defines that mode, and `./check` whole otherwise; a project with no `./check` "
            "yet has none to run), every affected case named in the brief, and current OR48(1) behavior evidence.")
assert a981[path] == [[a981_old, a981_new]], 'S849: A93 addendum 1 pair differs from the accepted Shared sentence'
expected_1065 = expected
expected = apply_exact(expected_1065, a981[path])
assert apply_exact(apply_exact(original, table['compose'](path, 981)), link2) == expected, 'S849: #981 chain differs from composed prefix'
actual = (root / 'skills/role-contracts/SKILL.md').read_bytes()
assert actual == expected, 'S849: candidate differs from the A78, A80, A77, #735, #699, #988, A92, #1076, #1065 and #981 exact allowances'
assert expected_698 != expected_807 and expected_807 != expected_695 and expected_695 != expected_735 and expected_735 != expected_699 and expected_699 != expected_988, 'S849: paragraph, QA-scope, #735, #699 or #988 control escaped'
assert expected_695.replace(a80_new.encode(), a80_old.encode(), 1) == apply_exact(expected_698, a77[path]), 'S849: A80 reverse control escaped'
assert expected_695.replace(a77_new.encode(), a77_old.encode(), 1) == expected_807, 'S849: A77 reverse control escaped'
assert expected_735.replace(a735_new.encode(), a735_old.encode(), 1) == expected_695, 'S849: #735 reverse control escaped'
assert expected_699.replace(a699_new.encode(), a699_old.encode(), 1) == expected_735, 'S849: #699 reverse control escaped'
assert expected_988.replace(a988_new.encode(), a988_old.encode(), 1) == expected_699, 'S849: #988 reverse control escaped'
assert expected_699 != actual, 'S849: #988 omission control escaped'
assert expected_735 != actual, 'S849: #699 omission control escaped'
assert expected_695 != actual, 'S849: #735 omission control escaped'
assert expected_807 != actual, 'S849: A77 omission control escaped'
assert expected_988 != actual, 'S849: A92 omission control escaped'
assert expected_1065 != actual, 'S849: #981 omission control escaped'
assert expected_1076 != actual and expected_1076 != expected_1065, 'S849: #1065 omission control escaped'
assert expected_762 != actual and expected_762 != expected_1076, 'S849: #1076 omission control escaped'
assert expected_762.replace(a762[path][0][1].encode(), a762[path][0][0].encode(), 1) == expected_988, 'S849: A92 reverse control escaped'
assert actual.replace(a981_new.encode(), a981_old.encode(), 1) == expected_1065, 'S849: #981 reverse control escaped'
# #1076: leaving out any one of the three D180 pairs, then applying #1065's pair and #981's, is not the candidate; undoing the
# three in reverse order from the state after them gives the #762 state back, and each undo needs its new text exactly once.
for omitted in range(len(a1076_pairs)):
    partial = apply_exact(expected_762, [pair for n, pair in enumerate(a1076_pairs) if n != omitted])
    assert apply_exact(apply_exact(partial, a1065[path]), a981[path]) != actual, 'S849: #1076 pair %d omission control escaped' % (omitted + 1)
undone = expected_1076
for old, new in reversed(a1076_pairs):
    assert undone.count(new.encode()) == 1, 'S849: #1076 reverse control: the new text is not there exactly once: ' + new[:40]
    undone = undone.replace(new.encode(), old.encode(), 1)
assert undone == expected_762, 'S849: #1076 reverse control escaped'
for old, new in a1076_pairs:
    assert expected_1076.replace(new.encode(), old.encode(), 1) != expected_1076, 'S849: #1076 single-pair reverse control escaped'
assert expected_1076 + b'X' != expected_1076, 'S849: #1076 extra-byte control escaped'
for omitted in range(len(pairs)):
    mutant = source
    for index, (old, new) in enumerate(pairs):
        if index != omitted:
            mutant = mutant.replace(old.encode(), new.encode(), 1)
    assert mutant != expected, 'S849: omission control escaped'
for old, new in pairs:
    assert expected.replace(new.encode(), old.encode(), 1) != expected, 'S849: reverse control escaped'
assert expected + b'X' != expected, 'S849: extra-byte control escaped'
print('S849: four exact A78 substitutions plus A80, A77, #735, #699, #988, A92, #1076, #1065 and #981 pairs, all mutation controls passed')

"""QA-owned exact #706 allowances on top of existing historical freezes.

No candidate bytes are learned as expected output. Every pair is literal in the
adjacent JSON; counts must be one. Original freezes and historical bases remain.
"""
from pathlib import Path
import json

BASE_TABLE = json.loads(Path(__file__).with_suffix('.json').read_text())['changes']

# #724 is an exact extension of the historical #706 pairs, never a new hash
# learned from candidate bytes. Fold dependent pairs into the earlier literal
# replacement so existing per-pair omission controls still remove a whole pair.
# The two JSON tables retain both historical and sanctioned source bytes.
# #726 extends them the same way for skills/role-contracts/SKILL.md only (its
# own literal JSON; no broader than the Temporary role resources text).
AMENDMENTS_724 = json.loads(Path(__file__).with_name('backlog-724-substitutions.json').read_text())['changes']
AMENDMENTS_726 = json.loads(Path(__file__).with_name('backlog-726-substitutions.json').read_text())['changes']
# #782 sanctions the D2 sentence (records, follow-up lines, dispatch lines read
# only from the authenticated account's comments), one literal pair, same file.
AMENDMENTS_782 = json.loads(Path(__file__).with_name('backlog-782-substitutions.json').read_text())['changes']
# #787 (D1) sanctions two literal pairs in the same file: check 6 says a dispatch line
# proves a return only with the reported size, and one validation sentence follows the
# line-author sentence. Both fold into the #726 pair; nothing looser is allowed.
AMENDMENTS_787 = json.loads(Path(__file__).with_name('backlog-787-substitutions.json').read_text())['changes']
# #684 (A72 addendum 1 D7) sanctions its literal pairs for the four TABLE paths the same
# way; its one `fold_into_link2` pair is not loaded here (merge-risk-646.py folds it into
# the #767 Link 2 pair).
AMENDMENTS_684 = json.loads(Path(__file__).with_name('backlog-684-substitutions.json').read_text())['changes']
AMENDMENTS_698 = json.loads(Path(__file__).with_name('backlog-698-substitutions.json').read_text())['changes']
AMENDMENTS_695 = json.loads(Path(__file__).with_name('backlog-695-substitutions.json').read_text())['changes']
# D695-2's native hook pair is applied after this table by S593 and S725,
# retaining their separate whole-file pin controls; the QA-scope pair still folds.
AMENDMENTS_695 = {path: pairs for path, pairs in AMENDMENTS_695.items()
                  if path != 'hooks/pre-commit'}
AMENDMENTS_807 = json.loads(Path(__file__).with_name('backlog-807-substitutions.json').read_text())['changes']
AMENDMENTS_832 = json.loads(Path(__file__).with_name('backlog-832-substitutions.json').read_text())['changes']
# #735 (A97 addendum 1) sanctions its literal pairs: the OR28/OR29/OR31 text, the TSV rows,
# the role-contracts model-record sentence and the OR29 core pin. Literal JSON, never learned.
AMENDMENTS_735 = json.loads(Path(__file__).with_name('backlog-735-substitutions.json').read_text())['changes']
# #699 (A97 addendum 6, section 8): OR28/OR29, the A54 D3 panel text, the OB28 Given and the OR29 pin. Literal JSON.
AMENDMENTS_699 = json.loads(Path(__file__).with_name('backlog-699-substitutions.json').read_text())['changes']
# #953 (A97 addendum 7): only the approved OR22, OR28 and OR30 literals.
AMENDMENTS_953 = json.loads(Path(__file__).with_name('backlog-953-substitutions.json').read_text())['changes']
# #988 (D988-1): the #699 panel sentence reworded, highest row to highest numeric score. Literal JSON.
AMENDMENTS_988 = json.loads(Path(__file__).with_name('backlog-988-substitutions.json').read_text())['changes']
# #762 (A92 D4, addendum 3): the read-restriction and literal-path paragraphs in Shared, one literal pair.
AMENDMENTS_762 = json.loads(Path(__file__).with_name('backlog-762-substitutions.json').read_text())['changes']
# #1010, #1108 (A128 D2, D5 item 5; D205): the QA provenance line shape and its prose, and the QA test provenance command and log
# line, four literal pairs on SKILL.md only; directly after #762 and before #1076, #1065 and #981 (rule C1 of A108 addendum 10
# amendment 2: after #684, whose `new` holds the command's `old`; before #1076, #1065 and #981, which stays last).
AMENDMENTS_1010 = json.loads(Path(__file__).with_name('backlog-1010-substitutions.json').read_text())['changes']
# #1022 (A134 D9, D10; AC10): the QA and the Reviewer pointers to write-spec's "Which criteria get a test", two literal pairs on
# SKILL.md only; directly after #1010 and before #1047, #1131, #1076, #1065 and #981, which stays last. The QA pair's `old` lies in
# #684's `new` and folds into it; the Reviewer pair's `old` is in the baseline text; the regions are disjoint from every later link's,
# so the composed bytes are the same with the link directly before #1076 (S849's place control).
AMENDMENTS_1022 = json.loads(Path(__file__).with_name('backlog-1022-substitutions.json').read_text())['changes']
# #1169 (A146 Decision 1, addendum 1): the Reviewer security checklist, one literal pair on SKILL.md only; directly after
# #1022 and before #1047, #1131, #1076, #1065 and #981, which stays last. Its `old` is in the baseline text and in no other
# link's pair, so it enters as a pair of its own.
AMENDMENTS_1169 = json.loads(Path(__file__).with_name('backlog-1169-substitutions.json').read_text())['changes']
# #981 (A93 addendum 1): the Shared D6 sentence, OR46(e) and OR48(2) carry D6's condition and exception,
# the OR46 and OR48 covered_by cells name OB105 and OB106, and the scenario file gains both. Literal JSON.
AMENDMENTS_981 = json.loads(Path(__file__).with_name('backlog-981-substitutions.json').read_text())['changes']
# #1047 (A96 addendum 1, Decisions 6-7): the OR28 and OR39 literals; sits directly before #981, which stays last.
AMENDMENTS_1047 = json.loads(Path(__file__).with_name('backlog-1047-substitutions.json').read_text())['changes']
# #1065 (A108 addendum 10, Decision 149): the whole "Temporary role resources" subsection of SKILL.md replaced by the
# accepted text, one literal pair, accepted as worded; registers before #981, which stays last (A108 addendum 10 amendment 2).
AMENDMENTS_1065 = json.loads(Path(__file__).with_name('backlog-1065-substitutions.json').read_text())['changes']
# #1052 (A113 D11): OR49, its inventory row, OB107-OB112, OB11's Given and their Intended changes items.
AMENDMENTS_1052 = json.loads(Path(__file__).with_name('backlog-1052-substitutions.json').read_text())['changes']
# #1076 (A119 addendum 1): OR11 and the three SKILL.md clauses; registers before #1065 and #981, which stays last
# (A119 addendum 3 part 2: its SKILL.md regions are disjoint from #1065's and #1052's, so the place is fixed by C1(a) and C1(c)).
AMENDMENTS_1076 = json.loads(Path(__file__).with_name('backlog-1076-substitutions.json').read_text())['changes']
# #1131 (A127 D1): the OR15 sentence on the orchestrator-run gate results. Literal JSON; registers before #981, which
# stays last, and before #1076, so the pinned #1076/#1065/#1052/#981 neighbours keep their places.
AMENDMENTS_1131 = json.loads(Path(__file__).with_name('backlog-1131-substitutions.json').read_text())['changes']
AMENDMENT_CHAIN = ((724, AMENDMENTS_724), (726, AMENDMENTS_726),
                   (782, AMENDMENTS_782), (787, AMENDMENTS_787),
                   (684, AMENDMENTS_684), (698, AMENDMENTS_698),
                   (807, AMENDMENTS_807), (832, AMENDMENTS_832),
                   (695, AMENDMENTS_695), (735, AMENDMENTS_735),
                   (699, AMENDMENTS_699), (953, AMENDMENTS_953),
                   (988, AMENDMENTS_988),
                   (762, AMENDMENTS_762),
                   (1010, AMENDMENTS_1010),
                   (1022, AMENDMENTS_1022),
                   (1169, AMENDMENTS_1169),
                   (1047, AMENDMENTS_1047),
                   (1131, AMENDMENTS_1131),
                   (1076, AMENDMENTS_1076),
                   (1065, AMENDMENTS_1065),
                   (1052, AMENDMENTS_1052),
                   (981, AMENDMENTS_981))


def compose(path, through):
    """Return the literal pairs for a historical prefix, without altering TABLE."""
    # #1065 sits before #981 in the chain; S1050 pins the tail of the tuple on the next line verbatim, so
    # the prefix S849 composes through for #1065 is added after it.
    assert through in (684, 698, 807, 832, 695, 735, 699, 953, 988, 762, 981) + (1065,), 'unsupported #706 amendment prefix'
    pairs = [pair.copy() for pair in BASE_TABLE.get(path, [])]
    for number, amendments in AMENDMENT_CHAIN:
        for old, new in amendments.get(path, []):
            owners = [i for i, pair in enumerate(pairs) if old in pair[1]]
            if owners:
                assert len(owners) == 1, '724 amendment overlaps #706 replacements: '+path
                pair = pairs[owners[0]]
                assert pair[1].count(old) == 1, '724 amendment source not unique: '+path
                pair[1] = pair[1].replace(old, new, 1)
            else:
                pairs.append([old, new])
        if number == through:
            break
    return pairs


TABLE = {path: compose(path, 981) for path in
         set(BASE_TABLE).union(*(amendments for _, amendments in AMENDMENT_CHAIN))}


def apply(path, data):
    for old, new in TABLE.get(path, []):
        old, new = old.encode(), new.encode()
        if data.count(old) != 1:
            raise AssertionError('706 substitution source not unique: '+path+' '+repr(old[:60]))
        data = data.replace(old, new, 1)
    return data


def restore(path, data):
    for old, new in reversed(TABLE.get(path, [])):
        old, new = old.encode(), new.encode()
        if data.count(new) != 1:
            raise AssertionError('706 substitution missing/not unique: '+path+' '+repr(new[:60]))
        data = data.replace(new, old, 1)
    return data


def controls(path, baseline):
    expected = apply(path, baseline)
    assert restore(path, expected) == baseline
    for omitted in range(len(TABLE.get(path, []))):
        value = baseline
        for index, (old, new) in enumerate(TABLE[path]):
            if index != omitted:
                assert value.count(old.encode()) == 1
                value = value.replace(old.encode(), new.encode(), 1)
        assert value != expected, '706 omission escaped: '+path
    assert expected+b'\n' != expected, '706 extra-byte control'
    return expected


def protected_a_checks(root):
    """S627's A identity stays fixed; S548 alone sanctions the genuine stamp.

    Read the literal SNAPSHOTS assignment without running S548's test program.
    Core/scenario expectations come from A plus this table, never the candidate.
    """
    import ast
    import hashlib
    import subprocess

    base = '51178851a1f6fba76e87d046788339c02f874f03'
    table_base = json.loads(Path(__file__).with_suffix('.json').read_text())['base']
    stamp = 'test/behavior/orchestrator-diff.stamp'
    source = ast.parse((root/'test/fixtures/stage-selection-647.py').read_text())
    assignments = [ast.literal_eval(node.value) for node in source.body
                   if isinstance(node, ast.Assign)
                   and any(isinstance(t, ast.Name) and t.id == 'SNAPSHOTS'
                           for t in node.targets)]
    assert len(assignments) == 1, 'S627: S548 SNAPSHOTS must be unique'
    digest = assignments[0][stamp]
    assert len(digest) == 64 and all(c in '0123456789abcdef' for c in digest)
    errors = []
    paths = ('skills/role-contracts/ORCHESTRATOR.md',
             'test/behavior/orchestrator-scenarios.md',
             'test/fixtures/orchestrator-core-pins.tsv', stamp)
    for path in paths:
        before = subprocess.check_output(['git', '-C', str(root), 'show', base+':'+path])
        shared_base = subprocess.check_output(['git', '-C', str(root), 'show', table_base+':'+path])
        assert before == shared_base, 'S627: A differs from #706 historical base: '+path
        actual = (root/path).read_bytes()
        if path == stamp:
            accepts = lambda data: hashlib.sha256(data).hexdigest() == digest
            # This historical stamp is superseded only by S548's genuine-run pin.
            for label, data in (('historical stamp', before),
                                ('arbitrary stamp', b'forged #706 stamp\n'),
                                ('stamp extra byte', actual+b'\n')):
                assert not accepts(data), 'S627 control survived: '+label
                print('KILLED: S627/'+label)
        else:
            expected = controls(path, before)
            accepts = lambda data: data == expected
            assert accepts(expected), 'S627: reconstructed control failed: '+path
            for index in range(len(TABLE.get(path, []))):
                omitted = before
                for n, (old, new) in enumerate(TABLE[path]):
                    if n != index:
                        assert omitted.count(old.encode()) == 1
                        omitted = omitted.replace(old.encode(), new.encode(), 1)
                assert not accepts(omitted), 'S627 omitted pair survived: '+path
                print('KILLED: S627/'+path+' omitted pair '+str(index+1))
            assert not accepts(expected+b'\n'), 'S627 extra byte survived: '+path
            print('KILLED: S627/'+path+' extra byte')
        if not accepts(actual):
            errors.append('S627 — protected A plus exact #706 allowance mismatch: '+path)
    return errors

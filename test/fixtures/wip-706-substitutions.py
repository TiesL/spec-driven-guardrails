"""QA-owned exact allowances on top of the freeze's one base.

The base is one record, the adjacent JSON: the full SHA of the commit that carries a release tag, the tag, its date and
its provenance (A141 D1, #1028). Every freeze reader takes its base from BASE and BASE_RECORD below. No candidate bytes
are learned as expected output. Every pair is literal in a JSON next to this file; counts must be one. The chain below
holds only the links merged after the base commit. A restart at the next release empties it again, and what each
restart dropped is listed in test/fixtures/freeze-resets.md.
"""
from pathlib import Path
import json

BASE_RECORD = json.loads(Path(__file__).with_suffix('.json').read_text())
BASE = BASE_RECORD['base']
BASE_TABLE = BASE_RECORD['changes']

# A link merged after the base adds a pair file, one loader line like the one below and one entry of AMENDMENT_CHAIN,
# and nothing else (A141 D5; S1326 and S1327 guard it). A link registers after every earlier link whose paths it
# shares; links with disjoint paths are unordered.
# #1022 (A134 D9, D10; AC10): the QA and the Reviewer pointers to write-spec's "Which criteria get a test", two literal
# pairs on SKILL.md only; the first link after the v0.14.0 restart. Each `old` text occurs once in the base commit's
# SKILL.md, so neither folds into another pair.
AMENDMENTS_1022 = json.loads(Path(__file__).with_name('backlog-1022-substitutions.json').read_text())['changes']
# #1169 (A146 Decision 1, addendum 1; A142 addendum 4): the Reviewer security checklist, one literal pair on SKILL.md
# only; the second link after the v0.14.0 restart, registered after #1022 because both carry SKILL.md. Its `old` text
# occurs once in the base commit's SKILL.md and in no other pair, so it enters as a pair of its own.
AMENDMENTS_1169 = json.loads(Path(__file__).with_name('backlog-1169-substitutions.json').read_text())['changes']
# #1188 (A178 as amended by A179; D251): the temporary-decision panel by default, pairs on OR43, five places of
# SKILL.md, the inventory's OR43 row and the two behavior scenarios. Its paths share SKILL.md with #1022 and #1169, so it
# registers after them; no `old` text of it lies in their pairs.
AMENDMENTS_1188 = json.loads(Path(__file__).with_name('backlog-1188-substitutions.json').read_text())['changes']
AMENDMENT_CHAIN = ((1022, AMENDMENTS_1022), (1169, AMENDMENTS_1169), (1188, AMENDMENTS_1188))


def compose(path):
    """Return the literal pairs of the base table and the whole chain for a path, without altering TABLE."""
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
    return pairs


TABLE = {path: compose(path) for path in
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
    """S627's protected artifacts stay at the base; S548 alone sanctions the genuine stamp.

    Read the literal SNAPSHOTS assignment without running S548's test program.
    Core/scenario expectations come from the base plus this table, never the candidate.
    """
    import ast
    import hashlib
    import re
    import subprocess

    base = BASE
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
        actual = (root/path).read_bytes()
        if path == stamp:
            accepts = lambda data: hashlib.sha256(data).hexdigest() == digest
            # The base's own stamp is the genuine one, so the earlier-stamp control is derived from it: the same
            # line with its scenarios count lowered by one, which no genuine run of S548's pin produced.
            earlier = re.sub(rb'scenarios=([0-9]+)', lambda m: b'scenarios='+str(int(m.group(1))-1).encode(), before)
            assert earlier != before, 'S627: no scenarios count in the base stamp to derive an earlier stamp from'
            for label, data in (('earlier stamp', earlier),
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
            errors.append('S627 — protected base plus exact allowance mismatch: '+path)
    return errors

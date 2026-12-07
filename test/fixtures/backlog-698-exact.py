"""QA's exact four-pair A78 freeze on the shared #706 table base."""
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
# #762 / A92 D4 (addendum 3): the read-restriction and literal-path paragraphs, one count-1 pair in
# Shared after the Finding-facts paragraph, applied last. Held in its own JSON, not learned from the file.
a762 = json.loads((root / 'test/fixtures/backlog-762-substitutions.json').read_text())['changes']
assert list(a762) == [path] and len(a762[path]) == 1, 'S849: A92 allowance is exactly one pair on SKILL.md'
expected_695 = expected
expected = apply_exact(expected_695, a762[path])
assert apply_exact(apply_exact(original, table['compose'](path, 762)), link2) == expected, 'S849: A92 chain differs from composed prefix'
actual = (root / 'skills/role-contracts/SKILL.md').read_bytes()
assert actual == expected, 'S849: candidate differs from the A78, A80, A77 and A92 exact allowances'
expected_a762 = expected
expected = expected_695
assert expected_698 != expected_807 and expected_807 != expected, 'S849: paragraph or QA-scope control escaped'
assert expected.replace(a80_new.encode(), a80_old.encode(), 1) == apply_exact(expected_698, a77[path]), 'S849: A80 reverse control escaped'
assert expected.replace(a77_new.encode(), a77_old.encode(), 1) == expected_807, 'S849: A77 reverse control escaped'
assert expected_807 != actual, 'S849: A77 omission control escaped'
assert expected_695 != actual and expected_a762 == actual, 'S849: A92 omission control escaped'
assert actual.replace(a762[path][0][1].encode(), a762[path][0][0].encode(), 1) == expected_695, 'S849: A92 reverse control escaped'
assert actual + b'X' != expected_a762, 'S849: A92 extra-byte control escaped'
for omitted in range(len(pairs)):
    mutant = source
    for index, (old, new) in enumerate(pairs):
        if index != omitted:
            mutant = mutant.replace(old.encode(), new.encode(), 1)
    assert mutant != expected, 'S849: omission control escaped'
for old, new in pairs:
    assert expected.replace(new.encode(), old.encode(), 1) != expected, 'S849: reverse control escaped'
assert expected + b'X' != expected, 'S849: extra-byte control escaped'
print('S849: four exact A78 substitutions plus A80, A77 and A92 pairs, all mutation controls passed')

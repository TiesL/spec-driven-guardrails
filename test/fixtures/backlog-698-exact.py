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
expected = apply_exact(apply_exact(original, table['compose'](path, 698)), link2)
assert apply_exact(source, pairs) == expected, 'S849: A78 pair chain differs from composed prefix'
actual = (root / 'skills/role-contracts/SKILL.md').read_bytes()
assert actual == expected, 'S849: candidate differs from the four exact A78 substitutions'
for omitted in range(len(pairs)):
    mutant = source
    for index, (old, new) in enumerate(pairs):
        if index != omitted:
            mutant = mutant.replace(old.encode(), new.encode(), 1)
    assert mutant != expected, 'S849: omission control escaped'
for old, new in pairs:
    assert expected.replace(new.encode(), old.encode(), 1) != expected, 'S849: reverse control escaped'
assert expected + b'X' != expected, 'S849: extra-byte control escaped'
print('S849: four exact A78 substitutions and all mutation controls passed')

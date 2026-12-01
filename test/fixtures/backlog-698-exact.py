"""QA's exact four-pair A78 freeze on the recorded pre-change base."""
import json
from pathlib import Path
import subprocess
root = Path(__file__).resolve().parents[2]
pairs = json.loads((root / 'test/fixtures/backlog-698-substitutions.json').read_text())['changes']['skills/role-contracts/SKILL.md']
base = '7e82af9dccb80f3720b72ca012b0bd29c17e7749'
assert subprocess.run(['git', 'merge-base', '--is-ancestor', base, 'HEAD'], cwd=root).returncode == 0, 'S849: historical base must be an ancestor of HEAD'
source = subprocess.check_output(['git', 'show', base + ':skills/role-contracts/SKILL.md'], cwd=root)
expected = source
for old, new in pairs:
    old, new = old.encode(), new.encode()
    assert expected.count(old) == 1, 'S849: pair source must occur once'
    expected = expected.replace(old, new, 1)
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

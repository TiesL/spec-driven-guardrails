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
actual = (root / 'skills/role-contracts/SKILL.md').read_bytes()
assert actual == expected, 'S849: candidate differs from the four exact A78 substitutions plus the one A80 paragraph'
assert expected_698 != expected and actual != expected_698, 'S849: A80 paragraph control escaped'
assert expected.replace(a80_new.encode(), a80_old.encode(), 1) == expected_698, 'S849: A80 reverse control escaped'
for omitted in range(len(pairs)):
    mutant = source
    for index, (old, new) in enumerate(pairs):
        if index != omitted:
            mutant = mutant.replace(old.encode(), new.encode(), 1)
    assert mutant != expected, 'S849: omission control escaped'
for old, new in pairs:
    assert expected.replace(new.encode(), old.encode(), 1) != expected, 'S849: reverse control escaped'
assert expected + b'X' != expected, 'S849: extra-byte control escaped'
print('S849: four exact A78 substitutions plus the one A80 paragraph, all mutation controls passed')

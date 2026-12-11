#!/usr/bin/env bash
# S725, S808 — #706 freeze amendments are exact, omissions and extra bytes refuse.
# #784 D1/D2: #767's Link 2 role-contracts pair; hooks/git-guardrails pair-only.
# Covers: F19, F38, F60, F76
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 -I - "$TEST_REPO_ROOT" <<'PY'
from pathlib import Path
import json,runpy,subprocess,sys
root=Path(sys.argv[1]); a=runpy.run_path(str(root/'test/fixtures/wip-706-substitutions.py'))
table=json.loads((root/'test/fixtures/wip-706-substitutions.json').read_text())
table['changes']=a['TABLE']  # literal #706 pairs plus the exact #724 extension
duties=runpy.run_path(str(root/'test/fixtures/wip-promotion-706.py'))
duties['core_duty_controls']([new for old,new in table['changes']['skills/role-contracts/ORCHESTRATOR.md']])
# The historical base must be an ancestor of HEAD, so every full clone can
# resolve it (#750 QA: the #706 WIP pin 97a3a61 was squashed away).
if subprocess.run(['git','-C',str(root),'merge-base','--is-ancestor',table['base'],'HEAD'],
                  stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode != 0:
    print('FAIL: S725/base '+table['base']+' is not an ancestor of HEAD (unreachable in a fresh clone)')
    sys.exit(1)
errors=a['protected_a_checks'](root)
# #784 D1 (maintainer, reserved protection): #767's Link 2 QA-entry pair for
# skills/role-contracts/SKILL.md is applied after the shared TABLE pairs. It is
# imported from main's ROLE_CONTRACTS_SUBSTITUTIONS (one authority), not copied.
mr=runpy.run_path(str(root/'test/fixtures/merge-risk-646.py'))
link2=[pair for pair in mr['ROLE_CONTRACTS_SUBSTITUTIONS'] if mr['ROLE_CONTRACTS_LINK2'] in pair[1]]
assert len(link2)==1, 'S725/D1: exactly one Link 2 pair in ROLE_CONTRACTS_SUBSTITUTIONS'
# D695-2: the hook stays whole-file pinned. Its single literal arm follows
# the #706 WIP-branch pair and uses the same omission/wrong/extra controls.
hook695=json.loads((root/'test/fixtures/backlog-695-substitutions.json').read_text())['changes']['hooks/pre-commit']
assert len(hook695)==1, 'S725/D8: exactly one hook pair'
# #979 (A104 decision 3, maintainer decision 32): three more literal count-1 pairs for
# the hook, applied after the #695 pair; the hook stays whole-file pinned.
hook979=json.loads((root/'test/fixtures/backlog-979-substitutions.json').read_text())['changes']['hooks/pre-commit']
assert len(hook979)==3, 'S725/#979: exactly three hook pairs'
AFTER_TABLE={'skills/role-contracts/SKILL.md': link2,
             'hooks/pre-commit': [(old.encode(),new.encode()) for old,new in hook695+hook979]}
# #784 D2 (maintainer, reserved protection; extends A71 addendum 1 Q5 to S725):
# hooks/git-guardrails is not compared whole-file. Only #706's wip/* pair is
# asserted: new text exactly once, old text absent. S718 and S758-S764 guard
# its behaviour. Every other S725 path stays whole-file.
PAIR_ONLY={'hooks/git-guardrails'}
assert PAIR_ONLY <= set(table['changes']), 'S725/D2: pair-only path must carry #706 pairs'

def flip(data):
    pos=len(data)//2
    return data[:pos]+bytes([data[pos]^1])+data[pos+1:]

def apply_after(path,data):
    for old,new in AFTER_TABLE.get(path,()):
        assert data.count(old)==1, 'S725/D1 pair source not unique: '+path
        data=data.replace(old,new,1)
    return data

def pair_only_oracle(path):
    pairs=[(o.encode(),n.encode()) for o,n in table['changes'][path]]
    return lambda data: all(data.count(n)==1 and data.replace(n,b'').count(o)==0 for o,n in pairs)

for path in table['changes']:
    before=subprocess.check_output(['git','-C',str(root),'show',table['base']+':'+path])
    table_only=a['controls'](path,before)
    expected=apply_after(path,table_only)
    if path in PAIR_ONLY:
        accepts=pair_only_oracle(path)
        assert accepts(expected), 'S725/D2 control: base with #706 pair must pass: '+path
        print('PASS: S725/'+path+'/D2 pair-only control')
    else:
        accepts=lambda data, expected=expected: data == expected
    for old,new in AFTER_TABLE.get(path,()):
        for label,mutant in (('D1 omitted',table_only),
                             ('D1 wrong',expected.replace(new,flip(new),1)),
                             ('D1 extra byte',expected.replace(new,new+b'!',1))):
            assert mutant != expected and not accepts(mutant), 'S725/'+label+' pair survived: '+path
            print('KILLED: S725/'+path+'/'+label)
        # #979: omitting this one pair alone (every other pair kept) is refused too.
        mutant=expected.replace(new,old,1)
        assert mutant != expected and not accepts(mutant), 'S725/D1 this pair omitted survived: '+path
        print('KILLED: S725/'+path+'/D1 this pair omitted')
    for index,(old,new) in enumerate(table['changes'][path]):
        for label,replacement in (('omitted',old.encode()),('wrong',b'UNAUTHORIZED')):
            mutant=expected.replace(new.encode(),replacement,1)
            assert not accepts(mutant), 'S725/'+label+' pair survived: '+path
            print('KILLED: S725/'+path+'/'+label+' pair '+str(index+1))
    actual=(root/path).read_bytes()
    if path in PAIR_ONLY:
        for index,(old,new) in enumerate(table['changes'][path]):
            old,new=old.encode(),new.encode()
            for label,mutant in (('D2 omitted',actual.replace(new,old,1)),
                                 ('D2 wrong',actual.replace(new,b'UNAUTHORIZED',1)),
                                 ('D2 duplicated',actual+b'\n'+new+b'\n')):
                assert mutant != actual and not accepts(mutant), 'S725/'+label+' pair survived: '+path
                print('KILLED: S725/'+path+'/'+label+' pair '+str(index+1))
    else:
        assert not accepts(expected+b'\n'), 'S725/extra byte survived: '+path
        print('KILLED: S725/'+path+'/extra byte')
        if path == 'hooks/pre-commit':
            assert not accepts(flip(expected[:1])+expected[1:]), 'S725/D8 one byte elsewhere survived'
            print('KILLED: S725/hooks/pre-commit/D8 one byte elsewhere')
    if not accepts(actual):
        errors.append('S725/exact-allowance: '+path+' differs from the #706 sanctioned substitutions'
                      +(' (pair-only, D2)' if path in PAIR_ONLY else ''))
for e in errors: print('FAIL: '+e)
sys.exit(bool(errors))
PY
[ "$?" -eq 0 ] || fail "S725 — #706 exact changes not implemented"
test_done

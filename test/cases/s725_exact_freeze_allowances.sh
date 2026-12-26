#!/usr/bin/env bash
# S725, S808 — #706 freeze amendments are exact, omissions and extra bytes refuse.
# #784 D2: hooks/git-guardrails pair-only. #1028 (A141, A142): the base is the one record and the chain holds
# only the links merged after it, so the frozen bytes are the base commit's plus those links.
# Covers: F19, F38, F60, F76
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 -I - "$TEST_REPO_ROOT" <<'PY'
from pathlib import Path
import json,runpy,subprocess,sys
root=Path(sys.argv[1]); a=runpy.run_path(str(root/'test/fixtures/wip-706-substitutions.py'))
table=json.loads((root/'test/fixtures/wip-706-substitutions.json').read_text())
table['changes']=dict(a['TABLE'])  # the pairs of the links merged after the base; the record's own `changes` holds only the path set
duties=runpy.run_path(str(root/'test/fixtures/wip-promotion-706.py'))
# The duty controls take the base commit's own OR46 and OR48 lines: no pair of the chain carries them any more (A142 D6).
orchestrator=subprocess.check_output(['git','-C',str(root),'show',table['base']+':skills/role-contracts/ORCHESTRATOR.md']).decode()
duties['core_duty_controls']([line for line in orchestrator.splitlines() if line.startswith(('- OR46 ','- OR48 '))])
# The base commit must be an ancestor of HEAD, so every full clone can
# resolve it (#750 QA: the #706 WIP pin 97a3a61 was squashed away).
if subprocess.run(['git','-C',str(root),'merge-base','--is-ancestor',table['base'],'HEAD'],
                  stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode != 0:
    print('FAIL: S725/base '+table['base']+' is not an ancestor of HEAD (unreachable in a fresh clone)')
    sys.exit(1)
errors=a['protected_a_checks'](root)
# #784 D2 (maintainer, reserved protection; extends A71 addendum 1 Q5 to S725):
# hooks/git-guardrails is not compared whole-file. Only #706's wip/* pair is
# asserted: new text exactly once, old text absent. S718 and S758-S764 guard
# its behaviour. Every other S725 path stays whole-file. The pair is kept as the
# record's `pair_only` data, not as a link of the chain: dropping it would make
# this check accept anything (A141 D4, AC6).
PAIR_ONLY=set(table['pair_only'])
assert PAIR_ONLY <= set(table['changes']), 'S725/D2: pair-only path must be a path of the record'
for path in PAIR_ONLY:
    assert not table['changes'][path], 'S725/D2: a pair-only path carries no chain pair: '+path
    assert table['pair_only'][path], 'S725/D2: pair-only path must carry pairs: '+path
    table['changes'][path]=table['pair_only'][path]

def flip(data):
    pos=len(data)//2
    return data[:pos]+bytes([data[pos]^1])+data[pos+1:]

def pair_only_oracle(path):
    pairs=[(o.encode(),n.encode()) for o,n in table['changes'][path]]
    return lambda data: all(data.count(n)==1 and data.replace(n,b'').count(o)==0 for o,n in pairs)

for path in table['changes']:
    before=subprocess.check_output(['git','-C',str(root),'show',table['base']+':'+path])
    expected=a['controls'](path,before)
    if path in PAIR_ONLY:
        accepts=pair_only_oracle(path)
        assert accepts(expected), 'S725/D2 control: the base with the pair-only pair must pass: '+path
        print('PASS: S725/'+path+'/D2 pair-only control')
    else:
        accepts=lambda data, expected=expected: data == expected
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

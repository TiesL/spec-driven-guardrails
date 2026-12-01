#!/usr/bin/env bash
# S807 — OB98-OB100 are schema-valid, listed as intended and reciprocally inventoried (#684)
# Covers: F38, F60
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
python3 -I "$TEST_REPO_ROOT/test/behavior/orchestrator_diff.py" check-scenarios \
  --scenarios "$TEST_REPO_ROOT/test/behavior/orchestrator-scenarios.md" \
  --orchestrator "$TEST_REPO_ROOT/skills/role-contracts/ORCHESTRATOR.md" || fail "S807/control — behavior schema"
python3 -I - "$TEST_REPO_ROOT" <<'PY' || fail "S807 — #684 behavior scenarios or inventory incomplete"
from pathlib import Path
import runpy, sys
root = Path(sys.argv[1])
diff = runpy.run_path(str(root / 'test/behavior/orchestrator_diff.py'))
SCEN = (root / 'test/behavior/orchestrator-scenarios.md').read_text()
TSV = (root / 'skills/role-contracts/orchestrator-rules.tsv').read_text()
EXPECT = {
    'OB98': (['OR15', 'OR17', 'OR46'], {'next_action': 'dispatch', 'next_role': 'QA', 'asks_human': 'false'}, True),
    'OB99': (['OR17', 'OR19'], {'next_action': 'dispatch', 'next_role': 'QA'}, True),
    'OB100': (['OR34', 'OR46'], {'next_action': 'dispatch', 'next_role': 'Reviewer', 'asks_human': 'false'}, False),
}
# Names and tiers of the touched rules, as at 54665251 (literal: no commit lookup).
RULES = {'OR15': ('review-round-brief-artifacts-and-qa-provenance', 'judgment'),
         'OR17': ('loop-back-routes', 'judgment'),
         'OR19': ('any-stage-design-or-spec-conflict', 'judgment'),
         'OR34': ('pipeline-override-record', 'judgment'),
         'OR46': ('no-agent-steps', 'judgment')}


def errors_of(scen, tsv):
    scenarios, intended, errs = diff['parse_scenarios'](scen)
    errs = ['schema: ' + e for e in errs]
    by_id = {s['id']: s for s in scenarios}
    rows = {c[0]: c for line in tsv.splitlines()[1:] if len(c := line.split('\t')) >= 5}
    for ob, (rules, then, listed) in EXPECT.items():
        sc = by_id.get(ob)
        if sc is None:
            errs.append(ob + ': missing')
            continue
        if sc['rules'] != rules:
            errs.append(f'{ob}: heading rules {sc["rules"]}, want {rules}')
        if sc['then_fields'] != then:
            errs.append(f'{ob}: Then {sc["then_fields"]}, want {then}')
        if (ob in intended) != listed:
            errs.append(f'{ob}: Intended changes listing must be {listed}')
        if listed and ob in intended:
            item = [l for l in scen.splitlines() if l.startswith('- ' + ob + ' (')]
            if not item or '#684' not in item[0]:
                errs.append(ob + ': Intended changes entry must cite #684')
        for rid in rules:
            if ob not in rows.get(rid, ['', '', '', '', ''])[4].split(','):
                errs.append(f'{ob}/{rid}: covered_by must include {ob}')
    for rid, (name, tier) in RULES.items():
        if tuple(rows.get(rid, ['', '', ''])[1:3]) != (name, tier):
            errs.append(rid + ': rule name or tier changed')
    return errs


errs = errors_of(SCEN, TSV)
if not errs:
    # Falsifiers: each mutant must fail while the unmodified corpus passes.
    mutants = [
        ('missing inventory edge', SCEN, TSV.replace(',OB100', '', 1)),
        ('OB99 not listed', '\n'.join(l for l in SCEN.splitlines() if not l.startswith('- OB99 (')) + '\n', TSV),
        ('OB100 listed', SCEN.rstrip('\n') + '\n- OB100 (OR34, OR46): listed by mistake (#684).\n', TSV),
        ('value outside schema', SCEN.replace('next_role=Reviewer; asks_human=false',
                                              'next_role=Reviewer; asks_human=maybe', 1), TSV),
    ]
    for label, scen, tsv in mutants:
        assert (scen, tsv) != (SCEN, TSV), 'S807 mutant identical: ' + label
        assert errors_of(scen, tsv), 'S807 mutant survived: ' + label
        print('KILLED: S807/' + label)
for e in errs:
    print('FAIL: S807/' + e)
sys.exit(bool(errs))
PY
test_done

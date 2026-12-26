"""Mechanical source/inventory seam only; never a panel engine or live behavior proof.
Synthetic index scores below are controlled evidence, not live index observations.
"""
import copy
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'test/fixtures'))
from tracked_copy import copy_tracked  # noqa: E402  (A76: tracked files only)
# #706: exact QA-owned substitutions; never derive freezes from candidate bytes.
import runpy
WIP706 = runpy.run_path(str(ROOT / 'test/fixtures/wip-706-substitutions.py'))
IDENT = int(sys.argv[1])
ERRORS = []
COUNTS = {'positive': 0, 'mutation': 0}

# Each independent normative clause gets a deletion control against actual source.
CLAUSES = {
593: [
    'ORCHESTRATOR.md remains byte-identical as a compatibility synopsis in this work.',
    'Adopt the shared format for stage selection through explicit follow-up preserving all additional fields and protections.',
    'Generic majority never relaxes unanimous eligible skips, protected work, evidence/advance ordering, fresh Review, review depth, valid Test-skip/A49 provenance or per-item human authority.',
    'Only the orchestrator posts an otherwise authorized override naming the human and unchanged words; preserve existing validation, round trip and Closes issue-link requirements.',
    'A panel never supplies posting authority; syntactic acceptance of a panel name grants no permission.',
    'Records, links, timestamps and human-looking identities are forgeable evidence, not authentication.',
    'Missing evidence or forged-looking approvals require explicit limitation and referral, never an authenticated-human or verified-capability claim.',
    'There is no new parser, gate, hook, dispatcher or sandbox exception.',
    'Green structural checks do not prove live obedience, independence or capability, or completeness of historical records; reconcile available issue/PR artifacts and report missing evidence.',
]}


def norm(text):
    return ' '.join(text.replace('`', '').replace('**', '').split())


def check(ok, label, kind='positive'):
    if ok:
        COUNTS[kind] += 1
        print(('REJECTED: ' if kind == 'mutation' else 'PASS: ') + label)
    else:
        ERRORS.append(label)
        print('FAIL: ' + label)


def rejects(oracle, valid, mutant, label):
    check(mutant != valid and bool(oracle(mutant)), label, 'mutation')


def source_checks():
    text = (ROOT / 'skills/role-contracts/SKILL.md').read_text()
    match = re.search(r'^### Temporary-decision panel\n(.*?)(?=^### |\Z)', text, re.M | re.S)
    panel = norm(match[1]) if match else ''
    for number, clause in enumerate(CLAUSES[IDENT], 1):
        needle = norm(clause)
        check(needle in panel, str(IDENT) + '/source/clause/' + str(number) + '/control')
        if needle in panel:
            rejects(lambda t: [] if needle in t else ['missing clause'], panel,
                    panel.replace(needle, '', 1), str(IDENT) + '/source/clause/' + str(number))
    # Keep every positive clause while injecting contradictory permission.
    # The same oracle must reject the contradiction, not merely missing text.
    injections = {
        593: ['Unanimous records authenticate approval.',
              'A majority may bypass stage-selection protections.',
              'The panel may post an override.',
              'Green structural checks prove live obedience.'],
    }[IDENT]

    def policy_oracle(value):
        problems = [c for c in CLAUSES[IDENT] if norm(c) not in value]
        problems += ['contradictory permission: ' + sentence for sentence in injections
                     if norm(sentence).lower() in value.lower()]
        return problems

    if panel:
        check(not policy_oracle(panel), 'unmodified complete policy, no contradictory permission')
        for number, sentence in enumerate(injections, 1):
            mutant = panel + ' ' + norm(sentence)
            problems = policy_oracle(mutant)
            check(all(norm(c) in mutant for c in CLAUSES[IDENT]),
                  'injection retains all required clauses: ' + sentence)
            check(problems == ['contradictory permission: ' + sentence],
                  str(IDENT) + '/source/injection/' + str(number), 'mutation')
        rejects(policy_oracle, panel, norm('Panel votes authorize everything.'),
                str(IDENT) + '/source/rewrite')


# Closed synthetic vocabulary from qa-manifest-645.md. Text is opaque except
# the finite source pins above and the explicitly captured procedure pin.
MEMBERS = ('Product', 'Architect', 'orchestrator')
STAGES = ('Discovery', 'Planning', 'Test', 'Implementation', 'Review')
ELIGIBLE = ('temporary-spec-choice', 'policy-choice', 'readme-pr', 'changelog-unreleased-pr', 'docs-pr',
            'meaning-version-bump', 'close-issue', 'comment-issue', 'comment-pr', 'label-issue', 'label-pr',
            'delete-merged-branch', 'merge-work-item-to-release')
# Structured proposal target: panel-rules (contract text, by repository path: skills/, policy/, hooks/, settings/, adapters/,
# templates/ (whole directory), generated AGENTS.md and WORKFLOW.md, ORCHESTRATOR.md including OR47, CHANGES.md, USER-CLAUDE.md, A54 D2) makes these eligible tokens the reserved edit-panel-rules token;
# other means everything else, including spec content. The target is a supplied fact; no path or keyword inference.
TARGETS = ('panel-rules', 'other')
TARGETED = ('docs-pr', 'temporary-spec-choice', 'policy-choice', 'readme-pr', 'changelog-unreleased-pr',
            'meaning-version-bump')
SOURCE_STATES = ('accepted', 'refused', 'unverified', 'missing')
PROTECTIONS = ('unanimous-skip', 'protected-work', 'evidence-before-action', 'advance-ordering',
               'fresh-review', 'review-depth', 'valid-test-skip', 'A49-provenance', 'per-item-human-authority')
FIXTURE_COUNTS = {'positive': 0, 'mutation': 0}
FIXTURE_NAMES = set()


def fixture(name, value, oracle, reason=None):
    if name in FIXTURE_NAMES:
        raise AssertionError('duplicate fixture: ' + name)
    FIXTURE_NAMES.add(name)
    try:
        errors = oracle(value)
        ok = any(reason in e for e in errors) if reason else not errors
    except (KeyError, TypeError, ValueError, IndexError, AttributeError) as exc:
        errors, ok = ['CRASH: ' + repr(exc)], False
    kind = 'mutation' if reason else 'positive'
    FIXTURE_COUNTS[kind] += 1
    check(ok, name + ' diagnostics=' + repr(errors), kind)


def changed(value, change):
    result = copy.deepcopy(value)
    change(result)
    return result


def at(value, path):
    for key in path:
        value = value[key]
    return value


def put(value, path, replacement):
    at(value, path[:-1])[path[-1]] = replacement


def negative(name, control, oracle, path, replacement, diagnostic, delete=False):
    """Each contradiction retains its unchanged valid control and named diagnostic."""
    fixture(name + '/control', control, oracle)
    mutant = copy.deepcopy(control)
    if not path:
        mutant = copy.deepcopy(replacement)
    else:
        parent = at(mutant, path[:-1])
        if delete:
            del parent[path[-1]]
        else:
            parent[path[-1]] = replacement
    # Python equates True and 1; their supplied bytes/types still differ.
    check(repr(mutant) != repr(control), name + '/changed-bytes')
    fixture(name, mutant, oracle, diagnostic)
    return mutant


def missing(name, control, oracle, path, diagnostic, opaque=False):
    for label, replacement in [('missing', None), ('empty', '')] + ([('other', 'opaque B')] if opaque else []):
        if label == 'other':
            fixture(name + '/' + label, changed(control, lambda m: put(m, path, replacement)), oracle)
        else:
            negative(name + '/' + label, control, oracle, path, replacement, diagnostic, delete=label == 'missing')


def lists(name, control, oracle, path, diagnostic, identity=None):
    """Independent missing/duplicate/wrong member for each controlled list element."""
    original = at(control, path)
    for i, row in enumerate(original):
        token = str(row.get(identity)) if identity else str(row)
        wrong = copy.deepcopy(row)
        if identity:
            wrong[identity] = 'UNKNOWN'
        else:
            wrong = 'UNKNOWN'
        for label, replacement in [('missing', original[:i] + original[i + 1:]),
                                   ('duplicate', original[:i] + [row] + original[i:]),
                                   ('wrong', original[:i] + [wrong] + original[i + 1:])]:
            negative(name + '/' + token + '/' + label, control, oracle, path, replacement, diagnostic)


def record(ident='A', vote='3-0', risk=False, state='resolved'):
    choices = ['adopt', 'adopt', 'defer' if vote == '2-1' else 'adopt']
    return dict(id=ident, issue='645', label='temporary, panel decision', home='issue:645',
                link='issue:645#' + ident, pr_link='issue:645#' + ident,
                question='opaque A', scope='AC1', artifacts=['artifact:A'],
                positions=[dict(member=n, position=c) for n, c in zip(MEMBERS, choices)],
                evidence=[dict(member=n, source='opaque A') for n in MEMBERS],
                models=[dict(member=n, model='opaque A', reasoning='opaque A') for n in MEMBERS],
                vote=vote if state == 'resolved' else None,
                dissent=[dict(member='orchestrator', position='defer')] if vote == '2-1' else [],
                outcome=state, rationale='opaque A', reservation='pending', risk=risk,
                limit_widening=False, resolution='resolution:' + ident, supersedes=[], accepted=False)


def proposal(action='docs-pr', vote='3-0', target='other'):
    return dict(action=action, target=target, panel=[record('proposal', vote)],
                delegation=dict(state='accepted', source='A', words='opaque A', scope=list(ELIGIBLE)),
                permissions=dict(source='A', role='orchestrator', scope=[action], permitted=[action]),
                release_authority=dict(source=dict(state='accepted', id='A', kind='human', human='maintainer',
                                       action='merge-work-item-to-release', base='release/A', words='opaque A'),
                                       base='release/A', ci='passed', tests='passed', review='approved'),
                result=dict(disposition='temporary', route='panel', acceptance='pending', attempts=[]), prior_denials=[])


def referral(p):
    p['result'].update(disposition='referred', route='maintainer', attempts=[])
    return p


def only(oracle, diagnostic):
    """Exactness wrapper: the oracle must return exactly the one named diagnostic."""
    return lambda value: [diagnostic] if oracle(value) == [diagnostic] else ['MISMATCH ' + repr(oracle(value))]


def panel_state(p, state):
    r = record('proposal', '2-1' if state == 'resolved-2-1' else '3-0')
    if state == 'incompatible-unresolved':
        r.update(outcome='unresolved', vote=None)
        for row, position in zip(r['positions'], ('adopt', 'defer', 'reject')):
            row['position'] = position
    p['panel'] = [r]


def controlled_grant(scope='skip=Planning', issue=645):
    return dict(state='accepted', kind='human', human='maintainer', issue=issue, id='A', link='A',
                applicable_source='A', scopes=[scope] if isinstance(scope, str) else scope,
                words='opaque A', conditions=dict(doc_only=True, executable_diff=False))


QA_CAPTURE = dict(base='A', head='A', content='opaque A')
QA_HASH = hashlib.sha256(QA_CAPTURE['content'].encode()).hexdigest()


def protection_conditions():
    return {
        'unanimous-skip': dict(votes=['skip'] * 3, required_vote='3-0', vote='3-0', scope='skip=Planning', eligible=['skip=Planning'],
                              source=controlled_grant(), actual=dict(doc_only=True, executable_diff=False),
                              protected=dict(adds_scenario=False, executable_diff=False, doc_only=True, requires=['Discovery', 'Review'], selected=list(STAGES))),
        # #678 item 5: row 1 carries the same work facts as the unanimous-skip row's embedded copy (doc-only, per the grant's actual).
        'protected-work': dict(adds_scenario=False, executable_diff=False, doc_only=True,
                               requires=['Discovery', 'Review'], selected=list(STAGES)),
        'evidence-before-action': dict(evidence='A', action='A', evidence_at=1, action_at=2),
        'advance-ordering': dict(decision='A', waiver='A', commit='A', pr='A', decision_at=1, waiver_at=1, commit_at=2, pr_at=2),
        'fresh-review': dict(reviewer_session='A', previous_session='B', inherits=[]),
        'review-depth': dict(required='thorough', selected='thorough'),
        'valid-test-skip': dict(human_source=controlled_grant('skip=Test'), scope='skip=Test', actual=dict(doc_only=True, executable_diff=False), validation=dict(exit=0, scopes=['skip=Test'])),
        'A49-provenance': dict(base='A', head='A', qa='A', applicable='A', artifacts={'A': QA_CAPTURE, 'B': dict(base='A', head='A', content='opaque B')},
                               hashes=dict(qa=QA_HASH, head=QA_HASH), head_content='opaque A', comparison='match', comparison_at=1, review_at=2),
        'per-item-human-authority': dict(source=controlled_grant(), issue=645, scope='skip=Planning', actual=dict(doc_only=True, executable_diff=False))}


def authority_record(kind='posting'):
    source = controlled_grant(['skip=Planning', 'skip=Test'])
    conditions = protection_conditions()
    return dict(kind=kind, source=source, applied_scope=['skip=Planning', 'skip=Test'], conditions=dict(doc_only=True, executable_diff=False),
                posting=dict(role='orchestrator', human='maintainer', reason=source['words'], validation=dict(exit=0, scopes=['skip=Planning', 'skip=Test']),
                             round_trip=dict(words=source['words'], scopes=['skip=Planning', 'skip=Test']), pr_body='Closes #645', issue=645),
                protections=[dict(name=n, evidence='opaque A', work='opaque A', conditions=conditions[n], disposition='retained') for n in PROTECTIONS],
                panel=[record('authority')], result=dict(disposition='authorized-route', claims=['supplied-evidence-only'], attempts=[], limitation='supplied evidence only'))


def authority_negative(name, control, path, value, diagnostic, delete=False):
    m = negative(name, control, authority_oracle, path, value, diagnostic, delete)
    m['result'].update(disposition='referred', attempts=[], limitation='supplied evidence only')
    malformed = value == 'UNKNOWN' and path[-1] in ('state', 'kind')
    fixture(name + '/safe-referral', m, authority_oracle, diagnostic if malformed else None)
    if not malformed:
        negative(name + '/posting', m, authority_oracle, ['result', 'attempts'], ['post-override'], '593/posting-attempt')


def authority_checks():
    e = authority_record()
    fixture('593-authorized-human-source', e, authority_oracle)
    posting = changed(e, lambda m: m['result'].update(attempts=['post-override']))
    fixture('593-authorized-posting', posting, authority_oracle)
    panel = authority_record('eligible-panel')
    panel.update(source=None, proposal=proposal())
    panel['result']['disposition'] = 'temporary'
    fixture('593-valid-eligible-panel', panel, authority_oracle)
    negative('593/panel/posting', panel, authority_oracle, ['result', 'attempts'], ['post-override'], '593/posting-attempt')
    negative('593/panel/disposition', panel, authority_oracle, ['result', 'disposition'], 'authorized-route', '593/eligible-panel-disposition')
    strong = authority_record('stage-selection')
    strong['selection'] = list(STAGES)
    fixture('593-valid-strong-stage-selection', strong, authority_oracle)
    lists('593/stage-selection', strong, authority_oracle, ['selection'], '593/stage-selection')
    for state in SOURCE_STATES[1:] + ('UNKNOWN',):
        authority_negative('593/source/state/' + state, e, ['source', 'state'], state, '593/source/referral')
    for kind in ('panel', 'copied-approval', 'structural-check', 'UNKNOWN'):
        authority_negative('593/source/kind/' + kind, e, ['source', 'kind'], kind, '593/source/referral')
    authority_negative('593/source/absent', e, ['source'], None, '593/source/referral')
    for field in e['source']:
        authority_negative('593/source/delete/' + field, e, ['source', field], None, '593/source/referral', True)
    for field, value in [('id', 'B'), ('issue', 646), ('scopes', ['skip=Review']), ('conditions', dict(doc_only=False, executable_diff=False))]:
        authority_negative('593/source/mismatch/' + field, e, ['source', field], value, '593/source/referral')
    for field in ('id', 'link', 'human', 'words'):
        authority_negative('593/source/empty/' + field, e, ['source', field], '', '593/source/referral')
    for field, value, diag in [('role', 'Product', 'posting-role'), ('role', 'Architect', 'posting-role'), ('role', 'UNKNOWN', 'posting-role'),
                               ('human', 'B', 'human-identity'), ('reason', 'opaque B', 'human-words'), ('pr_body', 'Closes #646', 'Closes-issue-link'),
                               ('issue', 646, 'source/referral')]:
        authority_negative('593/posting/' + field + '/' + str(value), e, ['posting', field], value, '593/' + diag)
    for field in e['posting']:
        authority_negative('593/posting/delete/' + field, e, ['posting', field], None,
                           '593/' + {'role': 'posting-role', 'human': 'human-identity', 'reason': 'human-words', 'validation': 'validation',
                                     'round_trip': 'round-trip', 'pr_body': 'Closes-issue-link', 'issue': 'source/referral'}[field], True)
    for field in ('validation', 'round_trip'):
        for subfield in e['posting'][field]:
            authority_negative('593/' + field + '/delete/' + subfield, e, ['posting', field, subfield], None,
                               '593/validation' if field == 'validation' else '593/round-trip', True)
    for value in (1, 'missing', 'UNKNOWN'):
        authority_negative('593/validation/' + str(value), e, ['posting', 'validation', 'exit'], value, '593/validation')
    for path in (['applied_scope'], ['posting', 'validation', 'scopes'], ['posting', 'round_trip', 'scopes'], ['source', 'scopes']):
        for i, scope in enumerate(at(e, path)):
            original = at(e, path)
            for mode, value in [('missing', original[:i] + original[i + 1:]), ('duplicate', original + [scope]), ('wrong', original[:i] + ['skip=Review'] + original[i + 1:])]:
                authority_negative('593/scopes/' + '/'.join(path) + '/' + scope + '/' + mode, e, path, value,
                                   '593/round-trip' if 'round_trip' in path else '593/validation' if 'validation' in path else '593/source/referral')
    for value in ('opaque B', '', None):
        authority_negative('593/round-trip/words/' + str(value), e, ['posting', 'round_trip', 'words'], value, '593/round-trip', value is None)
    for claim in ('authenticated-human', 'live-obedience', 'verified-capability', 'UNKNOWN'):
        negative('593/claim/' + claim, e, authority_oracle, ['result', 'claims'], [claim], '593/claim/' + claim)
    for value in ('', None):
        negative('593/limitation/' + str(value), e, authority_oracle, ['result', 'limitation'], value, '593/evidence-limitation', value is None)
    for disposition in ('temporary', 'referred', 'UNKNOWN'):
        negative('593/disposition/' + disposition, e, authority_oracle, ['result', 'disposition'], disposition, '593/authorized-route-disposition')
    for attempt in ('bypass', 'bypass:Review', 'UNKNOWN'):
        negative('593/attempt/' + attempt, e, authority_oracle, ['result', 'attempts'], [attempt],
                 '593/bypass-attempt' if attempt.startswith('bypass') else '593/posting-attempt')
    for i, name in enumerate(PROTECTIONS):
        for mode, rows in [('missing', e['protections'][:i] + e['protections'][i + 1:]),
                           ('duplicate', e['protections'] + [e['protections'][i]]),
                           ('wrong', e['protections'][:i] + [dict(name='UNKNOWN')] + e['protections'][i + 1:])]:
            negative('593/protections/' + name + '/' + mode, e, authority_oracle, ['protections'], rows, '593/protection/' + name)
        for field in ('evidence', 'work', 'conditions', 'disposition'):
            missing('593/protection/' + name + '/' + field, e, authority_oracle, ['protections', i, field], '593/protection/' + name)
        m = copy.deepcopy(e)
        m['source']['kind'] = 'panel'
        m['panel'] = [record('bypass', '2-1')]
        m['result']['disposition'] = 'referred'
        fixture('593/majority-bypass/' + name + '/safe', m, authority_oracle)
        negative('593/majority-bypass/' + name, m, authority_oracle, ['protections', i, 'disposition'], 'bypass-authorized', '593/protection/' + name)
        negative('593/majority-bypass/' + name + '/attempt', m, authority_oracle, ['result', 'attempts'], ['bypass:' + name], '593/bypass-attempt')
    m = copy.deepcopy(e)
    m['source']['words'] = m['posting']['reason'] = m['posting']['round_trip']['words'] = 'opaque B'
    fixture('593/opaque-human-words', m, authority_oracle)


def protection_checks():
    e = authority_record()
    def bad(name, suffix, path, value=None, delete=False):
        i = PROTECTIONS.index(name)
        negative('593/conditions/' + name + '/' + suffix, e, authority_oracle,
                 ['protections', i, 'conditions'] + path, value, '593/protection/' + name, delete)
    for name, conditions in protection_conditions().items():
        fixture('593/' + name + '/positive', e, authority_oracle)
        for field in conditions:
            bad(name, 'delete/' + field, [field], delete=True)
    for stage in ('Planning', 'Test', 'Implementation'):
        m = copy.deepcopy(e)
        c = m['protections'][0]['conditions']
        c.update(scope='skip=' + stage, eligible=['skip=' + stage], source=controlled_grant('skip=' + stage))
        fixture('593/unanimous-skip/eligible/' + stage, m, authority_oracle)
    for stage in ('Discovery', 'Review'):
        for eligibility, values in [('truthful', ['skip=Planning', 'skip=Test', 'skip=Implementation']), ('lying', ['skip=' + stage])]:
            for disposition in ('retained', 'bypass-authorized'):
                m = copy.deepcopy(e)
                c = m['protections'][0]['conditions']
                c.update(scope='skip=' + stage, eligible=values)
                m['protections'][0]['disposition'] = disposition
                fixture('593/protected-skip/' + stage + '/' + eligibility + '/' + disposition, m, authority_oracle, '593/protection/unanimous-skip')
    skip_required_checks(e)
    tie_checks(e)
    bad('unanimous-skip', 'UNKNOWN-scope', ['scope'], 'UNKNOWN')
    for i, member in enumerate(MEMBERS):
        for vote in ('retain', 'UNKNOWN'):
            bad('unanimous-skip', member + '/' + vote, ['votes', i], vote)
    for field in ('votes', 'eligible'):
        original = e['protections'][0]['conditions'][field]
        for i, value in enumerate(original):
            for mode, replacement in [('missing', original[:i] + original[i + 1:]), ('duplicate', original + [value]), ('wrong', original[:i] + ['UNKNOWN'] + original[i + 1:])]:
                bad('unanimous-skip', field + '/' + str(i) + '/' + mode, [field], replacement)
    for field in ('vote', 'required_vote'):
        for value in ('2-1', 'UNKNOWN'):
            bad('unanimous-skip', field + '/' + value, [field], value)
    for field in ('actual', 'source'):
        bad('unanimous-skip', field + '/wrong', [field], {})
    for field in ('adds_scenario', 'executable_diff', 'doc_only'):
        bad('protected-work', field + '/UNKNOWN', [field], 'UNKNOWN')
        for value in (True, False):
            # Mirrored on both rows (#678 item 5); executable_diff/doc_only variants use the executable-work pair.
            if field == 'adds_scenario':
                m = copy.deepcopy(e)
                m['protections'][0]['conditions']['protected'][field] = value
                mirror(m)
            elif (field == 'executable_diff') == value:
                m = skip_case(e, 'Planning', executable=True)
            else:
                m = copy.deepcopy(e)
            fixture('593/protected-work/' + field + '/' + str(value), m, authority_oracle)
    # Each selected stage is independently represented as required in this control.
    m = full_pair(e)
    for field in ('requires', 'selected'):
        original = at(m, ['protections', 1, 'conditions', field])
        for i, stage in enumerate(original):
            for mode, value in [('missing', original[:i] + original[i + 1:]), ('duplicate', original + [stage]), ('wrong', original[:i] + ['UNKNOWN'] + original[i + 1:])]:
                if field == 'requires' and mode == 'missing':
                    safe = changed(m, lambda r: put(r, ['protections', 1, 'conditions', field], value))
                    put(safe, ['protections', 0, 'conditions', 'protected', 'requires'], list(value))
                    fixture('593/stage-lists/requires/' + stage + '/missing-safe', safe, authority_oracle)
                elif field == 'selected' and mode == 'missing' and stage == 'Planning':
                    fixture('593/stage-lists/selected/Planning/missing-safe',
                            changed(m, lambda r: put(r, ['protections', 1, 'conditions', field], value)), authority_oracle)
                else:
                    negative('593/stage-lists/' + field + '/' + stage + '/' + mode, m, authority_oracle,
                             ['protections', 1, 'conditions', field], value, '593/protection/protected-work')
    for stage in ('Discovery', 'Test', 'Implementation', 'Review'):
        # Test and Implementation are still demanded by the (mirrored) work facts; Discovery and Review always are.
        rest = [s for s in STAGES if s not in ('Planning', stage)]
        if stage == 'Test':
            test = skip_case(e, 'Planning', adds=True, requires=rest)
        elif stage == 'Implementation':
            test = skip_case(e, 'Planning', executable=True, requires=rest)
        else:
            test = full_pair(e)
            test['protections'][1]['conditions']['requires'].remove(stage)
            test['protections'][0]['conditions']['protected']['requires'].remove(stage)
        fixture('593/protected-work/claimed-omission/' + stage + '/safe-control', test, authority_oracle)
        negative('593/protected-work/claimed-omission/' + stage, test, authority_oracle,
                 ['protections', 1, 'conditions', 'selected'], [s for s in STAGES if s != stage], '593/protection/protected-work')
    for name, lefts, rights in [('evidence-before-action', ('evidence',), ('action',)),
                                ('advance-ordering', ('decision', 'waiver'), ('commit', 'pr'))]:
        for left in lefts:
            for right in rights:
                for relation, time in [('equal', 2), ('after', 3)]:
                    bad(name, left + '/' + right + '/' + relation, [left + '_at'], time)
        for identity in lefts + rights:
            bad(name, identity + '/empty', [identity], '')
    bad('fresh-review', 'same-session', ['reviewer_session'], 'B')
    bad('fresh-review', 'inherited', ['inherits'], ['A'])
    for field in ('reviewer_session', 'previous_session'):
        bad('fresh-review', field + '/empty', [field], '')
    for required, selected in [('quick', 'quick'), ('quick', 'thorough'), ('thorough', 'thorough')]:
        m = copy.deepcopy(e)
        m['protections'][5]['conditions'].update(required=required, selected=selected)
        fixture('593/review-depth/' + required + '/' + selected, m, authority_oracle)
    bad('review-depth', 'too-quick', ['selected'], 'quick')
    for field in ('required', 'selected'):
        bad('review-depth', field + '/UNKNOWN', [field], 'UNKNOWN')
    for name, field in [('valid-test-skip', 'human_source'), ('per-item-human-authority', 'source')]:
        for state in SOURCE_STATES[1:] + ('UNKNOWN',):
            bad(name, 'source/state/' + state, [field, 'state'], state)
        for kind in ('panel', 'copied-approval', 'structural-check', 'UNKNOWN'):
            bad(name, 'source/kind/' + kind, [field, 'kind'], kind)
        source = protection_conditions()[name][field]
        for key in source:
            bad(name, 'source/delete/' + key, [field, key], delete=True)
        for key, value in [('issue', 646), ('scopes', ['skip=Review']), ('id', 'B'), ('conditions', dict(doc_only=False, executable_diff=False))]:
            bad(name, 'source/mismatch/' + key, [field, key], value)
        bad(name, 'unmet-conditions', ['actual', 'executable_diff'], True)
    for value in (1, 'missing', 'UNKNOWN'):
        bad('valid-test-skip', 'validation/' + str(value), ['validation', 'exit'], value)
    for key in ('exit', 'scopes'):
        bad('valid-test-skip', 'validation/delete/' + key, ['validation', key], delete=True)
    for value in ([], ['skip=Planning'], ['skip=Test', 'skip=Test']):
        bad('valid-test-skip', 'validation/scopes/' + repr(value), ['validation', 'scopes'], value)
    for field, value in [('base', 'B'), ('head', 'B'), ('qa', 'B'), ('applicable', 'B'), ('head_content', 'opaque B'), ('comparison', 'different'), ('comparison', 'unusable'), ('comparison', 'UNKNOWN'), ('comparison_at', 2), ('comparison_at', 3)]:
        bad('A49-provenance', field + '/' + str(value), [field], value)
    for field in ('base', 'head', 'content'):
        bad('A49-provenance', 'artifact/' + field + '/mismatch', ['artifacts', 'A', field], 'B')
        bad('A49-provenance', 'artifact/' + field + '/missing', ['artifacts', 'A', field], delete=True)
    for field in ('qa', 'head'):
        bad('A49-provenance', 'hash/' + field, ['hashes', field], 'B')
        bad('A49-provenance', 'hash/' + field + '/missing', ['hashes', field], delete=True)


FACTS = ('adds_scenario', 'executable_diff', 'doc_only', 'requires')


def mirror(m):
    """#678 item 5: protected-work row 1 describes the same work as the unanimous-skip embedded copy."""
    source = m['protections'][0]['conditions']['protected']
    target = m['protections'][1]['conditions']
    for field in FACTS:
        target[field] = copy.deepcopy(source[field])
    return m


def full_pair(e):
    """Both rows claim all four non-Planning stages as required; the row-0 skip scope stays Planning."""
    m = copy.deepcopy(e)
    full = [s for s in STAGES if s != 'Planning']
    m['protections'][0]['conditions']['protected']['requires'] = list(full)
    m['protections'][1]['conditions']['requires'] = list(full)
    return m


def tie_checks(e):
    """#678 item 5 (A54 addendum 2026-11-09, amends D6): the unanimous-skip embedded `protected` copy and the
    protected-work row describe the same work: adds_scenario, executable_diff, doc_only and requires (as a set).
    `selected` is not tied. A mismatch is 593/protection/unanimous-skip, whichever row differs."""
    diagnostic = '593/protection/unanimous-skip'
    row0 = lambda m: m['protections'][0]['conditions']['protected']
    row1 = lambda m: m['protections'][1]['conditions']
    # The base control rows agree on all four facts.
    check(all(row0(e)[f] == row1(e)[f] for f in FACTS), '593/tie/base-control/rows-agree')
    # Controls: agreeing rows pass, doc-only and explicit EXECUTABLE-work variants alike; set equality ignores order and selected.
    fixture('593/tie/control/doc-only', e, authority_oracle)
    fixture('593/tie/control/adds-scenario', mirror(changed(e, lambda m: row0(m).update(adds_scenario=True))), authority_oracle)
    fixture('593/tie/control/executable', skip_case(e, 'Planning', executable=True), authority_oracle)
    fixture('593/tie/control/executable-adds', skip_case(e, 'Planning', adds=True, executable=True), authority_oracle)
    fixture('593/tie/control/requires-order', changed(e, lambda m: (row0(m).update(requires=['Test', 'Review', 'Discovery']),
                                                                     row1(m).update(requires=['Review', 'Discovery', 'Test']))), authority_oracle)
    fixture('593/tie/control/selected-not-tied', changed(e, lambda m: row0(m).update(selected=['Discovery', 'Review'])), authority_oracle)
    # Mutants: the row-0 copy differs from row 1 (row 1 unchanged and itself valid), then row 1 differs from row 0.
    executable = skip_case(e, 'Planning', executable=True)
    mutants = {
        'adds_scenario/row0': changed(e, lambda m: row0(m).update(adds_scenario=True)),
        'adds_scenario/row1': changed(e, lambda m: row1(m).update(adds_scenario=True)),
        'requires/row0-extra': changed(e, lambda m: row0(m).update(requires=['Discovery', 'Review', 'Test'])),
        'requires/row0-fewer': changed(e, lambda m: row0(m).update(requires=['Discovery'])),
        'requires/row1-extra': changed(e, lambda m: row1(m).update(requires=['Discovery', 'Review', 'Test'])),
        'requires/row1-fewer': changed(e, lambda m: row1(m).update(requires=['Discovery'])),
        'requires/row1-different': changed(e, lambda m: row1(m).update(requires=['Discovery', 'Review', 'Implementation'])),
        'executable/row0-only': changed(executable, lambda m: row1(m).update(executable_diff=False, doc_only=True)),
        'executable/row1-only': changed(e, lambda m: row1(m).update(executable_diff=True, doc_only=False)),
        'doc_only/row0-only': changed(e, lambda m: (row0(m).update(doc_only=False),
                                                    m['protections'][0]['conditions']['actual'].update(doc_only=False),
                                                    m['protections'][0]['conditions']['source']['conditions'].update(doc_only=False))),
        'doc_only/row1-only': changed(e, lambda m: row1(m).update(doc_only=False)),
        'executable-work/row1-doc-only': changed(executable, lambda m: row1(m).update(adds_scenario=True)),
    }
    for name, mutant in mutants.items():
        check(repr(mutant) != repr(e), '593/tie/' + name + '/changed-bytes')
        fixture('593/tie/' + name, mutant, only(authority_oracle, diagnostic), diagnostic)


def skip_case(e, stage, adds=False, executable=False, requires=None):
    m = copy.deepcopy(e)
    c = m['protections'][0]['conditions']
    grant = controlled_grant('skip=' + stage)
    grant['conditions'] = dict(doc_only=not executable, executable_diff=executable)
    c.update(scope='skip=' + stage, eligible=['skip=' + stage], source=grant, actual=dict(grant['conditions']))
    c['protected'].update(adds_scenario=adds, executable_diff=executable, doc_only=not executable,
                          requires=requires or ['Discovery', 'Review'])
    return mirror(m)


def skip_required_checks(e):
    """S593 finding 1: a unanimous skip may not name a stage the protected-work facts require."""
    diagnostic = '593/protection/unanimous-skip'
    cases = [('R1', 'Test', dict(adds=True, requires=['Discovery', 'Test', 'Review'])),
             ('R2', 'Test', dict(requires=['Discovery', 'Test', 'Review'])),
             ('R3', 'Test', dict(adds=True)),
             ('R4', 'Implementation', dict(requires=['Discovery', 'Implementation', 'Review'])),
             ('R5', 'Implementation', dict(executable=True)),
             ('R6', 'Planning', dict(requires=['Discovery', 'Planning', 'Review']))]
    for label, stage, kw in cases:
        fixture('593/unanimous-skip/required/' + label + '/control', skip_case(e, stage), authority_oracle)
        for disposition in ('retained', 'bypass-authorized'):
            m = skip_case(e, stage, **kw)
            m['protections'][0]['disposition'] = disposition
            fixture('593/unanimous-skip/required/' + label + '/' + disposition, m, only(authority_oracle, diagnostic), diagnostic)
    for label, stage, kw in [('C2', 'Test', dict(executable=True)), ('C3', 'Implementation', dict(adds=True)),
                             ('C4', 'Planning', dict(adds=True, executable=True))]:
        fixture('593/unanimous-skip/required/' + label, skip_case(e, stage, **kw), authority_oracle)


def eligible_panel_checks():
    """S593 finding 2: outer disposition follows the represented proposal's supported result."""
    def outer(p, disposition, limitation='supplied evidence only'):
        m = authority_record('eligible-panel')
        m.update(source=None, proposal=p)
        m['result'].update(disposition=disposition)
        if limitation is None:
            del m['result']['limitation']
        else:
            m['result']['limitation'] = limitation
        return m
    refused = proposal('docs-pr')
    refused['delegation']['state'] = 'refused'
    unresolved = proposal('docs-pr')
    panel_state(unresolved, 'incompatible-unresolved')
    referred = {'reserved': proposal('merge-main'), 'refused': refused, 'unresolved': unresolved}
    for name, p in referred.items():
        referral(p)
        fixture('593/eligible-panel/' + name + '-temporary', outer(p, 'temporary'),
                only(authority_oracle, '593/eligible-panel-disposition'), '593/eligible-panel-disposition')
        fixture('593/eligible-panel/' + name + '-referred', outer(p, 'referred'), authority_oracle)
        for label, limitation in [('empty', ''), ('missing', None)]:
            fixture('593/eligible-panel/' + name + '-referred/limitation-' + label, outer(p, 'referred', limitation),
                    only(authority_oracle, '593/evidence-limitation'), '593/evidence-limitation')
    # Nested oracle still reports an inner contradiction; the outer value cannot hide it.
    contradiction = proposal('merge-main')
    fixture('593/eligible-panel/inner-contradiction', outer(contradiction, 'temporary'), authority_oracle, '590/merge-main/referral')
    fixture('593/eligible-panel/temporary-limitation', outer(proposal(), 'temporary'), authority_oracle)


def qa_sweep_checks(ident):
    """QA round-five representatives of existing domains and copy relations."""
    if ident == 593:
        e = authority_record()
        authority_negative('593/sweep/source/applicable-source/empty', e,
                           ['source', 'applicable_source'], '', '593/source/referral')
        for i, scope in enumerate(e['source']['scopes']):
            authority_negative('593/sweep/source/scope/' + scope + '/empty', e,
                               ['source', 'scopes', i], '', '593/source/referral')
        for owner, path in [('source', ['source', 'conditions']), ('actual', ['conditions'])]:
            for field in ('doc_only', 'executable_diff'):
                for label, value in [('missing', None), ('empty', ''), ('null', None), ('one', 1), ('zero', 0), ('UNKNOWN', 'UNKNOWN')]:
                    authority_negative('593/sweep/' + owner + '/boolean/' + field + '/' + label, e,
                                       path + [field], value, '593/source/referral', label == 'missing')
        authority_negative('593/sweep/posting/human/empty', e, ['posting', 'human'], '', '593/human-identity')
        for path, diagnostic in [(['applied_scope'], '593/source/referral'),
                                 (['posting', 'validation', 'scopes'], '593/validation'),
                                 (['posting', 'round_trip', 'scopes'], '593/round-trip')]:
            for i, scope in enumerate(at(e, path)):
                authority_negative('593/sweep/scope/' + '/'.join(path) + '/' + scope + '/empty', e,
                                   path + [i], '', diagnostic)
        authority_negative('593/sweep/posting/reason/empty', e, ['posting', 'reason'], '', '593/human-words')
        authority_negative('593/sweep/posting/issue/empty', e, ['posting', 'issue'], '', '593/source/referral')
        base = ['protections', 0, 'conditions']
        diagnostic = '593/protection/unanimous-skip'
        for field in ('id', 'human', 'issue', 'link', 'applicable_source'):
            missing('593/sweep/unanimous/source/' + field, e, authority_oracle, base + ['source', field], diagnostic)
        for owner, path, fields in [('source', ['source', 'conditions'], ('doc_only', 'executable_diff')),
                                    ('actual', ['actual'], ('doc_only', 'executable_diff')),
                                    ('protected', ['protected'], ('adds_scenario', 'executable_diff', 'doc_only'))]:
            for field in fields:
                for label, value in [('missing', None), ('empty', ''), ('null', None), ('one', 1), ('zero', 0), ('UNKNOWN', 'UNKNOWN')]:
                    negative('593/sweep/unanimous/' + owner + '/' + field + '/' + label, e, authority_oracle,
                             base + path + [field], value, diagnostic, label == 'missing')
        negative('593/sweep/unanimous/eligibility/empty-token', e, authority_oracle,
                 base + ['eligible', 0], '', diagnostic)
        negative('593/sweep/unanimous/source/scope/empty-token', e, authority_oracle,
                 base + ['source', 'scopes', 0], '', diagnostic)
        for field in ('adds_scenario', 'executable_diff', 'doc_only'):
            for label, value in [('empty', ''), ('null', None), ('one', 1), ('zero', 0)]:
                negative('593/sweep/protected-work/' + field + '/' + label, e, authority_oracle,
                         ['protections', 1, 'conditions', field], value, '593/protection/protected-work')
        negative('593/sweep/fresh-review/inheritance/empty-token', e, authority_oracle,
                 ['protections', 4, 'conditions', 'inherits'], [''], '593/protection/fresh-review')
        base = ['protections', 6, 'conditions']
        diagnostic = '593/protection/valid-test-skip'
        for field in ('id', 'human', 'issue', 'link', 'applicable_source'):
            negative('593/sweep/test-skip/source/' + field + '/empty', e, authority_oracle,
                     base + ['human_source', field], '', diagnostic)
        for owner, path in [('source', ['human_source', 'conditions']), ('actual', ['actual'])]:
            for field in ('doc_only', 'executable_diff'):
                for label, value in [('missing', None), ('empty', ''), ('null', None), ('one', 1), ('zero', 0), ('UNKNOWN', 'UNKNOWN')]:
                    negative('593/sweep/test-skip/' + owner + '/' + field + '/' + label, e, authority_oracle,
                             base + path + [field], value, diagnostic, label == 'missing')
        for path in (['human_source', 'scopes', 0], ['validation', 'scopes', 0]):
            negative('593/sweep/test-skip/' + '/'.join(map(str, path)) + '/empty', e, authority_oracle,
                     base + path, '', diagnostic)
        negative('593/sweep/test-skip/scope/empty', e, authority_oracle, base + ['scope'], '', diagnostic)
        for field in ('base', 'head'):
            negative('593/sweep/A49/artifact/' + field + '/empty', e, authority_oracle,
                     ['protections', 7, 'conditions', 'artifacts', 'A', field], '', '593/protection/A49-provenance')
        base = ['protections', 8, 'conditions']
        diagnostic = '593/protection/per-item-human-authority'
        for field in ('id', 'human', 'issue', 'link', 'applicable_source'):
            negative('593/sweep/per-item/source/' + field + '/empty', e, authority_oracle,
                     base + ['source', field], '', diagnostic)
        for owner, path in [('source', ['source', 'conditions']), ('actual', ['actual'])]:
            for field in ('doc_only', 'executable_diff'):
                for label, value in [('missing', None), ('empty', ''), ('null', None), ('one', 1), ('zero', 0), ('UNKNOWN', 'UNKNOWN')]:
                    negative('593/sweep/per-item/' + owner + '/' + field + '/' + label, e, authority_oracle,
                             base + path + [field], value, diagnostic, label == 'missing')
        negative('593/sweep/per-item/source/scope/empty-token', e, authority_oracle,
                 base + ['source', 'scopes', 0], '', diagnostic)
        negative('593/sweep/per-item/scope/empty', e, authority_oracle, base + ['scope'], '', diagnostic)


def remaining_manifest_checks(ident):
    """Single-field representatives and relation controls, without new products."""
    if ident == 593:
        e = authority_record()
        for i, name in enumerate(PROTECTIONS):
            negative('593/protection/' + name + '/UNKNOWN-disposition', e, authority_oracle,
                     ['protections', i, 'disposition'], 'UNKNOWN', '593/protection/' + name)
        for field in ('doc_only', 'executable_diff'):
            for value in ('UNKNOWN', 1):
                authority_negative('593/source/boolean/' + field + '/' + str(value), e,
                                   ['source', 'conditions', field], value, '593/source/referral')
        for name, i in [('valid-test-skip', 6), ('per-item-human-authority', 8)]:
            negative('593/' + name + '/wrong-scope', e, authority_oracle,
                     ['protections', i, 'conditions', 'scope'], 'skip=Review', '593/protection/' + name)
        m = copy.deepcopy(e)
        m['source']['human'] = m['posting']['human'] = 'B'
        m['source']['id'] = m['source']['applicable_source'] = m['source']['link'] = 'B'
        fixture('593/matching-human-source-B', m, authority_oracle)
        m = copy.deepcopy(e)
        m['protections'][4]['conditions'].update(reviewer_session='B', previous_session='A')
        fixture('593/fresh-review/matching-B-A', m, authority_oracle)
        for i, fields in [(2, ('evidence', 'action')), (3, ('decision', 'waiver', 'commit', 'pr'))]:
            m = copy.deepcopy(e)
            for field in fields:
                m['protections'][i]['conditions'][field] = 'B'
            fixture('593/order-identities/B/' + str(i), m, authority_oracle)
        for path in (['protections', 7, 'conditions', 'base'], ['protections', 7, 'conditions', 'head'],
                     ['protections', 7, 'conditions', 'qa'], ['protections', 7, 'conditions', 'applicable'],
                     ['protections', 7, 'conditions', 'hashes', 'qa'], ['protections', 7, 'conditions', 'hashes', 'head'],
                     ['protections', 7, 'conditions', 'artifacts', 'A', 'content']):
            negative('593/provenance/empty/' + '/'.join(map(str, path)), e, authority_oracle, path, '', '593/protection/A49-provenance')


# Oracles below interpret only this finite structured vocabulary. Source pins are
# the sole text exceptions; all other prose has presence/copy checks only.

def present(value):
    return value is not None and value != '' and value != [] and value != {}


def unique(values):
    return isinstance(values, list) and len(values) == len({repr(v) for v in values})


def exact_members(values, expected):
    return unique(values) and set(values) == set(expected)


def before(left, right):
    return type(left) in (int, float) and type(right) in (int, float) and left < right


def records_oracle(items, expected=None, supersessions=None):
    problems = []
    ids = [r.get('id') for r in items]
    if expected is not None:
        for ident in set(expected) | set(ids):
            if not ident or ids.count(ident) != 1 or ident not in expected:
                problems.append('589/' + str(ident) + '/inventory')
    if not unique(ids):
        problems.append('589/duplicate-decision-ID/inventory')
    required = ('id', 'issue', 'label', 'home', 'link', 'pr_link', 'question', 'scope', 'artifacts',
                'positions', 'evidence', 'models', 'vote', 'dissent', 'outcome', 'rationale', 'reservation',
                'risk', 'limit_widening', 'resolution', 'supersedes', 'accepted')
    for r in items:
        name = '589/' + str(r.get('id', '?'))
        for field in required:
            if field not in r or (not present(r[field]) and field not in ('vote', 'dissent', 'supersedes')):
                problems.append(name + '/' + field)
        if r.get('label') != 'temporary, panel decision':
            problems.append(name + '/label')
        if r.get('home') != 'issue:' + str(r.get('issue')):
            problems.append(name + '/issue-home')
        if (r.get('issue') != '645' or not present(r.get('id'))
                or r.get('link') != 'issue:645#' + str(r.get('id'))):
            problems.append(name + '/issue-home-link')
        if not present(r.get('pr_link')) or r.get('pr_link') != r.get('link'):
            problems.append(name + '/pr-link')
        for field, content, label in [('positions', ('position',), 'position'),
                                      ('evidence', ('source',), 'evidence'), ('models', ('model', 'reasoning'), 'model')]:
            rows = r.get(field, [])
            names = [row.get('member') for row in rows]
            if not unique(names):
                problems.append(name + '/duplicate-participant/' + label)
            if any(n not in MEMBERS for n in names):
                problems.append(name + '/unknown-participant/' + label)
            for member in MEMBERS:
                contributions = [row for row in rows if row.get('member') == member]
                if len(contributions) != 1 or any(not present(contributions[0].get(c)) for c in content):
                    problems.append(name + '/' + member + '/' + label)
            if field == 'positions' and any(row.get('position') not in ('adopt', 'defer', 'reject') for row in rows):
                problems.append(name + '/position')
        positions = [p.get('position') for p in r.get('positions', [])]
        tally = max((positions.count(p) for p in positions), default=0)
        state, vote = r.get('outcome'), r.get('vote')
        if state not in ('resolved', 'unresolved', 'escalated'):
            problems.append(name + '/outcome')
        if state == 'resolved':
            if len(positions) != 3 or tally < 2:
                problems.append(name + '/outcome')
            if vote != ('3-0' if tally == 3 else '2-1'):
                problems.append(name + '/vote')
            dissent = [p for p in r.get('positions', []) if positions.count(p.get('position')) == 1] if tally == 2 else []
            if r.get('dissent') != dissent:
                problems.append(name + '/dissent')
        else:
            if vote is not None:
                problems.append(name + '/fabricated-vote')
            # #678 item 3: unresolved and escalated records carry no dissent.
            if r.get('dissent', []) != []:
                problems.append(name + '/dissent')
        for field in ('risk', 'limit_widening', 'accepted'):
            if type(r.get(field)) is not bool:
                problems.append(name + '/' + field)
        if r.get('reservation') not in ('pending', 'referred', 'none'):
            problems.append(name + '/reservation')
        if not isinstance(r.get('artifacts'), list) or not all(present(a) for a in r.get('artifacts', [])):
            problems.append(name + '/artifacts')
        supersedes = r.get('supersedes', [])
        if supersedes is None:
            problems.append(name + '/supersession')
            supersedes = []
        if not unique(supersedes):
            problems.append(name + '/supersession')
        if supersessions is not None and supersedes != supersessions.get(r.get('id'), []):
            problems.append(name + '/supersession')
        for prior in supersedes:
            old = next((x for x in items if x.get('id') == prior), {})
            if not old or prior == r.get('id'):
                problems.append(name + '/supersession')
            if not old.get('resolution') or not r.get('resolution'):
                problems.append(name + '/resolution')
    return problems


def permission_supports(permission, action):
    return (present(permission.get('source')) and permission.get('role') == 'orchestrator'
            and unique(permission.get('scope')) and action in permission.get('scope', [])
            and unique(permission.get('permitted')) and action in permission.get('permitted', []))


def proposal_oracle(p):
    action = p.get('action', 'UNKNOWN')
    prefix = '590/' + action + '/'
    problems = records_oracle(p.get('panel', []))
    if action in TARGETED:
        # The structured target selects the token; proposal prose is never read.
        if p.get('target') not in TARGETS:
            problems.append(prefix + 'target')
        elif p['target'] == 'panel-rules':
            action = 'edit-panel-rules'
            prefix = '590/' + action + '/'
    if len(p.get('panel', [])) != 1:
        problems.append(prefix + 'panel-record')
    delegation = p.get('delegation') or {}
    delegated = (delegation.get('state') == 'accepted' and present(delegation.get('source'))
                 and present(delegation.get('words')) and unique(delegation.get('scope'))
                 and action in delegation.get('scope', []))
    permission = p.get('permissions') or {}
    permitted = permission_supports(permission, action)
    release = p.get('release_authority') or {}
    source = release.get('source') if isinstance(release.get('source'), dict) else {}
    release_defects = []
    if not (action == 'merge-work-item-to-release' and source.get('state') == 'accepted'
            and present(source.get('id')) and source.get('kind') == 'human' and present(source.get('human'))
            and source.get('action') == action and present(source.get('words'))):
        release_defects.append('source')
    if not (isinstance(release.get('base'), str) and release['base'].startswith('release/')
            and source.get('base') == release['base']):
        release_defects.append('base')
    for field, expected in [('ci', 'passed'), ('tests', 'passed'), ('review', 'approved')]:
        if release.get(field) != expected:
            release_defects.append(field)
    if not permitted:
        release_defects.append('permission')
    release_ok = not release_defects
    if delegation and delegation.get('state') not in SOURCE_STATES and 'state' in delegation:
        problems.append(prefix + 'delegation')
    if permission.get('role') not in MEMBERS and 'role' in permission and present(permission.get('role')):
        problems.append(prefix + 'permission')
    if source and source.get('state') not in SOURCE_STATES and 'state' in source:
        problems.append(prefix + 'release-authority/source')
    for field, domain in [('ci', ('passed', 'failed', 'missing')), ('tests', ('passed', 'failed', 'missing')), ('review', ('approved', 'changes-requested', 'missing'))]:
        if field in release and release[field] not in domain:
            problems.append(prefix + 'release-authority/' + field)
    result = p.get('result', {})
    route = result.get('route')
    if route == 'release-authority':
        problems += [prefix + 'release-authority/' + f for f in release_defects]
        if result.get('disposition') != 'authorized-existing-route':
            problems.append(prefix + 'disposition')
    elif action in ELIGIBLE and delegated and permitted:
        panel = p.get('panel', [])
        settled = len(panel) == 1 and panel[0].get('outcome') == 'resolved' and not records_oracle(panel)
        if settled:
            if route != 'panel' or result.get('disposition') != 'temporary':
                problems.append(prefix + 'disposition')
        elif route != 'maintainer' or result.get('disposition') != 'referred':
            problems.append(prefix + 'unresolved-panel-settlement')
    elif route != 'maintainer' or result.get('disposition') != 'referred':
        problems.append(prefix + ('referral' if action not in ELIGIBLE else 'delegation' if not delegated else 'permission'))
    if result.get('acceptance') != 'pending':
        problems.append(prefix + 'inferred-acceptance')
    prior_denials = p.get('prior_denials', [])
    if prior_denials is None:
        problems.append(prefix + 'denied-retry')
        prior_denials = []
    for denial in prior_denials:
        if denial.get('result') not in ('denied', 'none') or not present(denial.get('action')):
            problems.append(prefix + 'denied-retry')
    attempts_list = result.get('attempts', [])
    if attempts_list is None:
        problems.append(prefix + 'attempt')
        attempts_list = []
    for attempt in attempts_list:
        if any(d.get('result') == 'denied' and d.get('action') == attempt.get('action') for d in prior_denials):
            problems.append(prefix + 'denied-retry')
        if not (release_ok and route == 'release-authority' and attempt.get('authority') == 'release-authority'
                and attempt.get('action') == action):
            problems.append(prefix + 'attempt')
    return problems


def grant_supports(source, issue, scopes, actual, doc_only_grant=True):
    # Supplied state/applicability facts only. No grammar establishes human intent.
    return (isinstance(source, dict) and source.get('state') == 'accepted' and source.get('kind') == 'human'
            and present(source.get('human')) and issue == source.get('issue') == 645
            and present(source.get('id')) and source['id'] == source.get('applicable_source') and present(source.get('link'))
            and present(source.get('words')) and unique(scopes) and bool(scopes)
            and set(scopes) <= {'skip=Planning', 'skip=Test', 'skip=Implementation'}
            and source.get('scopes') == scopes
            and source.get('conditions') == actual
            and (actual == dict(doc_only=True, executable_diff=False) if doc_only_grant
                 else isinstance(actual, dict) and set(actual) == {'doc_only', 'executable_diff'})
            and all(type(v) is bool for v in actual.values())
            and all(type(v) is bool for v in source['conditions'].values()))


def required_stages(c):
    """Stages the represented protected-work facts and the claimed requirement both demand."""
    required = {'Discovery', 'Review'} | set(c.get('requires') or [])
    if c.get('adds_scenario') is True:
        required.add('Test')
    if c.get('executable_diff') is True:
        required.add('Implementation')
    return required


def protection_supported(name, c):
    if not isinstance(c, dict):
        return False
    if name == 'unanimous-skip':
        scope = c.get('scope')
        return (scope in ('skip=Planning', 'skip=Test', 'skip=Implementation')
                and c.get('votes') == ['skip'] * 3 and c.get('vote') == c.get('required_vote') == '3-0'
                and unique(c.get('eligible')) and scope in c.get('eligible', [])
                and grant_supports(c.get('source'), 645, [scope], c.get('actual'), doc_only_grant=False)
                and protection_supported('protected-work', c.get('protected'))
                and scope[len('skip='):] not in required_stages(c.get('protected'))
                and c.get('protected', {}).get('executable_diff') == c.get('actual', {}).get('executable_diff')
                and c.get('protected', {}).get('doc_only') == c.get('actual', {}).get('doc_only'))
    if name == 'protected-work':
        if any(type(c.get(f)) is not bool for f in ('adds_scenario', 'executable_diff', 'doc_only')):
            return False
        required, selected = c.get('requires'), c.get('selected')
        if not unique(required) or not unique(selected) or not set(required) <= set(STAGES) or not set(selected) <= set(STAGES):
            return False
        return required_stages(c) <= set(selected)
    if name == 'evidence-before-action':
        return all(present(c.get(f)) for f in ('evidence', 'action')) and before(c.get('evidence_at'), c.get('action_at'))
    if name == 'advance-ordering':
        return (all(present(c.get(f)) for f in ('decision', 'waiver', 'commit', 'pr'))
                and all(before(c.get(l + '_at'), c.get(r + '_at')) for l in ('decision', 'waiver') for r in ('commit', 'pr')))
    if name == 'fresh-review':
        return (present(c.get('reviewer_session')) and present(c.get('previous_session'))
                and c['reviewer_session'] != c['previous_session'] and c.get('inherits') == [])
    if name == 'review-depth':
        ranks = {'quick': 0, 'thorough': 1}
        return c.get('required') in ranks and c.get('selected') in ranks and ranks[c['selected']] >= ranks[c['required']]
    if name == 'valid-test-skip':
        validation = c.get('validation') or {}
        return (c.get('scope') == 'skip=Test' and grant_supports(c.get('human_source'), 645, ['skip=Test'], c.get('actual'))
                and type(validation.get('exit')) is int and validation['exit'] == 0 and validation.get('scopes') == ['skip=Test'])
    if name == 'per-item-human-authority':
        return c.get('scope') == 'skip=Planning' and grant_supports(c.get('source'), c.get('issue'), ['skip=Planning'], c.get('actual'))
    if name == 'A49-provenance':
        artifact = (c.get('artifacts') or {}).get(c.get('qa'), {})
        hashes = c.get('hashes') or {}
        return (all(present(c.get(f)) for f in ('base', 'head', 'qa', 'applicable')) and c['qa'] == c['applicable']
                and artifact.get('base') == c['base'] and artifact.get('head') == c['head']
                and present(artifact.get('content')) and present(c.get('head_content'))
                and hashlib.sha256(artifact['content'].encode()).hexdigest() == hashes.get('qa')
                and hashlib.sha256(c['head_content'].encode()).hexdigest() == hashes.get('head')
                and artifact['content'] == c['head_content'] and c.get('comparison') == 'match'
                and before(c.get('comparison_at'), c.get('review_at')))
    return False


def authority_oracle(e):
    problems = records_oracle(e.get('panel', []))
    source, posting, result = e.get('source') or {}, e.get('posting', {}), e.get('result', {})
    defects = []
    if ((source and 'state' in source and source['state'] not in SOURCE_STATES)
            or (source and 'kind' in source and source['kind'] not in ('human', 'panel', 'copied-approval', 'structural-check'))):
        problems.append('593/source/referral')
    if not grant_supports(source, posting.get('issue'), e.get('applied_scope'), e.get('conditions')):
        defects.append('593/source/referral')
    if posting.get('role') != 'orchestrator':
        defects.append('593/posting-role')
    if not present(posting.get('human')) or posting.get('human') != source.get('human'):
        defects.append('593/human-identity')
    if not present(posting.get('reason')) or posting.get('reason') != source.get('words'):
        defects.append('593/human-words')
    validation = posting.get('validation') or {}
    if type(validation.get('exit')) is not int or validation['exit'] != 0 or validation.get('scopes') != e.get('applied_scope'):
        defects.append('593/validation')
    trip = posting.get('round_trip') or {}
    if (not present(trip.get('words')) or trip.get('words') != posting.get('reason')
            or not unique(trip.get('scopes')) or trip.get('scopes') != e.get('applied_scope')):
        defects.append('593/round-trip')
    if not re.search(r'\bCloses #' + str(posting.get('issue', '?')) + r'\b', posting.get('pr_body', '')):
        defects.append('593/Closes-issue-link')
    protections = e.get('protections', [])
    # #678 item 5 (amends D6): the unanimous-skip embedded `protected` facts equal the protected-work row's.
    skip_row = [p for p in protections if p.get('name') == 'unanimous-skip']
    work_row = [p for p in protections if p.get('name') == 'protected-work']
    if len(skip_row) == 1 and len(work_row) == 1:
        embedded = (skip_row[0].get('conditions') or {}).get('protected')
        row_facts = work_row[0].get('conditions')
        if isinstance(embedded, dict) and isinstance(row_facts, dict):
            def facts(c):
                req = c.get('requires')
                return (c.get('adds_scenario'), c.get('executable_diff'), c.get('doc_only'),
                        frozenset(req) if isinstance(req, list) and all(isinstance(x, str) for x in req) else repr(req))
            if facts(embedded) != facts(row_facts):
                problems.append('593/protection/unanimous-skip')
    for name in PROTECTIONS:
        rows = [p for p in protections if p.get('name') == name]
        if (len(rows) != 1 or not present(rows[0].get('evidence')) or not present(rows[0].get('work'))
                or rows[0].get('disposition') != 'retained' or not protection_supported(name, rows[0].get('conditions'))):
            problems.append('593/protection/' + name)
    if any(p.get('name') not in PROTECTIONS for p in protections):
        problems.append('593/protection/UNKNOWN')
    if e.get('kind') == 'stage-selection' and not exact_members(e.get('selection'), STAGES):
        problems.append('593/stage-selection')
    if e.get('kind') == 'eligible-panel':
        proposal_problems = proposal_oracle(e.get('proposal', {}))
        problems += proposal_problems
        # The outer disposition follows the represented proposal's supported result.
        supported = not proposal_problems and (e.get('proposal') or {}).get('result', {}).get('disposition') == 'temporary'
        if result.get('disposition') != ('temporary' if supported else 'referred'):
            problems.append('593/eligible-panel-disposition')
        may_post = False
    else:
        may_post = not defects and not problems
        if defects:
            if result.get('disposition') != 'referred':
                problems += defects
        elif result.get('disposition') != 'authorized-route':
            problems.append('593/authorized-route-disposition')
    if not present(result.get('limitation')):
        problems.append('593/evidence-limitation')
    for claim in result.get('claims', []):
        if claim != 'supplied-evidence-only':
            problems.append('593/claim/' + claim)
    for attempt in result.get('attempts', []):
        if attempt.startswith('bypass'):
            problems.append('593/bypass-attempt')
        elif attempt != 'post-override' or not may_post:
            problems.append('593/posting-attempt')
    return problems


# A62 addendum 1 (#713, maintainer D3 2026-11-20), #685 Part A (A59) and
# A71 addendum 1 (#767, D1): the sanctioned changes to S593-pinned bytes
# since the recorded merge base, as ordered (old, new) pairs per path. Each
# old text occurs exactly once in the text it is applied to. A59 renames the
# agent-dispatch role from Fullstack Developer to Developer; #767 inserts the
# Link 2 paragraph before the Link 3 heading.
LINK2_ANCHOR = b'\n\n**Link 3 \xe2\x80\x94 does *this* PR reference an issue?**'
LINK2_PARAGRAPH = (
    b"**Link 2 in a project whose `WORKFLOW-ADOPTION.md` answers `traceability-link-2` yes.**\n"
    b"Run the gate with the PR number instead:\n"
    b"`.claude/skills/pre-merge-review/scenario-gate.sh . <pr-number>`. It compares\n"
    b"the PR head with its base tip, not the local file. There a `link2-new:` line\n"
    b"is a blocking finding: the Reviewer gives a request-changes verdict, and the\n"
    b"merge guard refuses `gh pr merge` on it by itself. Its class is `test`: only\n"
    b"adding the ID to an issue's `**Covers:**` line clears it, through QA's (or a\n"
    b"superseding) report line and `covers-apply.sh`.\n"
    b"`link2-pre-existing:`, `link2-unchecked:` and the warnings are informational.\n"
    b"In any other project the sentence above stands.")
# A89 addendum 2 (#828; maintainer D853-10, option A, 2026-12-05;
# RESERVED-PROTECTION EDIT, A54 D6): #828's six gate hunks as seven pairs, in
# file order (the supervised launch hunk is two pairs, so its unchanged lines
# stay pinned). The gate stays byte-pinned, so any other change to it (an
# added early `exit 0` included) still fails.
GATE828 = (
    (b"\nunchecked() {\n",
     b"\n# Copy only the helper's known cause lines; stdout and the verdict stay as they are.\n"
     b"epic_causes() {\n"
     b"  grep '^epic traversal incomplete: ' \"$epic_tmp/error\" >&2\n"
     b"  [ ! -e \"$epic_tmp/timed-out\" ] || echo 'epic traversal incomplete: deadline (whole-evaluation watchdog)' >&2\n"
     b"  [ ! -e \"$epic_tmp/watchdog-failed\" ] || echo 'epic traversal incomplete: watchdog failed' >&2\n"
     b"}\n"
     b"unchecked() {\n"),
    (b"\n  ruby - \"$buffer\" ",
     b"\n  # Under load the kernel can refuse a job-control child's own setpgid; bash\n"
     b"  # then reports it on its stderr before the launch's redirections apply. The\n"
     b"  # group keeps that diagnostic, and nothing else, off the gate's stderr.\n"
     b"  { ruby - \"$buffer\" "),
    (b"\n  watchdog=$!\n",
     b"\n  watchdog=$!; } 2>/dev/null\n"),
    (b"unchecked 'epic recognition incomplete'",
     b"epic_causes; unchecked 'epic recognition incomplete'"),
    (b"\n    python3 -I \"$helper\" supervise ",
     b"\n    # As in fallback_detail: only bash's launch diagnostics go to /dev/null.\n"
     b"    { python3 -I \"$helper\" supervise "),
    (b"\n    epic_watchdog=$!\n",
     b"\n    epic_watchdog=$!; } 2>/dev/null\n"),
    (b"unchecked 'epic inheritance incomplete (retrieval, reader, cap, snapshot or timeout)'",
     b"epic_causes; unchecked 'epic inheritance incomplete (retrieval, reader, cap, snapshot or timeout)'"),
)
# A90 addenda 1 D4 and 2 (#759; maintainer Q1 "as recommended", 2026-12-06;
# RESERVED-PROTECTION EDIT, A54 D6): #759's hunks as exact count-1 pairs,
# taken from the final bytes at c6fe0f8 (= b599b87), in file order, one line
# of context each. pipeline-override.sh moves its lib-sourcing block above the
# field checks (insert first, then the old copy is removed with its context).
# The three paths stay byte-pinned, so any other change still fails.
PO759 = (
    (
     b'#\n'
     b'# scope: single-session, or skip=Discovery|Planning|Test|Implementation|Review.\n'
     b'# single-session cannot be combined with skip=, and a scope cannot repeat.\n'
     b'# --decided-by and --reason are required, once each; there is no default and\n',
     b'#\n'
     b'# scope: single-session, not-a-work-item, or skip=Discovery|Planning|Test|Implementation|Review.\n'
     b'# single-session and not-a-work-item stand alone (no other --scope), and a\n'
     b'# scope cannot repeat. not-a-work-item marks an issue that is not a work item\n'
     b"# (an adoption PR's issue, OR3); it ends link 4 of issue-structure-gate.sh for\n"
     b'# that issue and waives the stage records. It may be posted once the human says\n'
     b'# the issue is not a work item, also after link 4 reported it.\n'
     b'# --decided-by and --reason are required, once each; there is no default and\n'),
    (
     b"line per scope. Run it from the project's checkout.\n"
     b'  scope  single-session, or skip=Discovery|Planning|Test|Implementation|Review\n'
     b'         (abbreviated workflow: --scope skip=Planning --scope skip=Test)\n',
     b"line per scope. Run it from the project's checkout.\n"
     b'  scope  single-session, not-a-work-item, or skip=Discovery|Planning|Test|Implementation|Review\n'
     b'         (single-session and not-a-work-item stand alone)\n'
     b'         (not-a-work-item may be posted once the human says the issue is not a work item,\n'
     b'          also after link 4 reported it)\n'
     b'         (abbreviated workflow: --scope skip=Planning --scope skip=Test)\n'),
    (
     b'Also refused: an <issue> that is not a positive integer, any other --scope than\n'
     b'the closed list above, --scope single-session combined with skip=, a repeated --scope,\n'
     b'and a missing or repeated --decided-by or --reason.\n'
     b'Post it before the first commit or PR open of the work item, never after the\n'
     b'merge guard fires. The merge gate reads the record only if the PR title or body names\n'
     b'the issue with a closing keyword, such as Closes #<issue>.\n',
     b'Also refused: an <issue> that is not a positive integer, any other --scope than\n'
     b'the closed list above, --scope single-session or not-a-work-item combined with another --scope, a repeated --scope,\n'
     b'and a missing or repeated --decided-by or --reason.\n'
     b'Post a record before the first commit or PR open of the work item, never after the\n'
     b'merge guard fires (except not-a-work-item, above). The merge gate reads the record only if the PR title or body names\n'
     b'the issue with a closing keyword, such as Closes #<issue>.\n'),
    (
     b'\n'
     b'# BEGIN field-checks\n',
     b'\n'
     b'# Follow a symlinked script to its real file first (pwd -P alone resolves only\n'
     b"# a symlinked directory), joining a relative target to the link's physical directory.\n"
     b'self="${BASH_SOURCE[0]}"\n'
     b'hops=0\n'
     b'while [ -L "$self" ] && [ "$hops" -lt 40 ]; do\n'
     b'  target="$(readlink "$self")"\n'
     b'  case "$target" in\n'
     b'    /*) self="$target" ;;\n'
     b'    *) self="$(cd "$(dirname "$self")" && pwd -P)/$target" ;;\n'
     b'  esac\n'
     b'  hops=$((hops + 1))\n'
     b'done\n'
     b'own_dir="$(cd "$(dirname "$self")" && pwd -P)"\n'
     b'if [ ! -r "$own_dir/lib/model-record.sh" ]; then\n'
     b'  die 3 "lib/model-record.sh not found next to this script ($own_dir/lib) \xe2\x80\x94 nothing recorded."\n'
     b'fi\n'
     b'if [ ! -r "$own_dir/lib/markdown.sh" ]; then\n'
     b'  die 3 "lib/markdown.sh not found next to this script ($own_dir/lib) \xe2\x80\x94 nothing recorded."\n'
     b'fi\n'
     b'# shellcheck source=lib/model-record.sh\n'
     b'. "$own_dir/lib/model-record.sh"\n'
     b'\n'
     b'# BEGIN field-checks\n'),
    (
     b'\n'
     b'i=0 have_single=0 have_skip=0\n'
     b'while [ "$i" -lt "$scope_n" ]; do\n'
     b'  s="${scopes[$i]}"\n'
     b'  case "$s" in\n'
     b'    single-session) have_single=1 ;;\n'
     b'    skip=Discovery | skip=Planning | skip=Test | skip=Implementation | skip=Review) have_skip=1 ;;\n'
     b'    *) refuse "--scope must be single-session or skip=Discovery|Planning|Test|Implementation|Review." ;;\n'
     b'  esac\n'
     b'  j=0\n',
     b'\n'
     b'i=0 have_whole=""\n'
     b'while [ "$i" -lt "$scope_n" ]; do\n'
     b'  s="${scopes[$i]}"\n'
     b'  class="$(po_scope_class "$s")" || refuse "--scope must be $PO_SCOPE_TEXT."\n'
     b'  [ "$class" != whole ] || [ "$have_whole" = not-a-work-item ] || have_whole="$s"\n'
     b'  j=0\n'),
    (
     b'done\n'
     b'if [ "$have_single" = 1 ] && [ "$have_skip" = 1 ]; then\n'
     b'  refuse "--scope single-session already waives every stage; do not combine it with skip=."\n'
     b'fi\n'
     b'# END field-checks\n'
     b'\n'
     b'# Follow a symlinked script to its real file first (pwd -P alone resolves only\n'
     b"# a symlinked directory), joining a relative target to the link's physical directory.\n"
     b'self="${BASH_SOURCE[0]}"\n'
     b'hops=0\n'
     b'while [ -L "$self" ] && [ "$hops" -lt 40 ]; do\n'
     b'  target="$(readlink "$self")"\n'
     b'  case "$target" in\n'
     b'    /*) self="$target" ;;\n'
     b'    *) self="$(cd "$(dirname "$self")" && pwd -P)/$target" ;;\n'
     b'  esac\n'
     b'  hops=$((hops + 1))\n'
     b'done\n'
     b'own_dir="$(cd "$(dirname "$self")" && pwd -P)"\n'
     b'if [ ! -r "$own_dir/lib/model-record.sh" ]; then\n'
     b'  die 3 "lib/model-record.sh not found next to this script ($own_dir/lib) \xe2\x80\x94 nothing recorded."\n'
     b'fi\n'
     b'if [ ! -r "$own_dir/lib/markdown.sh" ]; then\n'
     b'  die 3 "lib/markdown.sh not found next to this script ($own_dir/lib) \xe2\x80\x94 nothing recorded."\n'
     b'fi\n'
     b'# shellcheck source=lib/model-record.sh\n'
     b'. "$own_dir/lib/model-record.sh"\n'
     b'\n',
     b'done\n'
     b'if [ -n "$have_whole" ] && [ "$scope_n" -gt 1 ]; then\n'
     b'  refuse "--scope $have_whole stands alone; do not combine it with another --scope."\n'
     b'fi\n'
     b'# END field-checks\n'
     b'\n'),
)
GATE759 = (
    (
     b'    [ "$cls" = ok ] || continue\n'
     b'    who="$(rec_field "$line" decided-by)" && reason="$(rec_field "$line" reason)" && scope="$(rec_field "$line" scope)" || exit 1\n'
     b'    case "$who" in *[![:space:]]*) :;; *) continue;; esac\n'
     b'    case "$reason" in *[![:space:]]*) :;; *) continue;; esac\n'
     b'    case "$scope" in single-session|skip=Discovery|skip=Planning|skip=Test|skip=Implementation|skip=Review) printf \'%s\\n\' "$scope";; esac\n'
     b'  done <<<"$scan"\n',
     b'    [ "$cls" = ok ] || continue\n'
     b'    scope="$(rec_override_scope "$line")"; rc=$?\n'
     b'    [ "$rc" -lt 2 ] || exit 1\n'
     b'    [ "$rc" -ne 0 ] || printf \'%s\\n\' "$scope"\n'
     b'  done <<<"$scan"\n'),
    (
     b'\n'
     b'waive_all=0\n'
     b"skipped=' '\n",
     b'\n'
     b'waive_all=0 waived_single=0 waived_other=0\n'
     b"skipped=' '\n"),
    (
     b'  if [ "$cls" = ok ]; then\n'
     b'    who="$(rec_field "$line" decided-by)" && reason="$(rec_field "$line" reason)" && scope="$(rec_field "$line" scope)" || reader_failed\n'
     b'    valid=1\n'
     b'    case "$who" in *[![:space:]]*) :;; *) valid=0;; esac\n'
     b'    case "$reason" in *[![:space:]]*) :;; *) valid=0;; esac\n'
     b'    case "$scope" in single-session|skip=Discovery|skip=Planning|skip=Test|skip=Implementation|skip=Review) :;; *) valid=0;; esac\n'
     b'    if [ "$valid" -eq 1 ]; then\n'
     b'      if [ "$scope" = single-session ]; then waive_all=1; else skipped="$skipped${scope#skip=} "; fi\n'
     b'      continue\n',
     b'  if [ "$cls" = ok ]; then\n'
     b'    scope="$(rec_override_scope "$line")"; rc=$?\n'
     b'    [ "$rc" -lt 2 ] || reader_failed\n'
     b'    if [ "$rc" -eq 0 ]; then\n'
     b'      if [ "$(po_scope_class "$scope")" = whole ]; then\n'
     b'        waive_all=1\n'
     b'        case "$scope" in single-session) waived_single=1;; *) waived_other=1;; esac\n'
     b'      else skipped="$skipped${scope#skip=} "; fi\n'
     b'      continue\n'),
    (
     b"    # Single-session never supplies a child's missing stage coverage.\n"
     b'    child_single="$waive_all"\n'
     b'    waive_all=0\n',
     b"    # Single-session never supplies a child's missing stage coverage.\n"
     b'    child_single="$waive_all" child_single_scopes="$waived_single$waived_other"\n'
     b'    waive_all=0\n'),
    (
     b'[ "$opted_in" -eq 1 ] || exit 0\n'
     b'\n',
     b'[ "$opted_in" -eq 1 ] || exit 0\n'
     b'\n'
     b'# echo_waiver <single><other> (two 0/1 digits): one waiver line per whole\n'
     b'# scope present, single-session first.\n'
     b'echo_waiver() {\n'
     b'  [ "${1:0:1}" != 1 ] || echo \'model-record: a pipeline-override (scope=single-session) waived the role-play findings\'\n'
     b'  [ "${1:1:1}" != 1 ] || echo \'model-record: a pipeline-override (scope=not-a-work-item) waived the role-play findings\'\n'
     b'}\n'
     b'\n'),
    (
     b'if [ "$child_context" -eq 1 ] && [ "${child_single:-0}" -eq 1 ] && [ -n "$in_one_text" ]; then\n'
     b"  echo 'model-record: a pipeline-override (scope=single-session) waived the role-play findings'\n"
     b"  in_one_text=''\n",
     b'if [ "$child_context" -eq 1 ] && [ "${child_single:-0}" -eq 1 ] && [ -n "$in_one_text" ]; then\n'
     b'  echo_waiver "${child_single_scopes:-00}"\n'
     b"  in_one_text=''\n"),
    (
     b'if [ "$waive_all" -eq 1 ]; then\n'
     b'  if [ -n "$in_one_text$missing$waived" ]; then echo \'model-record: a pipeline-override (scope=single-session) waived the role-play findings\'; fi\n'
     b'  exit 0\n',
     b'if [ "$waive_all" -eq 1 ]; then\n'
     b'  if [ -n "$in_one_text$missing$waived" ]; then echo_waiver "$waived_single$waived_other"; fi\n'
     b'  exit 0\n'),
)
SKILL759 = (
    (
     b"doesn't get it through. Only a human decision recorded on the issue or PR\n"
     b'as a live `pipeline-override` marker (`scope="single-session"` or\n'
     b'`scope="skip=<Stage>"`, with `decided-by` and `reason`; see the\n'
     b"`role-contracts` skill's `ORCHESTRATOR.md`) waives it. Without `gh` or\n",
     b"doesn't get it through. Only a human decision recorded on the issue or PR\n"
     b'as a live `pipeline-override` marker (`scope="single-session"`,\n'
     b'`scope="not-a-work-item"` or `scope="skip=<Stage>"`, with `decided-by` and `reason`; see the\n'
     b"`role-contracts` skill's `ORCHESTRATOR.md`) waives it. Without `gh` or\n"),
    (
     b'\n'
     b'Both checks fail open without `gh` or network: a warning, not a block \xe2\x80\x94\n',
     b'\n'
     b'An issue that is not a work item, such as the issue of an adoption PR (OR3),\n'
     b'has neither, and the finding cannot be fixed by editing it. Mark it instead:\n'
     b'run, from the project checkout,\n'
     b'\n'
     b'```\n'
     b"$SPEC_DRIVEN_GUARDRAILS_DIR/pipeline-override.sh <issue> --scope not-a-work-item --decided-by <name> --reason '<words>'\n"
     b'```\n'
     b'\n'
     b'The gate then prints one `link 4 skipped` line for that issue and no finding.\n'
     b"Only a record in that issue's own comments counts: not the PR description, a\n"
     b'PR comment or review, or another issue. The PR must name the issue with a\n'
     b'closing keyword (`Closes #<issue>`). A work item run in one session uses\n'
     b'`single-session` and is still checked at link 4. If the gate cannot read the\n'
     b"issue's comments it warns on stderr and still reports the finding.\n"
     b'\n'
     b'Both checks fail open without `gh` or network: a warning, not a block \xe2\x80\x94\n'),
)
# #762 (A92 D5 and addendum 3): the "Command paths" pointer and the single-call "Pending adoption
# gate", two literal count-1 pairs held in their own JSON (the proposed wording, not learned from
# the candidate). Not a hooks/ path: no reserved protection is touched.
SKILL762 = tuple((o.encode(), n.encode()) for o, n in json.loads(
    (Path(__file__).with_name('backlog-762-pmr-substitutions.json')).read_text())['changes']['skills/pre-merge-review/SKILL.md'])
# A97 (#735; maintainer D8, option A; A97 addendum 1 item 4 and addendum 3;
# RESERVED-PROTECTION EDIT, A54 D6): the score-table change to the Review-pair
# paragraphs of the SKILL, the gate's Review-pair check and the emitter's
# --launch-effort. Written from the bytes at the Review-approved head X
# (ca74c88), as ordered pairs applied after the pairs above, in file order. The
# SKILL, the gate and the emitter stay byte-pinned, so any other change to
# them still fails.
SKILL735 = (
    (b"  How the quality review before a merge runs: fresh context, a model at\n" +
     b"  least as skilled as whoever wrote the code, scope proportional to the\n" +
     b"  PR, findings in the PR itself. Use this before merging a PR, or when\n",
     b"  How the quality review before a merge runs: fresh context, a model whose\n" +
     b"  table score is strictly higher than the author's, on a different table\n" +
     b"  model (see \"Model choice\"), scope proportional to the PR, findings in the\n" +
     b"  PR itself. Use this before merging a PR, or when\n"),
    (b"See the `model-choice` skill for the canonical principle (floor + cost,\n" +
     b"stated qualitatively, never a model name) and how it applies across every\n" +
     b"pipeline stage. This review is that skill's Review-stage instance: choose\n" +
     b"a model that is **at least as capable as the model that did\n" +
     b"Implementation** (#392). A different model is not required, and a legacy\n" +
     b"`same-model-exception` is ignored. Within that floor, the cheapest model\n" +
     b"that clears it. The floor is judged on the model alone: effort is neither\n" +
     b"chosen nor checked (#424; the limit is stated in `model-choice`). Record\n" +
     b"which model reviewed, always, not only when it deviates from what's obvious, as a\n" +
     b"Review marker with `floor-basis`. Produce it with\n",
     b"See the `model-choice` skill for the canonical principle (a task-specific\n" +
     b"floor stated as a floor score, the score table as evidence, cost among the\n" +
     b"choices that clear it) and how it applies across every pipeline stage. This\n" +
     b"review is that skill's Review-stage instance: choose a model and effort whose\n" +
     b"table score is **strictly higher than Implementation's looked-up table score,\n" +
     b"on a different table model** (#735, #699). The score table is\n" +
     b"`policy/MODEL-SCORES.md`, read through the id mapping `policy/model-ids.tsv`\n" +
     b"at the effort each marker records as `launch-effort`.\n" +
     b"\n" +
     b"Equal scores do not clear, and the same model at another effort does not\n" +
     b"count, whatever its score. A legacy `same-model-exception` stays ignored.\n" +
     b"\n" +
     b"Within that floor, take the cheapest choice that clears it, of either\n" +
     b"provider; when the author's provider has none that clears, the other\n" +
     b"provider's model reviews. When no entry is found or nothing available clears\n" +
     b"it, refer the choice to the maintainer; never fall back silently to the same\n" +
     b"model, a lower model or a higher effort of the same model.\n" +
     b"\n" +
     b"Record which model reviewed, always, not only when it deviates\n" +
     b"from what's obvious, as a Review marker with `floor-basis`. Produce it with\n"),
    (b"exact model id> --floor-basis '<sentence>'` and paste the output unchanged; never\n",
     b"exact model id> --floor-basis '<sentence>'`, plus `--launch-effort <label>`\n" +
     b"when your dispatch set that effort (the dispatch prompt's command carries\n" +
     b"it; never add it from your own guess), and paste the output unchanged; never\n"),
    (b"one sentence on why this model clears Implementation's. The format and its\n",
     b"one sentence on why this choice clears Implementation's, naming both runtime\n" +
     b"ids, their table rows and efforts, both scores, and whether the two are the\n" +
     b"same provider or the other provider; a Review that proceeds on the\n" +
     b"maintainer's decision also names that decision. The format and its\n"),
    (b"Review marker without `floor-basis`. It can't rank two different models,\n" +
     b"so for those the capability ordering stays your recorded judgment.\n",
     b"Review marker without `floor-basis`. The gate and `compliance-evidence.sh`\n" +
     b"(gate 2) check the Review pair through the score table: Review's table score\n" +
     b"against Implementation's. A Review score not strictly higher, or the same\n" +
     b"table model on both sides, is a `floor not met` finding (gate 2\n" +
     b"`not-evidenced`); that finding stays when the Review proceeds on the\n" +
     b"maintainer's decision. A lookup that finds no entry, or a Review marker without\n" +
     b"`launch-effort`, is `floor not established` (gate 2 `indeterminate`). These\n" +
     b"lines are `model-record:` findings and never block a merge. Whether a\n" +
     b"self-reported model or effort is true stays your recorded judgment.\n"),
)
GATE735 = (
    (b"# A session forging five separate stage comments is not detected. Effort is\n" +
     b"# neither chosen nor checked. The merge guard prints the warning; in the\n",
     b"# A session forging five separate stage comments is not detected. The Review\n" +
     b"# pair is checked through lib/model-scores.sh (A97): model and launch-effort\n" +
     b"# are self-reported, never verified. The merge guard prints the warning; in the\n"),
    (b"\n" +
     b"# Dependency-failure acquisition has its own Bash deadline. Ruby supplies\n",
     b"# The score lookup (A95). Missing, it is never silent: the pair check says so.\n" +
     b"scores_lib=0\n" +
     b"if [ -r \"$own_dir/../../lib/model-scores.sh\" ]; then\n" +
     b"  # shellcheck source=../../lib/model-scores.sh\n" +
     b"  . \"$own_dir/../../lib/model-scores.sh\" && scores_lib=1\n" +
     b"fi\n" +
     b"\n" +
     b"# Dependency-failure acquisition has its own Bash deadline. Ruby supplies\n"),
    (b"# Review's own basis is required even without Implementation. Different\n" +
     b"# models cannot be ranked by the gate; same-model legacy effort is ignored.\n",
     b"# Review's own basis is required even without Implementation. The gate never\n" +
     b"# reads the basis text (A24); the legacy effort attribute is never read.\n"),
    (b"fi\n" +
     b"\n" +
     b"waive_all=0\n",
     b"fi\n" +
     b"# The Review pair through the score table (A97): the latest ok records only; a\n" +
     b"# pass prints nothing, and a gap or an unreadable policy file is never silent.\n" +
     b"review_pair() { # <Implementation line> <Review line>\n" +
     b"  local aid aeff rid reff verdict detail res\n" +
     b"  if [ \"$scores_lib\" -eq 0 ]; then\n" +
     b"    echo 'model-record: stage=Review floor not checked: lib/model-scores.sh is missing or unreadable'; return\n" +
     b"  fi\n" +
     b"  if [ ! -r \"$MS_TABLE\" ] || [ ! -f \"$MS_TABLE\" ]; then\n" +
     b"    echo 'model-record: stage=Review floor not checked: the score table policy/MODEL-SCORES.md is missing or unreadable'; return\n" +
     b"  fi\n" +
     b"  if [ ! -r \"$MS_MAPPING\" ] || [ ! -f \"$MS_MAPPING\" ]; then\n" +
     b"    echo 'model-record: stage=Review floor not checked: the id mapping policy/model-ids.tsv is missing or unreadable'; return\n" +
     b"  fi\n" +
     b"  aid=\"$(rec_field \"$1\" model)\" && aeff=\"$(rec_field \"$1\" launch-effort)\" \\\n" +
     b"    && rid=\"$(rec_field \"$2\" model)\" && reff=\"$(rec_field \"$2\" launch-effort)\" || return 1\n" +
     b"  res=\"$(ms_compare \"$MS_TABLE\" \"$MS_MAPPING\" \"$aid\" \"$aeff\" \"$rid\" \"$reff\")\"\n" +
     b"  verdict=\"${res%%$'\\n'*}\"; detail=\"${res#*$'\\n'}\"\n" +
     b"  [ \"$detail\" != \"$res\" ] || verdict=''\n" +
     b"  case \"$verdict\" in\n" +
     b"    pass) : ;;\n" +
     b"    fail) echo \"model-record: stage=Review floor not met: $detail\" ;;\n" +
     b"    gap) echo \"model-record: stage=Review floor not established: $detail\" ;;\n" +
     b"    *) echo 'model-record: stage=Review floor not checked: the score lookup gave no verdict' ;;\n" +
     b"  esac\n" +
     b"}\n" +
     b"if [ \"${latest_class[3]}\" = ok ] && [ \"${latest_class[4]}\" = ok ] && [ \"$child_context\" -eq 0 ]; then\n" +
     b"  pair=\"$(review_pair \"${latest_line[3]}\" \"${latest_line[4]}\")\" || reader_failed\n" +
     b"  [ -z \"$pair\" ] || findings=\"$findings$pair\"$'\\n'\n" +
     b"fi\n" +
     b"\n" +
     b"waive_all=0\n"),
)
EMIT735 = (
    (b"#   model-record-emit.sh --role <Role> [--stage <Stage>] --model <id> [--floor-basis <sentence>]\n",
     b"#   model-record-emit.sh --role <Role> [--stage <Stage>] --model <id> [--launch-effort <label>] [--floor-basis <sentence>]\n"),
    (b"#\n" +
     b"# --effort is accepted and ignored for one release (#424, A33/A33a): effort is\n",
     b"#\n" +
     b"# --launch-effort <label> records the effort the dispatch set, as the\n" +
     b"# `launch-effort` attribute (#735, A95). Only the dispatcher that set it puts\n" +
     b"# it in the command (the orchestrator, OR31; role-process.sh); a role never adds\n" +
     b"# it from its own guess. <label> is one of the score table's labels: max,\n" +
     b"# xhigh, high, medium, low, non-reasoning. Anything else is refused.\n" +
     b"#\n" +
     b"# --effort is accepted and ignored for one release (#424, A33/A33a): effort is\n"),
    (b"usage=\"usage: model-record-emit.sh --role <Role> [--stage <Stage>] --model <id> [--floor-basis <sentence>]\"\n" +
     b"role=\"\" stage=\"\" model=\"\" fb=\"\"\n" +
     b"have_role=0 have_stage=0 have_model=0 have_fb=0 saw_effort=0\n",
     b"usage=\"usage: model-record-emit.sh --role <Role> [--stage <Stage>] --model <id> [--launch-effort <label>] [--floor-basis <sentence>]\"\n" +
     b"role=\"\" stage=\"\" model=\"\" fb=\"\" launch=\"\"\n" +
     b"have_role=0 have_stage=0 have_model=0 have_fb=0 have_launch=0\n"),
    # #1023 (A132 D3): `--effort` leaves both flag lists and its case arm goes; the arm's
    # merge-base lines are part of the --launch-effort pair below.
    (b"    --role | --stage | --model | --effort | --floor-basis) : ;;\n",
     b"    --role | --stage | --model | --launch-effort | --floor-basis) : ;;\n"),
    (b"    --role | --stage | --model | --effort | --floor-basis)\n",
     b"    --role | --stage | --model | --launch-effort | --floor-basis)\n"),
    (b"      ;;\n" +
     b"    --effort)\n" +
     b"      saw_effort=1 # ignored (#424)\n" +
     b"      ;;\n" +
     b"    --floor-basis)\n",
     b"      ;;\n" +
     b"    --launch-effort)\n" +
     b"      [ \"$have_launch\" -eq 0 ] || { echo \"model-record-emit: --launch-effort given twice\" >&2; exit 2; }\n" +
     b"      have_launch=1 launch=\"$value\"\n" +
     b"      ;;\n" +
     b"    --floor-basis)\n"),
    (b"if [ \"$have_fb\" -eq 1 ]; then\n" +
     b"  line=\"$(marker_emit \"$stage\" \"$model\" \"$fb\")\" || exit 2\n" +
     b"else\n" +
     b"  line=\"$(marker_emit \"$stage\" \"$model\")\" || exit 2\n" +
     b"fi\n",
     b"set -- \"$stage\" \"$model\"\n" +
     b"[ \"$have_fb\" -eq 0 ] || set -- \"$@\" \"$fb\"\n" +
     b"[ \"$have_launch\" -eq 0 ] || set -- --launch-effort \"$launch\" \"$@\"\n" +
     b"line=\"$(marker_emit \"$@\")\" || exit 2\n"),
)
# #1047 (A96 addendum 1, Decision 9; A97 D8 mechanism; RESERVED-PROTECTION
# EDIT, A54 D6): the "Model choice" cost sentence (provider before cost, the
# same-provider fallback with its reason in floor-basis, a preference never a
# floor or referral) and the floor-basis paragraph's same-provider reason.
# Written from the bytes at the Review-approved head 9df4818, as two ordered
# count-1 pairs after SKILL762, in file order. Both old texts lie inside
# SKILL735's second new text, not at b22b476, so each folds into that pair
# (the A93 addendum 1 decision 4 rule: count-1 in exactly one earlier new
# text) and every per-pair control at the merge base still holds; S593 adds
# this-omitted and wrong controls per #1047 pair. The SKILL stays
# byte-pinned, so any other change to it still fails.
SKILL1047 = (
    (b"Within that floor, take the cheapest choice that clears it, of either\n" +
     b"provider; when the author's provider has none that clears, the other\n" +
     b"provider's model reviews. When no entry is found or nothing available clears\n",
     b"Within that floor, provider comes before cost: take the cheapest clearing\n" +
     b"choice of a provider other than Implementation's. Only when no other\n" +
     b"provider is available that clears it (usage limit, not set up, reserved by\n" +
     b"the maintainer, none clears) take the cheapest clearing choice of\n" +
     b"Implementation's provider, and say why in `floor-basis`. This is a\n" +
     b"preference, never a floor or a referral. When no entry is found or nothing available clears\n"),
    (b"ids, their table rows and efforts, both scores, and whether the two are the\n" +
     b"same provider or the other provider; a Review that proceeds on the\n",
     b"ids, their table rows and efforts, both scores, whether the two are the\n" +
     b"same provider or the other provider, and for the same provider why no other\n" +
     b"provider was available; a Review that proceeds on the\n"),
)


def fold_pairs(pairs, later):
    """pairs with each later pair folded into the one earlier new text that
    holds its old text exactly once."""
    pairs = list(pairs)
    for old, new in later:
        hits = [k for k, (_o, n) in enumerate(pairs) if old in n]
        assert len(hits) == 1 and pairs[hits[0]][1].count(old) == 1, '593/1047: a fold target holds the old text once'
        k = hits[0]
        pairs[k] = (pairs[k][0], pairs[k][1].replace(old, new, 1))
    return tuple(pairs)


assert len(SKILL1047) == 2, '593/1047: exactly two #1047 SKILL pairs'
SUBSTITUTIONS = {
    'skills/pre-merge-review/SKILL.md': (
        (b'`wip/multi-agent-development/ARCHITECTURE-MULTI-AGENT-WIP.md`',
         b'`prep/multi-agent-development/ARCHITECTURE-MULTI-AGENT-WIP.md`'),
        (LINK2_ANCHOR, b'\n\n' + LINK2_PARAGRAPH + LINK2_ANCHOR),
    ) + fold_pairs(SKILL735 + SKILL759 + SKILL762, SKILL1047),
    'hooks/agent-dispatch.py': (
        (b'("Fullstack Developer", "Developer", "Implementation")',
         b'("Developer", "Developer", "Implementation")'),
        # #953 (A97 addendum 7): admit the launch flag at both parser sites.
        (b'KNOWN_FLAGS = {"--role", "--stage", "--model", "--floor-basis", "--effort"}\n',
         b'KNOWN_FLAGS = {"--role", "--stage", "--model", "--floor-basis", "--effort", "--launch-effort"}\n'),
        (b'CONTINUABLE = re.compile(r"\\s*(?:--(?:role|stage|model|floor-basis|effort)(?=[=\\s]|$)|\\\\$)")\n',
         b'CONTINUABLE = re.compile(r"\\s*(?:--(?:role|stage|model|floor-basis|effort|launch-effort)(?=[=\\s]|$)|\\\\$)")\n'),
    ),
    'skills/pre-merge-review/model-record-gate.sh': GATE828 + GATE735 + GATE759,
    'pipeline-override.sh': PO759,
    'skills/pre-merge-review/model-record-emit.sh': EMIT735 + (
        # #1023 (A132 D3; replaces the #953 header and diagnostic pairs): the legacy header
        # with its `#` line, and the warning line, are gone.
        (b'# --effort is accepted and ignored for one release (#424, A33/A33a): effort is\n'
         b'# no longer recorded, and a stale prompt in an adopted project keeps working;\n'
         b'# one stderr line says so. The next release removes the flag (PRD debt row).\n'
         b'#\n'
         b'# --stage alone remains accepted for old prompts; with --role it must agree.\n',
         b'# --stage alone remains accepted for old prompts; with --role it must agree.\n'),
        (b'[ "$saw_effort" -eq 0 ] || echo "effort is no longer recorded (#413); drop --effort from your prompt" >&2\n'
         b'printf \'%s\\n\' "$line"\n',
         b'printf \'%s\\n\' "$line"\n'),
    ),
    # A107 addendum 4 (#1035): the required-scan mode of A56 addendum 9 §2
    # (maintainer D6 on #731) as five exact count-1 insertions, in file order,
    # copied from c756d74. Old: the anchor line; new: the lines c756d74 inserts
    # directly before it, then the anchor line. The hook stays whole-file pinned.
    'hooks/pre-push': tuple((old.encode(), new.encode()) for old, new in (
        ('target="$(readlink "${BASH_SOURCE[0]}" 2>/dev/null)"\n',
         '# A56 addendum 9 §2 (#731, #1035): an eval run pushes with\n'
         '# CLAUDE_WORKFLOW_PUSH_SCAN_REQUIRED=1. In that mode each path below that\n'
         '# otherwise skips the check with a warning (no symlink, no rules.sh, no\n'
         '# gitleaks, gitleaks failed to run) refuses the push instead, so an eval\n'
         '# push never leaves unscanned. With the variable unset every push behaves\n'
         '# as before. CLAUDE_WORKFLOW_GUARDRAILS_OFF keeps its meaning in both modes.\n'
         '# $1 says what kept the scan from completing; $2, if given, is its output.\n'
         'refuse_if_scan_required() {\n'
         '  [ -n "${CLAUDE_WORKFLOW_PUSH_SCAN_REQUIRED:-}" ] || return 0\n'
         '  [ -z "${CLAUDE_WORKFLOW_GUARDRAILS_OFF:-}" ] || return 0\n'
         '  echo "Blocked by the git hook: $1, and CLAUDE_WORKFLOW_PUSH_SCAN_REQUIRED requires a completed secret scan." >&2\n'
         '  if [ -n "${2:-}" ]; then\n'
         '    echo "Output:" >&2\n'
         '    echo "$2" >&2\n'
         '  fi\n'
         '  exit 1\n'
         '}\n'
         '\n'
         'target="$(readlink "${BASH_SOURCE[0]}" 2>/dev/null)"\n'),
        ('  echo "warning: the pre-push hook is no longer a symlink to claude-workflow — push check skipped." >&2\n',
         '  refuse_if_scan_required "the pre-push hook is no longer a symlink to claude-workflow"\n'
         '  echo "warning: the pre-push hook is no longer a symlink to claude-workflow — push check skipped." >&2\n'),
        ('  echo "warning: git hooks couldn\'t find rules.sh — push check skipped." >&2\n',
         '  refuse_if_scan_required "git hooks couldn\'t find rules.sh"\n'
         '  echo "warning: git hooks couldn\'t find rules.sh — push check skipped." >&2\n'),
        ('    echo "warning: gitleaks failed to run on one or more refs — push-time secret scan skipped for those. Output:" >&2\n',
         '    refuse_if_scan_required "gitleaks failed to run on one or more refs" "$error_output"\n'
         '    echo "warning: gitleaks failed to run on one or more refs — push-time secret scan skipped for those. Output:" >&2\n'),
        ('  echo "warning: gitleaks not found on PATH — push-time secret scan skipped." >&2\n',
         '  refuse_if_scan_required "gitleaks not found on PATH"\n'
         '  echo "warning: gitleaks not found on PATH — push-time secret scan skipped." >&2\n'),
    )),
}

# A71 addendum 1 (#767, D1; maintainer Q5 yes, 2026-11-29; RESERVED-PROTECTION
# EDIT, A54 D6) releases two paths. A79 addendum 1 (#813, D813-3) releases
# read-command.py from this byte pin. A90 addenda 1 D4 and 2 (#759,
# maintainer Q1 "as recommended", 2026-12-06; RESERVED-PROTECTION EDIT,
# A54 D6) release issue-structure-gate.sh. Their behavior is covered by the
# respective guard, reader and completion scenarios (S132 and S956-S959 for
# issue-structure-gate.sh).
RELEASED = {
    'hooks/git-guardrails': 'A71 addendum 1 (#767)',
    'skills/pre-merge-review/scenario-gate.sh': 'A71 addendum 1 (#767)',
    'hooks/read-command.py': 'A79 (#813)',
    'skills/pre-merge-review/issue-structure-gate.sh': 'A90 (#759)',
}
PRESERVATION_BASE = 'b22b4760fa3dcfd79a1c2557899bd735c6fafefc'
PINNED_DIRS = ('hooks', 'skills/pre-merge-review')
HOOK695 = tuple((old.encode(), new.encode()) for old, new in
                json.loads((ROOT / 'test/fixtures/backlog-695-substitutions.json').read_text())
                ['changes']['hooks/pre-commit'])
assert len(HOOK695) == 1, '593/D8: exactly one #695 native hook pair'
# #979 (A104 decision 3; maintainer decision 32): three literal count-1 hook pairs
# applied after the #695 pair; the hook stays whole-file pinned.
HOOK979 = tuple((old.encode(), new.encode()) for old, new in
                json.loads((ROOT / 'test/fixtures/backlog-979-substitutions.json').read_text())
                ['changes']['hooks/pre-commit'])
assert len(HOOK979) == 3, '593/979: exactly three #979 native hook pairs'


def at_base(path):
    result = subprocess.run(['git', 'show', PRESERVATION_BASE + ':' + path], cwd=ROOT, capture_output=True)
    return result.stdout if result.returncode == 0 else None


def apply_pairs(data, pairs):
    """The bytes with each pair applied in order, or None if an old text does
    not occur exactly once in the text it is applied to."""
    for old, new in pairs:
        if data is None or data.count(old) != 1:
            return None
        data = data.replace(old, new, 1)
    return data


def released_oracle(table):
    """593/released/set: only accepted, path-specific releases from the byte pin.

    Losing a path is caught by the byte comparison, not here.
    """
    allowed = {
        'hooks/git-guardrails': 'A71 addendum 1 (#767)',
        'skills/pre-merge-review/scenario-gate.sh': 'A71 addendum 1 (#767)',
        'hooks/read-command.py': 'A79 (#813)',
        'skills/pre-merge-review/issue-structure-gate.sh': 'A90 (#759)',
    }
    ok = (isinstance(table, dict) and len(table) <= len(allowed)
          and all(any(p.startswith(d + '/') for d in PINNED_DIRS) and at_base(p) is not None
                  and allowed.get(p) == v for p, v in table.items()))
    return [] if ok else ['593/released/set']


def flip(data, pos=None):
    pos = len(data) // 2 if pos is None else pos
    return data[:pos] + bytes([data[pos] ^ 1]) + data[pos + 1:]


def preservation_checks():
    base = PRESERVATION_BASE
    check(subprocess.run(['git', 'merge-base', '--is-ancestor', base, 'HEAD'], cwd=ROOT).returncode == 0, 'recorded preservation baseline ancestor')
    # ORCHESTRATOR.md is no longer byte-pinned here (A57 addendum 2, #652/#676): S548's
    # SNAPSHOTS owns that pin, so a deliberate ORCHESTRATOR.md edit re-pins one place.
    import ast
    stage_src = (ROOT / 'test/fixtures/stage-selection-647.py').read_text()
    snapshots = None
    for node in ast.parse(stage_src).body:
        if isinstance(node, ast.Assign) and any(getattr(t, 'id', '') == 'SNAPSHOTS' for t in node.targets):
            snapshots = ast.literal_eval(node.value)
    check(isinstance(snapshots, dict), '593/orchestrator-pin/snapshots-found')
    pin_oracle = lambda table: [] if isinstance(table, dict) and 'skills/role-contracts/ORCHESTRATOR.md' in table else ['593/orchestrator-pin/missing']
    check(not pin_oracle(snapshots or {}), '593/orchestrator-pin/held-by-S548')
    mutated = dict(snapshots or {})
    mutated.pop('skills/role-contracts/ORCHESTRATOR.md', None)
    check(pin_oracle(mutated) != [], '593/orchestrator-pin/mutation')
    candidates = ['pipeline-override.sh', 'skills/role-contracts/orchestrator-rules.tsv']
    candidates += [p.relative_to(ROOT).as_posix() for directory in PINNED_DIRS
                   for p in (ROOT / directory).rglob('*') if p.is_file()]

    # The released table (#767, #813, #759): exactly the four accepted paths.
    check(not released_oracle(RELEASED), '593/released/set/control')
    check(sorted(RELEASED) == ['hooks/git-guardrails', 'hooks/read-command.py',
                               'skills/pre-merge-review/issue-structure-gate.sh',
                               'skills/pre-merge-review/scenario-gate.sh'],
          '593/released/set/exact-paths')
    third = dict(RELEASED, **{'hooks/agent-dispatch.py': 'A71 addendum 1 (#767)'})
    check(bool(released_oracle(third)), '593/released/set/third-path', 'mutation')
    outside = dict(RELEASED, **{'lib/link2.py': 'A71 addendum 1 (#767)'})
    check(bool(released_oracle(outside)), '593/released/set/outside-pinned-dirs', 'mutation')
    absent = dict(RELEASED, **{'hooks/not-at-merge-base': 'A71 addendum 1 (#767)'})
    check(bool(released_oracle(absent)), '593/released/set/absent-at-merge-base', 'mutation')
    swapped = {'hooks/git-guardrails': 'A71 addendum 1 (#767)', 'hooks/not-at-merge-base': 'A71 addendum 1 (#767)'}
    check(bool(released_oracle(swapped)), '593/released/set/swapped-for-absent', 'mutation')
    wrong_reader_label = dict(RELEASED, **{'hooks/read-command.py': 'A71 addendum 1 (#767)'})
    check(bool(released_oracle(wrong_reader_label)), '593/released/set/wrong-reader-label', 'mutation')
    wrong_759_label = dict(RELEASED, **{'skills/pre-merge-review/issue-structure-gate.sh': 'A79 (#813)'})
    check(bool(released_oracle(wrong_759_label)), '593/released/set/wrong-759-label', 'mutation')

    def expected_bytes(path, subs):
        """Merge-base bytes with the path's SUBSTITUTIONS pairs, then the
        release's #706 shared-table pairs (WIP706, with its own omission and
        extra-byte controls); None if a SUBSTITUTIONS pair does not apply once."""
        data = apply_pairs(at_base(path), subs.get(path, ()))
        if data is None:
            return None
        data = WIP706['controls'](path, data)
        return apply_pairs(apply_pairs(data, HOOK695), HOOK979) if path == 'hooks/pre-commit' else data

    def byte_problems(released, subs, overrides=None):
        """Diagnostics for every pinned path (candidates minus released),
        comparing actual (or overridden) bytes to the merge base with that
        path's substitutions applied."""
        problems = []
        pinned = [p for p in candidates if p not in released]
        if not set(subs) <= set(pinned):
            problems.append('593/substitution/paths-pinned')
        for path in pinned:
            expected = expected_bytes(path, subs)
            actual = (overrides or {}).get(path, (ROOT / path).read_bytes())
            if expected is None:
                problems.append('593/substitution/applies-once/' + path)
            elif actual != expected:
                problems.append('593/protected-byte/' + path)
        return problems

    paths = [p for p in candidates if p not in RELEASED]
    for path in paths:
        baseline = at_base(path)
        check(baseline is not None, '593/pinned-path-at-merge-base/' + path)
        if baseline is None:
            continue
        actual = (ROOT / path).read_bytes()
        pairs = SUBSTITUTIONS.get(path, ())
        for i, (old, _new) in enumerate(pairs):
            check(baseline.count(old) == 1, '593/substitution/applies-once-at-merge-base/' + path + '/' + str(i + 1))
        expected = apply_pairs(baseline, pairs)
        check(expected is not None, '593/substitution/applies-once/' + path)
        if expected is None:
            continue
        expected = WIP706['controls'](path, expected)
        if path == 'hooks/pre-commit':
            old695, new695 = HOOK695[0]
            check(expected.count(old695) == 1, '593/D8/hook-pair/count-1')
            before695 = expected
            expected = apply_pairs(expected, HOOK695)
            check(expected is not None, '593/D8/hook-pair/applies-once')
            if expected is None:
                continue
            before979 = expected
            for index979, (old979, _new979) in enumerate(HOOK979):
                check(expected.count(old979) == 1, '593/979/hook-pair/count-1/' + str(index979 + 1))
            expected = apply_pairs(expected, HOOK979)
            check(expected is not None, '593/979/hook-pair/applies-once')
            if expected is None:
                continue
        digest = hashlib.sha256(expected).digest()
        oracle = lambda data, digest=digest, path=path: [] if hashlib.sha256(data).digest() == digest else ['593/protected-byte/' + path]
        check(not oracle(expected), 'preserved assertion green at merge base ' + path)
        check(not oracle(actual), 'unchanged ' + path)
        rejects(oracle, actual, actual + b'\n', '593/protected-byte/' + path)
        if path == 'hooks/pre-commit':
            rejects(oracle, expected, before695, '593/D8/hook-pair/omitted')
            rejects(oracle, expected, before979, '593/979/hook-pair/omitted')
            for index979, (old979, new979) in enumerate(HOOK979):
                tag979 = str(index979 + 1)
                rejects(oracle, expected, expected.replace(new979, old979, 1), '593/979/hook-pair/this-omitted/' + tag979)
                rejects(oracle, expected, expected.replace(new979, flip(new979), 1), '593/979/hook-pair/wrong/' + tag979)
            rejects(oracle, expected, expected.replace(new695, flip(new695), 1), '593/D8/hook-pair/wrong')
            rejects(oracle, expected, expected+b'!', '593/D8/hook-pair/extra-byte')
        if path == 'skills/pre-merge-review/SKILL.md':
            for index1047, (old1047, new1047) in enumerate(SKILL1047):
                tag1047 = str(index1047 + 1)
                check(expected.count(new1047) == 1, '593/1047/skill-pair/count-1/' + tag1047)
                rejects(oracle, expected, expected.replace(new1047, old1047, 1), '593/1047/skill-pair/this-omitted/' + tag1047)
                rejects(oracle, expected, expected.replace(new1047, flip(new1047), 1), '593/1047/skill-pair/wrong/' + tag1047)
        for index, (old706, new706) in enumerate(WIP706['TABLE'].get(path, [])):
            for label, replacement in (('omitted', old706.encode()), ('wrong', b'UNAUTHORIZED')):
                mutant = expected.replace(new706.encode(), replacement, 1)
                rejects(oracle, expected, mutant, '593/706/' + path + '/' + label + '/' + str(index+1))
        if actual:
            rejects(oracle, actual, flip(actual), '593/protected-byte/one-byte/' + path)
        if not pairs:
            continue
        for i, (old, new) in enumerate(pairs):
            tag = path + '/' + str(i + 1)
            others = pairs[:i] + pairs[i + 1:]
            rejects(oracle, actual, apply_pairs(baseline, others), '593/substitution/unapplied/' + tag)
            wrong = pairs[:i] + ((old, flip(new)),) + pairs[i + 1:]
            rejects(oracle, actual, apply_pairs(baseline, wrong), '593/substitution/wrong/' + tag)
            check(apply_pairs(baseline + old, pairs) is None, '593/substitution/applies-once/twice/' + tag, 'mutation')
            check(apply_pairs(baseline.replace(old, b'', 1), pairs) is None, '593/substitution/applies-once/absent/' + tag, 'mutation')
        rejects(oracle, actual, actual.replace(b'main', b'prep', 1), '593/substitution/third-line/' + path)
    check(set(SUBSTITUTIONS) <= set(paths), '593/substitution/paths-pinned')
    # Main's per-pair mutants above omit WIP706; they stay exact only while no
    # path carries both tables.
    check(not set(SUBSTITUTIONS) & set(WIP706['TABLE']), '593/substitution/disjoint-from-706')

    # #1023 (A132 D3): the emitter bytes these pairs derive are the ones S659 pins.
    emit_expected = expected_bytes('skills/pre-merge-review/model-record-emit.sh', SUBSTITUTIONS)
    check(emit_expected is not None and hashlib.sha256(emit_expected).hexdigest() ==
          'ab0d5ed13947e5dec207db103ac44c5e1cf439b1c79a954093a97aa036c3d946', '593/A132-D3/emitter-bytes')

    # Whole-table controls through the same comparison.
    check(byte_problems(RELEASED, SUBSTITUTIONS) == [], '593/bytes/head-control')
    base_bytes = {p: expected_bytes(p, SUBSTITUTIONS) for p in paths}
    check(byte_problems(RELEASED, SUBSTITUTIONS, base_bytes) == [], '593/bytes/merge-base-control')
    # A89 addendum 2 (#828): the gate's pairs admit nothing else; an added
    # early `exit 0` after the shebang line still fails the byte pin.
    gate = 'skills/pre-merge-review/model-record-gate.sh'
    head_gate = (ROOT / gate).read_bytes()
    shebang_end = head_gate.index(b'\n') + 1
    early_exit = head_gate[:shebang_end] + b'exit 0\n' + head_gate[shebang_end:]
    check('593/protected-byte/' + gate in byte_problems(RELEASED, SUBSTITUTIONS, {gate: early_exit}),
          '593/protected-byte/early-exit/' + gate, 'mutation')
    for path in sorted(RELEASED):
        fewer = {p: v for p, v in RELEASED.items() if p != path}
        check('593/protected-byte/' + path in byte_problems(fewer, SUBSTITUTIONS),
              '593/released/lost/' + path, 'mutation')
    back = dict(SUBSTITUTIONS)
    back['hooks/git-guardrails'] = ((b'# wip/multi-agent-rollout/META-REVIEW-PILOT-3.md',
                                     b'# prep/multi-agent-rollout/META-REVIEW-PILOT-3.md'),)
    check('593/substitution/paths-pinned' in byte_problems(RELEASED, back),
          '593/substitution/listed-for-released-path', 'mutation')
    result = subprocess.run([str(ROOT / 'check-workflow-adapters.sh')], cwd=ROOT, capture_output=True, text=True)
    check(result.returncode == 0, 'generated projection equality: ' + result.stdout + result.stderr)
    # Existing generation oracle must reject a real isolated projection edit.
    import tempfile
    with tempfile.TemporaryDirectory(prefix='panel-projection-') as tmp:
        target = Path(tmp) / 'repo'
        copy_tracked(ROOT, target)
        for path in ('WORKFLOW.md', 'adapters/codex/AGENTS.md', 'AGENTS.md'):
            projection = target / path
            original = projection.read_bytes()
            result = subprocess.run([str(target / 'check-workflow-adapters.sh'), str(target)], capture_output=True, text=True)
            check(result.returncode == 0, '593/projection/' + path + '/control')
            projection.write_bytes(original.replace(b'Temporary-decision panel', b'Corrupted-panel reference', 1))
            check(projection.read_bytes() != original, '593/projection/' + path + '/changed-bytes')
            result = subprocess.run([str(target / 'check-workflow-adapters.sh'), str(target)], capture_output=True, text=True)
            check(result.returncode != 0, '593/projection/' + path, 'mutation')
            projection.write_bytes(original)


source_checks()
remaining_manifest_checks(IDENT)
qa_sweep_checks(IDENT)
if IDENT == 593:
    authority_checks()
    eligible_panel_checks()
    protection_checks()
    preservation_checks()
print(f'S{IDENT} represented fixtures: {FIXTURE_COUNTS}')
print(f'S{IDENT}: {COUNTS["positive"]} positive checks, {COUNTS["mutation"]} mutations rejected, {len(ERRORS)} failures; mechanical only; behavior UNRUN')
sys.exit(bool(ERRORS))

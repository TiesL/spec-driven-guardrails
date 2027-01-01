"""#663 offline regressions through the existing gate CLI and fixture Adapter."""
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time


def bundle(e):
    # Rename the empty world's epic and release; create actual children anew.
    raw = json.dumps(e.world(()))
    raw = raw.replace('608', '655').replace('648', '662').replace('inheritance', 'bundle')
    d = json.loads(raw); d['_release'] = 662
    for c in (647, 651, 660, 663):
        e.add_child(d, c, epic=655, base='release/655-bundle')
    release = d['pulls/662']
    release.update(state='open', merged=False, merged_at=None)
    release['body'] = '\n'.join(f'Closes #{c}' for c in (655, 647, 651, 660, 663))
    for c in (647, 651, 660, 663):
        d[f'issues/{c}/timeline'].append({'id': 662, 'created_at': e.STAMP,
            'event': 'cross-referenced', 'source': {'issue': dict(release,
                pull_request={'url': f'https://api.github.com/repos/{e.REPO}/pulls/662'})}})
    return d


def release_meaning_problems(text):
    # #1052 (D108; A113 D12) moved the entry from Meaning version 2 to 3. The field carries the v3 reason; the
    # #663/#651 obligations that v2 announced (late Epic-field children are members, the ledger is evidenced from
    # the children) stay in the entry's Yes means and are pinned there.
    entries = re.findall(r'^## release-branch-workflow\n(.*?)(?=^## |\Z)', text, re.M | re.S)
    if len(entries) != 1:
        return ['expected exactly one release-branch-workflow entry']
    fields = re.findall(r'^- \*\*Meaning version:\*\* (.*?)(?=^- \*\*|\Z)', entries[0], re.M | re.S)
    if len(fields) != 1:
        return ['expected one explicit Meaning version field']
    field = re.sub(r'\s+', ' ', fields[0]).strip()
    clauses = {
        'Meaning version 3': r'^3 — ',
        '#1052 reason': r'^3 — #1052:',
        'main reaches a release branch only through a dedicated sync work item':
            r'`main` reaches a release branch only through a dedicated sync work item merged with a merge commit',
        'ordinary work-item PR merges by squash after a preflight with the method and the reviewed head':
            r'an ordinary work-item PR merges by squash, after a preflight with the method and the reviewed head',
        'guard enforces it in spec-driven-guardrails only': r'the guard enforces this in spec-driven-guardrails only',
        'projects answered under v2 re-confirm': r'projects answered under v2 re-confirm these obligations \(#254\)',
    }
    problems = [name for name, pattern in clauses.items() if not re.search(pattern, field, re.I)]
    means = re.findall(r'^- \*\*Yes means:\*\* (.*?)(?=^- \*\*|\Z)', entries[0], re.M | re.S)
    if len(means) != 1:
        return problems + ['expected one Yes means field']
    yes = re.sub(r'\s+', ' ', means[0]).strip()
    retained = {
        'Yes means: a work-item PR merges by squash and main reaches the release branch only through a sync item':
            r'a work-item PR merges by squash, and `main` reaches the release branch only through a dedicated sync '
            r'work item merged with a merge commit\.',
        # Moved from the v2 reason (membership no longer frozen at opening; late Epic-field children must be covered).
        'Yes means: issues that gain the Epic field after opening are members':
            r'membership includes issues that gain the epic field after branch opening\.',
        # Moved from the v2 reason (the gate derives epic release stage status from the children).
        'Yes means: the ledger is reconciled from the fields, Work items list and merged release PRs':
            r'reconcile the fields, work items list and merged release prs',
        'Yes means: yes requires closed children, complete evidence and merged closing PRs':
            r'yes requires closed children, complete evidence and merged closing prs',
    }
    return problems + [name for name, pattern in retained.items() if not re.search(pattern, yes, re.I)]


def release_pending(t, workflow, text, label, now):
    """Run the real pending-changes.sh against `text`. `now` is the entry's Meaning version (None: the field is
    absent or at 1, so no answer can resurface). An answer recorded under an older meaning resurfaces once, as
    `answered under meaning v<old>, now v<now>`; an answer at the current version stays quiet."""
    (workflow / 'CHANGES.md').write_text(text)
    project = t.sandbox / 'release-adopter'
    project.mkdir(exist_ok=True)  # A plain fixture directory: no git writes needed.
    for version, old in (('implicit', 1), ('v1', 1), ('v2', 2), ('v3', 3)):
        notes = 'original answer' if version == 'implicit' else f're-confirmed (meaning {version})'
        (project / 'WORKFLOW-ADOPTION.md').write_text(
            '| Change | Answer | Date | Notes |\n|---|---|---|---|\n'
            f'| release-branch-workflow | yes | 2026-11-04 | {notes} |\n')
        result = subprocess.run(['bash', str(workflow / 'pending-changes.sh'), str(project)],
                                env=t.env, capture_output=True, text=True, timeout=30)
        t.arms += 1
        lines = [line for line in result.stdout.splitlines() if line.startswith('  - release-branch-workflow ')]
        want = now is not None and now > old
        notice = f'  - release-branch-workflow — answered under meaning v{old}, now v{now} — '
        if result.returncode or result.stderr:
            t.failures.append(f'{label}/{version}: pending command failed: {result.stderr}')
        if (want and (len(lines) != 1 or not lines[0].startswith(notice)
                      or 'Answered, but the meaning has changed since' not in result.stdout)
                or not want and lines):
            t.failures.append(f'{label}/{version}: expected resurfaced={want}'
                              + (f' as v{old} to v{now}' if want else '') + f', got {lines!r}')


# A158 (#1187): marks in the arm's copy of the gate, never in the gate itself. Each is a ':' builtin with a redirect (no
# process, no wait), and the file's modification time is the instant: (name, text in the gate, its replacement).
MARKS = (
    ('armed', '( sleep 10 ||', '( : > "$EPIC_LOG.t-armed"; sleep 10 ||'),
    ('fired', ': > "$buffer/timed-out"', ': > "$EPIC_LOG.t-fired"; : > "$buffer/timed-out"'),
    ('grace-expired', 'kill -KILL -- "-$worker" )',
     ': > "$EPIC_LOG.t-grace-expired"; kill -KILL -- "-$worker" )'),
    ('worker-exit', 'kill -KILL -- "-$worker" >/dev/null 2>&1',
     ': > "$EPIC_LOG.t-worker-exit"; kill -KILL -- "-$worker" >/dev/null 2>&1'),
)


def mtime(path):
    try:
        return os.stat(path).st_mtime
    except OSError:
        return None


def seconds(begin, end):
    """An instant that was not measured reads absent, never 0."""
    return 'absent' if begin is None or end is None else f'{end - begin:.2f}'


def hung_fields(log, ready, receipt, started, returned, elapsed):
    """One arm's A158 fields as text. started and returned are wall clock; returned is None when the 14 s limit
    expired."""
    marks = {name: mtime(f'{log}.t-{name}') for name, _, _ in MARKS}
    try:
        ready_at = float(ready.read_text())
    except (OSError, ValueError):
        ready_at = None
    try:
        load1 = f'{os.getloadavg()[0]:.2f}'
    except OSError:
        load1 = 'absent'
    fields = {
        'elapsed': elapsed,
        'startup': seconds(started, marks['armed']),
        'ready': seconds(started, ready_at),
        'receipt': seconds(started, mtime(receipt)),
        'fired': seconds(started, marks['fired']),
        'cleanup': seconds(marks['fired'], marks['worker-exit']),
        'grace_expired': 'no' if marks['grace-expired'] is None else 'yes',
        'tail': seconds(marks['worker-exit'], returned),
        'load1': load1,
    }
    return ' '.join(f'{key}={value}' for key, value in fields.items())


def process_count():
    try:
        listing = subprocess.run(['ps', '-A', '-o', 'pid='], capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        return 'absent'
    return len(listing.stdout.split()) if listing.returncode == 0 else 'absent'


def dependency_hang(t, e, missing, early_exit=False, faults=()):
    # faults is private to S1386/S1387 (#1187): (old, new) substitutions on the gate copy, applied before the marks.
    before = len(t.failures)
    label = missing + (" early-parent-exit" if early_exit else " live-parent")
    clone = t.sandbox / ('hung-' + label.replace(' ', '-'))
    (clone / 'skills/pre-merge-review').mkdir(parents=True)
    (clone / 'lib').mkdir()
    for lib in (t.root / 'lib').iterdir():
        if missing == 'helper' and lib.name == 'model-record-epic.py':
            continue
        (clone / 'lib' / lib.name).symlink_to(lib)
    gate = clone / 'skills/pre-merge-review/model-record-gate.sh'
    shutil.copyfile(t.root / 'skills/pre-merge-review/model-record-gate.sh', gate)
    text = gate.read_text()
    for old, new in tuple(faults) + tuple((old, new) for _, old, new in MARKS):
        if text.count(old) != 1:
            t.failures.append(f'{label}: the gate copy holds {old!r} {text.count(old)} times, expected once')
        text = text.replace(old, new)
    gate.write_text(text)
    saved = t.env['PATH']
    if missing == 'python':
        no_python = t.sandbox / ('hung-no-python-' + str(early_exit)); no_python.mkdir()
        script = no_python / 'python3'; script.write_text('#!/bin/sh\nexit 127\n'); script.chmod(0o755)
        t.env['PATH'] = str(no_python) + os.pathsep + saved
    # The 10s watchdog plus 2s grace may legitimately leave the child alive
    # within that bound. Schedule its witness strictly after 12s, never at 6s.
    marker_after = 12.5
    d = e.world(); d['_fault'] = {'key': 'pulls/648', 'mode': 'hung-descendant',
                                'marker_after': marker_after, 'early_exit': early_exit}
    Path(t.env['EPIC_DATA']).write_text(json.dumps(d))
    receipt = Path(t.env['EPIC_LOG'] + '.pids')
    survived = Path(t.env['EPIC_LOG'] + '.orphan-survived')
    ready = Path(t.env['EPIC_LOG'] + '.orphan-ready')
    marks = [Path(f"{t.env['EPIC_LOG']}.t-{name}") for name, _, _ in MARKS]
    for path in (receipt, survived, ready, *marks):
        path.unlink(missing_ok=True)
    supervisor = (os.getpid(), os.getpgrp())
    sentinel = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(30)'],
                                start_new_session=True, stdin=subprocess.DEVNULL,
                                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    started = time.time()  # the marks' clock
    start = time.monotonic()
    p = subprocess.Popen(['bash', str(gate), '648'], cwd=t.sandbox / 'project', env=t.env,
                         text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=True)
    t.arms += 1
    out = err = returned = None
    measured, expired, completed = 'absent', False, False
    try:
        try:
            out, err = p.communicate(timeout=14)  # 12s contract + 2s scheduling tolerance
            elapsed = time.monotonic() - start
            returned = time.time()
            measured = f'{elapsed:.2f}'
            if p.returncode or not e.accepts(out, err, 'unchecked'):
                t.failures.append(f'{label} hung initial: expected unchecked without block; {out!r} {err!r}')
            if elapsed > 14:
                t.failures.append(f'{label} hung initial exceeded bound: {elapsed:.2f}s')
        except subprocess.TimeoutExpired:
            measured, expired = '>14.00', True
            t.failures.append(f'{label} hung initial exceeded 12s + 2s tolerance')
        if not receipt.exists():
            t.failures.append(f'{label}: hung initial injection not reached')
        else:
            record = json.loads(receipt.read_text())
            if not ready.exists():
                t.failures.append(f'{label}: child did not reach marker delay')
            else:
                # Observe past the witness even if the gate returned quickly.
                time.sleep(max(0, float(ready.read_text()) + marker_after + 0.5 - time.time()))
            for pid in record['pids']:
                try:
                    os.kill(pid, 0)
                    t.failures.append(f'{label}: descendant {pid} survived')
                except ProcessLookupError:
                    pass
            for group in set((record['pgid'], record['child_pgid'])):
                assert group != supervisor[1], 'fixture must own separate groups'
                try:
                    os.killpg(group, 0)
                    t.failures.append(f'{label}: descendant group {group} survived')
                except ProcessLookupError:
                    pass
            if survived.exists():
                t.failures.append(f'{label}: orphan survival marker written')
        if sentinel.poll() is not None:
            t.failures.append(f'{label}: unrelated sentinel was killed')
        os.kill(supervisor[0], 0)
        if (os.getpid(), os.getpgrp()) != supervisor:
            t.failures.append(f'{label}: test supervisor identity changed')
        completed = True
    finally:
        # A158: report before the cleanup below kills anything, also when the arm raises.
        try:
            code = sentinel.poll()  # taken before the extra wait, which outlives the sentinel
            if expired:
                # The failure stands. This wait decides nothing; it lets a late gate finish writing its marks.
                try:
                    out, err = p.communicate(timeout=30)
                except subprocess.TimeoutExpired:
                    pass
            fields = hung_fields(t.env['EPIC_LOG'], ready, receipt, started, returned, measured)
            print(f'hung-arm {label}: {fields}', flush=True)
            if not completed or len(t.failures) > before:
                t.failures[before:] = [f'{failure} [{fields}]' for failure in t.failures[before:]]
                print(f"hung-arm {label} detail: exit={'running' if p.returncode is None else p.returncode} "
                      f"sentinel={'alive' if code is None else code} processes={process_count()} "
                      f"stdout={'absent' if out is None else repr(out[:300])} "
                      f"stderr={'absent' if err is None else repr(err[-600:])}", flush=True)
        finally:
            if sentinel.poll() is None:
                sentinel.kill()
            sentinel.wait()
            groups = [p.pid]
            if receipt.exists():
                record = json.loads(receipt.read_text()); groups += [record['pgid'], record['child_pgid']]
            for group in set(groups):
                assert group != os.getpgrp()
                try: os.killpg(group, signal.SIGKILL)
                except ProcessLookupError: pass
            p.communicate()
            t.env['PATH'] = saved


def scenario(n, t, e):
    if n in (579, 580, 581):
        t.pr_number = 662
        if n == 579:
            d = bundle(e)
            final = 'model-record: epic #655 inherited Discovery, Planning, Test and Implementation checked for 4 children\n'
            control = json.loads(json.dumps(d))
            for c in (647, 651, 660, 663):
                control[f'issues/{c}/timeline'] = control[f'issues/{c}/timeline'][:1]
            t.run(control, label='control: complete bundle without self events', exact=final)
            assert e.accepts(final, '', 'pass', attributed=True, exact=final)
            assert not e.accepts(final.replace('4 children', '3 children'), '', 'pass', exact=final)
            t.run(d, label='actual bundle self references', exact=final)
            for c in (647, 651, 660, 663):
                d[f'issues/{c}/comments'] = e.comments(*(e.marker(s) for s in e.STAGES if s != 'Test'))
            d['issues/647/comments'].append(e.comments(e.skip('skip=Test'))[0])
            # Pin the complete release-wide skip output, not just absence of blocks.
            expected = ('model-record: epic #655 release PR #662 a pipeline-override waived inherited stage absence for all children: skip=Test\n' + final)
            control = json.loads(json.dumps(d))
            for c in (647, 651, 660, 663):
                control[f'issues/{c}/timeline'] = control[f'issues/{c}/timeline'][:1]
            t.run(control, label='control: release-wide skip without self events', exact=expected)
            assert e.accepts(expected, '', 'pass', attributed=True, exact=expected)
            assert not e.accepts(final, '', 'pass', exact=expected)
            t.run(d, label='actual bundle release-wide Test skip', exact=expected)
        elif n == 580:
            for kind in ('open', 'wrong-base', 'merged-elsewhere'):
                d = bundle(e)
                # Isolate invalid-closer detection from F1: remove only self events.
                for c in (647, 651, 660, 663):
                    d[f'issues/{c}/timeline'] = d[f'issues/{c}/timeline'][:1]
                p = e.pr(9000, 647, 'release/655-bundle')
                if kind == 'open': p.update(state='open', merged_at=None, merged=False)
                elif kind == 'wrong-base': p['base']['ref'] = 'trunk'
                else: p['base']['ref'] = 'release/999-elsewhere'
                d['pulls/9000'] = p; d['issues/9000/comments'] = []; d['pulls/9000/reviews'] = []
                d['issues/647/timeline'].append({'id': 9000, 'created_at': e.STAMP,
                    'event': 'cross-referenced', 'source': {'issue': dict(p,
                        pull_request={'url': f'https://api.github.com/repos/{e.REPO}/pulls/9000'})}})
                t.run(d, 'block', ('child #647', 'closing PR #9000'), kind)
        else:
            d = bundle(e); d['pulls/662/reviews'] = []
            t.run(d, 'block', ('release PR #662', 'Review'), 'release Review still required')
            # A different PR with the release head/base is still a child closer;
            # exclusion must use identity, not merely branch shape.
            d = bundle(e)
            for c in (647, 651, 660, 663):
                d[f'issues/{c}/timeline'] = d[f'issues/{c}/timeline'][:1]
            other = e.pr(9001, 647, 'trunk')
            other.update(state='open', merged=False, merged_at=None)
            other['head']['ref'] = 'release/655-bundle'
            d['pulls/9001'] = other
            d['issues/9001/comments'] = []; d['pulls/9001/reviews'] = []
            d['issues/647/timeline'].append({'id': 9001, 'created_at': e.STAMP,
                'event': 'cross-referenced', 'source': {'issue': dict(other,
                    pull_request={'url': f'https://api.github.com/repos/{e.REPO}/pulls/9001'})}})
            t.run(d, 'block', ('child #647', 'closing PR #9001'), 'same shape, different PR identity')
    elif n == 582:
        e.scenario(565, t)
    elif n in (583, 584):
        for early_exit in (False, True):
            dependency_hang(t, e, 'helper' if n == 583 else 'python', early_exit)
    elif n == 588:
        baseline = (t.root / 'test/fixtures/baseline/CHANGES.md.snapshot').read_text()
        current = (t.root / 'CHANGES.md').read_text()
        for label, text in (('snapshot', baseline), ('current', current)):
            section = text.split('## process-multi-agent-roles\n', 1)[1].split('\n## ', 1)[0]
            assert '**Meaning version:** 5' in section, label + ': process-multi-agent-roles is not at Meaning version 5'
            assert 'stage-selection' in section and 'epic stage-inheritance obligations' in section
            t.failures += [f'{label} release entry: ' + x for x in release_meaning_problems(text)]
        if baseline != current:
            t.failures.append('CHANGES.md must match approved process v5 / release v3 snapshot')
        # Only the release entry is varied. The shared parser and real CLI run
        # unchanged in an isolated workflow, never editing production files.
        workflow = t.sandbox / 'release-workflow'; workflow.mkdir()
        shutil.copyfile(t.root / 'pending-changes.sh', workflow / 'pending-changes.sh')
        (workflow / 'lib').symlink_to(t.root / 'lib', target_is_directory=True)
        release_pending(t, workflow, baseline, 'approved snapshot control', 3)
        prefix, entry = baseline.split('## release-branch-workflow\n', 1)
        entry, suffix = entry.split('\n## ', 1)
        field = re.search(r'^- \*\*Meaning version:\*\* .*?(?=^- \*\*)', entry, re.M | re.S).group()
        # (mutant entry, the Meaning version pending-changes.sh then reads: None = at 1 or absent, nothing resurfaces)
        mutants = {
            'field removed': (entry.replace(field, ''), None),
            'version left at 2': (re.sub(r'(\*\*Meaning version:\*\* )\d+', r'\g<1>2', entry, count=1), 2),
            'version left at 1': (re.sub(r'(\*\*Meaning version:\*\* )\d+', r'\g<1>1', entry, count=1), None),
            'reason missing': (entry.replace(field, '- **Meaning version:** 3\n'), 3),
            'sync sentence missing from Yes means': (
                re.sub(r'A work-item PR merges by squash,.*?merge commit\.\s*', '', entry, flags=re.S), 3),
        }
        for label, (mutant, now) in mutants.items():
            text = prefix + '## release-branch-workflow\n' + mutant + '\n## ' + suffix
            assert release_meaning_problems(text), label + ' escaped entry oracle'
            release_pending(t, workflow, text, 'mutation: ' + label, now)
        release_pending(t, workflow, current, 'current CHANGES.md', 3)

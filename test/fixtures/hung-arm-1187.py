#!/usr/bin/env python3
"""Scenario driver for S1386 and S1387 (#1187; A158 Decision 2): what a hung-fetch arm reports.

Usage: python3 hung-arm-1187.py <scenario number> <repo root> <sandbox>

Seam: `dependency_hang(t, e, missing, early_exit, faults=())` of test/fixtures/release-663.py. `faults` is private to
these two cases: (old, new) substitutions on the arm's copy of the gate, each old text exactly once. No limit of the
arm or of the gate is changed by any of them.
"""
import contextlib
import importlib.util
import io
import re
import sys
from pathlib import Path

sys.dont_write_bytecode = True

FIELDS = ('elapsed', 'startup', 'ready', 'receipt', 'fired', 'cleanup', 'grace_expired', 'tail', 'load1')
NUMBER = re.compile(r'^\d+(\.\d+)?$')
# Removed after the watchdog was stopped, so every mark that was written is gone before the arm reads it.
STOP_WATCHDOG = 'kill -TERM -- "-$watchdog" >/dev/null 2>&1'
NO_MARKS = ((STOP_WATCHDOG, 'rm -f "$EPIC_LOG.t-armed" "$EPIC_LOG.t-fired" "$EPIC_LOG.t-worker-exit"; '
             + STOP_WATCHDOG),)
# The watchdog mark's own text a second time, in a comment: the arm must refuse a text that occurs twice.
END_WATCHDOG = 'wait "$watchdog" 2>/dev/null'
DOUBLED = ((END_WATCHDOG, END_WATCHDOG + '\n  # ( sleep 10 ||'),)
# A slow cleanup: 3 s pass before Ruby's final kills, more than the watchdog's 2 s grace.
KILLS = "  groups.each { |id| signal.call('KILL', -id) unless id == Process.getpgrp }\n"
SLOW_CLEANUP = ((KILLS, '  sleep 3\n' + KILLS),)
# A slow start: 5 s pass before the watchdog starts, so the gate cannot return within the arm's 14 s.
SLOW_START = (('( sleep 10 ||', 'sleep 5; ( sleep 10 ||'),)

failures = []


def check(cond, message):
    if not cond:
        failures.append(message)
    return bool(cond)


def load(root, name, file):
    spec = importlib.util.spec_from_file_location(name, root / 'test/fixtures' / file)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class Arm:
    """One run of dependency_hang: its added failures, its printed lines and what it raised."""

    def __init__(self, t, e, release, missing, early_exit, faults):
        label = missing + (' early-parent-exit' if early_exit else ' live-parent')
        self.label, before, printed, self.raised = label, len(t.failures), io.StringIO(), None
        try:
            with contextlib.redirect_stdout(printed):
                release.dependency_hang(t, e, missing, early_exit, faults=faults)
        except Exception as error:  # reported by the caller of this arm
            self.raised = error
        self.failures = t.failures[before:]
        del t.failures[before:]
        lines = printed.getvalue().splitlines()
        for line in lines + ['arm failure: ' + f for f in self.failures]:
            print(line[:1500])
        self.lines = [x for x in lines if x.startswith(f'hung-arm {label}: ')]
        self.details = [x for x in lines if x.startswith(f'hung-arm {label} detail: ')]

    def fields(self, what):
        """The fields of the one hung-arm line, or None."""
        if not check(len(self.lines) == 1, f'{what}: expected one "hung-arm {self.label}: ..." line, '
                     f'found {len(self.lines)}'):
            return None
        pairs = [part.partition('=') for part in self.lines[0].split(': ', 1)[1].split(' ')]
        if not check(tuple(k for k, _, _ in pairs) == FIELDS and all(sep for _, sep, _ in pairs),
                     f'{what}: the line does not hold the fields {", ".join(FIELDS)} in that order: {self.lines[0]}'):
            return None
        return {k: v for k, _, v in pairs}

    def clean(self, what):
        check(self.raised is None, f'{what}: the arm raised {type(self.raised).__name__}: {self.raised}')
        check(not self.failures, f'{what}: the arm failed: {self.failures[:3]}')
        check(not self.details, f'{what}: a passing arm printed a detail line')


def numbers(values, keys, what):
    good = True
    for key in keys:
        good = check(NUMBER.match(values[key]), f'{what}: {key}={values[key]!r}, expected a number of seconds') and good
    return {k: float(values[k]) for k in keys} if good else None


def s1386(t, e, release):
    what = 'passing arm'
    arm = Arm(t, e, release, 'helper', False, ())
    arm.clean(what)
    values = arm.fields(what)
    if values:
        check(values['grace_expired'] in ('yes', 'no'), f'{what}: grace_expired={values["grace_expired"]!r}')
        n = numbers(values, [k for k in FIELDS if k != 'grace_expired'], what)
        if n:
            # The values must hang together: the watchdog sleeps 10 s, and the three parts make up the whole.
            check(n['fired'] - n['startup'] >= 9.5, f'{what}: fired - startup is under the 10 s timer: {arm.lines[0]}')
            check(abs(n['elapsed'] - n['fired'] - n['cleanup'] - n['tail']) <= 0.5,
                  f'{what}: elapsed is not fired + cleanup + tail: {arm.lines[0]}')
            check(n['ready'] <= n['receipt'] + 0.1 <= n['fired'] + 0.1,
                  f'{what}: ready, receipt and fired are out of order: {arm.lines[0]}')

    what = 'arm whose marks are gone'
    arm = Arm(t, e, release, 'python', False, NO_MARKS)
    arm.clean(what)
    values = arm.fields(what)
    if values:
        for key in ('startup', 'fired', 'cleanup', 'tail'):
            check(values[key] == 'absent', f'{what}: {key}={values[key]!r}, expected absent')
        check(values['grace_expired'] in ('yes', 'no'), f'{what}: grace_expired={values["grace_expired"]!r}')
        numbers(values, ('elapsed', 'ready', 'receipt', 'load1'), what)

    what = 'arm whose watchdog mark text occurs twice'
    arm = Arm(t, e, release, 'helper', True, DOUBLED)
    check(arm.raised is None, f'{what}: the arm raised {type(arm.raised).__name__}: {arm.raised}')
    check(any('sleep 10' in f for f in arm.failures), f'{what}: no failure names the doubled text: {arm.failures[:3]}')

    class Raising:
        """The assertion adapter of epic-651.py, except that the arm raises when it judges the gate's output."""

        def __getattr__(self, name):
            return getattr(e, name)

        def accepts(self, *args, **kwargs):
            raise RuntimeError('lme1187 injected')

    what = 'arm that raises'
    arm = Arm(t, Raising(), release, 'python', True, ())
    check(isinstance(arm.raised, RuntimeError) and str(arm.raised) == 'lme1187 injected',
          f'{what}: the injected exception did not come through: {arm.raised!r}')
    arm.fields(what)


def check_failed_arm(arm, what):
    """Every FAIL message keeps the check's name and ends with the fields; one detail line follows."""
    check(arm.raised is None, f'{what}: the arm raised {type(arm.raised).__name__}: {arm.raised}')
    values = arm.fields(what)
    if values:
        for message in arm.failures:
            check(message.startswith(arm.label) and f'elapsed={values["elapsed"]} ' in message
                  and f'cleanup={values["cleanup"]} ' in message and f'load1={values["load1"]}' in message,
                  f'{what}: a failure does not name its check, elapsed and cleanup: {message[:400]}')
    if check(len(arm.details) == 1, f'{what}: expected one detail line, found {len(arm.details)}'):
        detail = arm.details[0]
        for pattern in (r' exit=(0|running)\b', r' sentinel=alive\b', r' processes=([1-9]\d*|absent)\b',
                        r' stdout=', r' stderr='):
            check(re.search(pattern, detail), f'{what}: the detail line lacks {pattern!r}: {detail[:600]}')
    return values


def s1387(t, e, release):
    what = 'slow cleanup'
    arm = Arm(t, e, release, 'helper', False, SLOW_CLEANUP)
    check(any('survived' in f for f in arm.failures), f'{what}: the fault gave no survivor failure: {arm.failures[:3]}')
    values = check_failed_arm(arm, what)
    if values:
        check(values['grace_expired'] == 'yes', f'{what}: grace_expired={values["grace_expired"]!r}, expected yes')
        n = numbers(values, ('cleanup',), what)
        if n:
            check(n['cleanup'] >= 1.9, f'{what}: cleanup={values["cleanup"]}, expected the whole 2 s grace')

    what = 'slow start'
    arm = Arm(t, e, release, 'python', False, SLOW_START)
    check(any('exceeded 12s + 2s tolerance' in f for f in arm.failures),
          f'{what}: the fault gave no bound failure: {arm.failures[:3]}')
    values = check_failed_arm(arm, what)
    if values:
        check(values['elapsed'] == '>14.00', f'{what}: elapsed={values["elapsed"]!r}, expected >14.00')
        check(values['grace_expired'] == 'no', f'{what}: grace_expired={values["grace_expired"]!r}, expected no')
        check(values['tail'] == 'absent', f'{what}: tail={values["tail"]!r}, expected absent')
        # cleanup is measured: the arm waits for the gate to return before it reads the marks.
        n = numbers(values, ('startup', 'cleanup'), what)
        if n:
            check(n['startup'] >= 5, f'{what}: startup={values["startup"]}, expected at least the 5 s pause')
    check(len(arm.details) == 1 and ' exit=0 ' in arm.details[0],
          f'{what}: the detail line does not give the exit status of the gate that returned late')


def main():
    number, root, sandbox = sys.argv[1], Path(sys.argv[2]), sys.argv[3]
    e = load(root, 'epic_651', 'epic-651.py')
    release = load(root, 'release_663', 'release-663.py')
    t = e.Check(root, sandbox)
    {'1386': s1386, '1387': s1387}[number](t, e, release)
    for message in failures + t.failures:
        print(f'FAIL S{number}: {message}', file=sys.stderr)
    sys.exit(bool(failures or t.failures))


if __name__ == '__main__':
    main()

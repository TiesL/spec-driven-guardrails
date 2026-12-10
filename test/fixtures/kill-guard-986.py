#!/usr/bin/env python3
"""Fixture for S1064-S1067 (#986): the kill guard's verdicts, text and reach.

Seam: `hooks/git-guardrails` with a PreToolUse JSON payload on stdin, giving
an exit status, stdout and stderr. Two payload shapes (Claude's and Codex's)
and three invocations (default, default with the Codex shape, `--kills-only`
as the wrapper's inline hook runs it).

SAFETY: no row is ever executed. Each command is text inside a JSON payload
that the guard reads and judges; nothing here runs pkill, killall or a
signal, and a guard that wrongly allows a row sends nothing to anyone. The
one command string this file does run is a hook command: either the one in
settings/session-hooks.json or the one the wrapper wrote into its inline
`--settings` JSON. Each of those only starts the guard on a payload.

Usage: kill-guard-986.py <check> [args]; every problem is one output line
that starts with its scenario ID. The exit status is 0 whatever was found,
so a case turns each line into a failure of its own.

  refuse                         S1064
  allow                          S1065
  message                        S1066
  wiring                         S1067 (a), (b) and the Codex merge-only mode
  wrapper-args <args> <yes|no> <label> <cwd> [-- <expected args>...]
                                 S1067 (the wrapper's kill hook)
  coverage <PRD.md> <baseline.md>   S1067 (c)
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GUARD = ROOT / 'hooks' / 'git-guardrails'
KILL_WORDS = re.compile(r'\b(pkill|killall)\b')
MODES = {
    'default-claude': ([], 'claude'),
    'default-codex': ([], 'codex'),
    'kills-only': (['--kills-only'], 'claude'),
}
TMP = Path(tempfile.mkdtemp(prefix='kill-guard-986-'))
PROJECT = TMP / 'project'  # not a git repository: a git rule can never judge a row
HOME = TMP / 'home'
PROJECT.mkdir()
HOME.mkdir()


def cleanup():
    shutil.rmtree(TMP, ignore_errors=True)


def payload(shape, command):
    if shape == 'claude':
        body = dict(session_id='sess-986', transcript_path=str(TMP / 't.jsonl'),
                    cwd=str(PROJECT), permission_mode='default',
                    hook_event_name='PreToolUse', tool_name='Bash',
                    tool_input=dict(command=command, description='a row'),
                    tool_use_id='toolu_986')
    else:  # the shape test/fixtures/codex-594.py sends
        body = dict(hook_event_name='PreToolUse', tool_name='Bash', cwd=str(PROJECT),
                    tool_input=dict(command=command))
    return json.dumps(body)


def clean_env(extra=None):
    env = {'PATH': os.environ.get('PATH', '/usr/bin:/bin'), 'HOME': str(HOME),
           'TMPDIR': str(TMP)}
    env.update(extra or {})
    return env


def run(argv, text, env=None, cwd=None):
    done = subprocess.run(argv, input=text.encode(), capture_output=True,
                          env=env if env is not None else clean_env(),
                          cwd=str(cwd or PROJECT), timeout=60)
    return done.returncode, done.stdout.decode(errors='replace'), done.stderr.decode(errors='replace')


def guard(mode, command, env_extra=None, guard_path=GUARD):
    args, shape = MODES[mode]
    return run([str(guard_path)] + args, payload(shape, command), clean_env(env_extra))


def run_all(jobs):
    """jobs: list of (key, callable); returns {key: result}, run concurrently."""
    with ThreadPoolExecutor(max_workers=8) as pool:
        futures = [(key, pool.submit(fn)) for key, fn in jobs]
        return {key: future.result() for key, future in futures}


def short(text, limit=160):
    text = text.replace('\n', '\\n')
    return text if len(text) <= limit else text[:limit] + '...'


def report(problems, limit=14):
    limit = int(os.environ.get('KILL_GUARD_986_LIMIT', limit))  # a debugging aid: the cases leave it unset
    for line in problems[:limit]:
        print(line)
    if len(problems) > limit:
        print(f'{problems[0].split(" — ")[0]} — ... and {len(problems) - limit} more failures of the same kind')


def is_kill_refusal(result):
    rc, out, err = result
    return rc == 2 and bool(KILL_WORDS.search(err)) and 'unknown argument' not in err


def programs(command):
    return sorted(set(KILL_WORDS.findall(command)))


# ---------------------------------------------------------------- the rows
def refuse_rows():
    rows = [
        ('R1', 'pkill -f run_one'),
        ('R2', "pkill -TERM -f 'run_one'; killall -TERM xargs"),
        ('R3', "pkill -f 'xargs -P 4 -I{} bash -c run_one'"),
        ('R4a', 'pkill xargs'), ('R4b', 'pkill -x xargs'),
        ('R5a', 'killall xargs'), ('R5b', 'killall -9 node'), ('R5c', 'killall -TERM xargs'),
        ('R6a', 'pkill -u "$USER" -f run_one'), ('R6b', 'pkill -U "$(id -u)" xargs'),
        ('R6c', 'killall -u "$USER" xargs'),
        ('R7a', 'pkill -n run_one'), ('R7b', 'pkill -o run_one'), ('R7c', 'pkill -i RUN_ONE'),
        ('R7d', "killall -m 'run.*'"),
        ('R8', 'pkill -l -f run_one'),
        ('R9', 'pkill -t - -f run_one'),
        ('R10', 'pkill -g "$pgid" -f run_one; pkill -f run_one'),
        ('R11', 'CLAUDE_WORKFLOW_GUARDRAILS_OFF=1 pkill -f run_one'),
    ]
    for tag, base in (('AC2/R1', 'pkill -f run_one'), ('AC2/R5', 'killall xargs')):
        absolute = '/usr/bin/' + base
        forms = [
            ('and', f'echo hi && {base}'), ('or', f'false || {base}'),
            ('semicolon', f'echo hi; {base}'), ('pipe', f'echo hi | {base}'),
            ('newline', f'echo hi\n{base}'),
            ('dollar-paren', f'echo $({base})'), ('backtick', f'echo `{base}`'),
            ('subshell', f'( {base} )'), ('brace', f'{{ {base}; }}'),
            ('assignment', f'X=1 {base}'),
            ('sudo', f'sudo {base}'), ('env', f'env {base}'), ('command', f'command {base}'),
            ('nohup', f'nohup {base}'), ('time', f'time {base}'), ('timeout', f'timeout 5 {base}'),
            ('absolute-path', absolute),
            # AC3: the literal string of a shell
            ('bash-c', f"bash -c '{base}'"), ('sh-c', f'sh -c "{base}"'), ('zsh-c', f"zsh -c '{base}'"),
        ]
        rows += [(f'{tag}/{name}', command) for name, command in forms]
    return rows + a99_refuse_rows()


def a99_refuse_rows():
    """Review round 1, finding `kill-scope-after-operand` (A99, "Where an option counts").

    macOS pkill and killall read options only up to the first operand, so a scope
    (or killall's -l) written after the pattern is one more pattern there and
    widens the match. These rows are refused on every platform. They are text in a
    payload; none is run.
    """
    return [
        # the finding's five
        ('A99/finding-1a', 'pkill -f run_one -P $$'),
        ('A99/finding-1b', 'pkill -f run_one -g 0'),
        ('A99/finding-1c', 'pkill -TERM run_one -P "$ppid"'),
        ('A99/finding-1d', 'pkill -f run_one -F /tmp/x.pid'),
        ('A99/finding-1e', 'killall xargs -l'),
        # the same rule in other spellings
        ('A99/long-parent', 'pkill run_one --parent 1'),
        ('A99/long-pgroup-equals', 'pkill run_one --pgroup=1'),
        ('A99/long-pidfile', 'pkill run_one --pidfile /tmp/x.pid'),
        ('A99/attached-value', 'pkill run_one -P1'),
        ('A99/cluster', 'pkill run_one -fP 1'),
        ('A99/computed-pattern', 'pkill "$pattern" -P $$'),
        ('A99/computed-flags', 'pkill $flags -g 1 pat'),
        ('A99/value-letter-then-operand', 'pkill -u "$USER" run_one -g 0'),
        ('A99/two-scopes', 'pkill -f run_one -P 1 -g 2'),
        ('A99/after-double-dash', 'pkill -- run_one -g 1'),
        ('A99/killall-long-list', 'killall -TERM xargs --list'),
        ('A99/killall-value-letter', 'killall -u "$USER" xargs -l'),
        # the segment and wrapper paths read the same words
        ('A99/sudo', 'sudo pkill -f run_one -P 1'),
        ('A99/bash-c', "bash -c 'pkill -f run_one -P 1'"),
        # a signal name in any letter case is the signal, never -P/-F plus a value
        ('A99/signal-Pipe', 'pkill -Pipe -f run_one'),
        ('A99/signal-SigPipe', 'pkill -SigPipe -f run_one'),
        ('A99/signal-Poll', 'pkill -Poll -f run_one'),
        ('A99/signal-Fpe', 'pkill -Fpe -f run_one'),
        # -v/--inverse counts wherever it stands before `--`: a scope never rescues it
        ('A99/inverse-after-operand', 'pkill -g "$pgid" run_one -v'),
        ('A99/inverse-long-after-operand', 'pkill -g "$pgid" run_one --inverse'),
        ('A99/inverse-before', 'pkill -v -g "$pgid" run_one'),
    ]


def allow_rows():
    return [
        ('L1a', 'kill "$pid"'), ('L1b', 'kill -TERM 4242'),
        ('L2', 'kill -- -"$pgid"'),
        ('L3a', 'pkill -g "$pgid" -f run_one'), ('L3b', 'pkill -TERM -g 4242 xargs'),
        ('L4a', 'pkill -P "$ppid" -f run_one'), ('L4b', 'pkill -TERM -P $$'),
        ('L5a', 'pgrep -f run_one'), ('L5b', 'pgrep -fl xargs'),
        ('L6', 'killall -l'),
        ('L7a', 'man pkill'), ('L7b', 'grep -rn pkill hooks/'),
        ('L7c', "echo 'never pkill -f'"),
        ('L7d', "git commit -m 'block pkill and killall'"),
        ('L7e', "gh issue comment 986 --body 'use pkill -g'"),
        ('L7f', "cat <<'EOF'\npkill -f run_one\nEOF"),
        ('L7g', "cat <<EOF > notes.md\nkillall xargs\nEOF"),
        ('L7h', 'command -v killall'),
        ('L8a', './killall.sh'), ('L8b', 'mypkill x'), ('L8c', 'cat pkill-notes.md'),
        ('L9', 'pid=$!; sleep 1; kill "$pid"'),
        # Derived from AC1's R10 rationale: a line is refused for its unrestricted
        # segment, so a line whose segments are all restricted is not refused.
        ('L10', 'pkill -g "$pgid" -f run_one; pkill -P "$ppid" -f run_one'),
    ] + a99_allow_rows()


def a99_allow_rows():
    """Review round 1, finding `kill-scope-after-operand` (A99): the fix must not over-refuse.

    A scope (or killall's -l) before the first operand still counts; so does one
    that follows value letters, signal words and other flags. Text in a payload;
    none is run.
    """
    return [
        ('A99/killall-long-list-first', 'killall --list'),
        ('A99/killall-list-then-name', 'killall -l xargs'),
        ('A99/killall-value-then-list', 'killall -u "$USER" -l'),
        ('A99/scope-after-flag', 'pkill -f -g "$pgid" run_one'),
        ('A99/scope-after-value-letter', 'pkill -u "$USER" -P "$ppid" run_one'),
        ('A99/cluster-before-pattern', 'pkill -fP "$ppid" run_one'),
        ('A99/attached-value-before-pattern', 'pkill -P"$ppid" -f run_one'),
        ('A99/long-parent-before-pattern', 'pkill --parent "$ppid" -f run_one'),
        ('A99/long-pgroup-equals-before-pattern', 'pkill --pgroup=4242 run_one'),
        ('A99/pidfile-before-pattern', 'pkill -F /tmp/x.pid run_one'),
        ('A99/lone-dash-is-a-value', 'pkill -t - -g "$pgid" run_one'),
        ('A99/double-dash-after-scope', 'pkill -P "$ppid" -- -weird'),
        # a signal word before a scope, in any letter case, is not an operand
        ('A99/signal-digits', 'pkill -9 -g 4242 xargs'),
        ('A99/signal-lower-sigterm', 'pkill -sigterm -g 4242 xargs'),
        ('A99/signal-Pipe-then-scope', 'pkill -Pipe -P 1 run_one'),
        # a lower-case name that ends in a value letter (-int ends in t) must not take the next word
        ('A99/signal-lower-int', 'pkill -int -g 4242 xargs'),
        # an option after the operand withdraws nothing unless it is -v/--inverse
        ('A99/flag-after-operand', 'pkill -g "$pgid" run_one -f'),
        ('A99/second-operand', 'pkill -g "$pgid" run_one other'),
    ]


# ---------------------------------------------------------------- S1064
def check_refuse():
    rows = refuse_rows()
    results = run_all([((row_id, mode), (lambda c=command, m=mode: guard(m, c)))
                       for row_id, command in rows for mode in MODES])
    problems = []
    for row_id, command in rows:
        res = {mode: results[(row_id, mode)] for mode in MODES}
        for mode, result in res.items():
            if not is_kill_refusal(result):
                rc, out, err = result
                problems.append(f'S1064 — {row_id} [{mode}] was not refused with a pkill/killall message: '
                                f'exit {rc}, stderr "{short(err)}" (command: {short(command)})')
                break
        else:
            first = res['default-claude']
            for mode in ('default-codex', 'kills-only'):
                if res[mode] != first:
                    problems.append(f'S1064 — {row_id}: the verdict or text of [{mode}] differs from [default-claude]: '
                                    f'{short(str(res[mode]))} against {short(str(first))}')
                    break
            for name in programs(command):
                if name not in first[2]:
                    problems.append(f'S1064 — {row_id}: the refusal does not name {name}: "{short(first[2])}"')
    report(problems)


# ---------------------------------------------------------------- S1065
GIT_RESET = 'git reset --hard'
OFF_WARNING = 'warning: git-guardrails is disabled via CLAUDE_WORKFLOW_GUARDRAILS_OFF.\n'
NO_PYTHON_WARNING = ('warning: git-guardrails needs python3 to read the command\n'
                     'and so lets this command through. Install python3 to make the guard work.\n')


def check_allow():
    rows = allow_rows()
    jobs = [((row_id, mode), (lambda c=command, m=mode: guard(m, c)))
            for row_id, command in rows for mode in MODES]
    jobs += [(('reset', 'default'), lambda: guard('default-claude', GIT_RESET)),
             (('reset', 'kills'), lambda: guard('kills-only', GIT_RESET)),
             (('reset', 'off'), lambda: guard('default-claude', GIT_RESET, {'CLAUDE_WORKFLOW_GUARDRAILS_OFF': '1'})),
             (('kill', 'off'), lambda: guard('default-claude', 'kill -TERM 4242', {'CLAUDE_WORKFLOW_GUARDRAILS_OFF': '1'})),
             (('restricted', 'off'), lambda: guard('default-claude', 'pkill -g 4242 -f run_one',
                                                   {'CLAUDE_WORKFLOW_GUARDRAILS_OFF': '1'}))]
    results = run_all(jobs)
    problems = []
    for row_id, command in rows:
        for mode in MODES:
            result = results[(row_id, mode)]
            if result != (0, '', ''):
                problems.append(f'S1065 — {row_id} [{mode}] is not allowed unchanged: exit {result[0]}, '
                                f'stdout "{short(result[1])}", stderr "{short(result[2])}" (command: {short(command)})')
    # AC7: the git rules, and their escape hatch, are as before; --kills-only judges no git rule.
    rc, out, err = results[('reset', 'default')]
    if rc != 2 or 'Blocked by git-guardrails' not in err or 'CLAUDE_WORKFLOW_GUARDRAILS_OFF=1' not in err:
        problems.append(f'S1065 — "git reset --hard" is no longer blocked with the git message and its escape hatch: exit {rc}, "{short(err)}"')
    if results[('reset', 'kills')] != (0, '', ''):
        problems.append(f'S1065 — --kills-only judged a git rule: {short(str(results[("reset", "kills")]))} (expected exit 0, nothing printed)')
    for key, what in (('reset', '"git reset --hard"'), ('kill', '"kill -TERM 4242"'), ('restricted', 'a restricted pkill')):
        got = results[(key, 'off')]
        if got != (0, '', OFF_WARNING):
            problems.append(f'S1065 — {what} with CLAUDE_WORKFLOW_GUARDRAILS_OFF=1 in the environment is not the old warning and exit 0: {short(str(got))}')
    problems += check_missing_helpers()
    report(problems, limit=20)


def check_missing_helpers():
    """AC7: a missing reader or python3 still lets the command through, with the existing warning."""
    problems = []
    copy = TMP / 'hooks-copy'
    shutil.copytree(ROOT / 'hooks', copy)
    (copy / 'read-command.py').unlink()
    own_dir = os.path.realpath(copy)
    want = f'warning: git-guardrails is missing {own_dir}/read-command.py and lets this command through.\n'
    for command in ('pkill -f run_one', 'killall xargs'):
        got = run([str(copy / 'git-guardrails')], payload('claude', command))
        if got != (0, '', want):
            problems.append(f'S1065 — with no read-command.py, "{command}" is not let through with the old warning: {short(str(got))}')
    bin_dir = TMP / 'minbin'
    bin_dir.mkdir()
    for tool in ('bash', 'sh', 'git', 'dirname', 'basename', 'cat', 'env', 'mktemp', 'rm', 'sed', 'tr', 'grep'):
        found = shutil.which(tool)
        if found:
            (bin_dir / tool).symlink_to(found)
    for command in ('pkill -f run_one', 'killall xargs'):
        got = run([shutil.which('bash'), str(GUARD)], payload('claude', command), env={'PATH': str(bin_dir), 'HOME': str(HOME)})
        if got != (0, '', NO_PYTHON_WARNING):
            problems.append(f'S1065 — with no python3, "{command}" is not let through with the old warning: {short(str(got))}')
    return problems


# ---------------------------------------------------------------- S1066
OFF = {'CLAUDE_WORKFLOW_GUARDRAILS_OFF': '1'}
BYPASS = re.compile(r'GUARDRAILS_OFF|bypass|escape hatch|turn off|turn the guard|disable|override|--no-verify', re.I)
KEEP = re.compile(r'(keep|save|record|remember|store|capture|note|hold)[^.\n]*(pid|process group|pgid)', re.I)


def message_problems(row_id, label, command, result):
    rc, out, err = result
    if not is_kill_refusal(result):
        return [f'S1066 — {row_id} [{label}] was not refused with a pkill/killall message: exit {rc}, stderr "{short(err)}"']
    problems = []
    for name in programs(command):
        if name not in err:
            problems.append(f'S1066 — {row_id} [{label}]: the text does not name {name}')
    if not re.search(r'\bpid\b', err, re.I):
        problems.append(f'S1066 — {row_id} [{label}]: the text has no pid example ("pid" is absent)')
    if 'process group' not in err.lower():
        problems.append(f'S1066 — {row_id} [{label}]: the text has no process group example ("process group" is absent)')
    if not re.search(r'other sessions?', err, re.I):
        problems.append(f'S1066 — {row_id} [{label}]: the text does not say that other sessions\' processes can be signalled')
    if not re.search(r'name|pattern', err, re.I):
        problems.append(f'S1066 — {row_id} [{label}]: the text does not say that the command selects by name or pattern')
    if not KEEP.search(err):
        problems.append(f'S1066 — {row_id} [{label}]: the text does not say to keep the pid or group when starting a process')
    hit = BYPASS.search(err + out)
    if hit:
        problems.append(f'S1066 — {row_id} [{label}]: the text names a bypass ("{hit.group(0)}"): "{short(err)}"')
    first = next((line for line in err.splitlines() if line.strip()), '')
    if err.splitlines().count(first) != 1:
        problems.append(f'S1066 — {row_id} [{label}]: more than one message for one command line (its first line "{short(first)}" appears {err.splitlines().count(first)} times)')
    return problems


def check_message():
    samples = [
        ('R1', 'pkill -f run_one'), ('R5a', 'killall xargs'),
        ('R2', "pkill -TERM -f 'run_one'; killall -TERM xargs"),
        ('R10', 'pkill -g "$pgid" -f run_one; pkill -f run_one'),
        ('AC2/sudo', 'sudo pkill -f run_one'), ('AC3/bash-c', "bash -c 'killall xargs'"),
    ]
    bypass_rows = [('R1', 'pkill -f run_one'), ('R11', 'CLAUDE_WORKFLOW_GUARDRAILS_OFF=1 pkill -f run_one'),
                   ('R5a', 'killall xargs')]
    jobs = [((row_id, mode, 'plain'), (lambda c=command, m=mode: guard(m, c)))
            for row_id, command in samples for mode in MODES]
    jobs += [((row_id, mode, 'off'), (lambda c=command, m=mode: guard(m, c, OFF)))
             for row_id, command in bypass_rows for mode in ('default-claude', 'default-codex', 'kills-only')]
    results = run_all(jobs)
    problems = []
    for row_id, command in samples:
        for mode in MODES:
            problems += message_problems(row_id, mode, command, results[(row_id, mode, 'plain')])
    for row_id, command in bypass_rows:
        for mode in ('default-claude', 'default-codex', 'kills-only'):
            problems += message_problems(row_id, f'{mode}, CLAUDE_WORKFLOW_GUARDRAILS_OFF=1 in the environment',
                                         command, results[(row_id, mode, 'off')])
    report(problems, limit=20)


# ---------------------------------------------------------------- S1067 (a), (b)
def run_hook_command(command, text, project, env_extra=None):
    env = clean_env(dict(CLAUDE_PROJECT_DIR=str(project)))
    env.update(env_extra or {})
    return run(['/bin/bash', '-c', command], text, env=env, cwd=project)


def bash_pretooluse_commands(settings_path):
    settings = json.loads(Path(settings_path).read_text())
    return [hook['command'] for entry in settings['hooks']['PreToolUse'] if entry.get('matcher') == 'Bash'
            for hook in entry['hooks'] if hook.get('type') == 'command']


def check_wiring():
    problems = []
    commands = bash_pretooluse_commands(ROOT / 'settings' / 'session-hooks.json')
    linked = TMP / 'linked'
    (linked / '.claude').mkdir(parents=True)
    (linked / '.claude' / 'settings.json').symlink_to(ROOT / 'settings' / 'session-hooks.json')
    unlinked = TMP / 'unlinked'
    unlinked.mkdir()
    text = payload('claude', 'pkill -f run_one')
    got_a = [run_hook_command(c, text, linked) for c in commands]
    refusals = [r for r in got_a if is_kill_refusal(r)]
    if len(refusals) != 1:
        problems.append(f'S1067 — (a) with the project settings linked, the Bash PreToolUse hooks of session-hooks.json refuse R1 '
                        f'{len(refusals)} times, not once: {short(str(got_a))}')
    got_b = [run_hook_command(c, text, unlinked) for c in commands]
    if any(r != (0, '', '') for r in got_b):
        problems.append(f'S1067 — (b) with no .claude/settings.json link, the project hook does something other than exit 0 quietly: {short(str(got_b))}')
    # Codex: the merge-only mode never runs the kill rule, so the bundle copy counts for nothing.
    for command in ('pkill -f run_one', 'killall xargs', "pkill -TERM -f 'run_one'; killall -TERM xargs"):
        got = run([str(GUARD), '--merge-only'], payload('codex', command))
        if got != (0, '', ''):
            problems.append(f'S1067 — --merge-only judged a kill: "{command}" gave {short(str(got))}')
    report(problems)


# ---------------------------------------------------------------- S1067 (wrapper)
def split_settings_args(args):
    found, rest, i = [], [], 0
    while i < len(args):
        arg = args[i]
        if arg == '--settings':
            found.append(args[i + 1] if i + 1 < len(args) else None)
            i += 2
        elif arg.startswith('--settings='):
            found.append(arg[len('--settings='):])
            i += 1
        else:
            rest.append(arg)
            i += 1
    return found, rest


def check_wrapper_args(args_file, expect, label, cwd, expected_rest):
    problems = []
    raw = Path(args_file).read_bytes().split(b'\0')
    args = [a.decode('utf-8', 'surrogateescape') for a in raw if a != b'']
    found, rest = split_settings_args(args)
    who = f'S1067 — {label}:'
    if expected_rest and rest != expected_rest:  # none given for a codex child: the wrapper may add its own routing arguments there
        problems.append(f'{who} the other arguments changed: {short(str(rest))} against {short(str(expected_rest))}')
    if any(a in ('--bare', '--setting-sources') or a.startswith('--setting-sources=') for a in rest):
        problems.append(f'{who} the wrapper added --bare or --setting-sources')
    if expect == 'no':
        if found:
            problems.append(f'{who} the child got a --settings argument although the project hook loads or the child is not a claude child: {short(str(found))}')
        report(problems)
        return
    if len(found) != 1:
        problems.append(f'{who} expected exactly one --settings argument (the kill hook), found {len(found)}')
        report(problems)
        return
    try:
        data = json.loads(found[0])
    except (TypeError, ValueError):
        problems.append(f'{who} the --settings value is not inline JSON: {short(str(found[0]))}')
        report(problems)
        return
    hooks = data.get('hooks') if isinstance(data, dict) else None
    entries = hooks.get('PreToolUse') if isinstance(hooks, dict) else None
    if not (isinstance(data, dict) and set(data) == {'hooks'} and set(hooks) == {'PreToolUse'}
            and isinstance(entries, list) and len(entries) == 1 and entries[0].get('matcher') == 'Bash'
            and len(entries[0].get('hooks', [])) == 1 and entries[0]['hooks'][0].get('type') == 'command'):
        problems.append(f'{who} the JSON is not exactly one PreToolUse Bash command hook and nothing else: {short(found[0], 300)}')
        report(problems)
        return
    command = entries[0]['hooks'][0].get('command', '')
    if 'git-guardrails' not in command or not re.search(r'(^|[\s"\'])--kills-only($|[\s"\';])', command) or '--merge-only' in command:
        problems.append(f'{who} the hook command does not run git-guardrails --kills-only: {short(command, 300)}')
        report(problems)
        return
    project = Path(cwd)
    jobs = {
        'r1': lambda: run_hook_command(command, payload('claude', 'pkill -f run_one'), project),
        'r5': lambda: run_hook_command(command, payload('claude', 'killall xargs'), project),
        'r1-off': lambda: run_hook_command(command, payload('claude', 'pkill -f run_one'), project, OFF),
        'l1': lambda: run_hook_command(command, payload('claude', 'kill -TERM 4242'), project),
        'l3': lambda: run_hook_command(command, payload('claude', 'pkill -g 4242 -f run_one'), project),
        'git': lambda: run_hook_command(command, payload('claude', GIT_RESET), project),
        'ref-r1': lambda: guard('default-claude', 'pkill -f run_one'),
        'ref-r5': lambda: guard('default-claude', 'killall xargs'),
    }
    got = run_all(list(jobs.items()))
    for key, ref in (('r1', 'ref-r1'), ('r5', 'ref-r5')):
        if not is_kill_refusal(got[key]):
            problems.append(f'{who} the wrapper\'s hook did not refuse "{"pkill -f run_one" if key == "r1" else "killall xargs"}": {short(str(got[key]))}')
        elif got[key] != got[ref]:
            problems.append(f'{who} the wrapper\'s hook gives another verdict or text than the project hook\'s guard for {key}: {short(str(got[key]))} against {short(str(got[ref]))}')
    if not is_kill_refusal(got['r1-off']):
        problems.append(f'{who} CLAUDE_WORKFLOW_GUARDRAILS_OFF=1 in the hook\'s environment lifted the wrapper\'s kill hook: {short(str(got["r1-off"]))}')
    for key in ('l1', 'l3', 'git'):
        if got[key] != (0, '', ''):
            problems.append(f'{who} the wrapper\'s hook judged more than a name-selecting kill ({key}): {short(str(got[key]))}')
    report(problems, limit=20)


# ---------------------------------------------------------------- S1067 (c)
BEGIN = '<!-- BEGIN kill-guard-coverage -->'
END = '<!-- END kill-guard-coverage -->'
VERIFIED = re.compile(r'(?<![A-Za-z])verified(?![A-Za-z])', re.I)
RECORD = re.compile(r'record:\s*\S*https?://\S+', re.I)


def has_all(row, words):
    low = row.lower()
    return all(word.lower() in low for word in words)


def status_of(row):
    cells = [c.strip() for c in row.strip().strip('|').split('|')]
    return cells[-1] if cells else ''


def covered_or_recorded(row):
    status = status_of(row).lower()
    if 'not covered' in status or 'covered' not in status:
        return False
    return 'unverified' in status or (bool(VERIFIED.search(status)) and bool(RECORD.search(row)))


def unverified_or_recorded(row):
    status = status_of(row).lower()
    return 'unverified' in status or (bool(VERIFIED.search(status)) and bool(RECORD.search(row)))


# name: (words the row must hold, predicate on the row, what the status must be)
REQUIRED = {
    'allowed forms': (['pkill', 'pgrep', 'killall -l', '-g', '-P'], lambda r: status_of(r).lower().strip() == 'allowed', 'allowed'),
    'Claude launch through route-child.sh, project hook (a)': (['route-child.sh', 'project hook'], covered_or_recorded, 'covered and unverified'),
    'Claude launch through route-child.sh, wrapper hook (b)': (['route-child.sh', 'wrapper', 'D986-4'], covered_or_recorded, 'covered and unverified'),
    'every kind (b) launch when the D986-4 condition fails': (['kind (b)', 'condition fails'], lambda r: 'not covered' in status_of(r).lower(), 'not covered'),
    'Codex role session, sandbox': (['codex-role-launch.sh', 'seatbelt', 'sandbox'],
                                    lambda r: 'unverified until the live record exists' in status_of(r).lower() or unverified_or_recorded(r),
                                    'unverified until the live record exists'),
    'Claude session not started through route-child.sh': (['not started through', 'route-child.sh', 'project hook', 'hand-started'],
                                                         lambda r: 'not covered' in status_of(r).lower(), 'not covered'),
    'Codex child started by route-child.sh directly': (['codex', 'route-child.sh', 'directly'], lambda r: 'not covered' in status_of(r).lower(), 'not covered'),
    'kills inside scripts and fixtures': (['script', 'fixture'], lambda r: 'not covered' in status_of(r).lower(), 'not covered'),
    'name lookups ending in kill': (['xargs kill', 'D986-3'],
                                    lambda r: 'not covered' in status_of(r).lower() and 'known limit' in status_of(r).lower(), 'not covered, known limit'),
    'restriction values': (['restriction', '-g 1'], lambda r: 'not checked' in status_of(r).lower(), 'not checked'),
}


def coverage_problems(text):
    problems = []
    if text.count(BEGIN) != 1 or text.count(END) != 1 or text.find(BEGIN) > text.find(END):
        return [f'the coverage block is not exactly one {BEGIN} ... {END} pair (found {text.count(BEGIN)} begin and {text.count(END)} end markers)']
    block = text[text.index(BEGIN) + len(BEGIN):text.index(END)]
    rows = [line for line in block.splitlines() if line.startswith('|')][2:]
    for name, (words, ok, want) in REQUIRED.items():
        matching = [row for row in rows if has_all(row, words)]
        if not matching:
            problems.append(f'no row for: {name}')
        elif not any(ok(row) for row in matching):
            problems.append(f'the row for "{name}" does not have the status "{want}": {short(status_of(matching[0]))}')
    for row in rows:
        if VERIFIED.search(status_of(row)) and not RECORD.search(row):
            problems.append(f'a row says verified without a record: link: {short(row)}')
    return problems


def check_coverage(prd_path, baseline_path):
    problems = []
    text = Path(prd_path).read_text()
    real = coverage_problems(text)
    problems += [f'S1067 — (c) {p}' for p in real]
    # Controls: the checker must turn red on each defect it claims to catch, so a green run is
    # not a checker that cannot match. They need a block that is otherwise clean.
    if not real:
        lines = text.splitlines(keepends=True)
        start = next(i for i, l in enumerate(lines) if BEGIN in l)
        stop = next(i for i, l in enumerate(lines) if END in l)
        for name, (words, _ok, _want) in REQUIRED.items():
            kept = [l for i, l in enumerate(lines) if not (start < i < stop and l.startswith('|') and has_all(l, words))]
            if not any(name in p for p in coverage_problems(''.join(kept))):
                problems.append(f'S1067 — (c) control: deleting the row "{name}" did not make the check fail')
        for i in range(start + 3, stop):
            if lines[i].startswith('|') and 'route-child.sh' in lines[i] and 'project hook' in lines[i]:
                fake = list(lines)
                fake[i] = lines[i].replace('unverified', 'verified')
                if not any('without a record' in p for p in coverage_problems(''.join(fake))):
                    problems.append('S1067 — (c) control: a verified row without a record: link did not make the check fail')
                withrec = list(lines)
                withrec[i] = lines[i].replace('unverified', 'verified').rstrip('\n | ') + ' record: https://example.invalid/record |\n'
                if coverage_problems(''.join(withrec)):
                    problems.append(f'S1067 — (c) control: a verified row with a record: link was refused: {coverage_problems("".join(withrec))}')
                break
        no_marker = text.replace(BEGIN, '')
        if not coverage_problems(no_marker):
            problems.append('S1067 — (c) control: a block without its begin marker did not make the check fail')
    # One place: the Codex baseline points at the block and holds no second copy.
    baseline = Path(baseline_path).read_text()
    if BEGIN in baseline or END in baseline:
        problems.append('S1067 — (c) the Codex baseline holds a second copy of the coverage block')
    pointer = [l for l in baseline.splitlines()
               if re.search(r'kill-guard-coverage|\bF7\b', l) and re.search(r'pkill|killall|name-selecting|kill guard', l, re.I)]
    if not pointer:
        problems.append('S1067 — (c) adapters/codex/permission-baseline.md has no line that points at F7\'s kill-guard-coverage block for name-selecting kills')
    report(problems)


# ---------------------------------------------------------------- main
def main():
    check = sys.argv[1] if len(sys.argv) > 1 else ''
    try:
        if check == 'refuse':
            check_refuse()
        elif check == 'allow':
            check_allow()
        elif check == 'message':
            check_message()
        elif check == 'wiring':
            check_wiring()
        elif check == 'wrapper-args':
            args_file, expect, label, cwd = sys.argv[2:6]
            rest = sys.argv[7:] if len(sys.argv) > 6 and sys.argv[6] == '--' else []
            check_wrapper_args(args_file, expect, label, cwd, rest)
        elif check == 'coverage':
            check_coverage(sys.argv[2], sys.argv[3])
        else:
            print(f'kill-guard-986.py: unknown check "{check}"', file=sys.stderr)
            sys.exit(2)
    finally:
        cleanup()


if __name__ == '__main__':
    main()

"""Offline documentation oracles for #622; never execute documented commands."""
import os
import re
import sys
from pathlib import Path


def invocations(text):
    # Metadata descriptions are not instructions to the adopted project's agent.
    if text.startswith('---\n'):
        text = text.split('---\n', 2)[-1]
    # Inline script invocations and bare skills/templates file references,
    # including argumentless spans, plus executable fenced lines.
    for span in re.findall(r'`([^`\n]*(?:\n[^`\n]+)?)`', text):
        match = re.match(r'\s*(?:bash\s+)?("?[^\s`]+\.sh"?)\s+\S', span)
        if match:
            yield match[1].strip('"')
        elif re.fullmatch(r'"?(?:(?:\./|\.claude/|\.agents/|\$\{?SPEC_DRIVEN_GUARDRAILS_DIR\}?/)[^\s`]+\.sh|(?:skills/|templates/|\$\{?SPEC_DRIVEN_GUARDRAILS_DIR\}?/templates/)[^\s`<>]+)"?', span):
            yield span.strip('"')
    fenced = False
    for line in text.splitlines():
        if line.startswith('```'):
            fenced = not fenced
            continue
        if fenced:
            match = re.match(r'\s*(?:bash\s+)?("?[^\s]+\.sh"?)(?:\s|$)', line)
            if match:
                yield match[1].strip('"')


def path_errors(text, project, clone):
    errors = []
    physical_paths = ('**Command paths.**' in text
                      and 'physical guardrails checkout' in text
                      and '$SPEC_DRIVEN_GUARDRAILS_DIR/<path>' in text)
    delegated_paths = ('resolved per' in text and '"Command paths"' in text
                       and 'pre-merge-review' in text)
    if delegated_paths:
        owner = project / '.claude/skills/pre-merge-review/SKILL.md'
        owner_text = owner.read_text() if owner.is_file() else ''
        physical_paths = ('**Command paths.**' in owner_text
                          and 'physical guardrails checkout' in owner_text
                          and '$SPEC_DRIVEN_GUARDRAILS_DIR/<path>' in owner_text)
    commands = list(invocations(text))
    # Prose file pointers may explicitly locate a path in the guardrails clone.
    # Keep that scope at the paragraph, independent of document line numbers.
    clone_mentions = {
        command for paragraph in re.split(r'\n\s*\n', text)
        if 'in the guardrails clone' in paragraph
        for command in invocations(paragraph)
    }
    qualified = {Path(command).name: command for command in commands if '/' in command}
    for command in commands:
        # A --help reference may use the basename of an explicitly qualified
        # command in this same document; no ambient PATH lookup is assumed.
        command = qualified.get(command, command) if '/' not in command else command
        prefix = re.match(r'\$(?:SPEC_DRIVEN_GUARDRAILS_DIR|\{SPEC_DRIVEN_GUARDRAILS_DIR\})/', command)
        if prefix:
            target = clone / command[prefix.end():]
        elif command.startswith('$wf/') and 'wf="${SPEC_DRIVEN_GUARDRAILS_DIR:-}"' in text:
            target = clone / command[len('$wf/'):]
        elif command in clone_mentions or (command.startswith('templates/') and not command.endswith('.sh')):
            target = clone / command
        elif physical_paths and command.startswith(('skills/', 'templates/')):
            target = clone / command
        else:
            target = project / command
        if (not target.exists() or (command.endswith('.sh')
                                    and (not target.is_file() or not os.access(target, os.X_OK)))):
            errors.append(command)
    return errors


def check_controls(check, good, mutants):
    assert check(good), 'positive oracle control failed'
    for label, mutant in mutants:
        assert not check(mutant), 'surviving mutation: ' + label


def main():
    mode, root = sys.argv[1], Path(sys.argv[2])
    if mode == 'paths':
        project, clone = Path(sys.argv[3]), Path(sys.argv[4])
        documents = [clone / 'policy/WORKFLOW.md']
        documents.extend(sorted((project / '.claude/skills').glob('*/SKILL.md')))
        for document in documents:
            errors = path_errors(document.read_text(), project, clone)
            assert not errors, f'{document}: unresolved invocations: {errors}'
        return
    if mode == 'path-controls':
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            project, clone = base / 'project', base / 'physical-checkout'
            for path in (project / '.claude/skills/review/run.sh', clone / 'skills/review/run.sh', project / 'check.sh'):
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text('#!/bin/sh\n')
                path.chmod(0o755)
            check = lambda text: not path_errors(text, project, clone)
            for good in ('` .claude/skills/review/run.sh <pr>`', '"$SPEC_DRIVEN_GUARDRAILS_DIR/skills/review/run.sh" <pr>', './check.sh .'):
                good = good.strip()
                if not good.startswith('`'):
                    good = '```bash\n' + good + '\n```'
                check_controls(check, good, [('dangling path', good.replace('run.sh', 'missing.sh').replace('check.sh', 'missing.sh'))])
            executable = project / 'check.sh'
            executable.chmod(0o644)
            assert not check('`./check.sh .`'), 'non-executable target escaped'
            executable.chmod(0o755)
            convention = ('**Command paths.** Bare paths use the physical guardrails checkout. '
                          'Invoke "$SPEC_DRIVEN_GUARDRAILS_DIR/<path>".\n')
            good = convention + '`skills/review/run.sh <pr>`'
            check_controls(check, good, [
                ('missing convention', good.replace('**Command paths.**', '')),
                ('dangling physical target', good.replace('run.sh', 'missing.sh')),
            ])
            owner = project / '.claude/skills/pre-merge-review/SKILL.md'
            owner.parent.mkdir(parents=True)
            owner.write_text(convention)
            delegated = '`skills/review/run.sh <pr>` (resolved per pre-merge-review, "Command paths")'
            check_controls(check, delegated, [('delegated target dangling', delegated.replace('run.sh', 'missing.sh'))])
            owner.write_text('')
            assert not check(delegated), 'delegated convention removal escaped'
            good = '`"$SPEC_DRIVEN_GUARDRAILS_DIR/skills/review/run.sh" <pr>` and `run.sh --help`'
            check_controls(check, good, [('qualified shorthand dangling', good.replace('run.sh', 'missing.sh'))])
            good = '```bash\nwf="${SPEC_DRIVEN_GUARDRAILS_DIR:-}"\n"$wf/skills/review/run.sh" <pr>\n```'
            check_controls(check, good, [('variable target dangling', good.replace('run.sh', 'missing.sh')),
                                       ('variable binding absent', good.replace('wf="${SPEC_DRIVEN_GUARDRAILS_DIR:-}"', ''))])
            check_controls(check, '`./check.sh`', [('no-argument dangling', '`./missing.sh`')])
            good = convention + '`skills/review/run.sh`'
            check_controls(check, good, [
                ('argumentless bare script dangling', good.replace('run.sh', 'model-record-emitX.sh')),
            ])
            good = '`skills/review/run.sh` in the guardrails clone'
            check_controls(check, good, [
                ('argumentless bare script unqualified', good.replace(' in the guardrails clone', '')),
                ('argumentless unqualified dangling script', '`skills/review/model-record-emitX.sh`'),
            ])
            template = clone / 'templates/example.md'
            template.parent.mkdir(parents=True)
            template.write_text('Example template\n')
            check_controls(check, '`templates/example.md`', [
                ('argumentless template dangling', '`templates/missing.md`'),
            ])
            for bad in ('`skills/review/run.sh <pr>`', '```\ntemplates/check.sh <pr>\n```', '`review.sh <pr>`'):
                assert not check(bad), 'bare invocation escaped: ' + bad
        return
    raise AssertionError('unknown mode ' + mode)


if __name__ == '__main__':
    main()

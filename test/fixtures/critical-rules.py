#!/usr/bin/env python3
"""S1298 (#1022; A134 D7b): the shared rule check.

One table (critical-rules.tsv), one function (check), two adapters. A row is one claim of one rule
that no other test guards: the file and anchor that hold it, a regex over the normalized section,
and the one literal reversal (flip_from -> flip_to) that proves the regex reads the meaning.

  check    [--root DIR] [--table FILE]   every row holds on the tree under test
  controls [--root DIR] [--table FILE]   each row fails on its own deletion, anchor removal and reversal,
                                         and the vacuous or duplicate rows are refused
  list     [--root DIR] [--table FILE]   per row: id, file, the matched span, the span after the flip

Exit 0 holds, 1 a row or control failed, 2 the table or the usage is unusable. Run as python3 -I.

check(rows, read): rows is the parsed table, read(path) returns the text of a file. The repository
reader and an in-memory reader (a mutated copy of one file) are the two adapters, so a check and its
controls are one function with two inputs. Text is compared normalized: backticks and asterisks
stripped, whitespace collapsed, case folded; patterns, anchors and flips are read in that form.

An anchor is h:<heading line> (the section from that heading to the next heading of the same or a
higher level, fenced blocks never holding a heading) or p:<line prefix> (the line that starts with
the prefix and its continuation lines, up to a blank line, a heading or a new top-level list item).
"""
import re
import sys
from pathlib import Path

COLUMNS = ['id', 'file', 'anchor', 'pattern', 'flip_from', 'flip_to', 'effect']
HERE = Path(__file__).resolve().parent
DEFAULT_ROOT = HERE.parent.parent
DEFAULT_TABLE = HERE / 'critical-rules.tsv'

NOT_FOUND = 'section not found'
AMBIGUOUS = 'ambiguous anchor'
FENCE = re.compile(r'^ {0,3}(`{3,}|~{3,})')
HEADING = re.compile(r'^(#{1,6}) +\S')
ITEM = re.compile(r'^(?:[-*+]|[0-9]+[.)]) ')


class TableError(Exception):
    pass


def norm(text):
    return ' '.join(text.replace('`', '').replace('*', '').split()).lower()


def parse_table(text, name='table'):
    lines = text.replace('\r\n', '\n').split('\n')
    if lines and lines[-1] == '':
        lines.pop()
    if not lines or lines[0].split('\t') != COLUMNS:
        raise TableError('%s:1: the header line must be the seven columns %s, tab-separated' % (name, ', '.join(COLUMNS)))
    rows = []
    for number, line in enumerate(lines[1:], start=2):
        if not line.strip():
            continue
        fields = line.split('\t')
        if len(fields) != len(COLUMNS):
            raise TableError('%s:%d: expected %d tab-separated columns, found %d' % (name, number, len(COLUMNS), len(fields)))
        rows.append(dict(zip(COLUMNS, fields)))
    return rows


def heading_levels(lines):
    """Line index -> heading level, for every heading line outside a fenced block."""
    levels = {}
    fence = None
    for index, line in enumerate(lines):
        opened = FENCE.match(line)
        if opened:
            marker = opened.group(1)
            if fence is None:
                fence = marker
            elif marker[0] == fence[0] and len(marker) >= len(fence):
                fence = None
            continue
        if fence is None:
            found = HEADING.match(line)
            if found:
                levels[index] = len(found.group(1))
    return levels


def locate(row, text):
    """(status, section, start, end): status is 'ok', NOT_FOUND, AMBIGUOUS or a bad-anchor message.

    The section is the raw text of lines[start:end]."""
    lines = text.replace('\r\n', '\n').split('\n')
    kind, _, value = row['anchor'].partition(':')
    target = norm(value)
    if kind not in ('h', 'p') or not target:
        return 'bad anchor %r (use h:<heading line> or p:<line prefix>)' % row['anchor'], '', -1, -1
    levels = heading_levels(lines)
    if kind == 'h':
        hits = [i for i in sorted(levels) if norm(lines[i]) == target]
    else:
        hits = [i for i, line in enumerate(lines) if norm(line).startswith(target)]
    if not hits:
        return NOT_FOUND, '', -1, -1
    if len(hits) > 1:
        return AMBIGUOUS, '', -1, -1
    start = hits[0]
    end = start + 1
    if kind == 'h':
        while end < len(lines) and not (end in levels and levels[end] <= levels[start]):
            end += 1
    else:
        while end < len(lines) and lines[end].strip() and not HEADING.match(lines[end]) and not ITEM.match(lines[end]):
            end += 1
    return 'ok', '\n'.join(lines[start:end]), start, end


def occurrences(haystack, needle):
    return len(re.findall('(?=' + re.escape(needle) + ')', haystack))


def row_problems(row, read):
    """Why this row does not hold on the files read() serves; empty when it holds."""
    problems = []
    if not row['effect'].strip():
        problems.append('empty effect')
    try:
        pattern = re.compile(row['pattern'], re.I)
    except re.error as error:
        return problems + ['pattern does not compile: %s' % error]
    if pattern.search(''):
        problems.append('pattern matches the empty string')
    flip_from = norm(row['flip_from'])
    flip_to = norm(row['flip_to'])
    if not flip_from:
        problems.append('empty flip_from')
    elif flip_from == flip_to:
        problems.append('flip_to equals flip_from')
    try:
        text = read(row['file'])
    except (OSError, ValueError):
        return problems + ['file not readable: %s' % row['file']]
    status, section, _, _ = locate(row, text)
    if status != 'ok':
        return problems + [status]
    section = norm(section)
    if flip_from:
        count = occurrences(section, flip_from)
        if count != 1:
            problems.append('flip_from occurs %d times in the section, expected exactly once' % count)
    if not pattern.search(section):
        problems.append('pattern does not match the section')
    return problems


def check(rows, read):
    """[(row id, message)] for every row that does not hold; empty when the table holds."""
    problems = []
    if not rows:
        problems.append(('table', 'the table has no rows'))
    seen = set()
    for row in rows:
        if row['id'] in seen:
            problems.append((row['id'], 'duplicate row id'))
        seen.add(row['id'])
        problems.extend((row['id'], message) for message in row_problems(row, read))
    return problems


def row_controls(row, read):
    """Controls (a), (b) and (c) for one row; [(row id, message)]."""
    rid = row['id']
    try:
        text = read(row['file'])
    except (OSError, ValueError):
        return [(rid, 'controls cannot run: file not readable: %s' % row['file'])]
    status, section, start, _ = locate(row, text)
    if status != 'ok':
        return [(rid, 'controls cannot run: %s' % status)]
    section = norm(section)
    pattern = re.compile(row['pattern'], re.I)
    found = pattern.search(section)
    if found is None:
        return [(rid, 'controls cannot run: pattern does not match the section')]
    problems = []
    # (a) deletion: the matched span is deleted from the section, the row must fail
    # (a pattern that matches in two places survives its own deletion and is refused here)
    cut = section[:found.start()] + section[found.end():]
    if pattern.search(cut):
        problems.append((rid, 'control (a) deletion: the row still holds with its matched span deleted'))
    # (b) anchor removal: the anchor line is removed from the file, the row must report NOT_FOUND
    lines = text.replace('\r\n', '\n').split('\n')
    removed = '\n'.join(lines[:start] + lines[start + 1:])
    reduced = lambda path: removed if path == row['file'] else read(path)
    if NOT_FOUND not in row_problems(row, reduced):
        problems.append((rid, 'control (b) anchor removal: the row does not report %r once its anchor line is removed' % NOT_FOUND))
    # (c) reversal in place: flip_from becomes flip_to once, in the live section, the pattern must fail
    flip_from = norm(row['flip_from'])
    flip_to = norm(row['flip_to'])
    if flip_from and occurrences(section, flip_from) == 1:
        flipped = section.replace(flip_from, flip_to, 1)
        if pattern.search(flipped):
            problems.append((rid, 'control (c) reversal: the pattern still matches with %r reversed to %r' % (flip_from, flip_to)))
    return problems


def refusal_controls(rows, read):
    """Control (d): vacuous and duplicate rows are refused by check, each by its own message."""
    base = next((row for row in rows if not row_problems(row, read)), None)
    if base is None:
        return [('(d)', 'no row holds, so the refusal controls cannot be shown')]
    rid = base['id']
    arms = [
        ('a duplicate row id', [base, dict(base)], 'duplicate row id'),
        ('a pattern that matches the empty string', [dict(base, pattern='x*')], 'pattern matches the empty string'),
        ('an empty flip_from', [dict(base, flip_from='')], 'empty flip_from'),
        ('a flip_from that does not occur', [dict(base, flip_from='zzqqxx')], 'flip_from occurs 0 times'),
        ('a flip_from that occurs twice', [dict(base, flip_from='e')], 'expected exactly once'),
        ('a flip_to equal to flip_from', [dict(base, flip_to=base['flip_from'])], 'flip_to equals flip_from'),
    ]
    problems = []
    if check([base], read):
        problems.append((rid, 'control (d) twin: the unmodified row is refused'))
    for name, table, needle in arms:
        if not any(i == rid and needle in message for i, message in check(table, read)):
            problems.append((rid, 'control (d): %s is not refused (%r)' % (name, needle)))
    return problems


def controls(rows, read):
    problems = []
    for row in rows:
        problems.extend(row_controls(row, read))
    problems.extend(refusal_controls(rows, read))
    return problems


def listing(rows, read):
    """One line per row: id, file, the matched span, the span after the flip."""
    lines = []
    for row in rows:
        span = after = 'NO MATCH'
        try:
            status, section, _, _ = locate(row, read(row['file']))
            section = norm(section) if status == 'ok' else ''
            found = re.search(row['pattern'], section, re.I) if section else None
        except (OSError, ValueError, re.error):
            found = None
        if found is not None:
            span = found.group(0)
            flip_from = norm(row['flip_from'])
            flip_to = norm(row['flip_to'])
            where = section.find(flip_from) if flip_from else -1
            if occurrences(section, flip_from) != 1:
                after = 'NO FLIP (flip_from occurs %d times)' % occurrences(section, flip_from)
            elif found.start() <= where and where + len(flip_from) <= found.end():
                inside = where - found.start()
                after = span[:inside] + flip_to + span[inside + len(flip_from):]
            else:
                after = span + ' [flip outside the span: %s -> %s]' % (flip_from, flip_to)
        lines.append('\t'.join([row['id'], row['file'], span, after]))
    return lines


def main(argv):
    args = list(argv)
    command = args.pop(0) if args else ''
    root, table = DEFAULT_ROOT, DEFAULT_TABLE
    while args:
        option = args.pop(0)
        if option == '--root' and args:
            root = Path(args.pop(0))
        elif option == '--table' and args:
            table = Path(args.pop(0))
        else:
            command = ''
    if command not in ('check', 'controls', 'list'):
        sys.stderr.write('usage: critical-rules.py check|controls|list [--root DIR] [--table FILE]\n')
        return 2
    try:
        rows = parse_table(Path(table).read_text(encoding='utf-8'), str(table))
    except (OSError, ValueError, TableError) as error:
        sys.stderr.write('critical-rules: %s\n' % error)
        return 2
    read = lambda path: (Path(root) / path).read_text(encoding='utf-8')
    if command == 'list':
        sys.stdout.write(''.join(line + '\n' for line in listing(rows, read)))
        return 0
    problems = check(rows, read) if command == 'check' else controls(rows, read)
    if problems:
        for rid, message in problems:
            sys.stderr.write('critical-rules: %s: %s\n' % (rid, message))
        return 1
    if command == 'check':
        sys.stdout.write('critical-rules: %d rows hold\n' % len(rows))
    else:
        sys.stdout.write('critical-rules: controls hold: %d rows, (a) (b) (c) each fail as required, (d) refusals shown\n' % len(rows))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

#!/usr/bin/env python3
"""S1298 (#1022; A134 D7b, D14): the shared rule check.

One table (critical-rules.tsv), one function (check), two adapters. A row is one claim of one rule
that no other test guards: the file and anchor that hold it, a regex over the normalized section,
and the one reversal (flip_term, flip_to) that proves the regex reads the meaning.

Key terms (D14): the capturing groups of a pattern are its key terms, at least two; an alternation
that is not a key term is written (?:...). Every character of the matched span outside the groups
is free text. flip_term is the number (1-based) of the key term the reversal replaces, flip_to the
text that replaces what that key term matched. Free text holds no negation word.

  check    [--root DIR] [--table FILE]   every row holds on the tree under test
  controls [--root DIR] [--table FILE]   each row fails on its own deletion, anchor removal and reversal,
                                         holds when a word or mark of its free text is changed, and the
                                         vacuous or duplicate rows are refused
  list     [--root DIR] [--table FILE]   per row: id, file, the span with its key terms in brackets,
                                         the span after the flip

Exit 0 holds, 1 a row or control failed, 2 the table or the usage is unusable. Run as python3 -I.

check(rows, read): rows is the parsed table, read(path) returns the text of a file. The repository
reader and an in-memory reader (a mutated copy of one file) are the two adapters, so a check and its
controls are one function with two inputs. Text is compared normalized: backticks and asterisks
stripped, whitespace collapsed, case folded; patterns, anchors and flip_to are read in that form.

An anchor is h:<heading line> (the section from that heading to the next heading of the same or a
higher level, fenced blocks never holding a heading) or p:<line prefix> (the line that starts with
the prefix and its continuation lines, up to a blank line, a heading or a new top-level list item).
"""
import re
import sys
from pathlib import Path

COLUMNS = ['id', 'file', 'anchor', 'pattern', 'flip_term', 'flip_to', 'effect']
HERE = Path(__file__).resolve().parent
DEFAULT_ROOT = HERE.parent.parent
DEFAULT_TABLE = HERE / 'critical-rules.tsv'

NOT_FOUND = 'section not found'
AMBIGUOUS = 'ambiguous anchor'
FENCE = re.compile(r'^ {0,3}(`{3,}|~{3,})')
HEADING = re.compile(r'^(#{1,6}) +\S')
ITEM = re.compile(r'^(?:[-*+]|[0-9]+[.)]) ')
WORD = re.compile(r"[a-z0-9]+(?:['\u2019][a-z0-9]+)*")
NEGATIONS = {'not', 'no', 'never', 'nor', 'without', 'cannot'}


class TableError(Exception):
    pass


def norm(text):
    return ' '.join(text.replace('`', '').replace('*', '').split()).lower()


def is_negation(word):
    return word in NEGATIONS or word.endswith("n't") or word.endswith('n\u2019t')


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


def flip_number(row, pattern):
    """The key term the reversal replaces (1-based), or None when flip_term names no key term."""
    value = row['flip_term'].strip()
    if value.isdigit() and 1 <= int(value) <= pattern.groups:
        return int(value)
    return None


def free_positions(found):
    """The positions of the matched span that lie outside every key term (the free text)."""
    keys = set()
    for number in range(1, found.re.groups + 1):
        if found.start(number) >= 0:
            keys.update(range(found.start(number), found.end(number)))
    return [i for i in range(found.start(), found.end()) if i not in keys]


def free_words(section, found):
    """The words of the section that have a character in the free text of the match."""
    free = set(free_positions(found))
    return [w.group(0) for w in WORD.finditer(section) if any(i in free for i in range(w.start(), w.end()))]


def section_problems(row, pattern, section, reversed_text=False):
    """Why the row does not hold on this normalized section (check's row rules); empty when it holds.

    On reversed text (control (c)) the flip rules are left out: there the key term holds flip_to."""
    found = pattern.search(section)
    if found is None:
        return ['pattern does not match the section']
    problems = []
    number = None if reversed_text else flip_number(row, pattern)
    if number is not None and found.group(number) is None:
        problems.append('flip_term names a key term that takes no part in the match')
    elif number is not None and norm(row['flip_to']) == found.group(number):
        problems.append("flip_to equals the key term '%s'" % found.group(number))
    for word in free_words(section, found):
        if is_negation(word):
            problems.append("negation word '%s' outside the key terms" % word)
    return problems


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
    if pattern.groups < 2:
        problems.append('fewer than two key terms: the pattern has %d capturing groups' % pattern.groups)
    if flip_number(row, pattern) is None:
        problems.append("flip_term names no key term: '%s'" % row['flip_term'])
    try:
        text = read(row['file'])
    except (OSError, ValueError):
        return problems + ['file not readable: %s' % row['file']]
    status, section, _, _ = locate(row, text)
    if status != 'ok':
        return problems + [status]
    return problems + section_problems(row, pattern, norm(section))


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


def free_units(section, found):
    """Control (e): each free word (a run of letters and digits) and each free punctuation mark,
    as (kind, start, end)."""
    units = []
    run = None
    for i in free_positions(found) + [None]:
        if i is not None and re.match(r'[a-z0-9]', section[i]):
            if run is not None and run[1] == i:
                run[1] = i + 1
            else:
                if run is not None:
                    units.append(('word', run[0], run[1]))
                run = [i, i + 1]
            continue
        if run is not None:
            units.append(('word', run[0], run[1]))
            run = None
        if i is not None and not section[i].isspace():
            units.append(('mark', i, i + 1))
    return units


def row_controls(row, read):
    """Controls (a), (b), (c) and (e) for one row; [(row id, message)]."""
    rid = row['id']
    try:
        text = read(row['file'])
    except (OSError, ValueError):
        return [(rid, 'controls cannot run: file not readable: %s' % row['file'])]
    status, section, start, _ = locate(row, text)
    if status != 'ok':
        return [(rid, 'controls cannot run: %s' % status)]
    section = norm(section)
    try:
        pattern = re.compile(row['pattern'], re.I)
    except re.error as error:
        return [(rid, 'controls cannot run: pattern does not compile: %s' % error)]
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
    # (c) reversal in place: the text key term flip_term matched becomes flip_to, the row must fail
    number = flip_number(row, pattern)
    if number is None or found.start(number) < 0:
        problems.append((rid, "control (c) cannot run: flip_term names no key term of the match: '%s'" % row['flip_term']))
    else:
        flip_to = norm(row['flip_to'])
        flipped = section[:found.start(number)] + flip_to + section[found.end(number):]
        if not section_problems(row, pattern, flipped, reversed_text=True):
            problems.append((rid, 'control (c) reversal: the row still holds with key term %d %r reversed to %r' % (number, found.group(number), flip_to)))
    # (e) rewording of the free text, generated from the live match: each free word becomes a
    # different word of the same length, each free mark a different mark; the row must still hold
    for kind, begin, end in free_units(section, found):
        old = section[begin:end]
        if kind == 'word':
            new = 'x' * len(old) if old != 'x' * len(old) else 'q' * len(old)
        else:
            new = ';' if old != ';' else ','
        changed = section[:begin] + new + section[end:]
        failed = section_problems(row, pattern, changed)
        if failed:
            problems.append((rid, "control (e) rewording: free %s '%s' is pinned outside the key terms (as '%s' the row fails: %s)" % (kind, old, new, '; '.join(failed))))
    return problems


def refusal_controls(rows, read):
    """Control (d): vacuous and duplicate rows are refused by check, each by its own message."""
    base = next((row for row in rows if not row_problems(row, read)), None)
    if base is None:
        return [('(d)', 'no row holds, so the refusal controls cannot be shown')]
    rid = base['id']
    pattern = re.compile(base['pattern'], re.I)
    _, section, _, _ = locate(base, read(base['file']))
    found = pattern.search(norm(section))
    key = found.group(flip_number(base, pattern))
    arms = [
        ('a duplicate row id', [base, dict(base)], 'duplicate row id'),
        ('a pattern that matches the empty string', [dict(base, pattern='x*')], 'pattern matches the empty string'),
        ('a pattern with one key term', [dict(base, pattern='(' + re.escape(found.group(0)) + ')', flip_term='1')], 'fewer than two key terms'),
        ('a flip_term past the last key term', [dict(base, flip_term=str(pattern.groups + 1))], 'flip_term names no key term'),
        ('a flip_to equal to its key term', [dict(base, flip_to=key)], 'flip_to equals the key term'),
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


def bracketed(span, spans):
    """The span with '[' and ']' around each key term; spans are (start, end) relative to the span."""
    events = sorted([(e, 0, -s, ']') for s, e in spans] + [(s, 1, -e, '[') for s, e in spans])
    out, last = [], 0
    for position, _, _, mark in events:
        out.append(span[last:position] + mark)
        last = position
    return ''.join(out) + span[last:]


def listing(rows, read):
    """One line per row: id, file, the span with its key terms in brackets, the span after the flip."""
    lines = []
    for row in rows:
        span = after = 'NO MATCH'
        try:
            pattern = re.compile(row['pattern'], re.I)
            status, section, _, _ = locate(row, read(row['file']))
            found = pattern.search(norm(section)) if status == 'ok' else None
        except (OSError, ValueError, re.error):
            found = None
        if found is not None:
            at = found.start()
            keys = [(found.start(n) - at, found.end(n) - at) for n in range(1, pattern.groups + 1) if found.start(n) >= 0]
            span = bracketed(found.group(0), keys)
            number = flip_number(row, pattern)
            if number is None or found.start(number) < 0:
                after = 'NO FLIP (flip_term names no key term)'
            else:
                fs, fe = found.start(number) - at, found.end(number) - at
                flip_to = norm(row['flip_to'])
                delta = len(flip_to) - (fe - fs)
                moved = []
                for s, e in keys:
                    if (s, e) == (fs, fe) or e <= fs:
                        moved.append((s, e) if (s, e) != (fs, fe) else (fs, fs + len(flip_to)))
                    elif s >= fe:
                        moved.append((s + delta, e + delta))
                    elif s <= fs and e >= fe:
                        moved.append((s, e + delta))
                text = found.group(0)
                after = bracketed(text[:fs] + flip_to + text[fe:], moved)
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
        sys.stdout.write('critical-rules: controls hold: %d rows, (a) (b) (c) (e) each as required, (d) refusals shown\n' % len(rows))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

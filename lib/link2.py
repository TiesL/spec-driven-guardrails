#!/usr/bin/env python3
"""lib/link2.py — the pure core of link 2 (scenario -> issue), A71, #767.

Three verbs, no network, no git; inputs are files, output is stdout (and
warnings on stderr for `classify`). Called only by
skills/pre-merge-review/scenario-gate.sh (yes mode) and covers-apply.sh,
always with `python3 -I`. Not a test seam: tests reach it through those
two scripts, and `attribute` also on this command line (A71 addendum 2,
one adapter, S773).

  classify --issues <json> --head <file> (--base <file> | --no-base)
           --limit <n> [--pr <n>]
      <json> is the issue read, [{"number": n, "body": "..."}].
      With --pr: `link2-new:` for an uncovered heading ID at the head that
      is absent at the base, `link2-pre-existing:` for one present at the
      base (suppressed when the read is full, len >= limit). Without --pr:
      today's unsplit `<id> is covered by no issue (link 2)` lines (also
      suppressed at a full read). Warnings on stderr: one line per issue
      holding non-token **Covers:**/**Dekt:** pieces, one line at a full
      read. Exit 0, or 2 on unreadable input.

  plan --body <file> --comment <file> --issue <n> --out <file>
      Decides the apply step for one issue body and QA's comment. Prints
      `refuse <QA|Product> <reason>` (exit 1), or `write <replaced|added>`
      with the new body written to --out, or `write unchanged` (exit 0).
      Exit 2 on unreadable input. The comment's marker and issue checks
      are covers-apply.sh's; this verb reads only the comment's lines.

  attribute --planned <file> --original <file> --body <file>
      #780, A71 addendum 2: names a body read back after covers-apply.sh's
      PATCH, comparing raw bytes. Prints one word: `planned` (body ==
      planned), `original` (body == original), `own` (a non-empty proper
      prefix of planned that is not a prefix of original: our truncated
      write), else `foreign`. Exit 0, or 2 on unreadable input.

This module owns, once: what a Covers line is (column 0, `**Covers:**`;
for the gate also the pre-migration `**Dekt:**`), how a line splits into
pieces (comma, trimmed), the token grammar and the heading rule. The
no-path bash pipeline in scenario-gate.sh does not call it (AC9).
"""

import json
import re
import sys

TOKEN = re.compile(r"^[A-Z]{1,2}[0-9]+[a-z]?$")
SPACE = " \t\n\r\f\v"
# The heading rule of link 1 (A91 decisions 2 and 4, A105): an ID heading is
# `#`s, whitespace, an ID, then whitespace, the end of the line, `:` or `.`
# and then whitespace or the end, or directly an em dash. A heading inside a
# fenced code block is no heading. The reference reader is `scan` in
# templates/check-traceability.sh; the awk in scenario-gate.sh is the third.
HEADING_ID = re.compile(
    r"^#+[ \t\n\r\f\v]+([A-Z]{1,2}[0-9]+[a-z]?)"
    r"(?:$|[ \t\n\r\f\v]|[:.](?:$|[ \t\n\r\f\v])|\u2014)")
COVERS = "**Covers:**"
DEKT = "**Dekt:**"
RELATED = re.compile(r"^## Related[ \t]*$")
SECTION_END = re.compile(r"^#{1,2}[ \t]")


def read_text(path):
    with open(path, "rb") as handle:
        return handle.read().decode("utf-8", "surrogateescape")


def write_text(path, text):
    with open(path, "wb") as handle:
        handle.write(text.encode("utf-8", "surrogateescape"))


def split_lines(text):
    """[content, terminator] per line; terminator is '\\r\\n', '\\n' or ''."""
    lines = []
    for match in re.finditer(r"[^\n]*\n|[^\n]+$", text):
        piece = match.group(0)
        if piece.endswith("\r\n"):
            lines.append([piece[:-2], "\r\n"])
        elif piece.endswith("\n"):
            lines.append([piece[:-1], "\n"])
        else:
            lines.append([piece, ""])
    return lines


def covers_rest(content, with_dekt):
    """The text after a column-0 Covers (or Dekt) prefix, or None. CR stripped."""
    content = content.rstrip("\r")
    if content.startswith(COVERS):
        return content[len(COVERS):]
    if with_dekt and content.startswith(DEKT):
        return content[len(DEKT):]
    return None


def pieces(rest):
    return [p.strip() for p in rest.split(",") if p.strip()]


def fence_open(line):
    """(char, run) when the line opens a fenced code block, else None."""
    stripped = line.lstrip(SPACE)
    char = stripped[:1]
    if char not in ("`", "~"):
        return None
    run = len(stripped) - len(stripped.lstrip(char))
    if run >= 3 and not (char == "`" and "`" in stripped[run:]):
        return char, run
    return None


def fence_closes(line, fence):
    stripped = line.lstrip(SPACE)
    run = len(stripped) - len(stripped.lstrip(fence[0]))
    return run >= fence[1] and stripped[run:].strip(SPACE) == ""


def heading_ids(text):
    """Heading IDs in file order, each once; a fenced block holds none."""
    seen = []
    fence = None
    for content, _ in split_lines(text):
        line = content[:-1] if content.endswith("\r") else content
        if fence:
            if fence_closes(line, fence):
                fence = None
            continue
        fence = fence_open(line)
        if fence:
            continue
        match = HEADING_ID.match(line)
        if match and match.group(1) not in seen:
            seen.append(match.group(1))
    return seen


def args_of(argv, flags, switches=()):
    values = {}
    i = 0
    while i < len(argv):
        name = argv[i]
        if name in switches:
            values[name] = True
            i += 1
        elif name in flags and i + 1 < len(argv):
            values[name] = argv[i + 1]
            i += 2
        else:
            raise ValueError("unknown or incomplete argument: %s" % name)
    return values


def classify(argv):
    opts = args_of(argv, ("--issues", "--head", "--base", "--limit", "--pr"), ("--no-base",))
    for need in ("--issues", "--head", "--limit"):
        if need not in opts:
            raise ValueError("missing %s" % need)
    issues = json.loads(read_text(opts["--issues"]))
    if not isinstance(issues, list):
        raise ValueError("the issue read is not a JSON list")
    limit = int(opts["--limit"])
    pr = opts.get("--pr")
    head = heading_ids(read_text(opts["--head"]))
    base = set()
    if pr is not None and "--base" in opts:
        base = set(heading_ids(read_text(opts["--base"])))

    covered = set()
    for issue in issues:
        body = issue.get("body") or ""
        bad = []
        for content, _ in split_lines(body):
            rest = covers_rest(content, with_dekt=True)
            if rest is None:
                continue
            for piece in pieces(rest):
                if TOKEN.match(piece):
                    covered.add(piece)
                else:
                    bad.append(piece)
        if bad:
            sys.stderr.write(
                "warning: scenario-gate: #%s **Covers:** pieces that are not tokens count as no coverage: %s\n"
                % (issue.get("number"), "; ".join('"%s"' % p for p in bad)))

    full = len(issues) >= limit
    if full:
        sys.stderr.write(
            "warning: scenario-gate read %d issues (its limit); older issues are unread, "
            "so pre-existing link-2 gaps are not reported\n" % len(issues))

    out = []
    for sid in head:
        if sid in covered:
            continue
        if pr is None:
            if not full:
                out.append("%s is covered by no issue (link 2)" % sid)
        elif sid not in base:
            out.append("link2-new: %s is added by PR #%s and covered by no issue (link 2)" % (sid, pr))
        elif not full:
            out.append("link2-pre-existing: %s is covered by no issue (link 2)" % sid)
    if out:
        sys.stdout.write("\n".join(out) + "\n")
    return 0


def refuse(route, reason):
    sys.stdout.write("refuse %s %s\n" % (route, reason))
    return 1


def plan(argv):
    opts = args_of(argv, ("--body", "--comment", "--issue", "--out"))
    for need in ("--body", "--comment", "--issue", "--out"):
        if need not in opts:
            raise ValueError("missing %s" % need)
    body = read_text(opts["--body"])
    comment = read_text(opts["--comment"])

    qa_lines = [c.rstrip("\r") for c, _ in split_lines(comment) if covers_rest(c, False) is not None]
    if not qa_lines:
        return refuse("QA", "QA's comment holds no column-0 **Covers:** line")
    if len(qa_lines) > 1:
        return refuse("QA", "QA's comment holds %d column-0 **Covers:** lines, not one" % len(qa_lines))
    qa_line = qa_lines[0]
    qa_pieces = pieces(covers_rest(qa_line, False))
    qa_bad = [p for p in qa_pieces if not TOKEN.match(p)]
    if qa_bad:
        return refuse("QA", "QA's **Covers:** line holds a piece that is not a token: %s"
                      % "; ".join('"%s"' % p for p in qa_bad))
    if not qa_pieces:
        return refuse("QA", "QA's **Covers:** line holds no token")

    lines = split_lines(body)
    at = [i for i, (c, _) in enumerate(lines) if covers_rest(c, False) is not None]
    if len(at) > 1:
        return refuse("Product", "the issue body holds %d column-0 **Covers:** lines; merge them into one first" % len(at))

    if at:
        i = at[0]
        old = lines[i][0].rstrip("\r")
        old_pieces = pieces(covers_rest(old, False))
        old_bad = [p for p in old_pieces if not TOKEN.match(p)]
        if old_bad:
            return refuse("Product", "the issue's **Covers:** line holds a piece that is not a token: %s"
                          % "; ".join('"%s"' % p for p in old_bad))
        dropped = [p for p in old_pieces if p not in qa_pieces]
        if dropped:
            return refuse("Product", "QA's **Covers:** line drops a token of the issue's line: %s"
                          % ", ".join(dropped))
        if lines[i][0] == qa_line:
            sys.stdout.write("write unchanged\n")
            return 0
        lines[i][0] = qa_line
        verb = "replaced"
    else:
        related = [i for i, (c, _) in enumerate(lines) if RELATED.match(c.rstrip("\r"))]
        if len(related) != 1:
            return refuse("Product", "the issue body has no **Covers:** line and %d column-0 ## Related headings, not one"
                          % len(related))
        start = related[0]
        last = start
        for j in range(start + 1, len(lines)):
            content = lines[j][0].rstrip("\r")
            if SECTION_END.match(content):
                break
            if content.strip():
                last = j
        term = lines[last][1]
        if term == "":
            term = "\r\n" if any(t == "\r\n" for _, t in lines) else "\n"
            lines[last][1] = term
            lines.insert(last + 1, [qa_line, ""])
        else:
            lines.insert(last + 1, [qa_line, term])
        verb = "added"

    write_text(opts["--out"], "".join(c + t for c, t in lines))
    sys.stdout.write("write %s\n" % verb)
    return 0


def attribute(argv):
    opts = args_of(argv, ("--planned", "--original", "--body"))
    for need in ("--planned", "--original", "--body"):
        if need not in opts:
            raise ValueError("missing %s" % need)
    read = {}
    for name in ("--planned", "--original", "--body"):
        with open(opts[name], "rb") as handle:
            read[name] = handle.read()
    planned, original, body = read["--planned"], read["--original"], read["--body"]
    if body == planned:
        word = "planned"
    elif body == original:
        word = "original"
    elif body and planned.startswith(body) and not original.startswith(body):
        word = "own"
    else:
        word = "foreign"
    sys.stdout.write(word + "\n")
    return 0


VERBS = {"classify": classify, "plan": plan, "attribute": attribute}


def main(argv):
    if len(argv) < 2 or argv[1] not in VERBS:
        sys.stderr.write("usage: link2.py classify|plan|attribute ...\n")
        return 2
    try:
        return VERBS[argv[1]](argv[2:])
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
        sys.stderr.write("link2.py: %s\n" % exc)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))

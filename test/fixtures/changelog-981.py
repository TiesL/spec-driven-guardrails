#!/usr/bin/env python3
"""Text seam for #981 AC6, part 2: the #981 entry of the v0.13.0 section of CHANGELOG.md.

Usage:
  changelog-981.py check ROOT           print one problem per line (nothing = pass)
  changelog-981.py units ROOT           print the entry's clauses, normalised, one per line
  changelog-981.py sample SRC DST       write DST/CHANGELOG.md: SRC's file, the entry replaced by SAMPLE
  changelog-981.py put ROOT TEXT        replace the entry by the one-line bullet "- TEXT"
  changelog-981.py edit ROOT KEY NEW    replace KEY (once, in the entry with its line breaks undone) by NEW
  changelog-981.py drop ROOT KEY        delete the one sentence of the entry that holds KEY
  changelog-981.py after ROOT TEXT      add TEXT as a last sentence of the entry
  changelog-981.py remove ROOT          delete the entry
  changelog-981.py bullet ROOT TEXT     add TEXT as a new bullet right after the entry
  changelog-981.py para ROOT TEXT       add TEXT as a last paragraph of the v0.13.0 section
  changelog-981.py move ROOT HEADING    move the entry to the top of the section that starts with HEADING
  changelog-981.py rename ROOT OLD NEW  replace OLD at the start of the one heading that starts with it
  changelog-981.py rewrap ROOT WIDTH    re-wrap the entry to WIDTH columns
  changelog-981.py nobackticks ROOT     delete every backtick of the entry

ROOT is any directory that holds CHANGELOG.md.

The scan reads the entry only: the list item of the `## v0.13.0` section that starts "#981",
never the section, never the file. Whitespace is normalised and backticks are dropped (S721's
rows do the same), and one sentence or clause (a sentence split at a semicolon) is read at a
time. The entry is green only if four different sentences or clauses carry these facts, in any
order:
  condition sentence   the Shared D6 sentence, OR46(e) and D6's condition
  limit sentence       OR48(2) and the whole ./check
  claude-code sentence Claude Code, symlinked, role-contracts and no refresh, and no Codex
  codex sentence       adopt.sh --runtime codex, AGENTS.md, OR46(e) and OR48(2)
and no sentence says "no refresh" without naming Claude Code or while naming Codex: a
no-refresh statement that names no runtime covers a Codex project too (AC6: the entry makes no
"no refresh" statement that covers a Codex project's OR46(e) or OR48(2)).

Checks are regexes on facts, never one wording. SAMPLE is QA's wording of the four sentences:
the positive control and the base of the planted controls, not what the entry has to say.
Exit 0, except 2 for a usage error or an unreadable file.
"""
import os
import re
import sys
import textwrap

CHANGELOG = "CHANGELOG.md"
SECTION = "## v0.13.0"

SPLIT = re.compile(r"(?<=[.!?])[\"')]*\s+(?=[A-Z`*\"(])")
CLAUSE = re.compile(r";\s+")
LIST_ITEM = re.compile(r"^\s{0,3}([-*]|[0-9]+\.)\s")
ENTRY = re.compile(r"^\s{0,3}[-*]\s+#981(?![0-9])")
LABEL = re.compile(r"#981(?![0-9])[:.,]?\s*")

SAMPLE = (
    "#981: The Shared D6 sentence in `skills/role-contracts/SKILL.md` and OR46(e) in "
    "`skills/role-contracts/ORCHESTRATOR.md` carry D6's condition for the project's static "
    "check: `./check --no-tests` where the project's own `./check` defines that mode, "
    "`./check` whole otherwise, and none to run for a project with no `./check` yet. "
    "OR48(2)'s once-only limit on a full `./check` does not bind the whole `./check` that D6 "
    "requires at each promotion. A Claude Code project gets all three through the symlinked "
    "`role-contracts` skill with no refresh. A Codex project gets the Shared sentence "
    "through its linked `role-contracts` skill, but gets OR46(e) and OR48(2) only after it "
    "runs `adopt.sh --runtime codex` again, because the orchestrator-core block that "
    "adoption installs in its `AGENTS.md` is a copy of `ORCHESTRATOR.md` that changes only "
    "on that run (S1044-S1051)."
)


def norm(s):
    return re.sub(r"\s+", " ", s.replace("`", "")).strip()


def clip(s):
    s = norm(s)
    return s if len(s) <= 90 else s[:87] + "..."


def die(msg):
    print(msg, file=sys.stderr)
    sys.exit(2)


def read_lines(root):
    path = os.path.join(root, CHANGELOG)
    try:
        with open(path, encoding="utf-8") as f:
            return f.read().split("\n")
    except OSError as e:
        die("cannot read %s: %s" % (path, e.strerror))


def write_lines(root, lines):
    os.makedirs(root, exist_ok=True)
    with open(os.path.join(root, CHANGELOG), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


# --- The section and its entry --------------------------------------------------

def find_heading(lines, heading):
    for i, ln in enumerate(lines):
        if ln == heading or ln.startswith(heading + " "):
            return i
    return None


def section(lines, heading):
    """(first, end): the body lines of the section, up to the next `## ` heading."""
    h = find_heading(lines, heading)
    if h is None:
        return None
    for j in range(h + 1, len(lines)):
        if lines[j].startswith("## "):
            return h + 1, j
    return h + 1, len(lines)


def spans(lines, first, end):
    """Line spans of the blocks: a paragraph, or one list item with its continuation lines."""
    out, cur = [], None
    for i in range(first, end):
        ln = lines[i]
        if not ln.strip():
            if cur is not None:
                out.append((cur, i))
            cur = None
        elif cur is not None and LIST_ITEM.match(ln):
            out.append((cur, i))
            cur = i
        elif cur is None:
            cur = i
    if cur is not None:
        out.append((cur, end))
    return out


def entries(lines, first, end):
    return [(b, e) for b, e in spans(lines, first, end) if ENTRY.match(lines[b])]


def unwrap(ls):
    """The entry's text with its list marker and line breaks removed."""
    return re.sub(r"^[-*]\s+", "", " ".join(l.strip() for l in ls))


def wrap(text, width=79):
    return textwrap.fill(text, width=width, initial_indent="- ", subsequent_indent="  ",
                         break_long_words=False, break_on_hyphens=False).split("\n")


def the_entry(lines):
    sec = section(lines, SECTION)
    es = entries(lines, *sec) if sec else []
    if len(es) != 1:
        die("the v0.13.0 section has %d entries that start with #981, expected 1" % len(es))
    return es[0]


def sentences(raw):
    return [s for s in SPLIT.split(raw) if s.strip()]


def clauses(text):
    """The entry's text without its label, as clauses: sentences split at a semicolon."""
    m = LABEL.match(text)
    rest = text[m.end():] if m else text
    return [c for s in sentences(rest) for c in CLAUSE.split(s) if c.strip()]


# --- The facts -----------------------------------------------------------------

def rx(pattern, flags=0):
    return lambda s: re.search(pattern, s, flags) is not None


def lit(text):
    return lambda s: text in s


def condition(s):
    """D6's condition, named or stated: "D6's condition", or the flag's "defines that mode"
    with the whole ./check as the other case."""
    named = (re.search(r"\bD6\b[^.]{0,40}\bcondition\b|\bcondition\b[^.]{0,40}\bD6\b", s)
             is not None)
    stated = re.search(r"\bdefines that mode\b", s) and re.search(r"\bwhole\b", s)
    return bool(named or stated)


def no_codex(s):
    return re.search(r"codex", s, re.I) is None


SHARED = ("the Shared D6 sentence", rx(r"\bShared (?:D6 )?sentence\b", re.I))
OR46E = ("OR46(e)", rx(r"\bOR46 ?\(e\)"))
OR48_2 = ("OR48(2)", rx(r"\bOR48 ?\(2\)"))

# (role, what it names, [(fact, test)]). The facts of a role all hold in one clause.
ROLES = [
    ("condition sentence", "the Shared D6 sentence, OR46(e) and D6's condition",
     [SHARED, OR46E, ("D6's condition", condition)]),
    ("limit sentence", "OR48(2) and the whole ./check",
     [OR48_2, ("whole", rx(r"\bwhole\b")), ("./check", rx(r"\./check(?![\w-])"))]),
    ("claude-code sentence", "Claude Code, symlinked, role-contracts and no refresh, without Codex",
     [("Claude Code", rx(r"\bClaude Code\b", re.I)), ("symlinked", rx(r"\bsymlinked\b")),
      ("role-contracts", rx(r"\brole-contracts\b")), ("no refresh", rx(r"\bno refresh\b", re.I)),
      ("no mention of Codex", no_codex)]),
    ("codex sentence", "adopt.sh --runtime codex, AGENTS.md, OR46(e) and OR48(2)",
     [("adopt.sh --runtime codex", lit("adopt.sh --runtime codex")), ("AGENTS.md", lit("AGENTS.md")),
      OR46E, OR48_2]),
]

# A "no refresh" statement, in the words the entry would use for it.
NO_REFRESH = re.compile(r"\bno refresh\b|\bwithout (?:a |any )?refresh", re.I)


def closeness(facts, row):
    """How many facts of a role a clause carries; a "no mention" fact counts only next to another."""
    named = sum(good for (label, _), good in zip(facts, row) if not label.startswith("no mention"))
    return named + (sum(row) - named if named else 0)


def assignable(cands):
    """True if each role can take a different clause."""
    def rec(k, used):
        if k == len(cands):
            return True
        return any(rec(k + 1, used | {i}) for i in cands[k] if i not in used)
    return rec(0, frozenset())


def check(root):
    lines = read_lines(root)
    sec = section(lines, SECTION)
    if sec is None:
        return ["entry: no %s section in %s" % (SECTION, CHANGELOG)]
    es = entries(lines, *sec)
    if not es:
        return ["entry: the v0.13.0 section has no entry that starts with #981"]
    if len(es) > 1:
        return ["entry: %d entries start with #981, expected 1" % len(es)]
    units = [norm(c) for c in clauses(unwrap(lines[es[0][0]:es[0][1]]))]
    ok = [[[test(u) for _, test in facts] for u in units] for _, _, facts in ROLES]
    cands = [[i for i, row in enumerate(rows) if all(row)] for rows in ok]
    used = {i for c in cands for i in c}
    out = []
    for r, (role, names, facts) in enumerate(ROLES):
        if cands[r]:
            continue
        msg = "%s: no sentence names %s" % (role, names)
        pool = [i for i in range(len(units)) if i not in used]
        best = max(pool, key=lambda i: (closeness(facts, ok[r][i]), -i), default=None)
        if best is not None and closeness(facts, ok[r][best]):
            lacks = [label for (label, _), good in zip(facts, ok[r][best]) if not good]
            msg += "; closest sentence lacks %s: %s" % (", ".join(lacks), clip(units[best]))
        out.append(msg)
    if all(cands) and not assignable(cands):
        out.append("entry: the four sentences are not four different sentences: one sentence or "
                   "clause is the only one that carries the facts of two of them (a period or a "
                   "semicolon splits it)")
    for u in units:
        if not NO_REFRESH.search(u):
            continue
        if not no_codex(u):
            out.append("no-refresh: a sentence says no refresh and names Codex: " + clip(u))
        elif not re.search(r"\bClaude Code\b", u, re.I):
            out.append("no-refresh: a sentence says no refresh and names no runtime, so it covers "
                       "a Codex project too: " + clip(u))
    return out


# --- Plants, for the controls --------------------------------------------------

def replace_once(text, old, new):
    if text.count(old) != 1:
        die("the text to replace occurs %d times, expected 1: %s" % (text.count(old), clip(old)))
    return text.replace(old, new, 1)


def put_entry(root, lines, b, e, new_lines):
    write_lines(root, lines[:b] + new_lines + lines[e:])


def op_sample(src, dst):
    lines = read_lines(src)
    sec = section(lines, SECTION)
    if sec is None:
        die("no %s section in %s" % (SECTION, os.path.join(src, CHANGELOG)))
    es = entries(lines, *sec)
    if len(es) > 1:
        die("the v0.13.0 section has %d entries that start with #981" % len(es))
    if es:
        b, e = es[0]
    else:  # no entry yet: after the last list item of the section
        items = [(b, e) for b, e in spans(lines, *sec) if LIST_ITEM.match(lines[b])]
        if not items:
            die("the v0.13.0 section has no list item to put the sample after")
        b = e = items[-1][1]
    put_entry(dst, lines, b, e, wrap(SAMPLE))


def op_put(root, text):
    lines = read_lines(root)
    b, e = the_entry(lines)
    put_entry(root, lines, b, e, ["- " + text])


def op_edit(root, key, new):
    lines = read_lines(root)
    b, e = the_entry(lines)
    put_entry(root, lines, b, e, wrap(replace_once(unwrap(lines[b:e]), key, new)))


def op_drop(root, key):
    lines = read_lines(root)
    b, e = the_entry(lines)
    text = unwrap(lines[b:e])
    m = LABEL.match(text)
    if not m:
        die("the entry has no #981 label")
    sents = sentences(text[m.end():])
    hits = [i for i, s in enumerate(sents) if key in s]
    if len(hits) != 1:
        die("the key occurs in %d sentences of the entry, expected 1: %s" % (len(hits), clip(key)))
    del sents[hits[0]]
    put_entry(root, lines, b, e, wrap(text[:m.end()].rstrip() + " " + " ".join(sents)))


def op_after(root, text):
    lines = read_lines(root)
    b, e = the_entry(lines)
    put_entry(root, lines, b, e, wrap(unwrap(lines[b:e]) + " " + text))


def op_remove(root):
    lines = read_lines(root)
    b, e = the_entry(lines)
    put_entry(root, lines, b, e, [])


def op_bullet(root, text):
    lines = read_lines(root)
    b, e = the_entry(lines)
    put_entry(root, lines, e, e, wrap(text))


def op_para(root, text):
    lines = read_lines(root)
    sec = section(lines, SECTION)
    if sec is None:
        die("no %s section" % SECTION)
    last = sec[1] - 1
    while last >= sec[0] and not lines[last].strip():
        last -= 1
    put_entry(root, lines, last + 1, last + 1, ["", text])


def op_move(root, heading):
    lines = read_lines(root)
    b, e = the_entry(lines)
    entry = lines[b:e]
    rest = lines[:b] + lines[e:]
    h = find_heading(rest, heading)
    if h is None:
        die("no section starts with " + heading)
    write_lines(root, rest[:h + 2] + entry + rest[h + 2:])


def op_rename(root, old, new):
    lines = read_lines(root)
    hits = [i for i, ln in enumerate(lines) if ln.startswith(old)]
    if len(hits) != 1:
        die("%d lines start with %s, expected 1" % (len(hits), old))
    lines[hits[0]] = new + lines[hits[0]][len(old):]
    write_lines(root, lines)


def op_rewrap(root, width):
    lines = read_lines(root)
    b, e = the_entry(lines)
    put_entry(root, lines, b, e, wrap(unwrap(lines[b:e]), int(width)))


def op_nobackticks(root):
    lines = read_lines(root)
    b, e = the_entry(lines)
    put_entry(root, lines, b, e, [ln.replace("`", "") for ln in lines[b:e]])


def main(a):
    n = len(a)
    if n == 2 and a[0] == "check":
        for p in check(a[1]):
            print(p)
    elif n == 2 and a[0] == "units":
        lines = read_lines(a[1])
        b, e = the_entry(lines)
        for c in clauses(unwrap(lines[b:e])):
            print(norm(c))
    elif n == 3 and a[0] == "sample":
        op_sample(a[1], a[2])
    elif n == 3 and a[0] == "put":
        op_put(a[1], a[2])
    elif n == 4 and a[0] == "edit":
        op_edit(a[1], a[2], a[3])
    elif n == 3 and a[0] == "drop":
        op_drop(a[1], a[2])
    elif n == 3 and a[0] == "after":
        op_after(a[1], a[2])
    elif n == 2 and a[0] == "remove":
        op_remove(a[1])
    elif n == 3 and a[0] == "bullet":
        op_bullet(a[1], a[2])
    elif n == 3 and a[0] == "para":
        op_para(a[1], a[2])
    elif n == 3 and a[0] == "move":
        op_move(a[1], a[2])
    elif n == 4 and a[0] == "rename":
        op_rename(a[1], a[2], a[3])
    elif n == 3 and a[0] == "rewrap":
        op_rewrap(a[1], a[2])
    elif n == 2 and a[0] == "nobackticks":
        op_nobackticks(a[1])
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main(sys.argv[1:])

#!/usr/bin/env bash
# S1140 — A98 reads as decided, its addendum 5 gives one held-lock outcome per entry state and caller, no session is told to remove a lock a live call holds, and no present-tense block by #800 remains (#944; AC1, AC2, AC3, AC6; A98 addendum 5)
# Covers: F92
#
# Seam: the text of ARCHITECTURE.md, read by an inline checker. Sections are found by their
# heading lines: "### A98 — " up to the next level-3 heading, "#### A98 addendum N " up to the
# next level-1 to level-4 heading, "#### Build items per route" (its first paragraph).
# AC1 (heading and status lines): the A98 heading ends "— Accepted 2026-12-07"; the first
# "Status:" line of A98, addenda 1, 2 and 5 links comment 7497557384; no "Status:" line of A98
# says "maintainer chooses" or "still chooses".
# AC2 (N10 table): addendum 5 holds one table with a state column and three caller columns, six
# state rows and no empty cell; the hook's cells for the absent and the link rows contain
# "prints nothing" and "lock not read"; the first "Status:" line of addendum 4 names addendum 5.
# AC3 (N11): the younger-lock line contains no "rmdir" and says "no removal command"; the
# older-lock line contains "rmdir .claude/sdg.lock" and "may still be held".
# AC6 (build items): the first paragraph under "Build items per route" opens with a bracketed
# note that names 57297aa, and the present-tense sentence "Every build item is blocked by #800"
# appears nowhere in ARCHITECTURE.md.
# Controls (`controls` mode): on in-memory copies of the same text, one targeted edit per pin
# (a heading word, one link, a status phrase, a table cell, a removed cell, the rmdir and
# wording of each N11 line, the note's commit, the old sentence). Each edit must turn the
# checker red under the pin's own label; the unedited text is green.
# Red on the base e84db2f: the addendum does not exist and the heading, the A98 status line and
# the build-items paragraph still carry the pre-decision text, so every pin reports its
# section or its label. The text is committed by Planning at c4f78d4, so QA's head is green.
# Issue AC4 (#937 and #938 bodies) is not pinned here: it is GitHub text, not a file.
# Case file: this file; scenario S1140 in TEST-SCENARIOS.md.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

# s1140 <mode> <ARCHITECTURE.md>: mode check (the real text) or controls (targeted edits).
# Prints one line per problem; an empty output means the pins hold.
s1140() {
  python3 -I - "$1" "$2" <<'PY'
import re, sys

mode, path = sys.argv[1], sys.argv[2]
try:
    with open(path, encoding="utf-8") as fh:
        LINES = fh.read().split("\n")
except OSError as e:
    print("unreadable: %s" % e.strerror); sys.exit(0)

LINK = "issues/920#issuecomment-7497557384"

def find(lines, prefix):
    for i, line in enumerate(lines):
        if line.startswith(prefix):
            return i
    return -1

def end_at(lines, start, level):
    # index of the next heading of level 1..level after start, or the end of the file
    for j in range(start + 1, len(lines)):
        if re.match(r"#{1,%d} " % level, lines[j]):
            return j
    return len(lines)

def first_status(lines, start, end):
    for j in range(start, end):
        if lines[j].startswith("Status:"):
            return lines[j]
    return None

def cells(row):
    return [c.strip() for c in row.strip().strip("|").split("|")]

def check(lines):
    out = []
    a98 = find(lines, "### A98 — ")
    if a98 < 0:
        out.append("AC1-section: no '### A98 — ' heading")
        a98_end = a98 = 0
    else:
        a98_end = end_at(lines, a98, 3)
        # AC1 heading
        if not lines[a98].endswith("— Accepted 2026-12-07"):
            out.append("AC1-heading: the A98 heading does not end '— Accepted 2026-12-07'")
        for j in range(a98, a98_end):
            if lines[j].startswith("Status:") and ("maintainer chooses" in lines[j] or "still chooses" in lines[j]):
                out.append("AC1-status-words: a status line of A98 still says the maintainer chooses the route")
                break
    # AC1 decision link in the first status line of A98 and of addenda 1, 2 and 5
    blocks = [("A98", a98, a98_end)]
    for n in (1, 2, 5):
        s = find(lines, "#### A98 addendum %d " % n)
        if s < 0:
            out.append("AC1-section: no '#### A98 addendum %d ' heading" % n)
            continue
        blocks.append(("addendum %d" % n, s, end_at(lines, s, 4)))
    for name, s, e in blocks:
        st = first_status(lines, s, e)
        if st is None or LINK not in st:
            out.append("AC1-status-link: the %s status line does not link comment 7497557384" % name)

    a5 = find(lines, "#### A98 addendum 5 ")
    if a5 < 0:
        out.append("AC2-section: no '#### A98 addendum 5 ' heading")
        out.append("AC3-section: no '#### A98 addendum 5 ' heading")
    else:
        a5_end = end_at(lines, a5, 4)
        # AC2 table
        rows = [lines[j].strip() for j in range(a5, a5_end) if lines[j].strip().startswith("|")]
        h = next((k for k, r in enumerate(rows) if r.startswith("| Entry state |")), -1)
        if h < 0:
            out.append("AC2-table: no N10 table with the header 'Entry state'")
        else:
            hdr = cells(rows[h])
            if len(hdr) != 4:
                out.append("AC2-table: the header has %d cells, expected the state and three callers" % len(hdr))
            body = [r for r in rows[h + 1:] if not re.match(r"\|\s*-{3}", r)]
            if len(body) != 6:
                out.append("AC2-table: %d state rows, expected 6" % len(body))
            for r in body:
                c = cells(r)
                if len(c) != 4 or any(not x for x in c):
                    out.append("AC2-table-empty-cell: a state row has an empty or missing cell (%s)" % (c[0] if c else "?"))
                    continue
                if c[0].startswith("absent") or c[0].startswith("link"):
                    if "prints nothing" not in c[2] or "lock not read" not in c[2]:
                        out.append("AC2-hook-cells: the hook cell of the '%s' row lacks 'prints nothing' or 'lock not read'" % c[0])
        # AC2 addendum 4 points to addendum 5
        a4 = find(lines, "#### A98 addendum 4 ")
        if a4 < 0:
            out.append("AC2-addendum-4-status: no '#### A98 addendum 4 ' heading")
        else:
            st = first_status(lines, a4, end_at(lines, a4, 4))
            if st is None or "addendum 5" not in st:
                out.append("AC2-addendum-4-status: the addendum 4 status line does not name addendum 5")
        # AC3 N11 lines
        younger = [l.strip() for l in lines[a5:a5_end] if l.strip().startswith("- Younger than 10 minutes")]
        older = [l.strip() for l in lines[a5:a5_end] if l.strip().startswith("- Older than 10 minutes")]
        if len(younger) != 1 or len(older) != 1:
            out.append("AC3-lines: %d younger-lock lines and %d older-lock lines in N11, expected 1 each" % (len(younger), len(older)))
        else:
            if "rmdir .claude/sdg.lock" in younger[0]:
                out.append("AC3-younger-rmdir: the younger-lock line gives the removal command")
            if "no removal command" not in younger[0]:
                out.append("AC3-younger-wording: the younger-lock line lacks 'no removal command'")
            if "rmdir .claude/sdg.lock" not in older[0]:
                out.append("AC3-older-rmdir: the older-lock line lacks 'rmdir .claude/sdg.lock'")
            if "may still be held" not in older[0]:
                out.append("AC3-older-wording: the older-lock line lacks 'may still be held'")

    # AC6 build-items paragraph and the old present-tense sentence
    bp = find(lines, "#### Build items per route")
    if bp < 0:
        out.append("AC6-section: no '#### Build items per route' heading")
    else:
        j = bp + 1
        while j < len(lines) and not lines[j].strip():
            j += 1
        para = lines[j] if j < len(lines) else ""
        if not para.startswith("[Historical"):
            out.append("AC6-note: the first paragraph under 'Build items per route' does not open with a bracketed historical note")
        if "57297aa" not in para:
            out.append("AC6-note: the note under 'Build items per route' does not name the closing commit 57297aa")
    if any("Every build item is blocked by #800" in l for l in lines):
        out.append("AC6-old-sentence: 'Every build item is blocked by #800' is still stated in ARCHITECTURE.md")
    return out

def plant(lines, anchor, old, new):
    hits = [i for i, l in enumerate(lines) if anchor in l]
    if len(hits) != 1:
        return None, "anchor matches %d lines" % len(hits)
    if old not in lines[hits[0]]:
        return None, "old text is not on the anchor line"
    edited = list(lines)
    edited[hits[0]] = lines[hits[0]].replace(old, new)
    return edited, None

# (label, anchor line text, old text on it, new text, the label the checker must then report)
PLANTS = [
    ("heading", "addenda 1-5) — Accepted 2026-12-07", "Accepted 2026-12-07", "Proposed 2026-12-07", "AC1-heading"),
    ("status-link-A98", "(route E, built in epic #925). Proposed on", "issuecomment-7497557384", "issuecomment-7497557385", "AC1-status-link"),
    ("status-link-addendum-2", "5c1580d", "issuecomment-7497557384", "issuecomment-7497557385", "AC1-status-link"),
    ("status-words", "(route E, built in epic #925). Proposed on", "Planning, by", "Planning, the maintainer still chooses the route, by", "AC1-status-words"),
    ("hook-absent-cell", "lock not read (M2, N4)", "lock not read", "lock read", "AC2-hook-cells"),
    ("empty-cell", "nothing; prints nothing; lock not read (N4, #938) | as N3; lock not read |", "as N3; lock not read", "", "AC2-table-empty-cell"),
    ("addendum-4-status", "Amended by addendum 5 (#944)", "Amended by addendum 5", "Amended by a later addendum", "AC2-addendum-4-status"),
    ("younger-rmdir", "Younger than 10 minutes", "It contains no removal command and no `rmdir`.", "It contains no removal command and no `rmdir`; `rmdir .claude/sdg.lock` clears it.", "AC3-younger-rmdir"),
    ("younger-wording", "Younger than 10 minutes", "It contains no removal command and no", "It contains no", "AC3-younger-wording"),
    ("older-wording", "Older than 10 minutes (the bound", "may still be held by a running call", "is stale", "AC3-older-wording"),
    ("older-rmdir", "Older than 10 minutes (the bound", "`rmdir .claude/sdg.lock`", "the removal command", "AC3-older-rmdir"),
    ("ac6-note", "[Historical, 2026-12-07; see addendum 5", "`57297aa`", "a later commit", "AC6-note"),
    ("ac6-old-sentence", "[Historical, 2026-12-07; see addendum 5", "[Historical", "Every build item is blocked by #800. [Historical", "AC6-old-sentence"),
]

if mode == "check":
    for p in check(LINES):
        print(p)
else:
    base = check(LINES)
    if base:
        print("control-baseline: the unedited text is not green: %s" % "; ".join(base))
    for label, anchor, old, new, expect in PLANTS:
        edited, why = plant(LINES, anchor, old, new)
        if edited is None:
            print("control-%s: the edit did not apply (%s)" % (label, why))
            continue
        got = check(edited)
        if not any(g.startswith(expect + ":") for g in got):
            print("control-%s: expected %s, got %s" % (label, expect, "; ".join(got) or "nothing"))
PY
}

p="$(s1140 check "$TEST_REPO_ROOT/ARCHITECTURE.md")"
[ -z "$p" ] || fail "S1140/text — $(printf '%s' "$p" | tr '\n' ';')"

p="$(s1140 controls "$TEST_REPO_ROOT/ARCHITECTURE.md")"
[ -z "$p" ] || fail "S1140/controls — $(printf '%s' "$p" | tr '\n' ';')"

test_done

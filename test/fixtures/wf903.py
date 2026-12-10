#!/usr/bin/env python3
"""Text seam for #903: the D6 paragraph and every other sentence that uses D6.

Usage:
  wf903.py check GROUP FILE     print one problem per line (nothing = pass)
  wf903.py paragraph FILE       print the D6 paragraph (one line)
  wf903.py good FILE            FILE with the A93 sample as its D6 paragraph and first D6 use
  wf903.py plant FILE N TEXT    put TEXT into the sentence of the N-th line (0-based, in file
                                order) that uses D6; for the paragraph, TEXT becomes a sentence
  wf903.py replace FILE KEY TEXT  replace the first sentence containing KEY by TEXT ('' deletes)
  wf903.py append FILE TEXT     FILE with TEXT appended as a last paragraph
GROUP: removed | flag | gloss | noproject | pipeline

Scope = every sentence of the D6 paragraph (the list item starting "- **D6")
plus every other sentence of the file that contains the word D6 (policy/
WORKFLOW.md at 7efb1bb: lines 9, 24, 26, 27). Facts are regexes on facts, not on
one wording. Exit 0, except 2 for a usage error or a file without a D6 paragraph.
"""
import re
import sys

SPLIT = re.compile(r"(?<=[.!?])[\"')]*\s+(?=[A-Z`*\"(])")
D6 = re.compile(r"\bD6\b")

# The A93 sentences as accepted by the maintainer (decision 6). Used only as the
# positive control and as the base of the planted controls; the checks do not
# require this wording.
SAMPLE_FIRST_USE = ("It receives only explicitly promoted heads that satisfy D6 "
                    "(promotion evidence, defined under \"During the work\" below).")
SAMPLE_PARAGRAPH = (
    "- **D6 — promotion evidence.** Validate the exact committed head with a clean working "
    "tree. The project's static check must exit 0. That is `./check --no-tests` (everything "
    "`./check` decides except its test suite) where the project's own `./check` defines that "
    "mode, and `./check` whole otherwise. A project with no `./check` yet has no automated "
    "check to run, and the other D6 conditions still hold. Every affected check the change "
    "needs must also exit 0 (in the multi-agent pipeline, those the Developer brief names "
    "under OR48(2)). Any behavior evidence the change requires (in the multi-agent pipeline, "
    "a behavior run required by OR48(1)) must be current for that commit. Commit generated "
    "artifacts before final validation. A later commit needs its own evidence; a doc-only "
    "checkpoint still needs D6 before promotion. Record the full SHA, exact commands and "
    "results in the Pipeline log (in the multi-agent pipeline) or, in a project without it, "
    "a PR comment. In the multi-agent pipeline, OR48(2) limits full `./check` to at most "
    "once before the PR opens, except where this paragraph has a project run it whole at "
    "each promotion.")

REMOVED = [("whole-file stamp gate", r"stamp gate"),
           ("runner-generated stamp", r"runner-generated stamp"),
           ("fast-check adopters", r"fast-check adopters")]
PIPELINE = [("OR48", r"\bOR48\b"), ("Developer brief", r"Developer brief"),
            ("Pipeline log", r"Pipeline log")]
# term -> the non-pipeline equivalent that must stand in the same sentence
EQUIVALENT = {"Developer brief": r"affected check", "Pipeline log": r"PR comment"}
MARK = r"multi-agent pipeline"


def norm(s):
    return re.sub(r"\s+", " ", s).strip()


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read().split("\n")


def para_index(lines):
    for i, ln in enumerate(lines):
        if ln.startswith("- **D6"):
            return i
    return None


def scope(lines):
    """[(line index, sentence, in paragraph)] for every scoped sentence."""
    p = para_index(lines)
    out = []
    for i, ln in enumerate(lines):
        if i == p:
            out += [(i, norm(s), True) for s in SPLIT.split(ln) if s.strip()]
        elif D6.search(ln):
            out += [(i, norm(s), False) for s in SPLIT.split(ln) if s.strip() and D6.search(s)]
    return out


def clip(s):
    return s if len(s) <= 70 else s[:67] + "..."


def check(group, path):
    lines = read(path)
    if para_index(lines) is None:
        return ["no D6 paragraph: no list item starts with '- **D6'"]
    sc = scope(lines)
    out = []
    if group == "removed":
        for name, pat in REMOVED:
            for _, s, _ in sc:
                if re.search(pat, s, re.I):
                    out.append("removed term: %s in: %s" % (name, clip(s)))
        return out
    if group == "flag":
        hits = [(i, s, inp) for i, s, inp in sc if "--no-tests" in s]
        if len(hits) != 1:
            out.append("flag in %d scoped sentences, expected 1" % len(hits))
        for _, s, inp in hits:
            if not inp:
                out.append("flag outside the D6 paragraph: %s" % clip(s))
            if not re.search(r"except its test suite", s):
                out.append("flag without its definition (except its test suite): %s" % clip(s))
            if not re.search(r"defines that mode", s):
                out.append("flag without its condition (defines that mode): %s" % clip(s))
            if not re.search(r"otherwise", s):
                out.append("flag without its fallback (otherwise): %s" % clip(s))
        return out
    if group == "gloss":
        first = next((i for i, ln in enumerate(lines) if D6.search(ln)), None)
        s = next((x for x in SPLIT.split(lines[first]) if D6.search(x)), "") if first is not None else ""
        s = norm(s)
        if not re.search(r"promotion evidence", s, re.I):
            out.append("first use of D6 does not say what it is (promotion evidence): %s" % clip(s))
        if not re.search(r"During the work", s):
            out.append("first use of D6 does not say where it is defined (During the work): %s" % clip(s))
        if not any(ln.strip() == "## During the work" for ln in lines):
            out.append("the section the first use names does not exist: During the work")
        return out
    if group == "noproject":
        s = next((s for _, s, inp in sc if inp and re.search(r"no `?\./check`? yet", s)), None)
        if s is None:
            return ["missing fact: no-check-yet (a sentence for a project with no ./check yet)"]
        if not re.search(r"no automated check|nothing automated", s):
            out.append("missing fact: nothing-automated: %s" % clip(s))
        if not re.search(r"other D6 conditions (still )?(hold|apply)", s):
            out.append("missing fact: other-conditions-hold: %s" % clip(s))
        return out
    if group == "pipeline":
        for _, s, inp in sc:
            if not inp:
                continue
            for name, pat in PIPELINE:
                if not re.search(pat, s):
                    continue
                if not re.search(MARK, s):
                    out.append("pipeline term without its mark (multi-agent pipeline): %s in: %s" % (name, clip(s)))
                eq = EQUIVALENT.get(name)
                if eq and not re.search(eq, s):
                    out.append("pipeline term without its non-pipeline equivalent (%s): %s in: %s" % (eq, name, clip(s)))
        return out
    print("unknown group " + group, file=sys.stderr)
    sys.exit(2)


def d6_lines(lines):
    return [i for i, ln in enumerate(lines) if D6.search(ln)]


def good(lines):
    p = para_index(lines)
    lines = list(lines)
    if p is None:
        print("no D6 paragraph", file=sys.stderr)
        sys.exit(2)
    lines[p] = SAMPLE_PARAGRAPH
    for i, ln in enumerate(lines):
        if i != p and "satisfy D6" in ln:
            s = next(x for x in SPLIT.split(ln) if "satisfy D6" in x)
            lines[i] = ln.replace(s, SAMPLE_FIRST_USE, 1)
            break
    return lines


def plant(lines, n, text):
    lines = list(lines)
    idx = d6_lines(lines)
    i = idx[n]
    if i == para_index(lines):
        head, sep, rest = lines[i].partition("** ")
        lines[i] = head + sep + text + " " + rest
    else:
        lines[i] = D6.sub("D6 (" + text + ")", lines[i], count=1)
    return lines


def replace(lines, key, text):
    lines = list(lines)
    for i, ln in enumerate(lines):
        for s in SPLIT.split(ln):
            if key in s:
                new = ln.replace(s, text, 1)
                lines[i] = re.sub(r"  +", " ", new).rstrip() if not text else new
                return lines
    print("no sentence contains " + repr(key), file=sys.stderr)
    sys.exit(2)


def main(a):
    if len(a) == 3 and a[0] == "check":
        for p in check(a[1], a[2]):
            print(p)
    elif len(a) == 2 and a[0] == "paragraph":
        lines = read(a[1])
        p = para_index(lines)
        if p is None:
            print("no D6 paragraph: " + a[1], file=sys.stderr)
            sys.exit(2)
        print(norm(lines[p]))
    elif len(a) == 2 and a[0] == "good":
        print("\n".join(good(read(a[1]))), end="")
    elif len(a) == 4 and a[0] == "plant":
        print("\n".join(plant(read(a[1]), int(a[2]), a[3])), end="")
    elif len(a) == 4 and a[0] == "replace":
        print("\n".join(replace(read(a[1]), a[2], a[3])), end="")
    elif len(a) == 3 and a[0] == "append":
        print("\n".join(read(a[1])).rstrip("\n") + "\n\n" + a[2] + "\n", end="")
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


main(sys.argv[1:])

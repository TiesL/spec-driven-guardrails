#!/usr/bin/env python3
"""Text seam for #763: the no-CI clause in step 4 of "Wrapping up".

Usage:
  wf763.py clause FILE                      print the clause (one line)
  wf763.py check GROUP FILE [--kill NAME]   print one problem per line
  wf763.py plant FILE TEXT                  FILE minus any clause, TEXT planted as the clause
  wf763.py append FILE TEXT                 FILE with TEXT appended as a last paragraph
GROUP: ac1 | defined | ac2 | forbid | terms | locate

The clause is the sentences of step 4 that are not in test/fixtures/
wf763-step4-base.txt (step 4 as it stood at a13fa84, one sentence per line).
Scoping to the clause lets D6 stay elsewhere in the file (#903). Facts are
regexes on facts, not on one wording. --kill NAME deletes every match of the
first pattern of that fact from the clause (the mutation control).
Exit 0, except 2 for a usage error or a file without a step 4.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPLIT = re.compile(r"(?<=[.!?])[\"')]*\s+(?=[A-Z`*\"(])")


def norm(s):
    return re.sub(r"\s+", " ", s).strip()


def base_sentences():
    with open(os.path.join(HERE, "wf763-step4-base.txt"), encoding="utf-8") as f:
        return {norm(x) for x in f if x.strip()}


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read().split("\n")


def step4(lines):
    """(index of step 4 line, its text) in the Wrapping up section, or None."""
    on = False
    for i, ln in enumerate(lines):
        if ln.startswith("## Wrapping up"):
            on = True
            continue
        if on and ln.startswith("## "):
            return None
        if on and ln.startswith("4. "):
            return i, ln
    return None


def sentences(line):
    return [norm(s) for s in SPLIT.split(line[3:]) if s.strip()]


def split_clause(path):
    lines = read(path)
    st = step4(lines)
    if st is None:
        print("no step 4 in Wrapping up of " + path, file=sys.stderr)
        sys.exit(2)
    i, ln = st
    base = base_sentences()
    sents = sentences(ln)
    new = [s for s in sents if s not in base]
    return lines, i, ln, sents, new


def outside_text(lines, i, new):
    # Whole file, whitespace-normalized, minus the clause sentences.
    txt = norm("\n".join(lines))
    for s in new:
        txt = txt.replace(s, " ")
    return norm(txt)


# fact name -> list of regexes that must all match the lowercased clause.
AC1 = [
    ("no-checks-reported", [r"\b(no|zero)\s+(ci\s+)?checks\b"]),
    ("ci-green-met-nothing-to-wait-for",
     [r"ci is green", r"nothing[^.]{0,30}(wait|pending)"]),
    ("guard-warns-and-allows", [r"merge guard", r"warn", r"allow"]),
    ("rests-on-review-approving",
     [r"review approv", r"rests? on|depends? on|relies on|holds on|based on"]),
    ("rests-on-applicable-pre-merge-checks",
     [r"pre-merge check", r"\bappl(y|ies)\b|the project (already )?has|the project's"]),
]
DEFINED_NEG = [r"unavailable", r"not available", r"cannot be (given|used|taken)",
               r"no advance approval", r"is not (valid|possible)",
               r"ci-gate-on-merge", r"\buntil\b[^.]*\byes\b"]
DEFINED_POS = [("approval-stays-given-in-advance",
                [r"\bapproval\b", r"\b(rests|holds|stands|stays|remains|is valid|may be given|can be given)\b"])]
AC2_POS = [("no-automated-check-stands-in-for-ci",
            [r"(no automated \w+|nothing automated|no automatic \w+)[^.]{0,40}"
             r"(stands? in for|takes? the place of|replaces?|substitutes? for|stands? for|covers?|in place of)"])]
AC2_NEG = [r"\./check", r"check --no-tests", r"--no-tests", r"\bd6\b",
           r"only automated gate", r"guard\s+(runs|executes|invokes|calls)",
           r"local (check|gate)"]
FORBID = [("D6", r"\bD6\b"), ("./check", r"\./check"), ("--no-tests", r"--no-tests"),
          ("whole-file stamp gate", r"whole-file stamp gate|stamp gate"),
          ("repo-only path", r"\b(hooks|lib|skills|test|tests|adapters|policy|templates)/"),
          ("repo-only file", r"\b(ARCHITECTURE|CHANGES|TEST-SCENARIOS|PRD|CONTEXT|CHANGELOG)\.md\b")]
GLOSS = r"such as|for example|e\.g\.|namely|that is|i\.e\.|including|\blike\b"


def facts(groups, text, kill):
    out = []
    for name, pats in groups:
        t = text
        if kill == name:
            t = re.sub(pats[0], " ", t)
        for p in pats:
            if not re.search(p, t):
                out.append("missing fact: " + name)
                break
    return out


def check(group, path, kill):
    lines, i, ln, sents, new = split_clause(path)
    if group == "locate":
        out = []
        if not ln.startswith("4. **Wait for TiesL's explicit approval"):
            out.append("step 4 is not the merge-approval step")
        if not new:
            out.append("no clause: step 4 has no sentence beyond its text at a13fa84")
        return out
    if not new:
        return ["no clause: step 4 has no sentence beyond its text at a13fa84"]
    clause = " ".join(new)
    low = clause.lower()
    if group == "ac1":
        return facts(AC1, low, kill)
    if group == "defined":
        out = facts(DEFINED_POS, low, kill)
        out += ["forbidden: " + p for p in DEFINED_NEG if re.search(p, low)]
        return out
    if group == "ac2":
        out = facts(AC2_POS, low, kill)
        out += ["forbidden: " + p for p in AC2_NEG if re.search(p, low)]
        return out
    rest = outside_text(lines, i, new)
    out = []
    if group == "forbid":
        for name, p in FORBID:
            if re.search(p, clause):
                out.append("forbidden term: " + name)
        for tok in re.findall(r"[\w./$-]+\.sh\b|#\d+|\b[AFSR]\d{1,4}\b", clause):
            if tok not in rest:
                out.append("not defined elsewhere in the file: " + tok)
        return out
    if group == "terms":
        for tok in re.findall(r"`([^`]+)`", clause):
            if tok not in rest:
                out.append("backticked term not in the rest of the file: " + tok)
        if "merge guard" in low and "merge guard" not in rest.lower():
            out.append("term not in the rest of the file: merge guard")
        if "pre-merge check" in low and not re.search(GLOSS, low):
            out.append("pre-merge check used in the clause without a gloss")
        return out
    print("unknown group " + group, file=sys.stderr)
    sys.exit(2)


def main(a):
    if len(a) == 2 and a[0] == "clause":
        print(" ".join(split_clause(a[1])[4]))
    elif len(a) >= 3 and a[0] == "check":
        kill = a[a.index("--kill") + 1] if "--kill" in a else None
        for p in check(a[1], a[2], kill):
            print(p)
    elif len(a) == 3 and a[0] == "plant":
        lines, i, ln, sents, new = split_clause(a[1])
        base = base_sentences()
        kept = [s for s in sents if s in base]
        at = next((k for k, s in enumerate(kept) if s.startswith("TiesL names no head SHA")), len(kept))
        kept.insert(at, norm(a[2]))
        lines[i] = "4. " + " ".join(kept)
        print("\n".join(lines), end="")
    elif len(a) == 3 and a[0] == "append":
        print("\n".join(read(a[1])).rstrip("\n") + "\n\n" + a[2] + "\n", end="")
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


main(sys.argv[1:])

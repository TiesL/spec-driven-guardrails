#!/usr/bin/env python3
"""Text seam for #998: the no-CI skip sentence in step 3 of "Wrapping up".

Usage:
  wf998.py sentence                      print the accepted sentence (R8, reserved text)
  wf998.py check FILE                    AC1: one problem per line for step 3 and step 4 of FILE
  wf998.py table FILE                    AC2: one "STATE: skip|wait|..." line per project state
  wf998.py put FILE OUT                  FILE with step 3 = base + the sentence in place, step 4 = base
  wf998.py mutate FILE OUT NAME          FILE (a `put` result) with one named mutation applied
  wf998.py swap FILE OUT TEXT            FILE (a `put` result) with TEXT in place of the sentence
  wf998.py names                         the mutation names, one per line

step 3 and step 4 are the first lines starting `3. ` and `4. ` after `## Wrapping up`
(the file also holds other `3. ` lines, so the section is the scope). The "base" is the
text of both lines before #998, recorded in wf998-step3-base.txt and wf998-step4-base.txt
(one line each, with a trailing newline), so no command reads a commit.

AC1 `check` (problem names, printed as `NAME: message`):
  step3-missing       no sentence of step 3 names either fact or the skip
  step3-wording       a sentence of step 3 names a fact or the skip but is not the accepted wording
  step3-count         the accepted sentence stands more than once in step 3
  outside-step3       the accepted sentence stands somewhere else in the file too
  place-after-first   it does not directly follow the first sentence of step 3
  place-before-waiter it is not before the sentence that holds wait-for-ci.sh
  step3-bytes         step 3 minus the sentence and one space is not the recorded base
  step4-bytes         step 4 is not the recorded base

AC2 `table`: a reader applies step 3 in order to four project states. The three of the
issue are (i), (ii) and (iii); (iv) is QA's: a project with no workflow whose PR has
checks from another CI service. The three alone cannot tell "no workflow" alone from the
accepted condition (both answer them the same way), so (iv) is what falsifies it.
  state            workflow under .github/workflows/   gh pr checks <n>
  i                no                                   no checks reported
  ii               yes                                  no checks reported (run not registered)
  iii              yes                                  a pending or failed check
  iv               no                                   a check from another CI service
The reader model: the sentences of step 3 in order; a sentence that holds `skip` ends the
reading at "skip" when its condition (the text before `skip`) holds for the state, and the
reading continues otherwise; the sentence that holds wait-for-ci.sh ends it at "wait". The
condition names the fact "no workflow" and/or the fact "no checks reported"; two facts
joined by `or` hold when either holds, otherwise when both hold; a condition with neither
fact always holds. A `skip` that names no `step 4` ends the reading at "skip-no-step4".
The expected table (i: skip, the others: wait) is held by the cases, not here, so the
reader model and its oracle are two texts.

Exit 0, except 2 for a usage error, a file without the steps, or a mutation that changed
nothing (a mutation that applies to nothing is a vacuous control, so it stops the case).
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# Accepted exactly as written by the maintainer (R8, #800 comment 7580678559).
SENTENCE = (
    "If the project has no CI workflow yet (nothing under `.github/workflows/`) and "
    "`gh pr checks <pr-number>` says no checks are reported, the PR has nothing to wait "
    "for: skip the rest of this step and go to step 4."
)
FIRST_END = "asking prematurely just costs a round trip."
SPLIT = re.compile(r"(?<=[.!?])[\"')]*\s+(?=[A-Z`*\"(])")

STATES = [("i", False, False), ("ii", True, False), ("iii", True, True), ("iv", False, True)]
W0 = re.compile(r"no (?:ci )?workflow|nothing under `?\.github/workflows", re.I)
C0 = re.compile(r"no checks (?:are )?reported|reports? no checks", re.I)
CANDIDATE = re.compile(r"\.github/workflows|no (?:ci )?workflow|gh pr checks <|no checks (?:are )?reported|\bskip\b", re.I)


def rd(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def base(n):
    return rd(os.path.join(HERE, "wf998-step%d-base.txt" % n)).rstrip("\n")


def steps(lines):
    """(index of step 3, index of step 4) in the Wrapping up section, None for a missing one."""
    on = False
    got = {}
    for i, ln in enumerate(lines):
        if ln.startswith("## Wrapping up"):
            on = True
            continue
        if on and ln.startswith("## "):
            break
        if on:
            for n in (3, 4):
                if ln.startswith("%d. " % n) and n not in got:
                    got[n] = i
    return got.get(3), got.get(4)


def load(path):
    text = rd(path)
    lines = text.split("\n")
    i3, i4 = steps(lines)
    if i3 is None or i4 is None:
        print("no step 3 or step 4 in Wrapping up of " + path, file=sys.stderr)
        sys.exit(2)
    return text, lines, i3, i4


def sentences(line):
    return [s for s in SPLIT.split(line[3:]) if s.strip()]


def expected3():
    b3 = base(3)
    k = b3.index(FIRST_END) + len(FIRST_END)
    return b3[:k] + " " + SENTENCE + b3[k:], b3[:k]


def check(path):
    text, lines, i3, i4 = load(path)
    l3, l4 = lines[i3], lines[i4]
    out = []
    n = l3.count(SENTENCE)
    cands = [s for s in sentences(l3) if CANDIDATE.search(s)]
    if n == 0:
        if cands:
            out.append("step3-wording: a sentence of step 3 is not the accepted wording: " + cands[0])
        else:
            out.append("step3-missing: step 3 has no sentence that names no workflow, no checks reported or a skip")
    elif n > 1:
        out.append("step3-count: the accepted sentence stands %d times in step 3" % n)
    if text.count(SENTENCE) > n:
        out.append("outside-step3: the accepted sentence stands outside step 3 too")
    if n == 1:
        _, first = expected3()
        at = l3.index(SENTENCE)
        if at != len(first) + 1 or not l3.startswith(first + " "):
            out.append("place-after-first: the sentence does not directly follow the first sentence of step 3")
        w = l3.find("wait-for-ci.sh")
        if w < 0 or at > w:
            out.append("place-before-waiter: the sentence is not before the wait-for-ci.sh sentence")
        before, after = l3[:at], l3[at + len(SENTENCE):]
        if before.endswith(" "):
            rest = before[:-1] + after
        else:
            rest = before + after
        if rest != base(3):
            out.append("step3-bytes: step 3 without the sentence and one space is not the recorded base")
    if l4 != base(4):
        out.append("step4-bytes: step 4 is not the recorded base")
    return out


def read_step3(l3, workflow, checks):
    """What a reader applying step 3 in order does for one project state."""
    for s in sentences(l3):
        m = re.search(r"\bskip\b", s, re.I)
        if m:
            pre = s[:m.start()]
            w, c = W0.search(pre), C0.search(pre)
            holds = []
            if w:
                holds.append(not workflow)
            if c:
                holds.append(not checks)
            if len(holds) == 2:
                between = pre[min(w.end(), c.end()):max(w.start(), c.start())]
                ok = any(holds) if re.search(r"\bor\b", between, re.I) and not re.search(r"\band\b", between, re.I) else all(holds)
            else:
                ok = all(holds)
            if ok:
                return "skip" if re.search(r"\bstep 4\b", s[m.start():], re.I) else "skip-no-step4"
        if "wait-for-ci.sh" in s:
            return "wait"
    return "no-waiter"


def table(path):
    _, lines, i3, _ = load(path)
    return [(name, read_step3(lines[i3], wf, ck)) for name, wf, ck in STATES]


def put(path):
    text, lines, i3, i4 = load(path)
    lines[i3] = expected3()[0]
    lines[i4] = base(4)
    return "\n".join(lines)


def sub1(line, old, new):
    if old not in line:
        print("mutation matched nothing: " + old, file=sys.stderr)
        sys.exit(2)
    return line.replace(old, new, 1)


def swap(path, text_in):
    text, lines, i3, i4 = load(path)
    lines[i3] = sub1(lines[i3], SENTENCE, text_in)
    return "\n".join(lines)


def mutate(path, name):
    text, lines, i3, i4 = load(path)
    l3 = lines[i3]
    if SENTENCE not in l3:
        print("mutation needs a put result: the sentence is not in step 3", file=sys.stderr)
        sys.exit(2)
    checks_part = " and `gh pr checks <pr-number>` says no checks are reported"
    workflow_part = "the project has no CI workflow yet (nothing under `.github/workflows/`) and "
    if name == "dup":
        l3 = sub1(l3, SENTENCE, SENTENCE + " " + SENTENCE)
    elif name == "elsewhere":
        lines[i4] = lines[i4] + " " + SENTENCE
    elif name == "after-waiter" or name == "before-first":
        sents = sentences(l3)
        if " ".join(sents) != l3[3:]:
            print("step 3 has a separator other than one space", file=sys.stderr)
            sys.exit(2)
        sents.remove(SENTENCE)
        k = 0 if name == "before-first" else next(i for i, x in enumerate(sents) if "wait-for-ci.sh" in x) + 1
        sents.insert(k, SENTENCE)
        l3 = "3. " + " ".join(sents)
    elif name == "wording":
        l3 = sub1(l3, "has no CI workflow yet", "has no CI pipeline yet")
    elif name == "other-step3":
        l3 = sub1(l3, "at least every 30 seconds", "at least every 31 seconds")
    elif name == "other-step4":
        lines[i4] = sub1(lines[i4], "Never merge without an approval.", "Never merge without approval.")
    elif name == "space":
        l3 = sub1(l3, SENTENCE + " ", SENTENCE + "  ")
    elif name == "drop":
        l3 = sub1(l3, SENTENCE + " ", "")
    elif name == "checks-alone":      # skips on "no checks reported" alone
        l3 = sub1(l3, "If " + workflow_part, "If ")
    elif name == "workflow-alone":    # skips on "no workflow" alone
        l3 = sub1(l3, checks_part, "")
    elif name == "either":            # skips on either fact
        l3 = sub1(l3, checks_part, checks_part.replace(" and ", " or ", 1))
    elif name == "unconditional":
        l3 = sub1(l3, SENTENCE, "Skip the rest of this step and go to step 4.")
    elif name == "no-step4":
        l3 = sub1(l3, " and go to step 4.", ".")
    else:
        print("unknown mutation " + name, file=sys.stderr)
        sys.exit(2)
    lines[i3] = l3
    return "\n".join(lines)


MUTATIONS_AC1 = ["dup", "elsewhere", "after-waiter", "before-first", "wording", "other-step3",
                 "other-step4", "space", "drop"]
MUTATIONS_AC2 = ["checks-alone", "workflow-alone", "either", "unconditional", "no-step4", "after-waiter"]


def main(a):
    if a == ["sentence"]:
        print(SENTENCE)
    elif len(a) == 2 and a[0] == "check":
        for p in check(a[1]):
            print(p)
    elif len(a) == 2 and a[0] == "table":
        for name, got in table(a[1]):
            print("%s: %s" % (name, got))
    elif len(a) == 3 and a[0] == "put":
        with open(a[2], "w", encoding="utf-8") as f:
            f.write(put(a[1]))
    elif len(a) == 4 and a[0] in ("mutate", "swap"):
        new = mutate(a[1], a[3]) if a[0] == "mutate" else swap(a[1], a[3])
        if new == rd(a[1]):
            print("mutation changed nothing: " + a[3], file=sys.stderr)
            sys.exit(2)
        with open(a[2], "w", encoding="utf-8") as f:
            f.write(new)
    elif a == ["names"]:
        print("\n".join(dict.fromkeys(MUTATIONS_AC1 + MUTATIONS_AC2)))
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


main(sys.argv[1:])

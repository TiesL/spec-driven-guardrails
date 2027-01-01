#!/usr/bin/env python3
"""Text seam for #762 (A92, addenda 2 and 3): the read-restriction text.

Usage:
  read-block-762.py check GROUP FILE        print one "name: message" per problem
  read-block-762.py put GROUP FILE OUT      FILE with the Architect's proposed text applied
  read-block-762.py mutate GROUP FILE OUT (--kill NAME | --plant NAME)
GROUP: policy | policy-text (check only)

Facts are regexes on facts, not on one wording (the contract text is still with the
maintainer). `put` uses the proposal in test/fixtures/read-block-762/ as the positive control;
`mutate --plant NAME` drops the policy sentence. A check that stays silent after it is a vacuous check.
Exit 0, except 2 for a usage error.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
PROP = os.path.join(HERE, "read-block-762")
SPLIT = re.compile(r"(?<=[.!?])[\"')]*\s+(?=[A-Z`*\"(])")


def norm(s):
    return re.sub(r"\s+", " ", s).strip()


def rd(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def prop(name):
    return rd(os.path.join(PROP, name)).rstrip("\n")


# --- policy/WORKFLOW.md and copies -----------------------------------------
def step3(lines):
    on = False
    for i, ln in enumerate(lines):
        if ln.startswith("## Wrapping up"):
            on = True
            continue
        if on and ln.startswith("## "):
            return None
        if on and ln.startswith("3. "):
            return i
    return None


def policy_clause(text):
    """(line index, lines, sentences, index of the printenv sentence or None)"""
    lines = text.split("\n")
    i = step3(lines)
    if i is None:
        return None
    sents = [norm(s) for s in SPLIT.split(lines[i][3:]) if s.strip()]
    wf = [k for k, s in enumerate(sents) if "wait-for-ci.sh" in s]
    pe = [k for k, s in enumerate(sents) if "SPEC_DRIVEN_GUARDRAILS_DIR" in s and "wait-for-ci" not in s]
    return i, lines, sents, wf, pe


def policy_text(text):
    r = policy_clause(text)
    if r is None:
        return None
    _, _, sents, wf, pe = r
    if len(pe) != 1:
        return None
    return " ".join(sents[pe[0]:pe[0] + 2])


def policy_put(text):
    i, lines, sents, wf, pe = policy_clause(text)
    if pe:
        return text
    k = wf[0]
    sents2 = sents[:k + 1] + [prop("policy-sentence.txt")] + sents[k + 1:]
    lines[i] = "3. " + " ".join(sents2)
    return "\n".join(lines)


def policy_mutate(text, mode, name):
    i, lines, sents, wf, pe = policy_clause(text)
    if mode == "plant" and name == "drop":
        if not pe:
            return text
        k = pe[0]
        n = 2 if k + 1 < len(sents) and "prints nothing" in sents[k + 1] else 1
        lines[i] = "3. " + " ".join(sents[:k] + sents[k + n:])
        return "\n".join(lines)


def main(argv):
    if len(argv) < 4 or argv[1] not in ("check", "put", "mutate"):
        print(__doc__, file=sys.stderr)
        return 2
    cmd, group = argv[1], argv[2]
    args = argv[3:]
    path = args[0]
    text = rd(path)
    if cmd == "check":
        if group == "policy-text":
            t = policy_text(text)
            res = [] if t is None else [t]
        else:
            return 2
        print("\n".join(res))
        return 0
    out = args[1]
    if cmd == "put":
        if group == "policy":
            new = policy_put(text)
        else:
            return 2
    else:
        mode, name = args[2][2:], args[3]
        if group == "policy":
            new = policy_mutate(text, mode, name)
        else:
            return 2
    with open(out, "w", encoding="utf-8") as f:
        f.write(new)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

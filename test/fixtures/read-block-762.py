#!/usr/bin/env python3
"""Text seam for #762 (A92, addenda 2 and 3): the read-restriction text.

Usage:
  read-block-762.py check GROUP FILE [--json PATH]   print one "name: message" per problem
  read-block-762.py put GROUP FILE OUT [--json PATH] FILE with the Architect's proposed text applied
  read-block-762.py mutate GROUP FILE OUT (--kill NAME | --plant NAME)
GROUP: d4 | policy | policy-text (check only)

Facts are regexes on facts, not on one wording (the contract text is still with the
maintainer). `put` uses the proposals in test/fixtures/read-block-762/ and in
backlog-762-substitutions.json as the positive control; `mutate --plant NAME` changes the
pair or drops the policy sentence. A check that stays silent after it is a vacuous check.
Exit 0, except 2 for a usage error.
"""
import json
import os
import re
import runpy
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
PROP = os.path.join(HERE, "read-block-762")
PAIR_JSON = os.path.join(HERE, "backlog-762-substitutions.json")
SKILL = "skills/role-contracts/SKILL.md"
SPLIT = re.compile(r"(?<=[.!?])[\"')]*\s+(?=[A-Z`*\"(])")


def norm(s):
    return re.sub(r"\s+", " ", s).strip()


def low(s):
    return norm(s).lower()


def rd(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def prop(name):
    return rd(os.path.join(PROP, name)).rstrip("\n")


def pair(path=None):
    d = json.loads(rd(path or PAIR_JSON))["changes"]
    return d


def facts_problems(prefix, text, facts):
    t = low(text)
    out = []
    for name, pats in facts:
        miss = [p for p in pats if not re.search(p, t)]
        if miss:
            out.append("%s%s: fact missing (%s)" % (prefix, name, miss[0]))
    return out


def forbid_problems(text, forbidden):
    t = low(text)
    return ["%s: forbidden text (%s)" % (n, re.search(p, t).group(0)) for n, p in forbidden if re.search(p, t)]


# --- role-contracts Shared --------------------------------------------------
AC5_FACTS = [
    ("trigger-refused-read", [r"\brefus\w*.{0,160}?\b(read|input|skill)\b", r"\b(setting|permission rule|hook|restriction)\b"]),
    ("stop-the-work", [r"\bstop\b"]),
    ("report-path", [r"\breport.{0,160}?\bpath\b"]),
    ("report-tool", [r"\breport.{0,160}?\btool\b"]),
    ("report-refusal-text", [r"\brefusal text\b"]),
    ("never-through-another-tool", [r"\bnever read.{0,160}?\banother tool\b"]),
    ("never-change-setting", [r"\bnever change.{0,160}?\bsetting\b"]),
    ("never-add-directory", [r"\bnever.{0,160}?\badd a directory\b"]),
]
AC7_FACTS = [
    ("literal-value-not-variable", [r"\btype\b.{0,160}?\bvalue\b", r"\bnever\b.{0,160}?\bthe variable\b"]),
    ("no-other-dollar-expansion", [r"\bany other `?\$`? ?expansion\b"]),
    ("why-read-restricted", [r"\bread-restricted\b.{0,160}?\b(refuses|asks|blocks)\b"]),
    ("source-dispatch-prompt", [r"\bdispatch prompt\b"]),
    ("source-printenv", [r"`printenv spec_driven_guardrails_dir`"]),
    ("empty-stops-the-step", [r"\bif neither gives a path\b.{0,160}?:.{0,160}?\bstop that step\b"]),
    ("empty-reports-variable-empty", [r"\breport that the variable is empty\b"]),
    ("empty-names-the-script", [r"\bnaming the script\b"]),
    ("no-search-for-checkout", [r"\bdo not look for the checkout another way\b"]),
]
AC7_FORBIDDEN = [
    ("readlink", r"readlink"),
    ("find", r"\bfind\b"),
    ("guardrails-source", r"\.guardrails/source"),
    ("codex-branch", r"\bcodex\b"),
    ("read-the-checkout", r"\b(cat|ls|read) .{0,160}?checkout\b"),
]


def apply_pair(text, path=None):
    d = pair(path)[SKILL][0]
    old, new = d
    if new in text:
        return text
    if text.count(old) != 1:
        sys.exit("pair anchor not unique in the file")
    return text.replace(old, new, 1)


def d4_check(text, json_path=None):
    out = []
    try:
        d = pair(json_path)
    except Exception as e:  # noqa: BLE001
        return ["pair-file-unreadable: %s" % e]
    if list(d) != [SKILL]:
        out.append("pair-paths: the pair file must change exactly %s, not %s" % (SKILL, sorted(d)))
        return out
    if len(d[SKILL]) != 1:
        out.append("pair-count: exactly one pair, found %d" % len(d[SKILL]))
        return out
    old, new = d[SKILL][0]
    if not new.startswith(old):
        out.append("pair-shape: new must be the anchor followed by the paragraphs")
        return out
    extra = new[len(old):]
    paras = [p for p in re.split(r"\n\s*\n", extra) if p.strip()]
    if len(paras) != 2:
        out.append("pair-paragraphs: the pair adds %d paragraphs, expected the rule and the literal-path rule" % len(paras))
    else:
        probs = facts_problems("pair-rule/", paras[0], AC5_FACTS)
        probs += facts_problems("pair-literal/", paras[1], AC7_FACTS) + ["pair-literal/" + x for x in forbid_problems(paras[1], AC7_FORBIDDEN)]
        out += probs
    if json_path is None:
        chain = runpy.run_path(os.path.join(HERE, "wip-706-substitutions.py"))
        if 762 not in [n for n, _ in chain["AMENDMENT_CHAIN"]]:
            out.append("chain-missing: #762 is not in AMENDMENT_CHAIN of wip-706-substitutions.py")
        elif [old, new] not in chain["TABLE"][SKILL]:
            out.append("chain-pair: the S725 TABLE does not carry the #762 pair")
    n = text.count(new)
    if n != 1:
        out.append("file-pair: SKILL.md carries the pair's new text %d times, expected 1" % n)
    return out


def skill_put(text):
    return apply_pair(text)


def skill_mutate(group, text, mode, name):
    if group == "d4":
        d = pair()[SKILL][0]
        new = d[1]
        if name == "omit":
            return text.replace(new, d[0], 1)
        if name == "duplicate":
            return text.replace(new, new + "\n\n" + new, 1)
        if name == "wrong-byte":
            pos = text.index(new) + len(new) // 2
            return text[:pos] + chr(ord(text[pos]) ^ 1) + text[pos + 1:]
        sys.exit("unknown d4 plant " + name)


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
    json_path = None
    args = argv[3:]
    if "--json" in args:
        k = args.index("--json")
        json_path = args[k + 1]
        args = args[:k] + args[k + 2:]
    path = args[0]
    text = rd(path)
    if cmd == "check":
        if group == "d4":
            res = d4_check(text, json_path)
        elif group == "policy-text":
            t = policy_text(text)
            res = [] if t is None else [t]
        else:
            return 2
        print("\n".join(res))
        return 0
    out = args[1]
    if cmd == "put":
        if group == "d4":
            new = skill_put(text) if json_path is None else apply_pair(text, json_path)
        elif group == "policy":
            new = policy_put(text)
        else:
            return 2
    else:
        mode, name = args[2][2:], args[3]
        if group == "d4":
            new = skill_mutate(group, text, mode, name)
        elif group == "policy":
            new = policy_mutate(text, mode, name)
        else:
            return 2
    with open(out, "w", encoding="utf-8") as f:
        f.write(new)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

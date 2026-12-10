#!/usr/bin/env python3
"""Text seam for #981: the three promotion texts and the OR48(2) limit against D6.

Usage:
  d6-texts-981.py check GROUP ROOT       print one problem per line (nothing = pass)
  d6-texts-981.py phrase ROOT            print the condition phrase read from the D6 paragraph
  d6-texts-981.py unit ROOT UNIT         print the normalised sentences of one unit
  d6-texts-981.py sample SRC DST         copy the three files of SRC to DST, the three
                                         contract units replaced by the proposed sentences
  d6-texts-981.py put ROOT UNIT TEXT     replace the one sentence of a contract unit by TEXT
  d6-texts-981.py edit ROOT UNIT KEY NEW replace KEY (once, in the unit's raw text) by NEW
  d6-texts-981.py after ROOT UNIT TEXT   add TEXT as a new sentence right after the unit
  d6-texts-981.py append ROOT FILE TEXT  add TEXT as a last paragraph of FILE
GROUP: states | phrase | flag | limit
UNIT: policy | shared | or46 | or48 (edit also takes d6: any sentence of the D6 paragraph)
FILE: policy | shared | orch

ROOT is any directory that holds the three files at their repository paths:
policy/WORKFLOW.md, skills/role-contracts/SKILL.md, skills/role-contracts/ORCHESTRATOR.md.

Units (one sentence at a time, never a whole file; whitespace is normalised and
backticks are dropped, as S721's rows do):
  policy  the D6 static-check clause of policy/WORKFLOW.md: the sentence that names the
          flag and the sentence after it (the four copies stay S1003's and S1007's)
  shared  the sentence of skills/role-contracts/SKILL.md that starts "D6 requires"
  or46    the sentence of OR46 in ORCHESTRATOR.md that starts "D6:"
  or48    the sentence of OR48 in ORCHESTRATOR.md that starts "Full ./check"

Checks are regexes on facts, never on one wording; the one exact comparison is the
condition phrase, which is read from the D6 paragraph, so a later D6 edit turns the
scan red. The A93 addendum 1 sentences are only the positive control and the base of
the planted controls. Exit 0, except 2 for a usage error or an unreadable file.
"""
import os
import re
import shutil
import sys

POLICY = "policy/WORKFLOW.md"
SHARED = "skills/role-contracts/SKILL.md"
ORCH = "skills/role-contracts/ORCHESTRATOR.md"
FILES = {"policy": POLICY, "shared": SHARED, "orch": ORCH}
UNIT_FILE = {"policy": POLICY, "shared": SHARED, "or46": ORCH, "or48": ORCH}
CONTRACT_UNITS = ("shared", "or46")

SPLIT = re.compile(r"(?<=[.!?])[\"')]*\s+(?=[A-Z`*\"(])")
LIST_ITEM = re.compile(r"^\s{0,3}([-*]|[0-9]+\.)\s")
FLAG = "--no-tests"

# The A93 addendum 1 sentences, proposals until the maintainer accepts them. Used only as
# the positive control and as the base of the planted controls; the checks do not
# require this wording.
SAMPLE = {
    "shared": ("D6 requires a clean exact committed head, the project's static check "
               "(`./check --no-tests` where the project's own `./check` defines that mode, "
               "and `./check` whole otherwise; a project with no `./check` yet has none to "
               "run), every affected case named in the brief, and current OR48(1) behavior "
               "evidence."),
    "or46": ("D6: clean exact committed head; static check (`./check --no-tests` where the "
             "project's own `./check` defines that mode, and `./check` whole otherwise; a "
             "project with no `./check` yet has none to run) and every affected check in "
             "brief exit 0; OR48(1) behavior evidence current for that commit; log full SHA, "
             "exact commands/results."),
    "or48": ("Full `./check` at most once before PR opens, never per commit (CI runs it), "
             "except where D6 has a project run it whole at each promotion."),
}

# Facts. Each is a regex on the normalised text of one unit.
NONE_TO_RUN = [r"no \./check yet\b.{0,60}?\b(none|nothing|no (automated )?check)\b.{0,20}?\bto run\b",
               r"\b(none|nothing|no (automated )?check)\b.{0,20}?\bto run\b.{0,60}?\bno \./check yet\b"]
OTHER_D6 = r"other D6 conditions (still )?(hold|apply)"
# other conditions, per unit: (label, regex). They must stand outside the group that holds
# the flag, so that they hold in every project state.
OTHER = {
    "shared": [
        ("clean exact committed head", r"clean exact committed head"),
        ("every affected case named in the brief", r"every affected case\b.*\bbrief\b"),
        ("current OR48(1) behavior evidence", r"\bcurrent\b.*OR48\(1\) behavior evidence"
                                              r"|OR48\(1\) behavior evidence.*\bcurrent\b"),
    ],
    "or46": [
        ("clean exact committed head", r"clean exact committed head"),
        ("every affected check in brief exit 0", r"every affected check in (the )?brief\b.*\bexits? 0\b"),
        ("OR48(1) behavior evidence current for that commit",
         r"OR48\(1\) behavior evidence current for that commit"),
        ("log full SHA, exact commands/results", r"log full SHA, exact commands/results"),
    ],
}
LIMIT_FACTS = [("at most once before PR opens", r"\bat most once before PR opens\b"),
               ("never per commit", r"\bnever per commit\b")]
EXCEPTION_FACTS = [("an exception marker (except, unless)", r"\b(except|unless)\b"),
                   ("D6", r"\bD6\b"),
                   ("a whole ./check", r"\bwhole\b"),
                   ("each promotion", r"\b(each|every) promotion\b")]


def norm(s):
    return re.sub(r"\s+", " ", s.replace("`", "")).strip()


def clip(s):
    s = norm(s)
    return s if len(s) <= 90 else s[:87] + "..."


def read(root, rel):
    path = os.path.join(root, rel)
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except OSError as e:
        print("cannot read %s: %s" % (path, e.strerror), file=sys.stderr)
        sys.exit(2)


def write(root, rel, text):
    with open(os.path.join(root, rel), "w", encoding="utf-8") as f:
        f.write(text)


def blocks(text):
    """Raw blocks: a paragraph or one list item with its continuation lines."""
    out, cur = [], []
    for ln in text.split("\n"):
        if not ln.strip():
            if cur:
                out.append("\n".join(cur))
            cur = []
        elif cur and LIST_ITEM.match(ln):
            out.append("\n".join(cur))
            cur = [ln]
        else:
            cur.append(ln)
    if cur:
        out.append("\n".join(cur))
    return out


def sentences(raw):
    return [s for s in SPLIT.split(raw) if s.strip()]


class Units:
    """Locate the four units; remember what could not be found."""

    def __init__(self, root):
        self.root = root
        self.problems = []
        self.raw = {}      # unit -> list of raw sentences (policy: 2, others: 1)
        self.text = {}     # file key -> raw file text
        for key, rel in FILES.items():
            self.text[key] = read(root, rel)
        self.policy()
        self.one("shared", self.text["shared"], None, r"^D6 requires\b",
                 'no sentence starts with "D6 requires"')
        self.one("or46", self.text["orch"], r"^- OR46\b", r"^D6:",
                 'no sentence of OR46 starts with "D6:"')
        self.one("or48", self.text["orch"], r"^- OR48\b", r"^Full \./check\b",
                 'no sentence of OR48 starts with "Full ./check"')

    def policy(self):
        paras = [b for b in blocks(self.text["policy"]) if b.startswith("- **D6")]
        if len(paras) != 1:
            self.problems.append("policy: %d paragraphs start with '- **D6', expected 1" % len(paras))
            return
        sents = sentences(paras[0])
        hits = [i for i, s in enumerate(sents) if FLAG in s]
        if len(hits) != 1:
            self.problems.append("policy: the D6 paragraph names the flag in %d sentences, expected 1"
                                 % len(hits))
            return
        i = hits[0]
        self.raw["d6"] = sents  # the whole paragraph: for edits only, no check reads it
        if i + 1 >= len(sents):
            self.problems.append("policy: no sentence follows the sentence that names the flag")
            return
        self.raw["policy"] = [sents[i], sents[i + 1]]

    def one(self, unit, text, block_re, start_re, missing):
        found = []
        for b in blocks(text):
            if block_re and not re.match(block_re, b):
                continue
            for s in sentences(b):
                if re.match(start_re, norm(s)):
                    found.append(s)
        if len(found) == 0:
            self.problems.append("%s: %s" % (unit, missing))
        elif len(found) > 1:
            self.problems.append("%s: %d sentences match, expected 1: %s" % (unit, len(found), missing))
        else:
            self.raw[unit] = found

    def norm_unit(self, unit):
        return " ".join(norm(s) for s in self.raw[unit])


def enclosing_group(s, i):
    """(start, end) of the innermost parenthesis group around index i, or None."""
    depth, start = 0, None
    for j in range(i - 1, -1, -1):
        if s[j] == ")":
            depth += 1
        elif s[j] == "(":
            if depth == 0:
                start = j
                break
            depth -= 1
    if start is None:
        return None
    depth = 0
    for k in range(start, len(s)):
        if s[k] == "(":
            depth += 1
        elif s[k] == ")":
            depth -= 1
            if depth == 0:
                return start, k + 1
    return start, len(s)


def flag_scope(s):
    """The group that holds the flag, or the whole text when the flag stands in none."""
    i = s.find(FLAG)
    if i < 0:
        return ""
    g = enclosing_group(s, i)
    return s[g[0]:g[1]] if g else s


def without_flag_group(s):
    i = s.find(FLAG)
    g = enclosing_group(s, i) if i >= 0 else None
    return s[:g[0]] + " " + s[g[1]:] if g else s


def d6_phrase(u):
    """The condition phrase of the D6 flag sentence: what follows the flag and its gloss."""
    s = norm(u.raw["policy"][0])
    m = re.search(re.escape(FLAG) + r"\s*(?:\([^)]*\))?\s*(.+)$", s.rstrip("."))
    return m.group(1).strip() if m else ""


def d6_exception_phrase(u):
    """The exception phrase of the last D6 sentence ("run it whole at each promotion")."""
    paras = [b for b in blocks(u.text["policy"]) if b.startswith("- **D6")]
    if len(paras) != 1:
        return ""
    m = re.search(r"\bproject (run it whole at (?:each|every) promotion)", norm(paras[0]))
    return m.group(1) if m else ""


def state_problems(unit, s, contract):
    """The three states of one text: (c) the flag with its mode, (b) whole otherwise, (a) none."""
    out = []
    if FLAG not in s:
        out.append("%s: state (c) the flag is not named: %s" % (unit, clip(s)))
        scope = s
    else:
        scope = flag_scope(s)
        if not re.search(r"defines that mode", scope):
            out.append("%s: state (c) the flag has no condition (defines that mode): %s" % (unit, clip(s)))
        if not (re.search(r"\./check whole", scope) and re.search(r"\botherwise\b", scope)):
            out.append("%s: state (b) no ./check whole otherwise next to the flag: %s" % (unit, clip(s)))
    if not any(re.search(p, s) for p in NONE_TO_RUN):
        out.append("%s: state (a) a project with no ./check yet has none to run is missing: %s" % (unit, clip(s)))
    if not contract and not re.search(OTHER_D6, s):
        out.append("%s: state (a) the other D6 conditions still hold is missing: %s" % (unit, clip(s)))
    if contract:
        rest = without_flag_group(s)
        for label, pat in OTHER[unit]:
            if not re.search(pat, rest):
                out.append("%s: other condition missing outside the flag's group (%s): %s"
                           % (unit, label, clip(s)))
    return out


def check(group, root):
    u = Units(root)
    out = list(u.problems)
    have = lambda *names: all(n in u.raw for n in names)
    if group == "states":
        if have("policy"):
            out += state_problems("policy", u.norm_unit("policy"), False)
        for unit in CONTRACT_UNITS:
            if have(unit):
                out += state_problems(unit, u.norm_unit(unit), True)
        return out
    if group == "phrase":
        if not have("policy"):
            return out
        phrase = d6_phrase(u)
        if not phrase:
            out.append("policy: the condition phrase cannot be read from the D6 flag sentence")
            return out
        if not (re.search(r"defines that mode", phrase) and re.search(r"\./check whole", phrase)
                and re.search(r"\botherwise\b", phrase)):
            out.append("policy: the D6 condition phrase lacks a fact (defines that mode, ./check whole, "
                       "otherwise): %s" % phrase)
        for unit in CONTRACT_UNITS:
            if not have(unit):
                continue
            s = u.norm_unit(unit)
            if phrase not in s:
                out.append("%s: the condition phrase differs from D6's (wanted: %s): %s" % (unit, phrase, clip(s)))
            elif phrase not in flag_scope(s):
                out.append("%s: D6's condition phrase is not in the group of the flag: %s" % (unit, clip(s)))
        return out
    if group == "flag":
        for unit, key in (("shared", "shared"), ("or46", "orch")):
            n = norm(u.text[key]).count(FLAG)
            if n != 1:
                out.append("%s: the file names the flag %d times, expected 1" % (unit, n))
            if have(unit):
                s = u.norm_unit(unit)
                inside = s.count(FLAG)
                if inside != 1:
                    out.append("%s: the changed sentence names the flag %d times, expected 1: %s"
                               % (unit, inside, clip(s)))
                if not re.search(r"defines that mode", s) or not re.search(r"\botherwise\b", s):
                    out.append("%s: the flag's sentence carries no condition (defines that mode, otherwise): %s"
                               % (unit, clip(s)))
        if have("policy"):
            if norm(u.raw["policy"][0]).count(FLAG) != 1:
                out.append("policy: the D6 flag sentence names the flag more than once")
        return out
    if group == "limit":
        if not have("or48"):
            return out
        s = u.norm_unit("or48")
        for label, pat in LIMIT_FACTS:
            if not re.search(pat, s):
                out.append("or48: the limit lost a clause (%s): %s" % (label, clip(s)))
        if FLAG in s:
            out.append("or48: the sentence names the flag: %s" % clip(s))
        phrase = d6_exception_phrase(u)
        exact = bool(phrase) and phrase in s
        facts = all(re.search(pat, s) for _, pat in EXCEPTION_FACTS)
        if not (exact or facts):
            missing = [label for label, pat in EXCEPTION_FACTS if not re.search(pat, s)]
            out.append("or48: no exception for the whole ./check that D6 requires at each promotion "
                       "(missing: %s; D6 says: %s): %s" % (", ".join(missing) or "none", phrase or "unreadable", clip(s)))
        return out
    print("unknown group " + group, file=sys.stderr)
    sys.exit(2)


# --- plants, for the controls --------------------------------------------------

def must_unit(u, unit):
    if unit not in u.raw:
        print("unit not found: %s (%s)" % (unit, "; ".join(u.problems)), file=sys.stderr)
        sys.exit(2)


def replace_raw(text, old, new):
    if text.count(old) != 1:
        print("the text to replace occurs %d times, expected 1: %s" % (text.count(old), clip(old)),
              file=sys.stderr)
        sys.exit(2)
    return text.replace(old, new, 1)


def file_key(unit):
    return {"or46": "orch", "or48": "orch", "shared": "shared"}.get(unit, "policy")


def op_put(root, unit, text):
    u = Units(root)
    must_unit(u, unit)
    if unit == "policy":
        print("put reads one sentence; use edit for the policy unit", file=sys.stderr)
        sys.exit(2)
    key = file_key(unit)
    write(root, FILES[key], replace_raw(u.text[key], u.raw[unit][0], text))


def op_edit(root, unit, key_text, new):
    u = Units(root)
    must_unit(u, unit)
    key = file_key(unit)
    for s in u.raw[unit]:
        if s.count(key_text) == 1:
            write(root, FILES[key], replace_raw(u.text[key], s, s.replace(key_text, new, 1)))
            return
    print("the key occurs once in no sentence of the unit: %s" % clip(key_text), file=sys.stderr)
    sys.exit(2)


def op_after(root, unit, text):
    u = Units(root)
    must_unit(u, unit)
    key = file_key(unit)
    last = u.raw[unit][-1]
    write(root, FILES[key], replace_raw(u.text[key], last, last + " " + text))


def op_append(root, name, text):
    if name not in FILES:
        print("unknown file " + name, file=sys.stderr)
        sys.exit(2)
    t = read(root, FILES[name])
    write(root, FILES[name], t.rstrip("\n") + "\n\n" + text + "\n")


def op_sample(src, dst):
    for rel in FILES.values():
        os.makedirs(os.path.join(dst, os.path.dirname(rel)), exist_ok=True)
        shutil.copyfile(os.path.join(src, rel), os.path.join(dst, rel))
    u = Units(dst)
    for unit in ("shared", "or46", "or48"):
        must_unit(u, unit)
    t = u.text["shared"]
    write(dst, SHARED, replace_raw(t, u.raw["shared"][0], SAMPLE["shared"]))
    o = replace_raw(u.text["orch"], u.raw["or46"][0], SAMPLE["or46"])
    o = replace_raw(o, u.raw["or48"][0], SAMPLE["or48"])
    write(dst, ORCH, o)


def main(a):
    if len(a) == 3 and a[0] == "check":
        for p in check(a[1], a[2]):
            print(p)
    elif len(a) == 2 and a[0] == "phrase":
        print(d6_phrase(Units(a[1])))
    elif len(a) == 3 and a[0] == "unit":
        u = Units(a[1])
        must_unit(u, a[2])
        for s in u.raw[a[2]]:
            print(norm(s))
    elif len(a) == 3 and a[0] == "sample":
        op_sample(a[1], a[2])
    elif len(a) == 4 and a[0] == "put":
        op_put(a[1], a[2], a[3])
    elif len(a) == 5 and a[0] == "edit":
        op_edit(a[1], a[2], a[3], a[4])
    elif len(a) == 4 and a[0] == "after":
        op_after(a[1], a[2], a[3])
    elif len(a) == 4 and a[0] == "append":
        op_append(a[1], a[2], a[3])
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main(sys.argv[1:])

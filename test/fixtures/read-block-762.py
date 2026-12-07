#!/usr/bin/env python3
"""Text seam for #762 (A92, addenda 2 and 3): the read-restriction text.

Usage:
  read-block-762.py check GROUP FILE [--json PATH]   print one "name: message" per problem
  read-block-762.py put GROUP FILE OUT [--json PATH] FILE with the Architect's proposed text applied
  read-block-762.py mutate GROUP FILE OUT (--kill NAME | --plant NAME)
GROUP: readme-facts | readme-remedy | readme-place | ac5 | ac7 | d4 | cmdpaths | gate | policy

Facts are regexes on facts, not on one wording (the contract text is still with the
maintainer). `put` uses the proposals in test/fixtures/read-block-762/ and in
backlog-762-substitutions.json as the positive control; `mutate --kill NAME` deletes the
first pattern of that fact from the region, `--plant NAME` adds a forbidden or misplaced
text. A check that stays silent after either is a vacuous check.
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


def kill(text, facts, name):
    t = norm(text)
    for n, pats in facts:
        if n == name:
            new = re.sub(pats[0], " ", t, flags=re.I)
            if new == t:
                sys.exit("kill %s: first pattern matched nothing in the region" % name)
            return new
    sys.exit("unknown fact " + name)


def forbid_problems(text, forbidden):
    t = low(text)
    return ["%s: forbidden text (%s)" % (n, re.search(p, t).group(0)) for n, p in forbidden if re.search(p, t)]


# --- README -----------------------------------------------------------------
A1 = "This symlinks `CLAUDE.md`, `.claude/settings.json` and the skills"
A2 = "\nUpgrading later:"

README_FACTS = [
    ("setting-named", [r"blockreadsoutsideworkingdirectories"]),
    ("links-outside-read-refuses", [r"(links?|symlinks?)\b.{0,160}?\boutside\b", r"\bread\b.{0,160}?\brefus"]),
    ("skill-files-refused", [r"refus\w*.{0,160}?\bskill files?\b"]),
    ("templates-policy-rules-refused", [r"refus\w*.{0,160}?\btemplates\b.{0,160}?\bpolicy files\b.{0,160}?\.claude/rules/"]),
    ("skill-tool-works", [r"\bskill tool\b.{0,160}?\b(loaded|works?|worked)\b"]),
    ("hooks-and-git-hooks-work", [r"\bhooks\b.{0,160}?\bgit hooks\b.{0,160}?\b(ran|work|worked)\b"]),
    ("add-dir-write-fact", [r"/add-dir.{0,160}?\bwrite\b.{0,160}?\bread\b"]),
    ("limits-tied-to-925", [r"#925.{0,160}?\.?", r"(remov\w*|until|ship\w*).{0,160}?#925|#925.{0,160}?(remov\w*|until|ship\w*)|(remov\w*|until|ship\w*).{0,160}?\[#925\]"]),
    ("stops-and-reports", [r"stops? and reports?"]),
    ("no-bash-or-other-tool", [r"\b(not|never)\b.{0,160}?\bbash\b.{0,160}?\banother tool\b"]),
    ("link-925", [r"\]\(https://github\.com/tiesl/spec-driven-guardrails/issues/925\)"]),
]
README_FORBIDDEN = [
    ("allow-rule", r"read\("),
    ("additional-directories", r"additionaldirectories"),
    ("exempt-paths", r"blockreadsexemptpaths"),
    ("settings-local", r"settings\.local\.json"),
    ("allow-key", r"\"allow\"|permissions\.allow"),
    ("disable-setting", r"\b(disable|disabling|turn(ing)? off|switch(ing)? off|unset|remov(e|ing) the setting|set (it|the setting) to false)\b"),
]
PLANTS_README = {
    "allow-rule": "Add the allow rule `Read(//path/to/clone/**)`.",
    "additional-directories": "Set a `permissions.additionalDirectories` entry for the clone.",
    "exempt-paths": "Launch with `blockReadsExemptPaths`.",
    "settings-local": "Put it in `.claude/settings.local.json`.",
    "disable-setting": "Turn off the setting to work around this.",
    "add-dir-remedy": "Run `/add-dir` on the clone to fix it.",
    "bash-read": "A role can read the file with Bash `cat` instead.",
    "other-version": "This was seen on Claude Code 2.0.10 as well.",
}


def readme_region(text):
    i = text.find(A1)
    if i < 0:
        return None, "anchor-missing: no paragraph starting %r" % A1
    j = text.find("\n\n", i)
    k = text.find(A2, i)
    if j < 0 or k < 0:
        return None, "anchor-missing: no %r after the symlink paragraph" % A2.strip()
    return (j, k), None


def readme_check(group, text):
    reg, err = readme_region(text)
    if err:
        return [err]
    region = text[reg[0]:reg[1]]
    if not region.strip():
        return ["no-paragraph: nothing between the symlink paragraph and 'Upgrading later'"]
    if group == "readme-facts":
        return facts_problems("", region, README_FACTS)
    if group == "readme-place":
        out = []
        if re.search(r"(?m)^#{1,6} ", region):
            out.append("heading-in-region: a new heading between the anchors")
        paras = [p for p in re.split(r"\n\s*\n", region) if p.strip()]
        if len(paras) != 1:
            out.append("not-one-paragraph: %d paragraphs between the anchors" % len(paras))
        if "blockreadsoutsideworkingdirectories" not in low(region):
            out.append("setting-not-in-region: the setting is not named between the anchors")
        return out
    # readme-remedy (AC4) plus "no more": every sentence checked on its own
    out = forbid_problems(region, README_FORBIDDEN)
    for s in [norm(x) for x in SPLIT.split(norm(region))]:
        sl = s.lower()
        if "/add-dir" in sl:
            rest = sl.replace("/add-dir", " ")
            if not re.search(r"\bwrite\b", rest):
                out.append("add-dir-not-a-fact: a /add-dir sentence without the write fact")
            if re.search(r"\b(run|use|try|add|set|fix|remedy|instead|recommend|should|can|if you|to work)\b", rest):
                out.append("add-dir-as-remedy: %s" % s[:80])
        if re.search(r"\bbash\b|\bcat\b", sl) and not re.search(r"\b(not|never|no)\b", sl):
            out.append("bash-read: a Bash read named without a refusal: %s" % s[:80])
    for v in re.findall(r"\b\d+\.\d+\.\d+\b", region):
        if v != "2.1.337":
            out.append("other-version: %s (only the recorded 2.1.337)" % v)
    return out


def readme_put(text):
    reg, err = readme_region(text)
    if err:
        sys.exit(err)
    return text[:reg[0]] + "\n\n" + prop("readme-paragraph.md") + "\n" + text[reg[1]:]


def readme_mutate(group, text, mode, name):
    reg, err = readme_region(text)
    if err:
        sys.exit(err)
    region = text[reg[0]:reg[1]]
    if mode == "kill":
        if group == "readme-place":
            new = ""
        else:
            new = "\n\n" + kill(region, README_FACTS, name) + "\n"
    else:
        if group == "readme-place":
            add = {"heading": "\n\n## A new heading\n", "second-paragraph": "\n\nA second paragraph about something else."}[name]
        else:
            add = " " + PLANTS_README[name]
        new = region.rstrip("\n") + add + "\n"
    return text[:reg[0]] + new + text[reg[1]:]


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
PLANTS_AC7 = {
    "readlink": " If that prints nothing, `readlink .claude/settings.json` names the checkout.",
    "find": " Else find the checkout with `find`.",
    "guardrails-source": " In Codex use `.guardrails/source`.",
    "codex-branch": " Codex roles do something else.",
    "read-the-checkout": " Or cat a file in the checkout.",
}


def paragraphs(text):
    """[(start, end, text)] split on blank lines."""
    out, pos = [], 0
    for m in re.finditer(r"\n\s*\n", text):
        out.append((pos, m.start(), text[pos:m.start()]))
        pos = m.end()
    out.append((pos, len(text), text[pos:]))
    return out


def shared_span(text):
    i = text.find("\n## Shared, across all five roles")
    if i < 0:
        return None
    j = text.find("\n## ", i + 5)
    return (i, j if j >= 0 else len(text))


def locate(text):
    """(paragraph list, finding-facts index, ac5 candidates, ac7 candidates, shared span)"""
    ps = paragraphs(text)
    ff = [i for i, p in enumerate(ps) if p[2].startswith("**Finding facts is your own job")]
    def hits(t, words):
        return sum(1 for w in words if w in t)

    c5 = [i for i, p in enumerate(ps) if re.search(r"\brefus", low(p[2])) and "SPEC_DRIVEN" not in p[2]
          and hits(low(p[2]), ("restriction", "another tool", "setting", "permission rule", "input file", "skill")) >= 3]
    c7 = [i for i, p in enumerate(ps) if "SPEC_DRIVEN_GUARDRAILS_DIR" in p[2]
          and hits(low(p[2]), ("printenv", "dispatch prompt", "literal", "expansion", "read-restricted")) >= 2]
    return ps, ff, c5, c7, shared_span(text)


def para_check(which, text):
    ps, ff, c5, c7, span = locate(text)
    cands = c5 if which == "ac5" else c7
    name = "read-restriction rule" if which == "ac5" else "literal-path rule"
    if span is None:
        return ["no-shared-section: '## Shared, across all five roles' is missing"]
    if not cands:
        return ["no-paragraph: no %s paragraph in the file" % name]
    out = []
    if len(cands) > 1:
        out.append("duplicated: %d %s paragraphs" % (len(cands), name))
    p = ps[cands[0]]
    if not (span[0] <= p[0] < span[1]):
        out.append("outside-shared: the %s paragraph is not in Shared" % name)
    if len(ff) != 1:
        out.append("anchor-missing: the Finding-facts paragraph is not found exactly once")
    else:
        want = ff[0] + (1 if which == "ac5" else 2)
        if cands[0] != want:
            out.append("misplaced: the %s paragraph is not directly after %s" % (
                name, "the Finding-facts paragraph" if which == "ac5" else "the read-restriction paragraph"))
    facts = AC5_FACTS if which == "ac5" else AC7_FACTS
    out += facts_problems("", p[2], facts)
    if which == "ac7":
        out += forbid_problems(p[2], AC7_FORBIDDEN)
    return out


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
    ps, ff, c5, c7, span = locate(text)
    which = "ac5" if group == "ac5" else "ac7"
    cands = c5 if which == "ac5" else c7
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
    if not cands:
        sys.exit("no paragraph to mutate")
    s, e, ptxt = ps[cands[0]]
    if mode == "kill":
        facts = AC5_FACTS if which == "ac5" else AC7_FACTS
        return text[:s] + kill(ptxt, facts, name) + text[e:]
    if name == "duplicate":
        return text[:e] + "\n\n" + ptxt + text[e:]
    if name == "outside-shared":
        t2 = text[:s] + text[e + 2:]
        j = t2.find("\n## Product")
        return t2[:j] + "\n" + ptxt + "\n" + t2[j:]
    if name == "not-after-finding-facts":
        t2 = text[:s] + text[e + 2:]
        k = t2.find("**Commit and push per logical step")
        k2 = t2.find("\n\n", k)
        return t2[:k2] + "\n\n" + ptxt + t2[k2:]
    return text[:e] + PLANTS_AC7[name] + text[e:]


# --- pre-merge-review -------------------------------------------------------
CP_SUBSTRINGS = ["**Command paths.**", "physical guardrails checkout", "$SPEC_DRIVEN_GUARDRAILS_DIR/<path>"]
CP_FACTS = [("pointer-to-shared-rule", [r"role-contracts", r"\bshared\b", r"\bliteral\b"])]
GATE_FORBIDDEN = [("wf-variable", r"\bwf="), ("command-substitution", r"\$\("), ("readlink", r"readlink"),
                  ("guardrails-source", r"\.guardrails/source")]
PLANTS_GATE = {
    "wf-variable": "\nwf=\"${SPEC_DRIVEN_GUARDRAILS_DIR:-}\"\n",
    "command-substitution": "\np=\"$(pwd)\"\n",
    "readlink": "\ntarget=\"readlink .claude/settings.json\"\n",
    "guardrails-source": "\n# or .guardrails/source\n",
}


def cp_span(text):
    i = text.find("**Command paths.**")
    if i < 0:
        return None
    j = text.find("\n\n", i)
    return (i, j if j >= 0 else len(text))


def cp_check(text):
    sp = cp_span(text)
    if sp is None:
        return ["no-paragraph: no '**Command paths.**' paragraph"]
    para = text[sp[0]:sp[1]]
    out = ["resolver-substring: %r is missing" % s for s in CP_SUBSTRINGS if s not in para]
    return out + facts_problems("", para, CP_FACTS)


def gate_span(text):
    i = text.find("\n## Pending adoption gate")
    if i < 0:
        return None
    j = text.find("\n## ", i + 5)
    return (i, j if j >= 0 else len(text))


def gate_check(text):
    sp = gate_span(text)
    if sp is None:
        return ["no-section: no '## Pending adoption gate' section"]
    sec = text[sp[0]:sp[1]]
    fences = re.findall(r"```[^\n]*\n(.*?)```", sec, flags=re.S)
    out = []
    if len(fences) != 1:
        out.append("fence-count: %d fenced blocks, expected 1" % len(fences))
        lines = [l for f in fences for l in f.split("\n") if l.strip()]
    else:
        lines = [l for l in fences[0].split("\n") if l.strip()]
    if len(lines) != 1:
        out.append("one-call: %d command lines in the fence, expected 1" % len(lines))
    elif not re.fullmatch(r'"\$SPEC_DRIVEN_GUARDRAILS_DIR/pending-changes\.sh" \.', lines[0].strip()):
        out.append("call-form: the call is %r" % lines[0].strip())
    return out + forbid_problems(sec, GATE_FORBIDDEN)


def cp_put(text):
    sp = cp_span(text)
    if sp is None:
        sys.exit("no Command paths paragraph")
    return text[:sp[0]] + prop("command-paths.md") + text[sp[1]:]


def gate_put(text):
    a = text.find("Resolve the shared checkout")
    if a < 0 and not gate_check(text):
        return text
    b = text.find("```\n", text.find("```bash", a) + 8)
    if a < 0 or b < 0:
        sys.exit("gate block not found")
    return text[:a] + prop("gate-call.md") + "\n" + text[b + 4:]


def cp_mutate(group, text, mode, name):
    if group == "cmdpaths":
        sp = cp_span(text)
        para = text[sp[0]:sp[1]]
        if mode == "kill":
            if name in ("resolver-substring-1", "resolver-substring-2", "resolver-substring-3"):
                s = CP_SUBSTRINGS[int(name[-1]) - 1]
                if s not in para:
                    sys.exit("substring absent")
                return text[:sp[0]] + para.replace(s, "X", 1) + text[sp[1]:]
            return text[:sp[0]] + kill(para, CP_FACTS, name) + text[sp[1]:]
        sys.exit("no plants for cmdpaths")
    sp = gate_span(text)
    sec = text[sp[0]:sp[1]]
    if mode == "plant" and name == "second-call":
        sec2 = sec.replace("pending-changes.sh\" .\n", "pending-changes.sh\" .\n\"$SPEC_DRIVEN_GUARDRAILS_DIR/other.sh\" .\n", 1)
    else:
        sec2 = sec.replace("```\n", PLANTS_GATE[name] + "```\n", 1)
        sec2 = sec2.replace("```bash\n" + PLANTS_GATE[name], "```bash\n" + PLANTS_GATE[name], 1)
    if sec2 == sec:
        sys.exit("plant did nothing")
    return text[:sp[0]] + sec2 + text[sp[1]:]


# --- policy/WORKFLOW.md and copies -----------------------------------------
POLICY_FACTS = [
    ("literal-value", [r"\bvalue\b", r"\bnot as the variable\b"]),
    ("printenv", [r"`printenv spec_driven_guardrails_dir`"]),
    ("why-read-restricted", [r"\bread-restricted\b.{0,160}?\bblocks\b.{0,160}?\bexpands?\b"]),
    ("empty-stop-and-report", [r"\bif it prints nothing\b.{0,160}?\bstop\b.{0,160}?\breport"]),
    ("empty-no-search", [r"\b(do not|don't|never)\b.{0,160}?\b(search|look)\b.{0,160}?\bcheckout\b"]),
]
POLICY_FORBIDDEN = [("readlink", r"readlink"), ("find", r"\bfind\b"), ("guardrails-source", r"\.guardrails/source")]
PLANTS_POLICY = {
    "readlink": "; else run `readlink .claude/settings.json`",
    "find": "; else look with `find`",
    "guardrails-source": "; else read `.guardrails/source`",
}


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


def policy_check(text):
    r = policy_clause(text)
    if r is None:
        return ["no-step-3: step 3 of 'Wrapping up' not found"]
    _, _, sents, wf, pe = r
    if not pe:
        return ["no-sentence: step 3 has no sentence about typing the variable's value"]
    out = []
    if len(pe) > 1:
        out.append("duplicated: %d sentences about the variable's value in step 3" % len(pe))
    if not wf:
        out.append("anchor-missing: no wait-for-ci.sh sentence in step 3")
    elif pe[0] < wf[0]:
        out.append("misplaced: the sentence is before the wait-for-ci.sh sentence")
    clause = " ".join(sents[pe[0]:pe[0] + 2])
    return out + facts_problems("", clause, POLICY_FACTS) + forbid_problems(clause, POLICY_FORBIDDEN)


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
    k = pe[0]
    clause = " ".join(sents[k:k + 2])
    if mode == "kill":
        new = kill(clause, POLICY_FACTS, name)
    else:
        new = clause.rstrip(".") + PLANTS_POLICY[name] + "."
    lines[i] = "3. " + " ".join(sents[:k] + [new] + sents[k + 2:])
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
        if group.startswith("readme"):
            res = readme_check(group, text)
        elif group in ("ac5", "ac7"):
            res = para_check(group, text)
        elif group == "d4":
            res = d4_check(text, json_path)
        elif group == "cmdpaths":
            res = cp_check(text)
        elif group == "gate":
            res = gate_check(text)
        elif group == "policy":
            res = policy_check(text)
        elif group == "policy-text":
            t = policy_text(text)
            res = [] if t is None else [t]
        else:
            return 2
        print("\n".join(res))
        return 0
    out = args[1]
    if cmd == "put":
        if group.startswith("readme"):
            new = readme_put(text)
        elif group in ("ac5", "ac7", "d4"):
            new = skill_put(text) if json_path is None else apply_pair(text, json_path)
        elif group == "cmdpaths":
            new = cp_put(text)
        elif group == "gate":
            new = gate_put(text)
        elif group == "policy":
            new = policy_put(text)
        else:
            return 2
    else:
        mode, name = args[2][2:], args[3]
        if group.startswith("readme"):
            new = readme_mutate(group, text, mode, name)
        elif group in ("ac5", "ac7", "d4"):
            new = skill_mutate(group, text, mode, name)
        elif group in ("cmdpaths", "gate"):
            new = cp_mutate(group, text, mode, name)
        elif group == "policy":
            new = policy_mutate(text, mode, name)
        else:
            return 2
    with open(out, "w", encoding="utf-8") as f:
        f.write(new)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

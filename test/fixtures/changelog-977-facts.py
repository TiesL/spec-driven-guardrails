#!/usr/bin/env python3
"""Text seam for #977 AC7 and AC8: two sets of facts about the `## v0.13.0` section of CHANGELOG.md.

Usage:
  changelog-977-facts.py <CHANGELOG.md> codex
      the names of the AC7 facts that the Codex part of the adopter paragraph does not
      state, one per line (nothing printed: all stated). The Codex part runs from the
      first sentence of the adopter paragraph (the text of the section outside the
      `- #NNN` entries) that mentions Codex, `--hooks`, the bundle, `role-played`, a
      `not-a-work-item` record, a merge verdict or the hook, to the last such sentence.
  changelog-977-facts.py <CHANGELOG.md> generated <path>...
      the violations of the AC8 facts, one per line "#NNN: <fact>: <detail>" (nothing
      printed: none). <path>... are the files the generator writes (the oracle, which
      the case reads from a run of the generator, never from this file).
  changelog-977-facts.py controls codex|generated
      runs the classifier on wordings that must pass and wordings that must not (the
      mutation controls of S1042 and S1043); prints one "FAIL: ..." line per control
      that went the wrong way, exit 1; nothing and exit 0 when all hold.
Exit 2: usage error or text that cannot be found.

The facts are about what the notes say, never about one wording (S1042, S1043). The
classifier is conservative the way a reader is: a clause it cannot read as the fact
leaves the fact missing, so the wording goes back to the Developer.
"""
import re
import sys

HEADING = "## v0.13.0"
SPAN = re.compile(r"`([^`]*)`")


def norm(text):
    return " ".join(text.split())


# --- The section, its entries and its adopter paragraph --------------------

def section_lines(text):
    out, on = [], False
    for line in text.split("\n"):
        if line.startswith("## "):
            if on:
                break
            on = line == HEADING or line.startswith(HEADING + " ")
            continue
        if on:
            out.append(line)
    return out


def paragraphs(lines):
    out, cur = [], []
    for line in lines + [""]:
        if line.strip():
            cur.append(line)
        elif cur:
            out.append(cur)
            cur = []
    return out


def entries(lines):
    """The `- #NNN` entries of the section: {"#763": whitespace-normalized text}."""
    res, key = {}, None
    for para in paragraphs(lines):
        if not para[0].startswith("- "):
            continue
        for line in para:
            m = re.match(r"- (#[0-9]+)\b", line)
            if m:
                key = m.group(1)
                res[key] = line[2:].strip()
            elif line.startswith("- "):
                key = None
            elif key is not None:
                res[key] += " " + line.strip()
    return {k: norm(v) for k, v in res.items()}


def adopter_text(lines):
    """The text of the section outside the bullet entries."""
    return norm(" ".join(" ".join(p) for p in paragraphs(lines) if not p[0].startswith("- ")))


def cut(text, clauses):
    """Split TEXT at sentence ends, and at ';' when CLAUSES, never inside a code span."""
    out, start, in_span, i, n = [], 0, False, 0, len(text)
    while i < n:
        c = text[i]
        if c == "`":
            in_span = not in_span
        elif not in_span:
            end = None
            if c in ".!?" and (i + 1 == n or text[i + 1].isspace() or text[i + 1] == ")"):
                end = i + 2 if i + 1 < n and text[i + 1] == ")" else i + 1
            elif clauses and c == ";":
                end = i + 1
            if end is not None:
                out.append(text[start:end].strip())
                start, i = end, end - 1
        i += 1
    if text[start:].strip():
        out.append(text[start:].strip())
    return out


# --- AC7: the Codex part of the adopter paragraph --------------------------

RELATED = re.compile(r"codex|--hooks|\bbundle\b|role-played|not-a-work-item|merge verdict|git-guardrails"
                     r"|\b(?:the|valid) record\b", re.I)
STALE = re.compile(r"\b(?:stale|unrefreshed|outdated|out of date|old|older)\b"
                   r"|\bbefore (?:the|a|that|its|your|you) (?:refresh|re-?run)"
                   r"|\buntil (?:the|a|it|you|they|that)\b[^,;]{0,40}\b(?:refresh|re-?run)", re.I)
FRESH = re.compile(r"\b(?:refreshed|re-?run|current|updated|up to date|newer|new)\b"
                   r"|\bafter (?:the|a|that|its|your|you) (?:refresh|re-?run)", re.I)
# A negation word, but never the "not" of "not-a-work-item".
NEG = re.compile(r"(?<![\w-])(?:no|not|never|without|nor|neither|none|cannot|nothing)(?![\w-])|n't", re.I)
ROLE = r"role-played"
# The verb only: "the managed AGENTS.md block" is a noun and is no blocking.
BLOCK = (r"\b(?:blocks|blocked|blocking|refuses|refused|rejects|rejected)\b"
         r"|(?:(?<=\bto )|(?<=\bnot )|(?<=\bwill )|(?<=\bwould )|(?<=\bshould )|(?<=\bdoes )|(?<=\bdo )"
         r"|(?<=\bcan )|(?<=\bmay )|(?<=\bmust )|(?<=\balso ))(?:block|refuse|reject)\b")
ALLOW = r"\b(?:allow|allows|allowed|lets?|pass|passes|passed|accept|accepts|accepted|permit|permits)\b"
WAIVE = r"\bwaiv\w*"
OBSERVED = re.compile(r"\b(?:observed|verified|confirmed|tested|reproduced|seen|saw|ran|measured)\b", re.I)
SESSION = re.compile(r"\bcodex (?:sessions?|runs?|hook run)\b|\b(?:live|real|actual) codex\b"
                     r"|\b(?:in|on) codex\b", re.I)
VERDICT = re.compile(r"\bverdicts?\b", re.I)
SCOPE = re.compile(r"\b(?:neither|both|either|each|any)\b|codex refresh|--hooks|\bbundle\b", re.I)
QUALIFIER = re.compile(r"\b(?:except|unless|but|apart from|other than|only|one|exactly)\b"
                       r"|role-played|not-a-work-item|process-multi-agent-roles", re.I)
KEEP = re.compile(r"\b(?:keeps?|kept|retains?|still|continues?)\b", re.I)
MUST = re.compile(r"\b(?:must|have to|has to|need to|needs to|required|requires?)\b", re.I)
NAWI = re.compile(r"\bnot-a-work-item\b", re.I)
VALID_RECORD = re.compile(r"\b(?:valid|qualifying)\b[^.;]{0,60}\bnot-a-work-item\b[^.;]{0,30}\brecord\b"
                          r"|\bvalid\s+record\b[^.;]{0,60}\bnot-a-work-item\b", re.I)
MARKER = re.compile(r"\b(?:stage|model[- ]record|Discovery|Planning|Test|Implementation|Review)\s+markers?\b"
                    r"|\bmodel-records?\b(?![-.])", re.I)
STAGES = r"(?:Discovery|Planning|Test|Implementation|Review)"
STAGE_LIST = re.compile(r"\b" + STAGES + r"(?:\s*(?:,\s*(?:and\s+)?|(?:and|or)\s+)" + STAGES + r")+"
                        r"\b|\b(?:all five|five|5)\s+stages\b", re.I)
EXAMPLE = re.compile(r"\b(?:for example|e\.g\.|for instance|such as)\b|\bexample\s*:", re.I)
MARKER_INDEPENDENT = re.compile(r"\b(?:regardless of|independent of|whether or not)\b"
                                r"|\b(?:stage )?markers? (?:do not matter|are irrelevant)\b", re.I)
MISSING = re.compile(r"\bstages missing\b", re.I)
ONE_TEXT = re.compile(r"\bstages in one text\b", re.I)
VARIABLE_STAGES = re.compile(r"\bstages (?:that |which )?(?:have|with) no record(?:s)?(?: of their own)?\b"
                             r"|\bstages without (?:a |their own )?record(?:s)?\b", re.I)
ISSUE = re.compile(r"\bissues?\b", re.I)
ISSUE_COMMENT = re.compile(r"\bcomments?\b[^.;]{0,50}\bissues?\b"
                           r"|\bissues?'?s?\b[^.;]{0,30}\bcomments?\b", re.I)
CLOSING_ISSUE = re.compile(r"\bclos(?:e|es|ed|ing)\b", re.I)
PR_PLACE = re.compile(r"\b(?:on|in)\s+(?:the |a |its )?(?:PR|pull request)(?:\s+itself)?\b"
                      r"|\b(?:PR|pull request)(?:'s)?(?:\s+own)?\s+(?:description|comments?|reviews?)\b", re.I)
PR_ALLOW = re.compile(r"\b(?:unblocks?|clears?)\s+(?:the |a )?(?:PRs?|pull requests?|merges?)\b"
                      r"|" + ALLOW + r"\s+(?:the |a |any )?(?:PRs?|pull requests?|merges?|it)\b"
                      r"|\b(?:PRs?|pull requests?|merges?)\b[^,;]{0,70}\b(?:pass(?:es)?|go(?:es)? through|can merge)\b",
                      re.I)
RECORD_ALONE = re.compile(r"\b(?:alone|by itself|on its own|is enough|is sufficient)\b", re.I)
UNCHANGED_CLAIM = re.compile(
    r"\b(?:even|regardless of)\b[^.;]{0,70}(?:\b(?:no|without|invalid|missing)\b[^.;]{0,50}"
    r"\b(?:valid record|record|role-played|finding)\b|\b(?:the )?record (?:is absent|is invalid)\b"
    r"|\bnothing to waive\b)", re.I)
CODEX_FACTS = ["n1-condition-roles-answered-yes", "n2-condition-not-a-work-item-record",
               "n2a-no-stage-marker-condition", "n2b-record-place-both-or-unspecified",
               "n2c-stale-line-generic-or-both-forms", "n2d-no-verdict-change-on-record-alone",
               "n3-stale-bundle-keeps-role-played", "n4-guard-blocks-on-it",
               "n4b-stale-bundle-does-not-allow-the-pr", "n5-refreshed-bundle-waives-it",
               "n6-no-unqualified-no-verdict-claim", "n7-no-observed-codex-session",
               "n8a-plain-refresh-still-should", "n8b-hooks-refresh-still-should",
               "n9-hook-not-changed-stays", "n10-no-new-dotslash-command"]


def codex_part(adopter):
    sentences = cut(adopter, False)
    hits = [i for i, s in enumerate(sentences) if RELATED.search(s)]
    return sentences[hits[0]:hits[-1] + 1] if hits else None


def occurrences(clauses, pattern):
    """Every match of PATTERN in the clauses: (clause, state, negated). The state is
    that of the nearest stale or refreshed word before the match in its clause, else
    the first one after it, else the last one of an earlier clause."""
    out, carried = [], None
    for clause in clauses:
        clause = re.sub(r"\bnot (?:yet )?(?:been )?(?:refreshed|updated)\b", "unrefreshed", clause, flags=re.I)
        marks = sorted([(m.start(), "stale") for m in STALE.finditer(clause)]
                       + [(m.start(), "fresh") for m in FRESH.finditer(clause)])
        for m in re.finditer(pattern, clause, re.I):
            before = [s for p, s in marks if p < m.start()]
            after = [s for p, s in marks if p >= m.start()]
            state = before[-1] if before else (after[0] if after else carried)
            negated = bool(NEG.search(clause[max(0, m.start() - 40):m.start()]))
            out.append((clause, state, negated))
        if marks:
            carried = marks[-1][1]
    return out


def keeps_the_finding(sentence):
    """A sentence that names role-played and has a stale clause that keeps it ("a stale
    bundle keeps it"), though the clause itself does not repeat the name."""
    clauses = cut(sentence, True)
    if all(neg for _, _, neg in occurrences(clauses, ROLE)):
        return False
    for clause in clauses:
        kept = KEEP.search(clause)
        if kept and STALE.search(clause) and not NEG.search(clause[:kept.start()][-40:]):
            return True
    return False


def codex_condition_facts(sentences, clauses):
    record_clauses = [c for c in clauses if NAWI.search(c)]
    # A note can put the locations in a separate sentence ("The record can be ...").
    location_clauses = record_clauses + [
        c for c in clauses if re.search(r"\bthe record\b", c, re.I) and not NAWI.search(c)]
    places = " ".join(location_clauses)
    names_issue = bool(ISSUE.search(places))
    names_pr_place = bool(PR_PLACE.search(places))
    no_marker_condition = True
    valid_stage_lists = True
    for sentence in sentences:
        example = EXAMPLE.search(sentence)
        variable_stages = VARIABLE_STAGES.search(sentence)
        for marker in MARKER.finditer(sentence):
            if not (MARKER_INDEPENDENT.search(sentence) or (example and example.start() < marker.start())):
                no_marker_condition = False
        for stages in STAGE_LIST.finditer(sentence):
            if (example and example.start() < stages.start()) or variable_stages:
                continue
            if re.search(ROLE, sentence[:stages.start()], re.I) or MISSING.search(sentence) or ONE_TEXT.search(sentence):
                valid_stage_lists = False
            else:
                no_marker_condition = False

    note = " ".join(sentences)
    both_or_neither = bool(MISSING.search(note)) == bool(ONE_TEXT.search(note))
    return {
        "n2-condition-not-a-work-item-record": any(VALID_RECORD.search(c) for c in record_clauses),
        "n2a-no-stage-marker-condition": no_marker_condition,
        "n2b-record-place-both-or-unspecified": (
            (not names_issue and not names_pr_place)
            or (names_pr_place and ISSUE_COMMENT.search(places) and CLOSING_ISSUE.search(places)
                and not re.search(r"\bissue(?:'s)? body\b", places, re.I))),
        "n2c-stale-line-generic-or-both-forms": both_or_neither and valid_stage_lists,
        "n2d-no-verdict-change-on-record-alone": not any(overstates_verdict_change(c) for c in clauses),
    }


def overstates_verdict_change(clause):
    allows = PR_ALLOW.search(clause)
    if allows and not NEG.search(clause[:allows.start()]):
        if RECORD_ALONE.search(clause) or (NAWI.search(clause) and not re.search(ROLE, clause, re.I)):
            return True
    return bool(UNCHANGED_CLAIM.search(clause))


def codex_missing(sentences):
    clauses = [c for s in sentences for c in cut(s, True)]
    roles = occurrences(clauses, ROLE)
    ok = {
        "n1-condition-roles-answered-yes": any(
            "process-multi-agent-roles" in s and re.search(r"\byes\b", s, re.I) for s in sentences),
        **codex_condition_facts(sentences, clauses),
        "n3-stale-bundle-keeps-role-played": any(st == "stale" and not neg for _, st, neg in roles)
        or any(keeps_the_finding(sent) for sent in sentences),
        "n4-guard-blocks-on-it": any(
            not neg and (st == "stale" or re.search(ROLE, c, re.I))
            for c, st, neg in occurrences(clauses, BLOCK)),
        "n4b-stale-bundle-does-not-allow-the-pr": not any(
            st == "stale" and not neg for _, st, neg in occurrences(clauses, ALLOW)),
        "n5-refreshed-bundle-waives-it": any(
            st == "fresh" and not neg for _, st, neg in occurrences(clauses, WAIVE))
        or any(st == "fresh" and neg for _, st, neg in roles),
        "n6-no-unqualified-no-verdict-claim": not any(
            VERDICT.search(c) and NEG.search(c) and SCOPE.search(c) and not QUALIFIER.search(c)
            for c in clauses),
        "n7-no-observed-codex-session": not any(
            OBSERVED.search(c) and SESSION.search(c)
            and not NEG.search(c[:OBSERVED.search(c).start()][-40:]) for c in clauses),
        "n10-no-new-dotslash-command": not any(
            s.startswith("./") for sentence in sentences for s in SPAN.findall(sentence)),
    }
    for name, span in (("n8a-plain-refresh-still-should", "`adopt.sh --runtime codex`"),
                       ("n8b-hooks-refresh-still-should", "`adopt.sh --runtime codex --hooks`")):
        ok[name] = any(span in s and re.search(r"\bshould\b", s, re.I) and not MUST.search(s)
                       for s in sentences)
    ok["n9-hook-not-changed-stays"] = any(
        "hooks/git-guardrails" in c and re.search(r"\bnot changed\b|\bunchanged\b|\bnot modified\b", c, re.I)
        for c in clauses)
    return [name for name in CODEX_FACTS if not ok[name]]


# --- AC8: what the entries call generated copies ---------------------------

SEP = r"(?:\s*,\s*and\s+|\s*,\s*|\s+and\s+|\s+or\s+|\s*&\s*)"
RUN = r"@C[0-9]+@(?:" + SEP + r"@C[0-9]+@)*"
COPIES = re.compile(r"generated\s+(?:copy|copies|files?)\b", re.I)
COUNT = {"two": 2, "three": 3, "four": 4, "five": 5, "2": 2, "3": 3, "4": 4, "5": 5}
ENTRY_FACTS = {  # what each entry still says (AC8: everything else stays)
    "#763": [("p-763-names-its-scenarios", r"S996-S1001"), ("p-763-defines-ci-is-green", r"CI is green")],
    "#903": [("p-903-names-its-scenarios", r"S1002-S1007"), ("p-903-glosses-d6", r"\bD6\b")],
    "#762": [("p-762-names-its-scenarios", r"S1010-S1019"), ("p-762-literal-path-rule", r"literal-path")],
}


def mask(text):
    spans = []

    def put(match):
        spans.append(norm(match.group(1)))
        return "@C%d@" % (len(spans) - 1)

    return SPAN.sub(put, text), spans


def phrases(masked):
    """Every phrase that calls files generated copies: (named copies, source, count),
    the copies and the source as indexes of the code spans of MASKED."""
    out = []
    for sentence in cut(masked, False):
        for m in COPIES.finditer(sentence):
            before, after = sentence[:m.start()], sentence[m.end():]
            named, source, count = [], None, None
            c = re.search(r"\b(two|three|four|five|[2-5])\s+$", before, re.I)
            if c:
                count = COUNT[c.group(1).lower()]
            s = re.search(r"(@C[0-9]+@)\s*(?:\(\s*)?(?:with|plus|and|\+)\s+(?:its\s+|their\s+|the\s+)?"
                          r"(?:(?:two|three|four|five|[2-5])\s+)?$", before, re.I)
            if s:
                source = int(s.group(1)[2:-1])
            o = re.match(r"\s+of\s+(@C[0-9]+@)", after)
            if o:
                source = int(o.group(1)[2:-1])
            a = re.match(r"\s*(?:are|is|:|—|-|\()?\s*(" + RUN + ")", after)
            if a:
                named = [int(i) for i in re.findall(r"@C([0-9]+)@", a.group(1))]
            b = re.search("(" + RUN + r")\s*\)?\s*(?:are|is|as)\s+(?:the\s+|its\s+)?"
                          r"(?:(?:two|three|four|five|[2-5])\s+)?$", before, re.I)
            if b:
                named = [int(i) for i in re.findall(r"@C([0-9]+)@", b.group(1))]
            out.append((named, source, count))
    return out


def generated_violations(text, written):
    lines = section_lines(text)
    found = entries(lines)
    if not found:
        return None
    written, out = set(written), []
    for key in sorted(found):
        masked, spans = mask(found[key])
        named_all = set()
        for named, source, count in phrases(masked):
            named_all.update(named)
            for i in named:
                if spans[i] not in written:
                    out.append("%s: g2-named-copy-is-not-generated: `%s`" % (key, spans[i]))
            if count is not None and count != len(written):
                out.append("%s: g3-count-differs: says %d, the generator writes %d" % (key, count, len(written)))
            if source is not None and spans[source] in written:
                out.append("%s: g4-generated-file-called-the-source: `%s`" % (key, spans[source]))
        if key in ENTRY_FACTS:
            if not any(s == "policy/WORKFLOW.md" for i, s in enumerate(spans) if i not in named_all):
                out.append("%s: g1-source-not-named: `policy/WORKFLOW.md` is not named outside a list of copies" % key)
            for name, pattern in ENTRY_FACTS[key]:
                if not re.search(pattern, found[key]):
                    out.append("%s: %s: the entry no longer says it" % (key, name))
    if not re.search(r"changed `adapters/codex/AGENTS\.md`", adopter_text(lines)) or not any(
            "stale" in s and "adapters/codex/AGENTS.md" in s and "`AGENTS.md`" in s
            for s in cut(adopter_text(lines), False)):
        out.append("adopter paragraph: p-codex-agents-md-stale: the sentence that names `adapters/codex/AGENTS.md` "
                   "as the file whose change makes the `AGENTS.md` block stale is gone")
    return out


# --- The mutation controls --------------------------------------------------

BASE = ("Codex adopters (`adopt.sh --runtime codex`) should re-run `adopt.sh --runtime codex`: until then "
        "their managed `AGENTS.md` block is reported stale, because #762, #763 and #903 changed "
        "`adapters/codex/AGENTS.md`. Codex adopters using `adopt.sh --runtime codex --hooks` should run it "
        "again to clear `guard bundle: stale (warning)`, because #759 changed `lib/model-record.sh`, "
        "`lib/model-record-epic.py` and `skills/pre-merge-review/model-record-gate.sh`, which are in the "
        "guard bundle (`adapters/codex/guard-bundle.list`); `hooks/git-guardrails` is not changed by this "
        "release.")
UNQUALIFIED = "Neither Codex refresh changes a merge verdict in the adopter's own repository."
NOTE_A = ("The managed `AGENTS.md` block refresh changes no merge verdict. The `--hooks` refresh changes one: "
          "in a project that answers `process-multi-agent-roles` yes, a pull request with a valid "
          "`not-a-work-item` record is read differently by the two gates. A stale bundle's gate keeps the "
          "`role-played:` finding, and the guard blocks on any `role-played:` line; a "
          "refreshed bundle's gate waives it, so the guard does not block.")
NOTE_B = ("Refreshing the `--hooks` bundle changes one merge outcome, in a project that answers "
          "`process-multi-agent-roles` yes: for a PR with a valid `not-a-work-item` record, an old "
          "bundle's gate still prints the `role-played:` finding and the guard blocks on it, while a "
          "refreshed bundle waives the finding. The record can be on the PR itself or in a comment on "
          "an issue it closes. Refreshing the managed `AGENTS.md` block changes no merge verdict.")
NOTE_D = ("Neither Codex refresh changes a merge verdict in the adopter's own repository, except for one case "
          "of the `--hooks` refresh: in a project that answers `process-multi-agent-roles` yes, a PR with "
          "a valid `not-a-work-item` record keeps the stale gate's `role-played:` "
          "finding, on which the guard blocks, and a refreshed gate waives it.")
NOTE_E = ("A refreshed bundle's gate waives the `role-played:` finding for a valid `not-a-work-item` "
          "record in a project that answers `process-multi-agent-roles` yes; a stale bundle keeps it, and the "
          "guard blocks on it. Refreshing the managed `AGENTS.md` block changes no merge verdict.")
NOTE_REVIEWED = ("The managed `AGENTS.md` block refresh changes no merge verdict. The `--hooks` refresh changes one "
                 "merge outcome, in a project that answers `process-multi-agent-roles` yes, for a pull request that "
                 "closes an issue holding one valid `not-a-work-item` record and no stage marker. A stale bundle's "
                 "gate prints `role-played: stages missing: Discovery, Planning, Test, Implementation, Review` "
                 "for that pull request, and the bundled guard's rule blocks `gh pr merge` on a `role-played:` line. "
                 "A refreshed bundle's gate waives the finding and prints no `role-played:` line, so the guard's rule "
                 "has no line to block on.")


def sub(text, old, new):
    assert old in text, old
    return text.replace(old, new, 1)


def codex_controls():
    a = BASE + " " + NOTE_A
    accepted = {
        "no place specified": a,
        "qualifying record": sub(a, "a valid `not-a-work-item` record", "a qualifying `not-a-work-item` record"),
        "both record places": BASE + " " + NOTE_B,
        "five stages only as an example": sub(
            a, "A stale bundle's gate keeps",
            "For example, with no stage marker the stale gate lists Discovery, Planning, Test, Implementation and Review. "
            "A stale bundle's gate keeps"),
        "both forms of the stale line": sub(a, "keeps the `role-played:` finding",
                                            "keeps the `role-played:` finding "
                                            "(`stages missing` or `stages in one text`)"),
        "stage list depends on missing records": sub(
            a, "keeps the `role-played:` finding",
            "keeps the `role-played:` finding (`stages missing` or `stages in one text`)") + (
                " For `stages missing`, the stale gate's `role-played:` line lists the stages that have no record "
                "of their own."),
        "qualified neither": BASE + " " + NOTE_D,
        "refreshed outcome first, stale clause uses a pronoun": BASE + " " + NOTE_E,
    }
    fail = {  # name -> (text, the facts it must lose, exactly)
        "the unqualified sentence alone (the release head)": (BASE + " " + UNQUALIFIED, [
            "n1-condition-roles-answered-yes", "n2-condition-not-a-work-item-record",
            "n3-stale-bundle-keeps-role-played", "n4-guard-blocks-on-it",
            "n5-refreshed-bundle-waives-it", "n6-no-unqualified-no-verdict-claim"]),
        "the note and the unqualified sentence": (a + " " + UNQUALIFIED, ["n6-no-unqualified-no-verdict-claim"]),
        "both refreshes change no verdict": (sub(a, "The managed `AGENTS.md` block refresh changes no merge verdict.",
                                                 "Both refreshes change no merge verdict."),
                                             ["n6-no-unqualified-no-verdict-claim"]),
        "the hooks refresh changes no verdict": (sub(a, "The managed `AGENTS.md` block refresh changes no merge verdict.",
                                                     "The `--hooks` refresh changes no merge verdict."),
                                                 ["n6-no-unqualified-no-verdict-claim"]),
        "a stale bundle allows the PR": (sub(a, "and the guard blocks on any `role-played:` line",
                                             "and the guard allows the PR"),
                                         ["n4-guard-blocks-on-it", "n4b-stale-bundle-does-not-allow-the-pr"]),
        "stale and refreshed swapped": (sub(sub(a, "A stale bundle's", "A refreshed bundle's"),
                                            "a refreshed bundle's gate waives it", "a stale bundle's gate waives it"),
                                        ["n3-stale-bundle-keeps-role-played", "n5-refreshed-bundle-waives-it"]),
        "no waiver named": (sub(a, "; a refreshed bundle's gate waives it, so the guard does not block", ""),
                            ["n5-refreshed-bundle-waives-it"]),
        "no role-played line named": (sub(a, "`role-played:` finding, and the guard blocks on any "
                                             "`role-played:` line", "finding, and the guard blocks on it"),
                                      ["n3-stale-bundle-keeps-role-played"]),
        "the opt-in condition gone": (sub(a, "answers `process-multi-agent-roles` yes", "answers yes"),
                                      ["n1-condition-roles-answered-yes"]),
        "the record gone": (sub(a, "with a valid `not-a-work-item` record", "with a record"),
                            ["n2-condition-not-a-work-item-record"]),
        "an observed Codex session": (a + " A Codex session confirmed this.", ["n7-no-observed-codex-session"]),
        "a new ./ command": (sub(a, "so the guard does not block.", "so the guard does not block; the bundle "
                                 "check is `./check-guard.sh`."), ["n10-no-new-dotslash-command"]),
        "the plain refresh turns into must": (sub(a, "should re-run", "must re-run"), ["n8a-plain-refresh-still-should"]),
        "the hooks refresh turns into must": (sub(a, "should run it again", "must run it again"),
                                              ["n8b-hooks-refresh-still-should"]),
        "the hook sentence gone": (sub(a, "; `hooks/git-guardrails` is not changed by this release", ""),
                                   ["n9-hook-not-changed-stays"]),
        "the reviewed note at d987b8f": (
            BASE + " " + NOTE_REVIEWED,
            ["n2a-no-stage-marker-condition", "n2b-record-place-both-or-unspecified",
             "n2c-stale-line-generic-or-both-forms"]),
        "the note requires no stage marker": (
            sub(a, "record is read differently", "record and no stage marker is read differently"),
            ["n2a-no-stage-marker-condition"]),
        "the issue alone as the record place": (
            sub(a, "with a valid `not-a-work-item` record",
                "with a valid `not-a-work-item` record in a comment on an issue it closes"),
            ["n2b-record-place-both-or-unspecified"]),
        "stages missing as the only form": (
            sub(a, "keeps the `role-played:` finding", "keeps the `role-played: stages missing` finding"),
            ["n2c-stale-line-generic-or-both-forms"]),
        "the note fixes the stage list despite naming both forms": (
            sub(a, "keeps the `role-played:` finding",
                "keeps the `role-played:` finding (`stages missing` or `stages in one text`), "
                "always listing Discovery, Planning, Test, Implementation and Review"),
            ["n2c-stale-line-generic-or-both-forms"]),
        "the record alone allows the PR": (
            a + " Having a valid `not-a-work-item` record alone lets the PR through after the refresh.",
            ["n2d-no-verdict-change-on-record-alone"]),
        "the same claim referring back to the record": (
            a + " The record alone lets the PR through after the refresh.",
            ["n2d-no-verdict-change-on-record-alone"]),
        "the verdict changes even without a valid record": (
            a + " The bundle refresh changes the outcome even without a valid record.",
            ["n2d-no-verdict-change-on-record-alone"]),
        "the verdict changes even without a finding": (
            a + " The bundle refresh changes the verdict even when there is no `role-played:` finding.",
            ["n2d-no-verdict-change-on-record-alone"]),
    }
    out = []
    for name, text in accepted.items():
        missing = codex_missing(codex_part(norm(text)) or [])
        if missing:
            out.append("FAIL: the accepted wording %s lacks %s" % (name, " ".join(missing)))
    for name, (text, want) in fail.items():
        part = codex_part(norm(text))
        missing = codex_missing(part or [])
        if missing != want:
            out.append("FAIL: control '%s' lacks [%s], expected exactly [%s]" % (name, " ".join(missing), " ".join(want)))
    return out


GEN = ["WORKFLOW.md", "adapters/codex/AGENTS.md", "AGENTS.md"]
CODEX_TAIL = ("Codex adopters (`adopt.sh --runtime codex`) should re-run `adopt.sh --runtime codex`: until then "
              "their managed `AGENTS.md` block is reported stale, because #762, #763 and #903 changed "
              "`adapters/codex/AGENTS.md`.")
E763 = ("- #763: Step 4 of \"Wrapping up\" in `policy/WORKFLOW.md` defines \"CI is green\" for a pull request that "
        "reports no CI checks. %s carry the same sentence (S996-S1001).")
E903 = ("- #903: `policy/WORKFLOW.md` names no repository-only term in D6. %s carry the same change (S1002-S1007).")
E762 = ("- #762: `skills/role-contracts/SKILL.md` adds two shared rules. `skills/pre-merge-review/SKILL.md` and %s "
        "follow the literal-path rule (S1010-S1019).")
COPIES_OK = "The generated copies `WORKFLOW.md`, `adapters/codex/AGENTS.md` and `AGENTS.md`"
WORDINGS_OK = {
    "the copies named after the source": (COPIES_OK, COPIES_OK, "`policy/WORKFLOW.md` (with its three generated copies)"),
    "the source and its copies": ("`policy/WORKFLOW.md` and its generated copies `WORKFLOW.md`, `AGENTS.md` and "
                                  "`adapters/codex/AGENTS.md`",) * 2 + ("`policy/WORKFLOW.md` and its three generated copies",),
    "copies named before the verb": ("`AGENTS.md` and `WORKFLOW.md` are generated copies of `policy/WORKFLOW.md`, as is "
                                     "`adapters/codex/AGENTS.md`; they",) * 2
    + ("`policy/WORKFLOW.md` (the source of the three generated copies)",),
}


def build(e763, e903, e762):
    return "\n".join([
        "## Unreleased", "", "## v0.13.0 — x (2026-12-09)", "",
        E763 % e763, E903 % e903, E762 % e762, "",
        "Claude Code adopters need no action. " + CODEX_TAIL, ""])


def generated_controls():
    out = []
    for name, (a, b, c) in WORDINGS_OK.items():
        got = generated_violations(build(a, b, c), GEN)
        if got != []:
            out.append("FAIL: the accepted wording '%s' is read as: %s" % (name, "; ".join(got or ["unreadable"])))
    src = "`policy/WORKFLOW.md` (with its three generated copies)"
    fail = {
        "policy/WORKFLOW.md among the copies of #763": (
            build("The generated copies `AGENTS.md`, `policy/WORKFLOW.md` and `adapters/codex/AGENTS.md`", COPIES_OK, src),
            ["#763: g2-"]),
        "policy/WORKFLOW.md among the copies of #903": (
            build(COPIES_OK, "The generated copies `AGENTS.md`, `policy/WORKFLOW.md` and `adapters/codex/AGENTS.md`", src),
            ["#903: g2-"]),
        "the original WORKFLOW.md has three generated copies (#762)": (
            build(COPIES_OK, COPIES_OK, "`WORKFLOW.md` (with the three generated copies)"),
            ["#762: g1-", "#762: g4-"]),
        "a count of two": (build(COPIES_OK, COPIES_OK, "`policy/WORKFLOW.md` (with its two generated copies)"),
                           ["#762: g3-"]),
        "a count of four": (build("The four generated copies `WORKFLOW.md`, `adapters/codex/AGENTS.md` and `AGENTS.md`",
                                  COPIES_OK, src), ["#763: g3-"]),
        "a file that is no copy": (build(COPIES_OK, "The generated copies `WORKFLOW.md`, `adapters/codex/AGENTS.md`, "
                                         "`AGENTS.md` and `lib/workflow-adapters.py`", src), ["#903: g2-"]),
        "the source is named nowhere in #763": (
            build(COPIES_OK, COPIES_OK, src).replace("in `policy/WORKFLOW.md` defines", "in the workflow defines"),
            ["#763: g1-"]),
        "the scenario references of #903 gone": (
            build(COPIES_OK, COPIES_OK, src).replace(" (S1002-S1007)", ""), ["#903: p-903-names-its-scenarios"]),
        "the Codex sentence gone": (
            build(COPIES_OK, COPIES_OK, src).replace(CODEX_TAIL, "Codex adopters should re-run."),
            ["adopter paragraph: p-codex-agents-md-stale"]),
    }
    for name, (text, want) in fail.items():
        got = generated_violations(text, GEN) or []
        if len(got) != len(want) or not all(any(g.startswith(w) for g in got) for w in want):
            out.append("FAIL: control '%s' is read as [%s], expected one violation each of [%s]"
                       % (name, "; ".join(got), " ".join(want)))
    return out


# --- Command line -----------------------------------------------------------

def main(argv):
    if len(argv) == 3 and argv[1] == "controls" and argv[2] in ("codex", "generated"):
        failed = codex_controls() if argv[2] == "codex" else generated_controls()
        if failed:
            print("\n".join(failed))
        return 1 if failed else 0
    if len(argv) >= 3 and argv[2] in ("codex", "generated"):
        try:
            text = open(argv[1], encoding="utf-8").read()
        except OSError as err:
            sys.stderr.write("cannot read %s: %s\n" % (argv[1], err))
            return 2
        if argv[2] == "codex":
            part = codex_part(adopter_text(section_lines(text)))
            if part is None:
                sys.stderr.write("the adopter paragraph of the v0.13.0 section has no Codex sentence\n")
                return 2
            missing = codex_missing(part)
            if missing:
                print("\n".join(missing))
            return 0
        got = generated_violations(text, argv[3:])
        if got is None:
            sys.stderr.write("the v0.13.0 section has no entries\n")
            return 2
        if got:
            print("\n".join(got))
        return 0
    sys.stderr.write(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))

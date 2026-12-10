#!/usr/bin/env python3
"""The prose pin check of #977 (A91 addendum 2): one SHA-256 per pinned unit of text.

A unit whose truth turns on a condition or a negation is not read by a scenario. Its
whitespace-normalized text is pinned, one TSV row per unit, as A41 pins the core rules
of ORCHESTRATOR.md. A pin says "this is the text a reader approved", not "this is
true": the reader's reading against the runs is the oracle for meaning, and a true
edit is red until its row moves.

The five units (A91 addendum 2, D2 as amended), their locators in the two facts fixtures:
  refresh-validation/skill      the bullet after the `cp ... && chmod +x ...` bullet of
                                skills/write-spec/SKILL.md (pending-902-facts.py)
  refresh-validation/step4      the text after **Step 4, now:** in ARCHITECTURE.md
  refresh-validation/note3      the text after **Release-note step (3), now:**
  refresh-validation/changelog  the `## v0.13.0` text from the end of the `cp` span to
                                the end of the sentence that holds `commit`
  adopter-paragraph/v0.13.0     the adopter paragraph of the `## v0.13.0` section of
                                CHANGELOG.md: its prose outside the bullet entries, so the
                                Codex passage and every other sentence of it
                                (changelog-977-facts.py; A91 addendum 2, amendment 1: the
                                unit is the structural block, not the span between two of
                                its sentences)
The rows are test/fixtures/prose-pins-977.tsv (columns unit, sha256). The hash is the
SHA-256 of the unit text with every run of whitespace folded to one space, UTF-8.

Usage (each FILE option defaults to the file of this repository):
  prose-pins-977.py check [--units SPEC] [--skill F] [--arch F] [--changelog F] [--pins F]
      "ERROR <name>: <detail>" per failure, exit 1 when any, else nothing and exit 0.
        pin-mismatch  the unit differs from its row; the detail prints the current text
        pin-missing   the unit has no row, or its locator finds no unit (never "nothing
                      to check")
        pin-extra     a row names no pinned unit
        pin-format    the TSV cannot be read (header, columns, a second row for a unit)
      SPEC: comma-separated unit names or the groups validation (the four
      refresh-validation units), codex, all (default). A row for any of the five units
      is never extra, whatever SPEC says.
  prose-pins-977.py unit NAME [file options]
      the current text of the unit; exit 3 when its locator finds none.
  prose-pins-977.py rows [file options]
      the TSV that the current texts give, header included. A reader reads each unit
      (`unit NAME`) before a row moves to it; this prints a hash, it approves nothing.
  prose-pins-977.py controls validation|codex [file options]
      the controls in copies, as A41: per unit a whitespace-only rewrap passes; a
      one-character edit, a locator that finds nothing, a deleted row, an edited hash
      alone each fail by their own error name; an unconditional `./check` added to a
      validation unit fails; an extra row and a doubled row fail by theirs. For the
      adopter paragraph, on both sides of its extent: a sentence that claims a merge
      verdict, put at the start of the paragraph, right after the `activation: unverified`
      sentence, at its end, directly before the sentence that begins `Codex adopters (` and
      as a new prose paragraph after it, fails as pin-mismatch, and so does a stale-bundle
      sentence that holds no phrase of the verdict one; an edit of a bullet entry (the first,
      and the one before the paragraph) and the same sentence in the section above and in
      the section below pass; a deleted paragraph is pin-missing. One "FAIL: ..." line per
      control that went the wrong way, exit 1; nothing, exit 0.
Exit 2: usage error.
"""
import hashlib
import importlib.util
import os
import re
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
HEADER = ["unit", "sha256"]


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, filename))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


PENDING = load("pending_902_facts", "pending-902-facts.py")
CHANGELOG_FACTS = load("changelog_977_facts", "changelog-977-facts.py")

VALIDATION = ["refresh-validation/skill", "refresh-validation/step4",
              "refresh-validation/note3", "refresh-validation/changelog"]
CODEX = ["adopter-paragraph/v0.13.0"]
UNITS = VALIDATION + CODEX
# unit -> (file option, locator)
LOCATORS = {
    "refresh-validation/skill": ("skill", PENDING.PLACES["skill"]),
    "refresh-validation/step4": ("arch", PENDING.PLACES["step4"]),
    "refresh-validation/note3": ("arch", PENDING.PLACES["note3"]),
    "refresh-validation/changelog": ("changelog", PENDING.PLACES["changelog"]),
    "adopter-paragraph/v0.13.0": ("changelog", CHANGELOG_FACTS.adopter_unit),
}
DEFAULT_FILES = {"skill": "skills/write-spec/SKILL.md", "arch": "ARCHITECTURE.md",
                 "changelog": "CHANGELOG.md", "pins": "test/fixtures/prose-pins-977.tsv"}


def normalize(text):
    return " ".join(text.split())


def digest(text):
    return hashlib.sha256(normalize(text).encode("utf-8")).hexdigest()


def locate(name, files):
    """The current text of a unit, or None when its locator finds none."""
    which, locator = LOCATORS[name]
    try:
        text = locator(files[which])
    except (SystemExit, OSError):
        return None
    return normalize(text) if text and text.strip() else None


def read_rows(path):
    rows, errors = {}, []
    with open(path, encoding="utf-8") as handle:
        lines = handle.read().split("\n")
    first = True
    for number, line in enumerate(lines, 1):
        if not line.strip():
            continue
        cols = line.split("\t")
        if first:
            first = False
            if cols != HEADER:
                errors.append(("pin-format", None, "the first line must be unit<TAB>sha256"))
            continue
        if len(cols) != 2:
            errors.append(("pin-format", None, "line %d has %d columns" % (number, len(cols))))
        elif cols[0] in rows:
            errors.append(("pin-format", cols[0], "line %d is a second row for %s" % (number, cols[0])))
        else:
            rows[cols[0]] = cols[1]
    return rows, errors


def check(files, units):
    """[(error name, unit or None, detail)]."""
    rows, errors = read_rows(files["pins"])
    for name in rows:
        if name not in UNITS:
            errors.append(("pin-extra", name, "%s has a row but is no pinned unit" % name))
    for name in units:
        text = locate(name, files)
        if text is None:
            errors.append(("pin-missing", name, "%s: its locator finds no unit in %s%s" % (
                name, files[LOCATORS[name][0]], "" if name in rows else ", and it has no row")))
        elif name not in rows:
            errors.append(("pin-missing", name, "%s has no row" % name))
        elif digest(text) != rows[name]:
            errors.append(("pin-mismatch", name, "%s differs from its row; current text: %s" % (name, text)))
    return errors


def units_of(spec):
    out = []
    for part in spec.split(","):
        names = {"validation": VALIDATION, "codex": CODEX, "all": UNITS}.get(part, [part])
        for name in names:
            if name not in UNITS:
                sys.stderr.write("unknown unit: %s\n" % name)
                sys.exit(2)
            if name not in out:
                out.append(name)
    return out


# --- The controls, in copies ---------------------------------------------------

def token_pattern(text):
    return r"\s+".join(re.escape(token) for token in text.split())


def place(raw, text):
    """The span of TEXT (whitespace-flexible) in RAW; exactly one."""
    found = list(re.finditer(token_pattern(text), raw))
    if len(found) != 1:
        raise ValueError("%d places for the unit text, expected 1" % len(found))
    return found[0].span()


def rewrap(text, lines, indent):
    """The same tokens with other whitespace: runs of spaces, tabs and, where LINES, line breaks."""
    tokens = text.split()
    gaps = [" ", "  ", "\t", " "]
    out = [tokens[0]]
    for i, token in enumerate(tokens[1:]):
        gap = gaps[i % len(gaps)]
        if lines and i % 6 == 5 and not re.match(r"^(?:[-*+#>]|[0-9]+[.)])", token):
            gap = "\n" + indent
        out.append(gap + token)
    return "".join(out)


def one_character(text):
    """TEXT with the first letter of a plain word in its middle upper-cased."""
    middle = len(text) // 2
    match = re.compile(r"(?<![\w`./-])[a-z][a-z]{3,}(?![\w`./-])").search(text, middle)
    if not match:
        raise ValueError("no plain word in the second half of the unit")
    at = match.start()
    return text[:at] + text[at].upper() + text[at + 1:]


def add_check(text):
    """TEXT with an unconditional ./check before its closing period (the AC3 falsifier)."""
    if not text.endswith("."):
        raise ValueError("the unit does not end with a period")
    return text[:-1] + ", then run `./check`."


SECTION = "## v0.13.0 —"  # the heading of the section that holds the adopter paragraph (once in the file)
ABOVE = "## Unreleased"  # the section above it
BELOW = "## v0.12.0 —"  # the section below it
VERDICT = "Neither Codex refresh changes a merge verdict."
MERGES = "With a stale bundle the pull request merges."  # holds no phrase of VERDICT: no word list sees it
STATUS_END = "`activation: unverified`."  # ends the sentence that holds it
CODEX_SENTENCE = ("Codex adopters (`adopt.sh --runtime codex`) should re-run `adopt.sh --runtime codex`: "
                  "until then their managed `AGENTS.md` block is reported stale, because #762")  # v0.11.0 begins one alike
EDITED = " (edited)"

ANCHORS = {  # unit -> (file, text its locator needs, what replaces it in the control)
    "refresh-validation/skill": ("skill", PENDING.CP, "cp-step-removed"),
    "refresh-validation/step4": ("arch", "**Step 4, now:**", "**Step 4 (new):**"),
    "refresh-validation/note3": ("arch", "**Release-note step (3), now:**", "**Release-note step (new):**"),
    "refresh-validation/changelog": ("changelog", PENDING.CP, "cp-step-removed"),
    "adopter-paragraph/v0.13.0": ("changelog", SECTION, "## v0.13.1 —"),  # no section, so no adopter text
}
INDENT = {"skill": "      ", "changelog": "", "arch": ""}


def controls(spec, files):
    failures = []
    units = units_of(spec)
    head = check(files, units)
    if head:
        return ["FAIL: the files are not green before any control: %s" % "; ".join(
            "%s %s" % (name, unit) for name, unit, _ in head)]
    with tempfile.TemporaryDirectory(prefix="pins-977-") as scratch:
        counter = [0]

        def copy(edit_file=None, edit=None, pins_edit=None):
            counter[0] += 1
            copies, edits = {}, {edit_file: edit, "pins": pins_edit}
            for which, path in files.items():
                copies[which] = os.path.join(scratch, "copy%d-%s" % (counter[0], which))
                if edits.get(which):  # an edited file is a copy, the others are links
                    with open(path, encoding="utf-8") as handle:
                        raw = handle.read()
                    with open(copies[which], "w", encoding="utf-8") as handle:
                        handle.write(edits[which](raw))
                else:
                    os.symlink(os.path.abspath(path), copies[which])
            return copies

        def expect(label, copies, want):
            got = [(name, unit) for name, unit, _ in check(copies, units)]
            if got != want:
                failures.append("FAIL: control '%s' gave %s, expected %s" % (label, got or "no error", want))

        def replace_text(text, new):
            def apply(raw):
                start, end = place(raw, text)
                return raw[:start] + new + raw[end:]
            return apply

        def put(anchor, sentence, after):
            """SENTENCE right after or right before ANCHOR (the anchor is in the file once)."""
            def apply(raw):
                start, end = place(raw, anchor)
                if after:
                    return raw[:end] + " " + sentence + raw[end:]
                return raw[:start] + sentence + " " + raw[start:]
            return apply

        def new_paragraph(text, sentence):
            """SENTENCE as a prose paragraph of its own right after the block TEXT."""
            def apply(raw):
                _, end = place(raw, text)
                return raw[:end] + "\n\n" + sentence + raw[end:]
            return apply

        def below_heading(heading, sentence):
            """SENTENCE as a prose paragraph right under the heading line that begins with HEADING."""
            def apply(raw):
                start, _ = place(raw, heading)
                line_end = raw.find("\n", start)
                line_end = len(raw) if line_end < 0 else line_end
                return raw[:line_end] + "\n\n" + sentence + raw[line_end:]
            return apply

        def edit_first_entry(raw):
            """A harmless clause at the end of the first line of the first bullet entry of the section."""
            _, after = place(raw, SECTION)
            found = re.compile(r"^- #[0-9]+.*$", re.M).search(raw, after)
            if not found:
                raise ValueError("the section has no bullet entry")
            return raw[:found.end()] + EDITED + raw[found.end():]

        def edit_entry_before(text):
            """A harmless clause at the end of the line just before the block TEXT, which must be a bullet entry."""
            def apply(raw):
                start, _ = place(raw, text)
                before = raw[:start].rstrip()
                if not before.rsplit("\n\n", 1)[-1].lstrip().startswith("- "):
                    raise ValueError("the block before the unit is no bullet entry")
                return before + EDITED + raw[len(before):]
            return apply

        for unit in units:
            which = LOCATORS[unit][0]
            text = locate(unit, files)
            anchor_file, anchor, lost = ANCHORS[unit]
            try:
                wrapped = rewrap(text, which != "arch", INDENT[which])
                if re.search(r"\n[ \t]*\n", wrapped):
                    raise ValueError("the rewrap made a blank line, which would split the block")
                expect("%s: a whitespace-only rewrap" % unit, copy(which, replace_text(text, wrapped)), [])
                expect("%s: a one-character edit" % unit,
                       copy(which, replace_text(text, one_character(text))), [("pin-mismatch", unit)])
                if unit in VALIDATION:
                    expect("%s: an unconditional ./check added" % unit,
                           copy(which, replace_text(text, add_check(text))), [("pin-mismatch", unit)])
                expect("%s: a locator that finds no unit" % unit,
                       copy(anchor_file, replace_text(anchor, lost)), [("pin-missing", unit)])
                if unit in CODEX:  # the extent has two sides: a claim anywhere inside fails, an edit outside passes
                    inside = [
                        ("at the start of the paragraph", put(text, VERDICT, False)),
                        ("right after the `activation: unverified` sentence", put(STATUS_END, VERDICT, True)),
                        ("at the end of the paragraph", put(text, VERDICT, True)),
                        ("directly before the sentence that begins `Codex adopters (`",
                         put(CODEX_SENTENCE, VERDICT, False)),
                        ("as a new prose paragraph after the paragraph", new_paragraph(text, VERDICT)),
                        ("right after the `activation: unverified` sentence, a sentence that holds no phrase of the verdict one",
                         put(STATUS_END, MERGES, True)),
                    ]
                    for where, edit in inside:
                        expect("%s: a false verdict claim %s" % (unit, where), copy(which, edit), [("pin-mismatch", unit)])
                    expect("%s: the paragraph deleted" % unit, copy(which, replace_text(text, "")), [("pin-missing", unit)])
                    expect("%s: an edit of the first bullet entry" % unit, copy(which, edit_first_entry), [])
                    expect("%s: an edit of the bullet entry before the paragraph" % unit,
                           copy(which, edit_entry_before(text)), [])
                    expect("%s: the verdict sentence in the section above" % unit,
                           copy(which, below_heading(ABOVE, VERDICT)), [])
                    expect("%s: the verdict sentence in the section below" % unit,
                           copy(which, below_heading(BELOW, VERDICT)), [])
            except ValueError as err:
                failures.append("FAIL: a control for %s cannot be placed: %s" % (unit, err))

            def without_row(raw, unit=unit):
                return "".join(line + "\n" for line in raw.split("\n")
                               if line.strip() and not line.startswith(unit + "\t"))

            def edited_hash(raw, unit=unit):
                return "\n".join(line[:-1] + ("1" if line.endswith("0") else "0")
                                 if line.startswith(unit + "\t") else line for line in raw.split("\n"))
            expect("%s: its row deleted" % unit, copy(pins_edit=without_row), [("pin-missing", unit)])
            expect("%s: its hash edited alone" % unit, copy(pins_edit=edited_hash), [("pin-mismatch", unit)])
        extra = "refresh-validation/other"
        expect("an extra row", copy(pins_edit=lambda raw: raw.rstrip("\n") + "\n%s\t%s\n" % (extra, "0" * 64)),
               [("pin-extra", extra)])
        expect("a second row for a unit",
               copy(pins_edit=lambda raw: raw.rstrip("\n") + "\n%s\t%s\n" % (units[0], "0" * 64)),
               [("pin-format", units[0])])
        expect("a TSV with another header", copy(pins_edit=lambda raw: raw.replace("unit\tsha256", "unit\thash", 1)),
               [("pin-format", None)])
    return failures


# --- Command line --------------------------------------------------------------

def parse(argv):
    """(positional arguments, files) from ARGV; the file options override the defaults."""
    rest, files, units = [], {}, "all"
    i = 0
    while i < len(argv):
        arg = argv[i]
        if arg in ("--skill", "--arch", "--changelog", "--pins", "--units"):
            if i + 1 >= len(argv):
                sys.stderr.write(__doc__)
                sys.exit(2)
            if arg == "--units":
                units = argv[i + 1]
            else:
                files[arg[2:]] = argv[i + 1]
            i += 2
        else:
            rest.append(arg)
            i += 1
    return rest, files, units


def main(argv):
    rest, given, spec = parse(argv[1:])
    files = {which: given.get(which, os.path.join(ROOT, default)) for which, default in DEFAULT_FILES.items()}
    command = rest[0] if rest else ""
    if command == "check" and len(rest) == 1:
        errors = check(files, units_of(spec))
        for name, _, detail in errors:
            print("ERROR %s: %s" % (name, detail))
        return 1 if errors else 0
    if command == "unit" and len(rest) == 2 and rest[1] in UNITS:
        text = locate(rest[1], files)
        if text is None:
            sys.stderr.write("the locator of %s finds no unit in %s\n" % (rest[1], files[LOCATORS[rest[1]][0]]))
            return 3
        print(text)
        return 0
    if command == "rows" and len(rest) == 1:
        print("\t".join(HEADER))
        for name in UNITS:
            text = locate(name, files)
            if text is None:
                sys.stderr.write("the locator of %s finds no unit\n" % name)
                return 3
            print("%s\t%s" % (name, digest(text)))
        return 0
    if command == "controls" and len(rest) == 2 and rest[1] in ("validation", "codex"):
        failed = controls(rest[1], files)
        if failed:
            print("\n".join(failed))
        return 1 if failed else 0
    sys.stderr.write(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))

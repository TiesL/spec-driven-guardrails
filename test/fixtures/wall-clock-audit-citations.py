"""Read-only checks on the published Markdown of the #874 audit."""

import re
import sys
from pathlib import Path


ISSUE_COMMENT = "https://github.com/TiesL/spec-driven-guardrails/issues/874#issuecomment-"
VOLUME = "7522047454"
W01_RULING = "7532926278"
COLLECTOR = "7532988741"
RESERVATION = "7528202286"
PIPELINE_LOG = "7521233843"
DECISIONS = {
    "D874-1": "7522413413",
    "D874-2": "7533245123",
    "D874-3": "7543339822",
}
CITATION_LABELS = {
    "Volume ruling": VOLUME,
    "Judgment with raw links": "7532836174",
    "QA W01 pilot judgment": "7532836174",
    "Ownership limit": "7531224436",
    "W01 ruling": W01_RULING,
    "Collector options": COLLECTOR,
    "Collector ruling": COLLECTOR,
    "Reservation procedure": RESERVATION,
    "Cleanup handling": RESERVATION,
    "Replacement eligibility and pilot rules": W01_RULING,
    "Pilot handoff": W01_RULING,
}
RAW_LABELS = (
    "Window log and identity", "Harness identity and checkpoint", "Attempt decision",
    "Window log", "Window state", "Wrapper",
)
REQUIRED_PATHS = (
    "out/harness/<SHA>.g1", "out/harness/<SHA>.g2",
    "qa-pass1-hit-ledger.tsv", "qa-pass1-cases.tsv",
)
OTHER_PATHS = (
    "windows.tsv", "run-a89.sh", "window.jsonl", "window-state.json",
    "night-W01-try1.record", "night-W01.record", "decision.json", "checkpoint.json",
)
MARKER = " (unavailable workspace artifact)"
INLINE = re.compile(
    r'`[^`\n]+`|(?<!!)\[([^\]\n]+)\]\(\s*<?([^\s)>]+)>?(?:\s+"[^"]*")?\s*\)'
)


def published_prose(markdown):
    # Commands, raw TSVs and HTML comments cannot supply a prose citation.
    markdown = re.sub(r"<!--.*?-->", "", markdown, flags=re.S)
    return re.sub(r"^`{3}[^\n]*\n.*?^`{3}[ \t]*$", "\n", markdown, flags=re.M | re.S)


def section(prose, heading):
    header = re.search(rf"^## {re.escape(heading)}[ \t]*$", prose, re.M)
    if not header:
        return ""
    return re.split(r"^## ", prose[header.end():], maxsplit=1, flags=re.M)[0]


def links(prose):
    # A link written inside an inline code span is an example, not a citation.
    return (match for match in INLINE.finditer(prose) if match[2])


def missing_targets(prose, context, *ids):
    urls = {link[2] for link in links(prose) if link[1].strip()}
    return [
        f"{context} needs a Markdown citation to comment {comment_id}"
        for comment_id in ids if ISSUE_COMMENT + comment_id not in urls
    ]


def citation_errors(prose):
    errors = missing_targets(prose, "the audit", *DECISIONS.values())
    errors += missing_targets(section(prose, "Open queue and holds"), "the open queue", VOLUME)
    errors += missing_targets(
        section(prose, "W01 invalid evidence"), "W01 invalid evidence",
        "7532836174", "7531224436", W01_RULING, COLLECTOR,
    )
    errors += missing_targets(
        section(prose, "#970 qualification and measurement protocol"), "the #970 protocol",
        COLLECTOR, RESERVATION, VOLUME, W01_RULING,
    )

    expected = {label.casefold(): target for label, target in {**CITATION_LABELS, **DECISIONS}.items()}
    for link in links(prose):
        label = " ".join(link[1].split()).strip("`*_")
        target = expected.get(label.casefold())
        if target and link[2] != ISSUE_COMMENT + target:
            errors.append(f"{label} points to {link[2]}, expected comment {target}")

    unlinked = INLINE.sub(lambda match: " [linked] " if match[2] else match[0], prose)
    for decision in DECISIONS:
        if re.search(rf"\b{decision}\b", unlinked):
            errors.append(f"{decision} is cited without its decision link")

    # The old citation tails start after a sentence or a middle-dot separator.
    # Match the entire tail label so ordinary prose such as "the wrapper
    # verified cleanup" is outside this check.
    tails = "|".join(re.escape(label) for label in sorted(
        (*CITATION_LABELS, *RAW_LABELS), key=len, reverse=True
    ))
    for match in re.finditer(
        rf"(?:^|[.·]\s*)({tails})(?=\s*(?:[.·]|$))", unlinked, re.M | re.I
    ):
        errors.append(f"bare citation label: {match[1]}")
    return errors


def workspace_errors(prose):
    errors = []
    for path in (*REQUIRED_PATHS, *OTHER_PATHS):
        mention = re.compile(rf"(?<![\w.-]){re.escape(path)}(?![\w.-])`?")
        matches = list(mention.finditer(prose))
        if path in REQUIRED_PATHS and not matches:
            errors.append(f"missing historical artifact citation: {path}")
        if any(not prose.startswith(MARKER, match.end()) for match in matches):
            errors.append(f"{path} lacks its immediately following workspace marker")

    for link in links(prose):
        target = link[2]
        if (
            "://" not in target
            and re.search(r"(?:^|/)(?:out/harness|harness|load-874|pilot)/", target)
        ):
            errors.append(f"workspace-relative link: {target}")
    return errors


def main():
    scenario, report = sys.argv[1:]
    prose = published_prose(Path(report).read_text(encoding="utf-8"))
    if scenario == "S1035":
        errors = citation_errors(prose) + workspace_errors(prose)
    else:
        errors = missing_targets(
            section(prose, "Using the checked inventory"), "the checked inventory follow-up",
            PIPELINE_LOG,
        )
    for error in errors:
        print(f"{scenario}: {error}", file=sys.stderr)
    return bool(errors)


if __name__ == "__main__":
    sys.exit(main())

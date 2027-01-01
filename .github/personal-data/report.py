#!/usr/bin/env python3
"""Report home paths and e-mail addresses on added lines (#748, A144).

    python3 -I .github/personal-data/report.py <base-sha> <head-sha>

Reads the lines added between the merge base of the two commits and the head.
A finding names file, line and kind, never the matched text. A file name that
may hold such text, or that holds "##[", is replaced whole by the id of the
file's new content; "git ls-tree -r <head>" gives the file. Exit 0 after a
complete run, with or without findings. Otherwise exit 2 and "did not run",
with no count. Runs local git only; allow.tsv beside this file is the one list
of allowed forms.
"""

import os
import re
import subprocess
import sys

KINDS = ("home-path", "home-path-encoded", "email")
FORMS = ("email-domain", "email-address", "email-local", "home-name")

HOME_PATH = re.compile(r"(?<![\w.})>-])/(?:Users|home)/(\w(?:[\w.-]*\w)?)")
HOME_ENCODED = re.compile(r"(?<![\w.-])-(?:Users|home)-(\w(?:[\w.]*\w)?)")
EMAIL = re.compile(
    r"(?<![A-Za-z0-9._%+-])([A-Za-z0-9._%+-]+)@((?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,})"
)
COMMIT = re.compile(r"[0-9a-f]{40}|[0-9a-f]{64}")
# Wider than the patterns above on purpose (A144 addendum 1): whatever they can
# match, this matches too. Keep it so when one of them changes. The last form is
# no personal data: the runner may read it as a command (A144 addendum 2).
SUSPECT_PATH = re.compile(
    r"/(?:Users|home)/\w|-(?:Users|home)-\w"
    r"|[A-Za-z0-9._%+-]@(?:[A-Za-z0-9-]+\.)+[A-Za-z]{2,}"
    r"|##\["
)
INDEX = re.compile(rb"index [0-9a-f]+\.\.([0-9a-f]{40}(?:[0-9a-f]{24})?)(?: [0-7]+)?")
HUNK = re.compile(rb"@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")


class DidNotRun(Exception):
    """Carries a fixed reason: never an argument, a path or git's own text."""


def load_allowed(path):
    allowed = {form: set() for form in FORMS}
    try:
        with open(path, encoding="utf-8") as handle:
            rows = handle.read().split("\n")
    except (OSError, ValueError):
        raise DidNotRun("the allow list cannot be read")
    for row in rows:
        if not row.strip() or row.startswith("#"):
            continue
        fields = row.split("\t")
        if len(fields) != 3 or fields[0] not in FORMS or not all(f.strip() for f in fields):
            raise DidNotRun("the allow list is malformed")
        form, value = fields[0], fields[1]
        if form in ("email-domain", "email-address"):
            value = value.lower()
        allowed[form].add(value)
    return allowed


def kinds_in(text, allowed):
    """One kind per match that no row of the list lets through."""
    for kind, pattern in (("home-path", HOME_PATH), ("home-path-encoded", HOME_ENCODED)):
        for match in pattern.finditer(text):
            if match.group(1) not in allowed["home-name"]:
                yield kind
    for match in EMAIL.finditer(text):
        local, domain = match.group(1), match.group(2).lower()
        if (
            local in allowed["email-local"]
            or match.group(0).lower() in allowed["email-address"]
            or any(domain == d or domain.endswith("." + d) for d in allowed["email-domain"])
        ):
            continue
        yield "email"


def git(args, reason="git failed", reason_status=None):
    """Runs local git. Its error text is captured and never shown."""
    done = subprocess.run(["git"] + args, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if done.returncode != 0:
        if reason_status is not None and done.returncode != reason_status:
            reason = "git failed"
        raise DidNotRun(reason)
    return done.stdout


def read_patch(base, head):
    git(["rev-parse", "--git-dir"])
    for commit in (base, head):
        git(["cat-file", "-e", commit + "^{commit}"], "unknown commit")
    fork = git(["merge-base", base, head], "no merge base", 1).decode("ascii").strip()
    # The settings and options keep the user's git configuration out of the format.
    return git(
        [
            "-c", "core.quotePath=true",
            "-c", "diff.suppressBlankEmpty=false",
            "-c", "diff.noprefix=false",
            "-c", "diff.mnemonicPrefix=false",
            "diff", "--no-color", "--no-ext-diff", "--no-textconv", "--no-relative",
            "--find-renames", "-l0", "--unified=0", "--inter-hunk-context=0", "--full-index",
            "--submodule=short", "--src-prefix=a/", "--dst-prefix=b/",
            fork, head, "--",
        ]
    )


def added_lines(patch):
    """Yields (path header, blob id, new line number, text); None for a binary file.

    The hunk's line counts decide what is content, so an added line that looks
    like a diff header is still read as a line.
    """
    old_left = new_left = number = 0
    path, blob, deleted = None, None, False
    for line in patch.split(b"\n"):
        if old_left or new_left:
            marker = line[:1]
            if marker == b"+" and path is not None:
                yield path, blob, number, line[1:].decode("utf-8", "replace")
                number += 1
                new_left -= 1
            elif marker == b"-":
                old_left -= 1
            elif marker == b" ":
                number += 1
                old_left -= 1
                new_left -= 1
            elif marker != b"\\":
                raise DidNotRun("the diff cannot be read")
        elif line.startswith(b"diff --git "):
            path, blob, deleted = None, None, False
        elif line.startswith(b"deleted file mode "):
            deleted = True
        elif line.startswith(b"index "):
            index = INDEX.fullmatch(line)
            blob = index.group(1).decode("ascii") if index else None
        elif line.startswith(b"+++ "):
            path = line[4:].decode("utf-8", "replace")
        elif line.startswith(b"Binary files ") and line.endswith(b" differ"):
            if not deleted:
                yield None
        elif line.startswith(b"@@ "):
            hunk = HUNK.match(line)
            if hunk is None or blob is None:
                raise DidNotRun("the diff cannot be read")
            old_left = int(hunk.group(1) or 1)
            number = int(hunk.group(2))
            new_left = int(hunk.group(3) or 1)
    if old_left or new_left:
        raise DidNotRun("the diff cannot be read")


def shown_path(header, blob):
    """The path as git quotes it, or <masked:blob> for all of a suspect one.

    header is what follows "+++ ": the path behind "b/", in double quotes with
    C escapes when git needs them, and with a tab after a name with a space.
    The allow list is not consulted.
    """
    if header.endswith("\t"):
        header = header[:-1]
    quoted = header.startswith('"')
    printed = header[1:-1][2:] if quoted else header[2:]
    name = printed
    if quoted:
        # The real name too: an escape such as \303 would hide a match.
        name = printed.encode("ascii").decode("unicode_escape")
        name = name.encode("latin-1").decode("utf-8", "replace")
    # The slash lets a home tree at the repository root match.
    if any(SUSPECT_PATH.search("/" + text) for text in (name, printed)):
        return "<masked:%s>" % blob
    return '"%s"' % printed if quoted else printed


def scan(args):
    """Reads the whole range and returns the output lines of a complete run."""
    if len(args) != 2 or not all(COMMIT.fullmatch(arg) for arg in args):
        raise DidNotRun("wrong arguments, expected a base and a head commit id")
    allowed = load_allowed(os.path.join(os.path.dirname(os.path.abspath(__file__)), "allow.tsv"))
    counts = dict.fromkeys(KINDS, 0)
    findings, binary = [], 0
    for entry in added_lines(read_patch(*args)):
        if entry is None:
            binary += 1
            continue
        header, blob, number, text = entry
        for kind in kinds_in(text, allowed):
            counts[kind] += 1
            findings.append(
                "finding file=%s line=%d kind=%s" % (shown_path(header, blob), number, kind)
            )
    totals = " ".join("%s=%d" % (kind, counts[kind]) for kind in KINDS)
    return findings, "done %s binary-files-not-read=%d" % (totals, binary)


def say(line, annotation=None):
    print("personal-data: " + line)
    if annotation and os.environ.get("GITHUB_ACTIONS") == "true":
        print("::%s::personal-data: %s" % (annotation, line))


def main():
    try:
        findings, done = scan(sys.argv[1:])
    except DidNotRun as error:
        say("did not run: " + error.args[0], "warning")
        return 2
    except BaseException:
        # No traceback: it can hold the data.
        say("did not run: unexpected error", "warning")
        return 2
    for finding in findings:
        say(finding)
    say(done, "notice")
    return 0


if __name__ == "__main__":
    sys.exit(main())

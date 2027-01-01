#!/usr/bin/env python3
"""Report-only zizmor trial on this repository's workflow files (A148, #1170).

Call: python3 -I .github/zizmor/trial.py, without arguments, from the repository
root. It works on GitHub's runner only and always exits 0: it blocks nothing. A
run ends in a `done` line with counts, or in `did not run: <reason>` with no
finding and no count.

The pin in pin.tsv is the only place that says what is downloaded. The scanner's
own text is never printed for a real file: it can quote lines of a pull request,
which the runner could read as commands.
"""

import hashlib
import io
import json
import os
import re
import shutil
import subprocess
import tarfile
import tempfile
import time

PREFIX = "zizmor-trial: "
HERE = os.path.dirname(os.path.abspath(__file__))
WORKFLOWS = ".github/workflows"
# Every scan uses a copy at this one path, so that the tool treats a real file
# as it treated the sample.
SCAN_PATH = WORKFLOWS + "/scan.yml"
# One deadline for the download and all calls, inside the step's time limit.
DEADLINE_SECONDS = 240
OPTIONS = ["--offline", "--format=json-v1", "--no-config", "--no-ignores",
           "--strict-collection"]
PIN_KEYS = ("version", "url", "sha256", "member")
# Exit codes with findings; 0 is a scan without any.
FINDING_CODES = (11, 12, 13, 14)
# Exit codes that say a file was not audited.
REFUSED_CODES = (1, 3)
# Texts the tool must refuse, or a file it cannot read could pass as clean.
CONTROLS = (("syntax", b"jobs: [\n"), ("content", b"not-a-workflow: true\n"))
SAMPLE_KIND = "template-injection"


class DidNotRun(Exception):
    """A fixed reason, and the tool's stderr where only our own text was read."""

    def __init__(self, reason, tool_said=None):
        super().__init__(reason)
        self.reason = reason
        self.tool_said = tool_said


def say(line):
    print(line, flush=True)


def shown(path):
    """A path as plain text: no line break, runner command or look-alike field."""
    return re.sub(r"[^A-Za-z0-9._/ -]",
                  lambda match: "\\u{%x}" % ord(match.group()), path)


def cleaned(stderr):
    text = stderr.decode("utf-8", "replace")[:300]
    return re.sub(r"[^A-Za-z0-9 .,_/-]", "?", text)


def read_pin():
    try:
        with open(os.path.join(HERE, "pin.tsv"), encoding="utf-8",
                  newline="") as source:
            rows = source.read().split("\n")
    except (OSError, UnicodeError):
        raise DidNotRun("pin not readable")
    if rows[-1] == "":
        rows.pop()
    pin = {}
    for row in rows:
        cells = row.split("\t")
        if (len(cells) != 2 or cells[0] not in PIN_KEYS or cells[0] in pin
                or not cells[1]):
            raise DidNotRun("pin is not well formed")
        pin[cells[0]] = cells[1]
    if (len(pin) != len(PIN_KEYS)
            or not re.fullmatch(r"[0-9a-fA-F]{64}", pin["sha256"])
            or not re.fullmatch(r"[A-Za-z0-9._+-]+", pin["version"])):
        raise DidNotRun("pin is not well formed")
    return pin


def child(command, cwd, home, deadline):
    """Runs one program with PATH and the given HOME only, inside the deadline."""
    left = deadline - time.monotonic()
    if left <= 0:
        raise DidNotRun("deadline passed")
    env = {"PATH": os.environ.get("PATH", os.defpath), "HOME": home}
    try:
        return subprocess.run(command, cwd=cwd, env=env,
                              stdin=subprocess.DEVNULL, capture_output=True,
                              timeout=left)
    except subprocess.TimeoutExpired:
        raise DidNotRun("deadline passed")


def install(pin, scratch, deadline):
    """Fetches the pinned archive, checks its hash, writes out the one member."""
    archive_path = os.path.join(scratch, "archive")
    command = ["curl", "-fsSL", "--proto", "=https,file", "--proto-redir",
               "=https", "-o", archive_path, "--", pin["url"]]
    try:
        got = child(command, scratch, scratch, deadline)
    except OSError:
        raise DidNotRun("download failed")
    if got.returncode != 0:
        raise DidNotRun("download failed exit=%d" % got.returncode)
    with open(archive_path, "rb") as source:
        data = source.read()
    if hashlib.sha256(data).hexdigest() != pin["sha256"].lower():
        raise DidNotRun("hash does not match the pin")
    # Only from here on are the bytes opened, and these are the bytes hashed.
    try:
        with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as archive:
            member = archive.getmember(pin["member"])
            if not member.isfile():
                raise DidNotRun("the program in the archive is not a file")
            content = archive.extractfile(member).read()
    except KeyError:
        raise DidNotRun("the program is not in the archive")
    except (tarfile.TarError, OSError, EOFError):
        raise DidNotRun("archive not readable")
    # The path is ours, never a name from the archive.
    program = os.path.join(scratch, "zizmor")
    with open(program, "wb") as target:
        target.write(content)
    os.chmod(program, 0o700)
    return program


def scan(program, data, scratch, deadline):
    """One call on an unchanged copy of `data`, alone in a directory of its own."""
    call = tempfile.mkdtemp(dir=scratch)
    work = os.path.join(call, "work")
    home = os.path.join(call, "home")
    os.makedirs(os.path.join(work, WORKFLOWS))
    os.mkdir(home)
    with open(os.path.join(work, SCAN_PATH), "wb") as target:
        target.write(data)
    try:
        return child([program] + OPTIONS + [SCAN_PATH], work, home, deadline)
    except OSError:
        raise DidNotRun("program did not start")


def findings_of(done):
    """The findings of a complete scan as (kind, severity, lines), else None.

    The exit code and the output must agree and every entry must have the
    expected shape. None is never read as "no findings".
    """
    try:
        entries = json.loads(done.stdout.decode("utf-8"))
        if not isinstance(entries, list):
            return None
        clean = done.returncode == 0 and not entries
        found = done.returncode in FINDING_CODES and bool(entries)
        if not (clean or found):
            return None
        result = []
        for entry in entries:
            kind = entry["ident"]
            severity = entry["determinations"]["severity"]
            # json-v1 counts lines from 0.
            rows = [location["concrete"]["location"]["start_point"]["row"]
                    for location in entry["locations"]]
            if not (re.fullmatch(r"[A-Za-z0-9-]+", kind)
                    and re.fullmatch(r"[A-Za-z]+", severity)
                    and rows
                    and all(type(row) is int and row >= 0 for row in rows)):
                return None
            result.append((kind, severity, sorted({row + 1 for row in rows})))
    except (ValueError, KeyError, TypeError, RecursionError):
        return None
    return result


def workflow_paths():
    """Every .yml and .yaml file directly in the workflows directory."""
    try:
        names = os.listdir(WORKFLOWS)
    except OSError:
        names = []
    paths = [WORKFLOWS + "/" + name for name in sorted(names)
             if name.endswith((".yml", ".yaml"))]
    paths = [path for path in paths
             if os.path.islink(path) or not os.path.isdir(path)]
    if not paths:
        raise DidNotRun("no workflow file")
    return paths


def check_sample(program, scratch, deadline):
    """The planted finding must be reported on its line, the sample's last."""
    with open(os.path.join(HERE, "sample.yml"), "rb") as source:
        sample = source.read()
    last = len(sample.splitlines())
    done = scan(program, sample, scratch, deadline)
    found = findings_of(done)
    if found is None:
        raise DidNotRun("sample scan exit=%d" % done.returncode, done.stderr)
    if not any(kind == SAMPLE_KIND and lines[-1] == last
               for kind, _, lines in found):
        raise DidNotRun("sample not found", done.stderr)
    say("%ssample ok kind=%s line=%d" % (PREFIX, SAMPLE_KIND, last))


def check_controls(program, scratch, deadline):
    for name, data in CONTROLS:
        done = scan(program, data, scratch, deadline)
        if done.returncode not in REFUSED_CODES:
            raise DidNotRun("control %s not refused exit=%d"
                            % (name, done.returncode), done.stderr)


def run(scratch, started):
    """Returns the finding lines and the done line of a complete run."""
    deadline = started + DEADLINE_SECONDS
    pin = read_pin()
    program = install(pin, scratch, deadline)
    # The sample comes first: a program that does not start also "refuses".
    check_sample(program, scratch, deadline)
    check_controls(program, scratch, deadline)
    paths = workflow_paths()
    report = []
    for path in paths:
        if os.path.islink(path) or not os.path.isfile(path):
            raise DidNotRun("not a regular file file=%s" % shown(path))
        with open(path, "rb") as source:
            data = source.read()
        done = scan(program, data, scratch, deadline)
        found = findings_of(done)
        if found is None:
            raise DidNotRun("scan failed file=%s exit=%d"
                            % (shown(path), done.returncode))
        for kind, severity, lines in found:
            report.append("%sfinding file=%s line=%s kind=%s severity=%s"
                          % (PREFIX, shown(path),
                             ",".join(str(line) for line in lines),
                             kind, severity))
    summary = "%sdone version=%s files=%d findings=%d seconds=%d" % (
        PREFIX, pin["version"], len(paths), len(report),
        time.monotonic() - started)
    return report, summary


def stopped(reason):
    line = PREFIX + "did not run: " + reason
    say(line)
    say("::warning::" + line)


def main():
    started = time.monotonic()
    try:
        # Before anything is read or started: a local call downloads nothing.
        if os.environ.get("GITHUB_ACTIONS") != "true":
            raise DidNotRun("not on GitHub Actions")
        scratch = tempfile.mkdtemp()
        try:
            report, summary = run(scratch, started)
        finally:
            shutil.rmtree(scratch, ignore_errors=True)
    except DidNotRun as stop:
        if stop.tool_said is not None:
            say(PREFIX + "tool said: " + cleaned(stop.tool_said))
        stopped(stop.reason)
    except Exception as error:  # Report-only: never a traceback, never red.
        stopped("unexpected error %s" % type(error).__name__)
    else:
        # Held back until every file is scanned: never beside "did not run".
        for line in report:
            say(line)
        say(summary)
        say("::notice::" + summary)


if __name__ == "__main__":
    main()

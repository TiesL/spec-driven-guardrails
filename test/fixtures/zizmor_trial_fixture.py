"""Lab for S1356-S1358 (#1170; A148 and addendum 1).

No real scanner and no network: the scratch pin points with file:// at an
archive that holds a stand-in program written here. The stand-in scans
nothing. It knows a call by the content of the file it gets and answers from a
table. Every problem is printed as one line; the case turns each into a fail.
"""
import hashlib
import io
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tarfile
import time

PREFIX = "zizmor-trial: "
DNR = PREFIX + "did not run: "
SAID = PREFIX + "tool said: "
SCAN_PATH = ".github/workflows/scan.yml"
OPTIONS = ["--offline", "--format=json-v1", "--no-config", "--no-ignores",
           "--strict-collection"]
VERSION = "v9.9.9"
KEYS = ["version", "url", "sha256", "member"]
TITLE = "github.event.issue.title"
# Variables the caller holds and the scanner must not get.
PLANTED = ["GH_TOKEN", "GITHUB_TOKEN", "ZIZMOR_GITHUB_TOKEN",
           "ACTIONS_RUNTIME_TOKEN", "ZIZMOR_OFFLINE", "ZZQA_PLANTED"]
# What a scanner started with PATH and HOME alone may see: the two names asked
# for, and the two that the interpreter or macOS adds to the stand-in itself.
ENV_ALLOWED = {"PATH", "HOME", "LC_CTYPE", "__CF_USER_TEXT_ENCODING"}
# Used by the self-check alone, while the committed sample does not exist.
SPARE_SAMPLE = ("on: issues\npermissions: {}\njobs:\n  a:\n"
                "    runs-on: ubuntu-latest\n    steps:\n"
                "      - run: echo \"${{ " + TITLE + " }}\"\n")

STANDIN = r'''#!__PYTHON__ -I
# Stand-in for the scanner, written by the test (#1170). It scans nothing.
import json, os, re, sys, time
with open(__CONFIG__) as f:
    cfg = json.load(f)
here = os.path.dirname(os.path.abspath(sys.argv[0]))
cwd = os.getcwd()
files = sorted(os.path.relpath(os.path.join(d, n), cwd)
               for d, _, names in os.walk(cwd) for n in names)
try:
    with open(os.path.join(".github", "workflows", "scan.yml"), "rb") as f:
        data = f.read().decode("latin-1")
except OSError:
    data = None
title = 0
kind = "other"
if data is None:
    kind = "unreadable"
elif data == cfg["sample"]:
    kind = "sample"
    rows = [i for i, l in enumerate(data.split("\n"))
            if "github.event.issue.title" in l]
    title = rows[-1] if rows else 0
elif data.strip() == "jobs: [":
    kind = "syntax"
elif data.strip() == "not-a-workflow: true":
    kind = "content"
else:
    m = re.search(r"# standin-key: ([A-Za-z0-9_]+)", data)
    if m:
        kind = m.group(1)
with open(cfg["log"], "a") as f:
    f.write(json.dumps({
        "kind": kind, "argv": sys.argv[1:], "env": dict(os.environ),
        "cwd": os.path.realpath(cwd), "files": files, "data": data,
        "pid": os.getpid(), "beside": sorted(os.listdir(here)),
        "above": os.path.exists(os.path.join(here, "..", "zzqa-escape")),
    }) + "\n")
answer = cfg["responses"].get(kind, cfg["defaults"].get(kind, cfg["defaults"]["other"]))
time.sleep(answer.get("sleep", cfg["sleep"]))
sys.stderr.write(answer.get("stderr", ""))

def line_row(row):
    if isinstance(row, str):
        return title + int(row[len("title"):] or 0)
    return row

if "stdout" in answer:
    sys.stdout.write(answer["stdout"])
else:
    sys.stdout.write(json.dumps([{
        "ident": f["ident"],
        "desc": "zzqa-tool-text ::error::zzqa-tool-text",
        "determinations": {"severity": f["severity"], "confidence": "High"},
        "locations": [{
            "symbolic": {"key": {"Local": {"verbatim_path": ".github/workflows/scan.yml"}}},
            "concrete": {"location": {"start_point": {"row": line_row(r), "column": 4}}},
        } for r in f["rows"]],
    } for f in answer["findings"]]))
sys.stdout.flush()
sys.exit(answer.get("exit", 0))
'''


def found(ident="template-injection", severity="High", rows=(0,)):
    return {"ident": ident, "severity": severity, "rows": list(rows)}


def answer(exit_code=0, findings=None, stdout=None, stderr=None, sleep=None):
    result = {"exit": exit_code}
    if findings is not None:
        result["findings"] = findings
    else:
        result["stdout"] = "" if stdout is None else stdout
    if stderr is not None:
        result["stderr"] = stderr
    if sleep is not None:
        result["sleep"] = sleep
    return result


DEFAULTS = {
    "sample": answer(14, [found(rows=[0, "title"])]),
    "syntax": answer(1),
    "content": answer(3),
    "other": answer(0, stdout="[]"),
}


def workflow(key):
    return "# standin-key: %s\nname: %s\non: [push]\njobs: {}\n" % (key, key)


def write(path, content):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if isinstance(content, str):
        content = content.encode("utf-8")
    with open(path, "wb") as f:
        f.write(content)


def read(path):
    with open(path, "rb") as f:
        return f.read()


class Result:
    def __init__(self, code, out, err, calls, curl, seconds):
        self.code, self.out, self.err = code, out, err
        self.lines = out.splitlines()
        self.calls, self.curl, self.seconds = calls, curl, seconds

    def real_calls(self):
        return [c for c in self.calls
                if c["kind"] not in ("sample", "syntax", "content")]


class Lab:
    def __init__(self, label, root, sandbox):
        self.label, self.root, self.sandbox = label, root, sandbox
        self.count = 0
        self.module = os.path.join(root, ".github", "zizmor")

    def bad(self, what, message):
        print("%s %s — %s" % (self.label, what, message))
        sys.stdout.flush()

    def require(self, *names):
        missing = [n for n in names
                   if not os.path.isfile(os.path.join(self.module, n))]
        if missing:
            print("%s — does not exist: %s" % (
                self.label, ", ".join(".github/zizmor/" + n for n in missing)))
            sys.exit(0)

    def sample(self):
        path = os.path.join(self.module, "sample.yml")
        if os.path.isfile(path):
            return read(path)
        return SPARE_SAMPLE.encode()

    def sample_line(self):
        rows = [i for i, l in enumerate(self.sample().split(b"\n"))
                if TITLE.encode() in l]
        return (rows[-1] if rows else 0) + 1

    def tree(self, **options):
        self.count += 1
        return Tree(self, os.path.join(self.sandbox, "t%d" % self.count), **options)

    # --- The harness proves itself, with or without trial.py -----------------
    def selfcheck(self):
        tree = self.tree(files={"a.yml": workflow("a")})
        fetched = os.path.join(tree.base, "fetched")
        got = subprocess.run([os.path.join(tree.bin, "curl"), "-fsS", "-o", fetched,
                              tree.pin["url"]], capture_output=True, timeout=30)
        if got.returncode != 0 or read(fetched) != read(tree.archive):
            self.bad("harness", "curl does not fetch a file:// URL: %r" % got.stderr)
        with tarfile.open(tree.archive) as archive:
            program = archive.extractfile("zizmor").read()
        path = os.path.join(tree.base, "unpacked", "zizmor")
        write(path, program)
        os.chmod(path, 0o755)
        expected = (("sample", self.sample(), 14), ("syntax", b"jobs: [\n", 1),
                    ("content", b"not-a-workflow: true\n", 3),
                    ("a", workflow("a").encode(), 0))
        for kind, data, code in expected:
            cwd = os.path.join(tree.base, "self-" + kind)
            write(os.path.join(cwd, SCAN_PATH), data)
            run = subprocess.run([path] + OPTIONS + [SCAN_PATH], cwd=cwd,
                                 env={"PATH": os.environ.get("PATH", ""), "HOME": tree.home},
                                 capture_output=True, timeout=30)
            calls = tree.calls()
            if run.returncode != code or not calls or calls[-1]["kind"] != kind:
                self.bad("harness", "stand-in on %s: exit %d, %r" % (kind, run.returncode, run.stderr))
                continue
            extra = sorted(set(calls[-1]["env"]) - ENV_ALLOWED)
            if extra:
                self.bad("harness", "the stand-in adds to its own environment: %r" % extra)
            if kind == "sample":
                rows = [l["concrete"]["location"]["start_point"]["row"]
                        for l in json.loads(run.stdout)[0]["locations"]]
                if max(rows) + 1 != self.sample_line():
                    self.bad("harness", "stand-in sample rows %r" % rows)
            if kind == "a" and run.stdout != b"[]":
                self.bad("harness", "stand-in clean output %r" % run.stdout)

    # --- Assertions ----------------------------------------------------------
    def did_not_run(self, what, r, reason=None, tool_said=None, sample_ok=None,
                    annotated=True):
        if r.code != 0:
            self.bad(what, "exit %r, expected 0; stderr %r" % (r.code, r.err[-300:]))
        hits = [l for l in r.lines if l.startswith(DNR)]
        if len(hits) != 1:
            self.bad(what, "expected one did-not-run line, got %r" % r.out[:600])
            return
        line = hits[0]
        if not line[len(DNR):].strip():
            self.bad(what, "did not run without a reason")
        if reason is not None and line != DNR + reason:
            self.bad(what, "expected %r, got %r" % (DNR + reason, line))
        tail = [line, "::warning::" + line]
        if r.lines[-2:] == tail:
            before = r.lines[:-2]
        elif not annotated and r.lines[-1:] == [line]:
            before = r.lines[:-1]
        else:
            self.bad(what, "does not end with the line and its ::warning::, got %r" % r.out[:600])
            return
        for other in before:
            if not other.startswith((PREFIX + "sample ok ", SAID)):
                self.bad(what, "a line beside did-not-run: %r" % other)
        said = [l for l in r.lines if l.startswith(SAID)]
        if tool_said is True and (len(said) != 1 or before[-1:] != said):
            self.bad(what, "no single 'tool said' line directly before did-not-run: %r" % r.out[:600])
        if tool_said is False and said:
            self.bad(what, "the tool's text is printed: %r" % said[0])
        if sample_ok is False and any(l.startswith(PREFIX + "sample ok") for l in r.lines):
            self.bad(what, "says sample ok")
        if "Traceback" in r.err:
            self.bad(what, "a traceback: %r" % r.err[-300:])

    def done(self, what, r, files, findings):
        """findings: (file, line text, kind, severity). Returns seconds or None."""
        if r.code != 0:
            self.bad(what, "exit %r, expected 0; stderr %r" % (r.code, r.err[-300:]))
        first = "%ssample ok kind=template-injection line=%d" % (PREFIX, self.sample_line())
        if len(r.lines) < 3 or r.lines[0] != first:
            self.bad(what, "no complete run starting with %r, got %r" % (first, r.out[:600]))
            return None
        printed = []
        for line in r.lines[1:-2]:
            m = re.fullmatch(PREFIX + r"finding file=(.*) line=([0-9,]+) "
                             r"kind=([A-Za-z0-9-]+) severity=([A-Za-z]+)", line)
            if not m:
                self.bad(what, "not a finding line: %r" % line)
                continue
            printed.append((m.group(1), m.group(2), m.group(3), m.group(4).lower()))
        expected = [(f, l, k, s.lower()) for f, l, k, s in findings]
        if sorted(printed) != sorted(expected):
            self.bad(what, "findings differ; expected %r got %r" % (sorted(expected), sorted(printed)))
        m = re.fullmatch(PREFIX + r"done version=(\S+) files=([0-9]+) findings=([0-9]+) "
                         r"seconds=([0-9]+)", r.lines[-2])
        if not m:
            self.bad(what, "no done line before the annotation: %r" % r.out[:600])
            return None
        if (m.group(1), int(m.group(2)), int(m.group(3))) != (VERSION, files, len(findings)):
            self.bad(what, "expected version=%s files=%d findings=%d, got %r"
                     % (VERSION, files, len(findings), r.lines[-2]))
        if r.lines[-1] != "::notice::" + r.lines[-2]:
            self.bad(what, "the last line is not the ::notice:: of the done line: %r" % r.lines[-1])
        return int(m.group(4))


class Tree:
    def __init__(self, lab, base, files=None, responses=None, members=None,
                 sleep=0, curl_sleep=0):
        self.lab, self.base = lab, base
        self.repo = os.path.join(base, "repo")
        self.module = os.path.join(self.repo, ".github", "zizmor")
        self.home = os.path.join(base, "home")
        self.tmp = os.path.join(base, "tmp")
        self.bin = os.path.join(base, "bin")
        self.log = os.path.join(base, "calls.jsonl")
        self.curl_log = os.path.join(base, "curl.log")
        self.archive = os.path.join(base, VERSION, "scanner.tar.gz")
        self.pin_path = os.path.join(self.module, "pin.tsv")
        for path in (self.module, self.home, self.tmp, self.bin, os.path.dirname(self.archive)):
            os.makedirs(path, exist_ok=True)
        for name in ("trial.py", "sample.yml"):
            source = os.path.join(lab.module, name)
            if os.path.isfile(source):
                shutil.copyfile(source, os.path.join(self.module, name))
        if files is not None:
            directory = os.path.join(self.repo, ".github", "workflows")
            os.makedirs(directory, exist_ok=True)
            for name, content in files.items():
                write(os.path.join(directory, name), content)
        config = os.path.join(base, "standin.json")
        write(config, json.dumps({
            "sample": lab.sample().decode("latin-1"), "log": self.log,
            "responses": responses or {}, "defaults": DEFAULTS, "sleep": sleep}))
        self.program = STANDIN.replace("__PYTHON__", sys.executable).replace(
            "__CONFIG__", repr(config))
        self.pack(members if members is not None else [("zizmor", self.program)])
        self.pin = {"version": VERSION, "url": "file://" + self.archive,
                    "sha256": hashlib.sha256(read(self.archive)).hexdigest(),
                    "member": "zizmor"}
        self.write_pin()
        shim = os.path.join(self.bin, "curl")
        write(shim, "#!/bin/sh\nprintf '%%s\\n' \"$*\" >> '%s'\nsleep %d\nexec '%s' \"$@\"\n"
              % (self.curl_log, curl_sleep, shutil.which("curl")))
        os.chmod(shim, 0o755)

    def pack(self, members):
        with tarfile.open(self.archive, "w:gz") as archive:
            for name, content in members:
                if isinstance(content, str):
                    content = content.encode("utf-8")
                info = tarfile.TarInfo(name)
                info.size, info.mode = len(content), 0o755
                archive.addfile(info, io.BytesIO(content))

    def write_pin(self, text=None):
        if text is None:
            text = "".join("%s\t%s\n" % (k, self.pin[k]) for k in KEYS)
        write(self.pin_path, text)

    def deadline(self, what, seconds):
        """Changes the 240 second deadline in this scratch copy only."""
        path = os.path.join(self.module, "trial.py")
        if not os.path.isfile(path):
            self.lab.bad(what, "there is no trial.py to copy")
            return
        text, changed = re.subn(r"\b240\b", str(seconds), read(path).decode("utf-8"))
        if not changed:
            self.lab.bad(what, "trial.py does not hold the deadline as the number 240")
        write(path, text)

    def calls(self):
        if not os.path.isfile(self.log):
            return []
        return [json.loads(l) for l in read(self.log).decode("utf-8").split("\n") if l]

    def run(self, actions="true", timeout=90):
        env = {"PATH": self.bin + os.pathsep + os.environ.get("PATH", ""),
               "HOME": self.home, "TMPDIR": self.tmp}
        for name in PLANTED:
            env[name] = "zzqa-planted-value"
        if actions is not None:
            env["GITHUB_ACTIONS"] = actions
        for path in (self.log, self.curl_log):
            if os.path.exists(path):
                os.remove(path)
        out, err = os.path.join(self.base, "out"), os.path.join(self.base, "err")
        started = time.time()
        # Files, not pipes: a stand-in that outlives the script cannot block us.
        with open(out, "wb") as stdout, open(err, "wb") as stderr:
            try:
                code = subprocess.run(
                    [sys.executable, "-I", ".github/zizmor/trial.py"], cwd=self.repo,
                    env=env, stdin=subprocess.DEVNULL, stdout=stdout, stderr=stderr,
                    timeout=timeout).returncode
            except subprocess.TimeoutExpired:
                code = "still running after %d s" % timeout
        seconds = time.time() - started
        calls = self.calls()
        self.reap(calls)
        curl = []
        if os.path.isfile(self.curl_log):
            curl = read(self.curl_log).decode("utf-8", "replace").splitlines()
        return Result(code, read(out).decode("utf-8", "replace"),
                      read(err).decode("utf-8", "replace"), calls, curl, seconds)

    def reap(self, calls):
        """Stops, by its own id, a stand-in that the script left running."""
        for pid in [c["pid"] for c in calls]:
            for _ in range(20):
                # An id that now belongs to some other program is not ours.
                shown = subprocess.run(["ps", "-o", "command=", "-p", str(pid)],
                                       capture_output=True, text=True).stdout
                if os.path.basename(self.lab.sandbox) not in shown and "zizmor" not in shown:
                    break
                time.sleep(0.1)
            else:
                self.lab.bad("process", "a started program was left running")
                try:
                    os.kill(pid, signal.SIGKILL)
                except OSError:
                    pass

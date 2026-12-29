"""Lab for S1372-S1379 (#1171; A152 with addenda 1 and 2).

No real tool, no real pip and no network. `python3` and `sudo` on PATH are
stand-ins written here. The python3 stand-in makes an "environment" whose
Python is the same stand-in; it answers as venv, pip, the launcher's control
or the tool. The tool stand-in has one rule: a line that holds ".invalid" is a
finding of kind ZZ1. It decides about the made-up package by reading the
archives at SKILLSPECTOR_OSV_DB_PATH. trial.py runs under a guard that ends it
when it opens a connection or starts a program that is no stand-in.

Every problem is printed as one line; the case turns each into a fail.
"""
import concurrent.futures
import hashlib
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import threading
import time
import zipfile

PREFIX = "skillspector-trial: "
STATEMENT = ("packages are NOT checked against a real vulnerability database; "
             "a package without a finding is not shown to be safe")
OLD_STATEMENT = "packages are NOT checked for real vulnerabilities"
FIRST = PREFIX + STATEMENT
END = "; " + STATEMENT
DNR = PREFIX + "did not run: "
SAID = PREFIX + "tool said: "
MODULE = ".github/skillspector/"
FILES = ("trial.py", "launch.py", "pin.txt", "snapshot.json", "snapshot.sha256")
PACKAGE = "sdg-made-up-package"
VERSION = "9.9.9"
TOOL_TEXT = "zzqa-tool-text"
SETTING = "SKILLSPECTOR_OSV_DB_PATH"
AC = "analysis_completeness"
TYPES = ["type:json", "type:md", "type:none", "type:py", "type:sh", "type:tsv"]
SAMPLES = ["gate", "without"] + TYPES + ["package:1.0.0", "package:1.0.1"]
# Variables the caller holds and no child may get.
PLANTED = ["GH_TOKEN", "GITHUB_TOKEN", "ACTIONS_RUNTIME_TOKEN", "OPENAI_API_KEY",
           "ANTHROPIC_API_KEY", "PIP_INDEX_URL", "PYTHONPATH", "ZZQA_PLANTED"]
# Added to a stand-in's own environment by the interpreter or macOS.
ENV_NOISE = {"LC_CTYPE", "__CF_USER_TEXT_ENCODING"}
PIP = ["install", "--require-hashes", "--only-binary", ":all:", "--no-cache-dir",
       "--no-input", "--disable-pip-version-check", "--index-url",
       "https://pypi.org/simple", "-r"]
PIN = ("# scratch pin written by the test\n"
       "skillspector==%s --hash=sha256:%s\n"
       "zzqa-other==1.2.3 --hash=sha256:%s\n" % (VERSION, "0" * 63 + "a", "0" * 63 + "b"))

STANDIN = r'''#!__PYTHON__ -ISB
# Stand-in for python3, pip, the launcher and the tool, written by the test
# (#1171). It installs and scans nothing.
import json, os, re, shutil, sys, time, zipfile
with open(__CONFIG__) as f:
    cfg = json.load(f)
me, args = os.path.abspath(sys.argv[0]), sys.argv[1:]
answers = cfg["answers"]


def log(role, **row):
    try:
        with open(cfg["out"], encoding="utf-8", errors="replace") as f:
            seen = f.read()
    except OSError:
        seen = ""
    row.update(role=role, program=me, argv=args, env=dict(os.environ),
               pid=os.getpid(), ppid=os.getppid(), seen=seen)
    with open(cfg["log"], "a") as f:
        f.write(json.dumps(row) + "\n")


def give(answer):
    time.sleep(answer.get("sleep", 0))
    sys.stderr.write(answer.get("stderr", ""))
    sys.stdout.write(answer.get("stdout", ""))
    sys.stdout.flush()
    sys.stderr.flush()
    sys.exit(answer.get("exit", 0))


def attempt(launcher, event):
    """The real launcher, over a module that only raises the audit event."""
    env = {"PATH": os.environ.get("PATH", ""), "PYTHONPATH": cfg["attempt"],
           "ZZQA_EVENT": event}
    os.execve(sys.executable, [sys.executable, "-B", launcher, "scan", ".",
                               "--no-llm", "--format", "json"], env)


def number(text):
    return [int(p) for p in text.split(".")]


def scan(launcher, rest):
    directory = [a for a in rest[1:] if not a.startswith("-") and a != "json"][0]
    files = {}
    for where, _, names in os.walk(directory):
        for name in names:
            path = os.path.join(where, name)
            with open(path, "rb") as f:
                files[os.path.relpath(path, directory)] = f.read().decode("latin-1")
    main = files.get("SKILL.md", "")
    others = sorted(set(files) - {"SKILL.md"})
    found = re.search(r"standin-key: ([A-Za-z0-9_-]+)", main)
    wanted = []
    if found:
        key = "skill:" + found.group(1)
    elif "requirements.txt" in files or "package.json" in files:
        for line in files.get("requirements.txt", "").splitlines():
            m = re.match(r"\s*([A-Za-z0-9._-]+)==([0-9.]+)\s*$", line)
            if m:
                wanted.append(("PyPI", "requirements.txt") + m.groups())
        depends = json.loads(files.get("package.json", "{}")).get("dependencies", {})
        wanted += [("npm", "package.json", n, v) for n, v in depends.items()]
        key = "package:" + "+".join(sorted(set(w[3] for w in wanted)))
    elif others:
        key = "type:" + "+".join(os.path.splitext(o)[1].lstrip(".") or "none" for o in others)
    else:
        key = "gate" if ".invalid" in main else "without"

    archives = {}
    for ecosystem in ("PyPI", "npm"):
        path = os.path.join(os.environ.get("SKILLSPECTOR_OSV_DB_PATH", "/zzqa-none"),
                            ecosystem, "all.zip")
        try:
            with zipfile.ZipFile(path) as z:
                members = {n: json.loads(z.read(n)) for n in z.namelist()}
            stat = os.stat(path)
            archives[ecosystem] = {"members": members, "stamp": [
                stat.st_mtime_ns, stat.st_ino, stat.st_size]}
        except (OSError, ValueError, zipfile.BadZipFile):
            pass
    log("scan", key=key, rest=rest, directory=os.path.realpath(directory), files=files,
        archives=archives)

    answer = answers.get(key, {})
    if "attempt" in answer:
        attempt(launcher, answer["attempt"])
    if "stdout" in answer:
        give(answer)

    text = "zzqa-tool-text ::error::osv advisory, a vulnerability"
    issues = []

    def issue(kind, path, line):
        place = {"file": path, "start_line": line, "end_line": line}
        issues.append({"id": kind, "finding_id": "zzqa-%d" % len(issues), "category": text,
                       "pattern": text, "severity": "HIGH", "finding": text,
                       "explanation": text, "location": dict(place), "occurrences": [place]})

    for path in sorted(files):
        for n, line in enumerate(files[path].split("\n"), 1):
            if ".invalid" in line:
                issue("ZZ1", path, n)
    complete = True
    for ecosystem, path, name, version in wanted:
        if cfg["package_kinds"] is not None:
            for kind in cfg["package_kinds"].get(ecosystem, {}).get(version, []):
                issue(kind, path, 1)
            continue
        if ecosystem not in archives:
            complete = False
            continue
        for record in archives[ecosystem]["members"].values():
            affected = record["affected"][0]
            limits = {}
            for event in affected["ranges"][0]["events"]:
                limits.update(event)
            if affected["package"] == {"ecosystem": ecosystem, "name": name} and \
                    number(limits["introduced"]) <= number(version) < number(limits["fixed"]):
                issue("SC4", path, 1)

    report = {
        "execution_successful": True, "issues": issues,
        "components": [{"path": p, "type": "text", "lines": len(files[p].splitlines()),
                        "executable": False, "size_bytes": len(files[p])} for p in sorted(files)],
        "suppressed_count": 0, "suppressed": [], "metadata": {"osv_lookup": {"source": text}},
        "analysis_completeness": {
            "status": "complete" if complete else "partial", "is_complete": complete,
            "partially_inspected_files": 0, "entirely_uninspected_files": 0,
            "limitations": [], "ledger_exceptions": [], "scope_exclusions": []}}

    def at(node, step):
        if isinstance(node, list) and not isinstance(step, int):
            return [i for i, item in enumerate(node) if item.get("path") == step][0]
        return step

    for change in answer.get("patch", []):
        node = report
        for step in change[1][:-1]:
            node = node[at(node, step)]
        last = at(node, change[1][-1])
        if change[0] == "set":
            node[last] = change[2]
        elif change[0] == "add":
            node[last] += change[2]
        else:
            del node[last]
    give({"stdout": json.dumps(report) + "\n", "sleep": answer.get("sleep", 0),
          "stderr": answer.get("stderr", text + "\n"),
          "exit": answer.get("exit", 1 if issues else 0)})


def main():
    names = [os.path.basename(a) for a in args]
    if "launch.py" in names:
        at = names.index("launch.py")
        launcher, rest = os.path.abspath(args[at]), args[at + 1:]
        if rest == ["--control"]:
            log("control")
            if "control" in answers:
                give(answers["control"])
            print("closed", flush=True)
            attempt(launcher, "socket.connect")
        scan(launcher, rest)
    module = args[args.index("-m") + 1] if "-m" in args[:-1] else ""
    if module == "venv":
        log("venv")
        answer = answers.get("venv", {})
        if not answer.get("exit"):
            where = os.path.join(args[-1], "bin")
            os.makedirs(where)
            for name in ("python", "python3", "pip", "pip3"):
                shutil.copyfile(me, os.path.join(where, name))
                os.chmod(os.path.join(where, name), 0o755)
        give(answer)
    if module == "pip" or os.path.basename(me).startswith("pip"):
        rest = args[args.index("pip") + 1:] if module == "pip" else args
        pin = None
        if "-r" in rest[:-1]:
            with open(rest[rest.index("-r") + 1]) as f:
                pin = f.read()
        log("pip", rest=rest, pin=pin)
        give(answers.get("pip", {"stdout": "zzqa-tool-text installed\n"}))
    log("other")


try:
    main()
except Exception as error:
    log("standin-error", error=repr(error))
    sys.exit(70)
'''

SUDO = r'''#!__PYTHON__ -ISB
# Stand-in for sudo, written by the test (#1171). It reads the chain unshare,
# setpriv, timeout, env and starts the program at its end with the environment
# and the time limit the chain gives. It gains no rights.
import json, os, subprocess, sys
with open(__CONFIG__) as f:
    cfg = json.load(f)
args = sys.argv[1:]
names = [os.path.basename(a) for a in args]
row = {"role": "sudo", "argv": args, "pid": os.getpid(), "parsed": False}
try:
    t = names.index("timeout")
    e = names.index("env", t)
    i = t + 1
    while args[i].startswith("-"):
        i += 2 if args[i] in ("-k", "-s", "--signal", "--kill-after") else 1
    limit = float(args[i].rstrip("s"))
    row["between"] = args[i + 1:e]
    i = e + 1
    row["env_options"] = []
    while args[i].startswith("-"):
        row["env_options"].append(args[i])
        i += 1
    env = {}
    while "=" in args[i]:
        name, _, value = args[i].partition("=")
        env[name] = value
        i += 1
    row.update(parsed=True, limit=limit, env=env, program=args[i:], before=args[:t])
except (ValueError, IndexError):
    pass
with open(cfg["log"], "a") as f:
    f.write(json.dumps(row) + "\n")
if cfg["sudo"] is not None:
    sys.stderr.write(cfg["sudo"]["stderr"])
    sys.exit(cfg["sudo"]["exit"])
if not row["parsed"]:
    sys.stderr.write("zzqa: the chain has no timeout and env\n")
    sys.exit(125)
child = subprocess.Popen(row["program"], env=env)
try:
    code = child.wait(limit)
except subprocess.TimeoutExpired:
    child.kill()
    child.wait()
    code = 124
sys.exit(code if code >= 0 else 128 - code)
'''

# Raises an audit event without doing what the event stands for.
ATTEMPT = r'''import os, socket, sys
event = os.environ["ZZQA_EVENT"]
values = {"socket.connect": (socket.socket(), ("192.0.2.1", 443)),
          "socket.getaddrinfo": ("zzqa.invalid", 443, 0, 0, 0),
          "subprocess.Popen": ("zzqa", ["zzqa"], None, None)}[event]
sys.audit(event, *values)
print("zzqa: the launcher let the event pass")
'''

# trial.py under a guard: no connection, and no program outside the lab.
GUARD = r'''
import os, runpy, shutil, sys
base, python3 = os.path.realpath(sys.argv[1]), sys.argv[2]
script = ".github/skillspector/trial.py"
sys.executable, sys.argv = python3, [script]


def refuse(what):
    os.write(2, ("zzqa-guard: " + what + "\n").encode())
    os._exit(95)


def program(name, env):
    name = os.fsdecode(name)
    path = (os.environ if env is None else env).get("PATH", "")
    found = os.path.realpath(shutil.which(name, path=path) or name)
    if not found.startswith(base + os.sep):
        refuse("the script starts a program that is no stand-in: " + name)


def hook(event, args):
    if event == "subprocess.Popen":
        program(args[0], args[3])
    elif event == "os.posix_spawn":
        program(args[0], None)
    elif event in ("os.system", "os.exec", "socket.connect", "socket.getaddrinfo",
                   "socket.gethostbyname", "socket.sendto"):
        refuse("the script itself does " + event)


sys.addaudithook(hook)
runpy.run_path(script, run_name="__main__")
'''


def write(path, content):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if isinstance(content, str):
        content = content.encode("utf-8")
    with open(path, "wb") as f:
        f.write(content)


def read(path):
    with open(path, "rb") as f:
        return f.read()


def text(path):
    return read(path).decode("utf-8", "replace")


def cleaned(value):
    return re.sub(r"[^A-Za-z0-9 .,_/-]", "?", value)


def skill(name, findings=0, **files):
    """A made-up skill; its findings are on line 5 and further."""
    body = "---\nname: %s\n---\nstandin-key: %s\n" % (name, name)
    result = {"SKILL.md": body + "see https://zzqa.invalid\n" * findings}
    result.update({k.replace("__", "."): v for k, v in files.items()})
    return result


def hits(name, findings):
    return [("skills/%s/SKILL.md" % name, 5 + i, "ZZ1", "HIGH") for i in range(findings)]


def record(ecosystem, **changes):
    result = {
        "id": "SDG-MADE-UP-%s-1" % ecosystem.upper(),
        "summary": "This entry is made up for a test of the offline route.",
        "affected": [{
            "package": {"ecosystem": ecosystem, "name": PACKAGE},
            "ranges": [{"type": {"PyPI": "ECOSYSTEM", "npm": "SEMVER"}[ecosystem],
                        "events": [{"introduced": "1.0.0"}, {"fixed": "1.0.1"}]}]}],
        "database_specific": {"severity": "HIGH"}}
    result.update(changes)
    return result


def records():
    return [record("PyPI"), record("npm")]


def as_text(value):
    return json.dumps(value, indent=2) + "\n"


# --- Answers of the tool: one changed field in the stand-in's own report ---------
def put(*steps_and_value):
    return ["set", list(steps_and_value[:-1]), steps_and_value[-1]]


def gone(*steps):
    return ["del", list(steps)]


def answer(*patch, **options):
    return dict(options, patch=list(patch))


def row(path="notes.txt", outcome="partial", code="opaque_content", **changes):
    """One row of ledger_exceptions; a value of None leaves the field out."""
    result = {"outcome": outcome, "phase": "analysis", "reason_code": code, "path": path,
              "message": TOOL_TEXT + " ::error::", "fatal": outcome == "failed",
              "analyzers": ["zzqa_analyzer"]}
    result.update(changes)
    return {k: v for k, v in result.items() if v is not None}


def gap(rows, number=0, exclusions=(), limitations=1):
    """The patch that makes a report incomplete."""
    return [put(AC, "is_complete", False), put(AC, "status", "partial"),
            put(AC, "ledger_exceptions", list(rows)),
            put(AC, "scope_exclusions", list(exclusions)),
            put(AC, "entirely_uninspected_files", number),
            put(AC, "limitations", [TOOL_TEXT + " ::error::"] * limitations)]


def issue(kind="ZZ7", places=(("SKILL.md", 1),), severity="LOW", **changes):
    """places: (file, start_line); a line of None leaves the field out."""
    def place(file, line):
        return {k: v for k, v in (("file", file), ("start_line", line)) if v is not None}
    result = {"id": kind, "severity": severity, "pattern": TOOL_TEXT, "explanation": TOOL_TEXT,
              "location": place(*places[0]) if places else {},
              "occurrences": [place(*p) for p in places]}
    result.update(changes)
    return {k: v for k, v in result.items() if v is not None}


class Result:
    def __init__(self, code, out, err, calls, seconds):
        self.code, self.out, self.err = code, out, err
        self.lines = out.splitlines()
        self.calls, self.seconds = calls, seconds

    def of(self, *roles):
        return [c for c in self.calls if c["role"] in roles]

    def keys(self):
        return [c["key"] for c in self.of("scan")]


class Lab:
    def __init__(self, label, root, sandbox):
        self.label, self.root, self.sandbox = label, root, sandbox
        self.module = os.path.join(root, ".github", "skillspector")
        self.count, self.lock = 0, threading.Lock()

    def bad(self, what, message):
        with self.lock:
            print(("%s %s — %s" % (self.label, what, message)).replace("\n", " "))
            sys.stdout.flush()

    def require(self, *names):
        missing = [MODULE + n for n in names
                   if not os.path.isfile(os.path.join(self.module, n))]
        if missing:
            print("%s — does not exist: %s" % (self.label, ", ".join(missing)))
            sys.stdout.flush()
            sys.exit(0)

    def tree(self, **options):
        with self.lock:
            self.count += 1
            number = self.count
        return Tree(self, os.path.join(self.sandbox, "t%d" % number), **options)

    def each(self, jobs):
        """Runs the jobs, a few at a time; every one makes its own tree."""
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            for future in [pool.submit(job) for job in jobs]:
                future.result()

    # --- The harness proves itself, with or without trial.py ----------------------
    def selfcheck(self):
        tree = self.tree(skills={"alpha": skill("alpha", 1)}, answers={
            "skill:beta": answer(put("suppressed_count", 3), exit=7)})
        # A launcher that stops nothing: only its name counts here.
        launcher = os.path.join(tree.base, "launch.py")
        write(launcher, "")
        env = {"PATH": tree.path, SETTING: os.path.join(tree.base, "db")}
        made = os.path.join(tree.base, "env")
        subprocess.run([os.path.join(tree.bin, "python3"), "-m", "venv", made], env=env,
                       timeout=60)
        for ecosystem in ("PyPI", "npm"):
            archive(os.path.join(tree.base, "db", ecosystem, "all.zip"), record(ecosystem))

        def ask(files):
            where = os.path.join(tree.base, "ask")
            shutil.rmtree(where, ignore_errors=True)
            for name, content in files.items():
                write(os.path.join(where, name), content)
            done = subprocess.run(
                [os.path.join(tree.bin, "sudo"), "-n", "unshare", "--net", "--", "setpriv",
                 "--no-new-privs", "timeout", "30", "env", "-i"]
                + ["%s=%s" % pair for pair in sorted(env.items())]
                + [os.path.join(made, "bin", "python"), launcher, "scan", where, "--no-llm",
                   "--format", "json"], env=env, capture_output=True, timeout=60)
            try:
                report = json.loads(done.stdout.decode("utf-8"))
            except ValueError:
                self.bad("harness", "the stand-in gives no report: %r" % done.stderr[-300:])
                return "", 0, [], {}
            kinds = [(i["id"], i["location"]["file"]) for i in report["issues"]]
            return tree.calls()[-1].get("key"), done.returncode, kinds, report

        def packages(version):
            return {"SKILL.md": "x\n", "requirements.txt": "%s==%s\n" % (PACKAGE, version),
                    "package.json": json.dumps({"dependencies": {PACKAGE: version}})}

        both = [("SC4", "requirements.txt"), ("SC4", "package.json")]
        for files, expected in (
                ({"SKILL.md": "x\nhttps://a.invalid\n"}, ("gate", 1, [("ZZ1", "SKILL.md")])),
                ({"SKILL.md": "x\n"}, ("without", 0, [])),
                ({"SKILL.md": "x\n", "a.sh": "curl https://a.invalid\n"},
                 ("type:sh", 1, [("ZZ1", "a.sh")])),
                ({"SKILL.md": "x\n", "a": "https://a.invalid"}, ("type:none", 1, [("ZZ1", "a")])),
                (packages("1.0.0"), ("package:1.0.0", 1, both)),
                (packages("1.0.1"), ("package:1.0.1", 0, [])),
                (skill("alpha", 1), ("skill:alpha", 1, [("ZZ1", "SKILL.md")])),
                (skill("beta"), ("skill:beta", 7, []))):
            got = ask(files)
            if got[:3] != expected:
                self.bad("harness", "expected %r, got %r" % (expected, got[:3]))
            if expected[0] == "skill:beta" and got[3].get("suppressed_count") != 3:
                self.bad("harness", "a changed field does not arrive")
        shutil.rmtree(os.path.join(tree.base, "db", "npm"))
        got = ask(packages("1.0.0"))
        if got[2] != both[:1] or got[3][AC]["is_complete"]:
            self.bad("harness", "the stand-in does not read the archives: %r" % (got[:3],))
        chain = tree.calls()[-2]
        if chain["role"] != "sudo" or tree.calls()[-1]["ppid"] != chain["pid"]:
            self.bad("harness", "a call cannot be tied to its sandbox chain")
        self.guard_check()
        self.assertion_check()

    def guard_check(self):
        """The guard lets a stand-in start and stops everything else."""
        for body, code, roles in (
                ("import subprocess\nsubprocess.run(['python3', '-c', 'zzqa'])\n", 0, ["other"]),
                ("import subprocess\nsubprocess.run(['/bin/echo', 'zzqa'])\n", 95, []),
                ("import os\nos.system('echo zzqa')\n", 95, []),
                ("import socket\nsocket.socket().connect(('127.0.0.1', 9))\n", 95, [])):
            tree = self.tree()
            write(os.path.join(tree.module, "trial.py"), body)
            r = tree.run()
            if (r.code, [c["role"] for c in r.calls]) != (code, roles):
                self.bad("harness", "the guard over %r: exit %r, calls %r"
                         % (body, r.code, [c["role"] for c in r.calls]))

    def assertion_check(self):
        """The assertions accept the designed output and hear each change to it."""
        quiet = Quiet(self.label, self.root, self.sandbox)
        calls = [{"role": "scan", "key": k} for k in SAMPLES + ["skill:alpha"]]
        early = [FIRST, PREFIX + "control ok network=closed", PREFIX + "sample ok kind=ZZ1"]
        early += [PREFIX + "type=%s reported=yes" % t for t in "abcdef"]
        early += [PREFIX + "made-up package reported ecosystem=%s kind=SC4" % e
                  for e in ("PyPI", "npm")]
        finding = PREFIX + "finding file=skills/alpha/SKILL.md line=5 kind=ZZ1 severity=HIGH"
        numbers = " version=9.9.9 skills=1 findings=%s1 reported-gaps=%d seconds=3"
        whole = PREFIX + "done" + numbers % ("", 0) + END
        part = PREFIX + "done but incomplete" + numbers % ("at least ", 1) + END
        marked = PREFIX + "incomplete skill=alpha reasons=a,b rows=2 limitations=0"
        stop = DNR + "zzqa reason" + END
        good = "\n".join(early + [finding, whole, "::notice::" + whole]) + "\n"
        gaps = "\n".join(early + [finding, marked, part, "::warning::" + part]) + "\n"
        none = "\n".join(early + [stop, "::warning::" + stop]) + "\n"

        def heard(output, check, *args, **options):
            del quiet.heard[:]
            getattr(quiet, check)("self", Result(0, output, "", calls, 0), *args, **options)
            return list(quiet.heard)

        done = ("done", 1, hits("alpha", 1))
        gapped = {"gaps": {"alpha": ({"a", "b"}, 2, 0)}}
        for output, args, options in ((good, done, {}), (gaps, done, gapped),
                                      (none, ("did_not_run", "zzqa reason"), {})):
            if heard(output, *args, **options):
                self.bad("harness", "designed output is refused: %r" % quiet.heard)
        for output, old, new, args, options in (
                (good, FIRST + "\n", "", done, {}), (good, finding + "\n", "", done, {}),
                (good, "findings=1", "findings=2", done, {}),
                (good, "line=5", "line=6", done, {}),
                (good, "reported-gaps=0", "reported-gaps=1", done, {}),
                (good, "::notice::", "::warning::", done, {}), (good, END, "", done, {}),
                (good, "type=a", "type=b", done, {}), (good, finding, finding + "\nzzqa", done, {}),
                (good, "sample ok", "sample clean", done, {}), (gaps, marked + "\n", "", done, gapped),
                (gaps, "at least ", "", done, gapped), (gaps, "a,b", "b,a", done, gapped),
                (gaps, "a,b", "a", done, gapped), (gaps, "rows=2", "rows=1", done, gapped),
                (none, END, "", ("did_not_run", None), {}),
                (none, "zzqa reason", "zzqa other", ("did_not_run", "zzqa reason"), {}),
                (none, stop + "\n::", finding + "\n" + stop + "\n::", ("did_not_run", None), {}),
                (none, "::warning::", "::notice::", ("did_not_run", None), {})):
            if old not in output or not heard(output.replace(old, new), *args, **options):
                self.bad("harness", "a change is not heard: %r to %r" % (old[:80], new[:80]))

    # --- Assertions ----------------------------------------------------------------
    def common(self, what, r):
        """What holds for every run, whatever its end."""
        if r.code != 0:
            self.bad(what, "exit %r, expected 0; stderr %r" % (r.code, r.err[-300:]))
        if "Traceback" in r.err:
            self.bad(what, "a traceback: %r" % r.err[-300:])
        for call in r.of("standin-error"):
            self.bad("harness", "%s: the stand-in failed: %s" % (what, call["error"]))
        if not r.lines or r.lines[0] != FIRST:
            self.bad(what, "the first line is not the statement: %r" % r.out[:200])
        if TOOL_TEXT in "\n".join(l for l in r.lines if not l.startswith(SAID)):
            self.bad(what, "the tool's own text is printed")
        if OLD_STATEMENT in r.out:
            self.bad(what, "the old statement is printed")
        for line in r.lines:
            if not line.startswith((PREFIX, "::notice::" + PREFIX, "::warning::" + PREFIX)):
                self.bad(what, "a line of another form: %r" % line[:200])
            if line.count(STATEMENT) > 1:
                self.bad(what, "the statement stands twice in one line: %r" % line[:300])
            # Only the trial's own words: values from a report are taken out.
            own = re.sub(r"\b(file|kind|reasons|skill|severity)=\S*", "", line.replace(STATEMENT, ""))
            if re.search(r"vulnerab|advisor|osv", own, re.I):
                self.bad(what, "a line speaks about packages beside the statement: %r" % line[:200])
            if not line.startswith(SAID) and re.search(r"(?<!in)complete|clean", own, re.I):
                self.bad(what, "a line says complete or clean: %r" % line[:200])

    def did_not_run(self, what, r, reason=None, tool_said=False, annotated=True):
        """reason: the whole text, or a compiled pattern for the whole text."""
        self.common(what, r)
        places = [i for i, l in enumerate(r.lines) if l.startswith(DNR)]
        if len(places) != 1:
            self.bad(what, "expected one did-not-run line, got %r" % r.out[-600:])
            return
        line, before = r.lines[places[0]], r.lines[:places[0]]
        after = r.lines[places[0] + 1:]
        if after != ["::warning::" + line] and (annotated or after):
            self.bad(what, "does not end with the line and its ::warning::, got %r" % r.out[-600:])
        if not line.endswith(END):
            self.bad(what, "the closing line lacks the statement: %r" % line)
            return
        given = line[len(DNR):-len(END)]
        if not given.strip():
            self.bad(what, "did not run without a reason")
        if isinstance(reason, str) and given != reason:
            self.bad(what, "expected the reason %r, got %r" % (reason, given))
        elif reason is not None and not isinstance(reason, str) and not reason.fullmatch(given):
            self.bad(what, "expected a reason like %r, got %r" % (reason.pattern, given))
        for other in before:
            if other.startswith(tuple(PREFIX + w for w in (
                    "finding", "done", "not read", "incomplete"))) or "findings=" in other:
                self.bad(what, "a result beside did-not-run: %r" % other[:200])
        said = [l for l in r.lines if l.startswith(SAID)]
        if tool_said is True and (len(said) != 1 or before[-1:] != said):
            self.bad(what, "no single 'tool said' line directly before did-not-run: %r" % r.out[-600:])
        if tool_said is False and said:
            self.bad(what, "the tool's error text is printed: %r" % said[0][:200])

    def done(self, what, r, skills, findings, gaps=None, not_read=()):
        """findings: (file, line or None, kind, severity), or a number.
        gaps: {skill: (set of reasons, rows, limitations)}."""
        self.common(what, r)
        gaps = gaps or {}
        early, held = [], []
        for line in r.lines[1:-2]:
            is_held = line.startswith(tuple(
                PREFIX + w for w in ("finding ", "not read ", "incomplete ")))
            if held and not is_held:
                self.bad(what, "a line after the held-back ones: %r" % line[:200])
            (held if is_held else early).append(line[len(PREFIX):])
        kinds = [re.sub(r"kind=[A-Za-z0-9_-]+$|type=\S+|reported=(yes|no)$", "", l).strip()
                 for l in early]
        expected = sorted(["control ok network=closed", "sample ok"] + [""] * 6
                          + ["made-up package reported ecosystem=" + e for e in ("PyPI", "npm")])
        if sorted(kinds) != expected or len(set(self.types(r))) != 6:
            self.bad(what, "not one control, sample, package and type line each: %r" % r.out[:900])
        printed, incomplete, unread = [], {}, []
        for line in held:
            f = re.fullmatch(r"finding file=(.*?)(?: line=([0-9]+))? kind=(\S+) severity=(\S+)", line)
            g = re.fullmatch(r"incomplete skill=(\S+) reasons=(\S+) rows=(\S+) limitations=(\S+)",
                             line)
            if f:
                printed.append((f.group(1), int(f.group(2)) if f.group(2) else None,
                                f.group(3), f.group(4)))
            elif g:
                if g.group(1) in incomplete:
                    self.bad(what, "two incomplete lines for one skill: %r" % line)
                incomplete[g.group(1)] = g.groups()[1:]
            elif line.startswith("not read file="):
                unread.append(line[len("not read file="):])
            else:
                self.bad(what, "not a line of the design: %r" % line[:200])
        number = findings if isinstance(findings, int) else len(findings)
        if len(printed) != number or (number and not isinstance(findings, int) and
                                      sorted(printed, key=repr) != sorted(findings, key=repr)):
            self.bad(what, "findings differ; expected %r got %r"
                     % (findings, printed if number < 20 else len(printed)))
        if sorted(unread) != sorted(not_read):
            self.bad(what, "expected not read %r, got %r" % (sorted(not_read), sorted(unread)))
        if sorted(incomplete) != sorted(gaps):
            self.bad(what, "expected incomplete %r, got %r" % (sorted(gaps), sorted(incomplete)))
        for name in set(gaps) & set(incomplete):
            codes, rows, limitations = incomplete[name]
            codes = codes.split(",")
            if len(codes) != len(set(codes)) or set(codes) != set(gaps[name][0]):
                self.bad(what, "expected the reasons %r, got %r" % (sorted(gaps[name][0]), codes))
            real = [c for c in codes if c != "not-given"]
            if real != sorted(real):
                self.bad(what, "the reasons are not sorted: %r" % codes)
            if (rows, limitations) != (str(gaps[name][1]), str(gaps[name][2])):
                self.bad(what, "expected rows=%s limitations=%s, got rows=%s limitations=%s"
                         % (gaps[name][1], gaps[name][2], rows, limitations))
        form = (r"done but incomplete version=%s skills=%d findings=at least %d reported-gaps=%d "
                if gaps else r"done version=%s skills=%d findings=%d reported-gaps=%d ")
        form = PREFIX + form % (re.escape(VERSION), skills, number, len(gaps))
        closing = r.lines[-2] if len(r.lines) > 1 else ""
        m = re.fullmatch(form + r"seconds=([0-9]+)" + re.escape(END), closing)
        if not m:
            self.bad(what, "expected the closing line %r..., got %r" % (form, r.out[-700:]))
            return None
        if r.lines[-1] != ("::warning::" if gaps else "::notice::") + closing:
            self.bad(what, "the last line is not the closing line as annotation: %r" % r.lines[-1])
        if sorted(r.keys()) != sorted(SAMPLES + ["skill:" + n for n in self.names(r)]) \
                or len(self.names(r)) != skills:
            self.bad(what, "not one call for each sample and skill directory: %r" % r.keys())
        return int(m.group(1))

    def types(self, r):
        """{name: yes or no} of the type lines."""
        return dict(m.groups() for m in (re.fullmatch(
            re.escape(PREFIX) + r"type=(\S+) reported=(yes|no)", l) for l in r.lines) if m)

    def names(self, r):
        return sorted(set(k[len("skill:"):] for k in r.keys() if k.startswith("skill:")))


class Quiet(Lab):
    """Collects the problems instead of printing them (assertion_check)."""
    def __init__(self, *args):
        super().__init__(*args)
        self.heard = []

    def bad(self, what, message):
        self.heard.append(message)


def archive(path, content):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with zipfile.ZipFile(path, "w") as target:
        target.writestr(content["id"] + ".json", json.dumps(content))


class Tree:
    def __init__(self, lab, base, skills=None, answers=None, package_kinds=None, sudo=None,
                 pin=PIN, snapshot=None, digest=None):
        self.lab, self.base = lab, os.path.realpath(base)
        self.repo = os.path.join(self.base, "repo")
        self.module = os.path.join(self.repo, ".github", "skillspector")
        self.home = os.path.join(self.base, "home")
        self.tmp = os.path.join(self.base, "tmp")
        self.bin = os.path.join(self.base, "bin")
        self.log = os.path.join(self.base, "calls.jsonl")
        self.path = os.pathsep.join([self.bin, "/usr/bin", "/bin"])
        for path in (self.module, self.home, self.tmp, self.bin):
            os.makedirs(path)
        for name in ("trial.py", "launch.py"):
            source = os.path.join(lab.module, name)
            if os.path.isfile(source):
                shutil.copyfile(source, os.path.join(self.module, name))
        self.pin_path = os.path.join(self.module, "pin.txt")
        if pin is not None:
            write(self.pin_path, pin)
        self.write_snapshot(as_text(records()) if snapshot is None else snapshot, digest)
        if skills is None:
            skills = {"alpha": skill("alpha")}
        for name, files in skills.items():
            for path, content in files.items():
                write(os.path.join(self.repo, "skills", name, path), content)
        attempts = os.path.join(self.base, "attempt")
        write(os.path.join(attempts, "skillspector", "__init__.py"), "")
        write(os.path.join(attempts, "skillspector", "cli.py"), ATTEMPT)
        config = os.path.join(self.base, "standin.json")
        write(config, json.dumps({
            "log": self.log, "out": os.path.join(self.base, "out"), "attempt": attempts,
            "answers": answers or {}, "package_kinds": package_kinds, "sudo": sudo}))
        for name, source in (("python3", STANDIN), ("sudo", SUDO)):
            path = os.path.join(self.bin, name)
            write(path, source.replace("__PYTHON__", sys.executable).replace(
                "__CONFIG__", repr(config)))
            os.chmod(path, 0o755)

    def write_snapshot(self, content, digest=None):
        """digest: None for the right record, else the whole text of the record."""
        write(os.path.join(self.module, "snapshot.json"), content)
        if digest is None:
            digest = "%s  snapshot.json\n" % hashlib.sha256(content.encode("utf-8")).hexdigest()
        write(os.path.join(self.module, "snapshot.sha256"), digest)

    def deadline(self, what, seconds):
        """Changes the 480 second deadline in this scratch copy only."""
        path = os.path.join(self.module, "trial.py")
        changed, count = re.subn(r"\b480\b", str(seconds), text(path))
        if not count:
            self.lab.bad(what, "trial.py does not hold the deadline as the number 480")
        write(path, changed)

    def calls(self):
        if not os.path.isfile(self.log):
            return []
        return [json.loads(l) for l in text(self.log).split("\n") if l]

    def run(self, actions="true", timeout=120):
        env = {"PATH": self.path, "HOME": self.home, "TMPDIR": self.tmp}
        for name in PLANTED:
            env[name] = "zzqa-planted-value"
        if actions is not None:
            env["GITHUB_ACTIONS"] = actions
        if os.path.exists(self.log):
            os.remove(self.log)
        out, err = os.path.join(self.base, "out"), os.path.join(self.base, "err")
        started = time.time()
        # Files, not pipes: a stand-in that outlives the script cannot block us.
        with open(out, "wb") as stdout, open(err, "wb") as stderr:
            try:
                code = subprocess.run(
                    [sys.executable, "-I", "-B", "-c", GUARD, self.base,
                     os.path.join(self.bin, "python3")], cwd=self.repo, env=env,
                    stdin=subprocess.DEVNULL, stdout=stdout, stderr=stderr,
                    timeout=timeout).returncode
            except subprocess.TimeoutExpired:
                code = "still running after %d s" % timeout
        seconds = time.time() - started
        calls = self.calls()
        self.reap(calls)
        return Result(code, text(out), text(err), calls, seconds)

    def reap(self, calls):
        """Stops, by its own id, a stand-in that the script left running."""
        for pid in [c["pid"] for c in calls if c["role"] != "sudo"][-1:]:
            for _ in range(20):
                shown = subprocess.run(["ps", "-ww", "-o", "command=", "-p", str(pid)],
                                       capture_output=True, text=True).stdout
                # An id that now belongs to some other program is not ours.
                if self.base not in shown:
                    break
                time.sleep(0.1)
            else:
                self.lab.bad("process", "a started program was left running")
                try:
                    os.kill(pid, signal.SIGKILL)
                except OSError:
                    pass


# --- The workflow (S1376, S1379) ---------------------------------------------------
def children(lines, indent):
    """Splits lines into (key, inline value, block) at one indent."""
    found = []
    for l in lines:
        m = re.match(r"^ {%d}(?! )[\"']?([A-Za-z_-]+)[\"']?:(.*)$" % indent, l)
        if m:
            found.append((m.group(1), re.sub(r"(^|\s)#.*$", "", m.group(2)).strip(), []))
        elif found:
            found[-1][2].append(l)
    return found


def workflow_steps(name):
    """(top-level keys, jobs, the first job's keys, its steps), comments dropped."""
    lines = [l.rstrip() for l in text(name).split("\n")
             if l.strip() and not l.lstrip().startswith("#")]
    top = {k: (v, b) for k, v, b in children(lines, 0)}
    jobs = children(top.get("jobs", ("", []))[1], 2)
    job = {k: (v, b) for k, v, b in children(jobs[0][2], 4)} if jobs else {}
    steps = []
    for l in job.get("steps", ("", []))[1]:
        if l.startswith("      - "):
            steps.append(["        " + l[8:]])
        elif steps:
            steps[-1].append(l)
    return top, jobs, job, [{k: (v, b) for k, v, b in children(s, 8)} for s in steps]


def run_text(step):
    """(the step's run: text, whether it is the designed call and nothing else)."""
    inline, block = step.get("run", ("", []))
    if not inline or inline[0] in "|>":
        inline = (" " if inline.startswith(">") else "\n").join(l.strip() for l in block)
    flat = " ".join(inline.replace("\\\n", " ").split())
    designed = (r"python3 -I \.github/skillspector/trial\.py \|\| echo (['\"])%s\1"
                % re.escape("::warning::skillspector-trial: did not run" + END))
    return inline, bool(re.fullmatch(designed, flat))

#!/usr/bin/env bash
# S1373 — Every start of the tool goes through the chain without a network
# interface, the control must pass first, and a network attempt that the hook
# sees ends the tool at once (#1171 AC4, AC5; A152 Decision 3, addendum 1 points
# 2 and 6, addendum 3 points 1 and 2).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

python3 -I -B - "$TEST_REPO_ROOT" "$SANDBOX" > "$SANDBOX/problems" <<'CASE'
import json, os, re, socket, subprocess, sys
root, sandbox = sys.argv[1], sys.argv[2]
sys.path.insert(0, os.path.join(root, "test", "fixtures"))
import skillspector_trial_fixture as s

lab = s.Lab("S1373", root, sandbox)
lab.selfcheck()

# A made-up connect for launch.py --control, so that no test contacts 192.0.2.1.
# Every real use of a socket ends the process with 96 before it happens.
SITE = r'''
import errno, os, socket, sys
mode, faking = os.environ["ZZQA_CONNECT"], []


def guard(event, args):
    if event == "socket.getaddrinfo" and args[0] == "192.0.2.1":
        return
    if event in ("socket.connect", "socket.sendto", "socket.getaddrinfo",
                 "socket.gethostbyname") and not faking:
        os._exit(96)


def outcome(self, address):
    faking.append(1)
    try:
        sys.audit("socket.connect", self, address)
    finally:
        faking.pop()
    with open(os.path.join(os.environ["ZZQA_BASE"], "asked"), "a") as f:
        f.write("%s\n" % address[0])
    return {"unreachable": errno.ENETUNREACH, "refused": errno.ECONNREFUSED,
            "timeout": errno.ETIMEDOUT, "open": 0}[mode]


def connect(self, address):
    code = outcome(self, address)
    if code:
        raise OSError(code, os.strerror(code))


sys.addaudithook(guard)
socket.socket.connect, socket.socket.connect_ex = connect, outcome
'''
# It proves itself: made up under the patch, stopped beside it.
probe = os.path.join(sandbox, "probe")
s.write(os.path.join(probe, "sitecustomize.py"), SITE)
for body, expected in (
        ("import socket\ntry:\n    socket.create_connection(('192.0.2.1', 9), 1)\n"
         "except ConnectionRefusedError:\n    raise SystemExit(5)\n", 5),
        ("import _socket\n_socket.socket().connect(('127.0.0.1', 9))\n", 96)):
    done = subprocess.run([sys.executable, "-B", "-c", body], timeout=60, env={
        "PYTHONPATH": probe, "ZZQA_CONNECT": "refused", "ZZQA_BASE": probe})
    if done.returncode != expected:
        lab.bad("harness", "the made-up connect: exit %r, expected %d" % (done.returncode, expected))

lab.require("trial.py", "launch.py")

# --- Seam 1: the chain, for the control and every scan ------------------------------
tree = lab.tree(skills={"alpha": s.skill("alpha", 1), "beta": s.skill("beta")})
r = tree.run()
lab.done("good run", r, 2, s.hits("alpha", 1))
chains = {c["pid"]: c for c in r.of("sudo")}
started = r.of("control", "scan")
if len(chains) != len(started):
    lab.bad("chain", "%d chains for %d starts" % (len(chains), len(started)))
if [c["role"] for c in started][:1] != ["control"] or len(r.of("control")) != 1:
    lab.bad("chain", "the control is not the first start, once")
made = r.of("venv")[0]["argv"][-1]
for call in started:
    what = "start of " + call.get("key", "control")
    chain = chains.get(call["ppid"])
    if chain is None:
        lab.bad(what, "not started through sudo")
        continue
    argv = chain["argv"]
    names = [os.path.basename(a) for a in argv]
    if argv[:1] != ["-n"] or names[1:2] != ["unshare"] or "setpriv" not in names:
        lab.bad(what, "not sudo -n unshare ... setpriv: %r" % argv[:8])
        continue
    at, end = names.index("setpriv"), names.index("timeout")
    if [a for a in argv[2:at] if a != "--"] != ["--net"]:
        lab.bad(what, "unshare options %r, expected --net alone" % argv[2:at])
    options = []
    for word in argv[at + 1:end]:
        options += word.split("=", 1) if word.startswith("--") else [word]
    options = [o for o in options if o != "--"]
    wanted = ["--reuid", str(os.getuid()), "--regid", str(os.getgid()), "--clear-groups",
              "--no-new-privs"]
    pairs = dict(zip(options, options[1:]))
    if sorted(options) != sorted(wanted) or pairs.get("--reuid") != str(os.getuid()) \
            or pairs.get("--regid") != str(os.getgid()):
        lab.bad(what, "setpriv options %r, expected %r" % (options, wanted))
    if not 0 < chain["limit"] <= 480 or chain["between"]:
        lab.bad(what, "timeout %r then %r" % (chain["limit"], chain["between"]))
    if chain["env_options"] != ["-i"]:
        lab.bad(what, "env options %r, expected -i" % chain["env_options"])
    env = chain["env"]
    needed = {"PATH", "HOME", s.SETTING}
    if set(env) - needed or (call["role"] == "scan" and set(env) != needed):
        lab.bad(what, "expected the environment %r, got %r" % (sorted(needed), sorted(env)))
    if not env.get("HOME") or env["HOME"] == tree.home:
        lab.bad(what, "no scratch HOME")
    program = os.path.realpath(chain["program"][0])
    if not program.startswith(os.path.realpath(made) + os.sep):
        lab.bad(what, "not the Python of the installed environment: %r" % program)


# --- A control that does not pass: nothing is scanned, nothing is retried -----------
def no_control(what, **options):
    r = lab.tree(**options).run()
    lab.did_not_run(what, r, tool_said=True)
    if r.of("scan") or len(r.of("sudo")) != 1 or len(r.of("control")) > 1:
        lab.bad(what, "expected one start and no scan, got %r" % [c["role"] for c in r.calls])
    if any("control ok" in l for l in r.lines):
        lab.bad(what, "says control ok")


def control(what, code, out):
    no_control("control: " + what,
               answers={"control": {"exit": code, "stdout": out, "stderr": "zzqa control text"}})


# --- A network attempt under a scan ---------------------------------------------------
events = {}


def attempt(key, event):
    what = "%s in %s" % (event, key)
    r = lab.tree(skills={"alpha": s.skill("alpha", 1), "beta": s.skill("beta")},
                 answers={key: {"attempt": event}}).run()
    lab.did_not_run(what, r, reason=re.compile(r"network attempt event=[A-Za-z0-9_.-]+"),
                    tool_said=None if key == "gate" else False)
    events.setdefault(event, set()).update(re.findall(r"event=([A-Za-z0-9_.-]+)", r.out))
    if r.keys()[-1:] != [key]:
        lab.bad(what, "the run goes on after it: %r" % r.keys())


def code_97():
    # Exit 97 comes before everything else, also beside a good report.
    r = lab.tree(answers={"skill:alpha": s.answer(exit=97)}).run()
    lab.did_not_run("exit 97 with a good report", r, reason=re.compile(r"network attempt\b.*"))


lab.each([
    lambda: control("closed, but the hook did not stop it", 0, "closed\n"),
    lambda: control("closed with another exit code", 1, "closed\n"),
    lambda: control("exit 97 without closed", 97, ""),
    lambda: control("exit 97 with another word", 97, "not-closed\n"),
    lambda: no_control("no namespace allowed", sudo={"exit": 1, "stderr": "zzqa: not permitted"}),
    lambda: attempt("gate", "socket.getaddrinfo"),
    lambda: attempt("package:1.0.0", "socket.connect"),
    lambda: attempt("skill:alpha", "socket.getaddrinfo"),
    lambda: attempt("skill:beta", "subprocess.Popen"),
    code_97,
])
names = [sorted(events.get(e, ())) for e in ("socket.getaddrinfo", "subprocess.Popen")]
if any(len(n) != 1 for n in names) or names[0] == names[1]:
    lab.bad("event", "a lookup cannot be told from a child process: %r" % names)

# --- Seam 2: launch.py itself, on modules written here --------------------------------
launcher = os.path.join(lab.module, "launch.py")
count = [0]
ARGS = ["scan", "zzqa dir", "--no-llm", "--format", "json"]


def launch(body, args=ARGS, site=None, connect=None, **options):
    count[0] += 1
    base = os.path.join(sandbox, "launch%d" % count[0])
    s.write(os.path.join(base, "skillspector", "__init__.py"), "")
    s.write(os.path.join(base, "skillspector", "cli.py"), body)
    if site:
        s.write(os.path.join(base, "sitecustomize.py"), site)
    env = {"PATH": os.environ.get("PATH", ""), "HOME": base, "PYTHONPATH": base, "ZZQA_BASE": base}
    if connect:
        env["ZZQA_CONNECT"] = connect
    done = subprocess.run([sys.executable, "-B", launcher] + args, cwd=base, env=env,
                          stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60,
                          **options)
    return base, done


for code in (0, 1, 2, 3):
    _, done = launch("import json, sys\n"
                     "print(json.dumps([__name__] + sys.argv[1:]))\n"
                     "sys.stderr.write('zzqa err')\nsys.exit(%d)\n" % code)
    if (done.returncode, done.stdout, done.stderr) != (
            code, json.dumps(["__main__"] + ARGS) + "\n", "zzqa err"):
        lab.bad("quiet module, exit %d" % code, "exit %r, output %r, stderr %r"
                % (done.returncode, done.stdout, done.stderr[-300:]))

# Real attempts, to this machine only; none of them may arrive.
tcp = socket.socket()
tcp.bind(("127.0.0.1", 0))
tcp.listen(5)
tcp.setblocking(False)
udp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
udp.bind(("127.0.0.1", 0))
udp.setblocking(False)
places = (tcp.getsockname(), udp.getsockname())
attempts = (
    ("a lookup", "socket.getaddrinfo", "socket.getaddrinfo('localhost', 80)"),
    ("an older lookup", "socket.gethostbyname", "socket.gethostbyname('localhost')"),
    ("a connect", "socket.connect", "socket.socket().connect(%r)" % (places[0],)),
    ("a connect that returns a code", "socket.connect", "socket.socket().connect_ex(%r)" % (places[0],)),
    ("a send", "socket.sendto",
     "socket.socket(socket.AF_INET, socket.SOCK_DGRAM).sendto(b'x', %r)" % (places[1],)),
    ("a child process", "subprocess.Popen", "subprocess.run(['touch', 'child'])"),
    ("a shell", "os.system", "os.system('touch child')"),
    ("a spawned program", "os.posix_spawn",
     "os.posix_spawn('/usr/bin/touch', ['touch', 'child'], {})"),
)
wrappers = (
    ("", "%s\nopen('after', 'w')\n"),
    (", every exception caught",
     "import atexit\natexit.register(lambda: open('after', 'w'))\n"
     "try:\n    %s\nexcept BaseException:\n    pass\nfinally:\n    open('after', 'w')\n"
     "sys.exit(0)\n"),
    (", in a thread",
     "import threading\nt = threading.Thread(target=lambda: %s)\nt.start()\nt.join()\n"
     "open('after', 'w')\n"),
)
for what, event, code in attempts:
    for how, form in wrappers:
        base, done = launch("import os, socket, subprocess, sys\nprint('{}', flush=True)\n"
                            + form % code)
        if done.returncode != 97:
            lab.bad(what + how, "exit %r, expected 97; stderr %r"
                    % (done.returncode, done.stderr[-300:]))
        lines = [l for l in (done.stdout + done.stderr).splitlines() if event in l]
        if len(lines) != 1:
            lab.bad(what + how, "expected one line with %s, got %r"
                    % (event, done.stdout + done.stderr))
        for name in ("after", "child"):
            if os.path.exists(os.path.join(base, name)):
                lab.bad(what + how, "the module went on: %s exists" % name)
try:
    tcp.accept()
    lab.bad("a connect", "it reached the other side")
except BlockingIOError:
    pass
try:
    udp.recvfrom(10)
    lab.bad("a send", "it reached the other side")
except BlockingIOError:
    pass
tcp.close()
udp.close()

# --- launch.py --control, over the made-up connect ------------------------------------
def no_new_privs():
    import ctypes
    if ctypes.CDLL(None).prctl(38, 1, 0, 0, 0) != 0:
        raise OSError("prctl")


arms =[(m, False) for m in ("unreachable", "refused", "timeout", "open")]
if sys.platform.startswith("linux"):
    arms += [(m, True) for m in ("unreachable", "refused", "timeout", "open")]
for mode, private in arms:
    what = "control, connect %s, no_new_privs %s" % (mode, "on" if private else "off")
    base, done = launch("raise SystemExit('zzqa: the control starts the tool')\n", ["--control"],
                        SITE, mode, **({"preexec_fn": no_new_privs} if private else {}))
    if done.returncode == 96:
        lab.bad(what, "uses the network in another way than a connect to 192.0.2.1")
    asked = os.path.join(base, "asked")
    if os.path.exists(asked) and set(s.text(asked).split()) != {"192.0.2.1"}:
        lab.bad(what, "connects to %r" % s.text(asked).split())
    passed = "closed" in done.stdout.split() and done.returncode == 97
    if passed != (private and mode == "unreachable"):
        lab.bad(what, "%s: exit %r, output %r, stderr %r" % (
            "passes" if passed else "does not pass", done.returncode, done.stdout,
            done.stderr[-300:]))
CASE
[ $? -eq 0 ] || fail "S1373 — the harness did not finish"
while IFS= read -r problem; do
  [ -n "$problem" ] && fail "$problem"
done < "$SANDBOX/problems"

test_done

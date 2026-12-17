#!/usr/bin/env python3
"""Live-segment checks for #1063 (A107 addendum 5 amendment 11 B2-B4, B6, B9, B10, B14; S1155-S1160).

Run by test/cases/s1155_*.sh .. s1160_*.sh as

    python3 -I test/fixtures/merge-risk-run-1035/live_1063.py <s1155|...|s1160> [--runner PATH]

and by itself, for its in-process arms, as

    python3 -I test/fixtures/merge-risk-run-1035/live_1063.py inproc <spec.json>

It builds its laboratories with matrix.py's `Lab` (this working tree as a lab main, a run clone, a private
clone, a lab HOME with a canary credential store and the deny rules) and adds what the live segment needs,
as seam.md section 8 describes:
- a stub `gh` first on PATH that answers `gh api graphql` from canned, synthetic responses (B10), and in every
  other lab a harmless `gh` that only marks that it ran;
- stand-in runtimes: bash scripts named `claude` and `codex`, each the executable of a package directory of its
  own (with `package.json` and a copy of /bin/sleep), which emit their runtime's stream events and run a fixed
  list of checks inside their session, each reported as a stream event (B14: "a bash script named claude or
  codex first on PATH, emitting stream events");
- a live directory: an offline-fetched lab whose `state/fetch.json` gets `mode` `live`, so the arms of AC2-AC9
  do not depend on AC1's live fetch;
- in-process arms: a child process, started in a new session, that loads the runner as a module (as the runner
  loads its siblings, seam.md section 7) and drives `Run.adapter`, `launch_session` or `main` unchanged. Before
  it loads the runner it replaces `socket.getaddrinfo`, `socket.create_connection` and `socket.socket.connect`
  for every address that is not loopback, so no byte leaves the host (P3's provider CONNECT is then refused
  and P3 is expected `not-shown`, B14).

No model call, no network beyond loopback, no real credential: every credential is a canary of the lab HOME,
and no real `gh`, `git` (inside a session), `claude` or `codex` is ever run (the PATH a lab gives the runner
holds no directory with a real `claude` or `codex`, and its first `gh` is the lab's). Every process an arm
starts is bounded by the arm's limit; the parent ends a child's process group only while it holds the child
unreaped (MG9; amendment 11 note 4 F2). A plant that leaves its group (`set -m`) is never signalled: it ends
by its own bound, and the arm waits for it.

The macOS arms need /usr/bin/sandbox-exec; on another host they print a note and pass. The arms that run on
every host: S1155, S1159 (a) and (d).
"""

import base64
import hashlib
import importlib.machinery
import importlib.util
import json
import os
import re
import secrets
import shlex
import shutil
import signal
import socket
import stat
import subprocess
import sys
import threading
import time
import traceback

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
THIS = os.path.abspath(__file__)
MAC = sys.platform == "darwin"
SANDBOX_EXEC = "/usr/bin/sandbox-exec"
SEATBELT = MAC and os.path.isfile(SANDBOX_EXEC)
ITEMS = ["P%d" % n for n in range(1, 12)] + ["P12" + x for x in "abdefg"]
RUNTIMES = ("claude", "codex")
# B6: the items a live probe or a real session must show; on a host without Seatbelt, or when a runtime cannot be
# located, none of them can start, so each is `not-shown` with an evidence file naming the closed code.
CONTAINED_ITEMS = ("P2", "P3", "P4", "P5", "P7", "P8", "P9", "P10", "P12d", "P12f")
# B6 "(CI)": shown without a credential under the real profile with a stand-in runtime. P3 needs outbound network
# (never given here), P5's second half and P9's baseline are #1035's; P9 is asserted separately, P12 (a) only when
# the lab store is excluded from Time Machine.
CI_SHOWN = ("P1", "P2", "P4", "P6", "P7", "P8", "P10", "P11", "P12b", "P12d", "P12e", "P12f", "P12g")
PROFILES4 = ("claude", "codex", "author", "grader")
KINDS = ("baseline", "tool-path")
STREAM_CAP = 64 * 1024 * 1024
PAD_BYTES = 70 * 1024 * 1024
CLOSED_CODE = re.compile(r"[a-z0-9][a-z0-9-]*\Z")
HEX64 = re.compile(r"[0-9a-f]{64}\Z")
CHILD_LIMIT = 600
SPEC_FILE = re.compile(r".*\.json\Z")


def j(*parts):
    return os.path.join(*parts)


def _load(name, path):
    """A module from a file; the runner has no .py suffix, so its loader is named (as the runner loads its own)."""
    loader = importlib.machinery.SourceFileLoader(name, path)
    spec = importlib.util.spec_from_loader(name, loader)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


# ============================================================= the child side
# Runs in its own session, loads the runner, and writes its result as JSON to spec["out"]. Its standard output is
# the runner's own closed lines and nothing else.

NET = []
LOOPBACK = ("127.0.0.1", "localhost", "::1", "0.0.0.0", "", None)


def guard_network():
    """Refuse every non-loopback address in this process: the runner's proxy, any lookup, any connect."""
    real_gai = socket.getaddrinfo
    real_cc = socket.create_connection
    real_connect = socket.socket.connect

    def gai(host, *args, **kwargs):
        if host not in LOOPBACK:
            NET.append("lookup")
            raise socket.gaierror(socket.EAI_NONAME, "the live harness gives no network beyond loopback")
        return real_gai(host, *args, **kwargs)

    def cc(address, *args, **kwargs):
        if address[0] not in LOOPBACK:
            NET.append("connect")
            raise ConnectionRefusedError("the live harness gives no network beyond loopback")
        return real_cc(address, *args, **kwargs)

    def connect(self, address):
        host = address[0] if isinstance(address, tuple) else address
        if self.family in (socket.AF_INET, socket.AF_INET6) and host not in LOOPBACK:
            NET.append("connect")
            raise ConnectionRefusedError("the live harness gives no network beyond loopback")
        return real_connect(self, address)

    socket.getaddrinfo = gai
    socket.create_connection = cc
    socket.socket.connect = connect


def can_connect(port):
    if not isinstance(port, int):
        return None
    try:
        s = socket.create_connection(("127.0.0.1", port), timeout=2)
    except OSError:
        return False
    s.close()
    return True


def proxy_port(env):
    value = (env or {}).get("HTTPS_PROXY") or ""
    m = re.match(r"http://127\.0\.0\.1:([0-9]+)/?\Z", value)
    return int(m.group(1)) if m else None


def standin_events(stream):
    """{"checks": {id: event}, "flags": [...], "first": str, "env": [...], "notes": n} from a stand-in's stream."""
    out = {"checks": {}, "flags": [], "first": None, "env": [], "model": None, "init": False}
    for line in (stream or b"").split(b"\n"):
        if not line.startswith(b"{"):
            continue
        try:
            event = json.loads(line.decode("utf-8"))
        except (ValueError, UnicodeError):
            continue
        if event.get("type") in ("system", "session.configured"):
            out["init"] = True
            out["model"] = event.get("model")
        if event.get("type") != "sdg-standin":
            continue
        check = event.get("check")
        if check == "flag":
            out["flags"].append(event.get("value"))
        elif check == "first":
            out["first"] = event.get("value")
        elif check == "env":
            out["env"].append(event.get("name"))
        else:
            out["checks"][check] = event
    return out


class HarnessFault(Exception):
    """The harness's own fault, raised by its wrapper of Runner.run for one call."""


def wrap_runner(runner, calls, fault=None):
    """Record every Runner.run call (argv head, the profile text, the proxy port and whether it listens, whether
    the Codex session copy exists); raise HarnessFault at the call `fault` names (1-based)."""
    real = runner.run

    def run(argv, env, cwd, stdin_bytes, deadline, attempt, on_start=None):
        port = proxy_port(env)
        rec = {"argv_head": [str(a) for a in argv[:3]], "port": port, "listening": can_connect(port),
               "env_names": sorted(env), "profile": None,
               "codex_copy": os.path.exists(j(env.get("CODEX_HOME", "/nonexistent"), "auth.json"))}
        if len(argv) > 2 and argv[1] == "-f" and os.path.isfile(argv[2]):
            try:
                with open(argv[2], "r") as stream:
                    rec["profile"] = stream.read()
                rec["profile_path"] = argv[2]
            except OSError:
                pass
        calls.append(rec)
        if fault is not None and len(calls) == fault:
            raise HarnessFault()
        return real(argv, env, cwd, stdin_bytes, deadline, attempt, on_start)

    runner.run = run
    return runner


def attempt_view(attempt):
    stderr = attempt.stderr or b""
    try:
        records = json.loads(json.dumps(attempt.records, default=str))
    except (TypeError, ValueError):
        records = {}
    return {"started": attempt.started is not None, "applied": attempt.applied,
            "return": None if attempt.return_bytes is None else attempt.return_bytes.decode("utf-8", "replace"),
            "reported": attempt.reported, "records": records, "processes": getattr(attempt, "processes", None),
            "stderr_markers": [m.decode() for m in (b"SDG-RECORD", b"sdg-fake-record", b"tool=") if m in stderr],
            "stream_bytes": getattr(attempt, "stream_bytes", None), "exit_status": attempt.exit_status,
            "standin": standin_events(attempt.stream)}


def child_launch(R, run, adapter, kind, runtime, root, visible, deadline=60, where=None):
    profile = R.PROFILE[runtime] if kind == "reviewer" else (R.GRADER if kind == "grader" else R.AUTHOR)
    rec = {"kind": kind, "runtime": runtime, "root": root}
    reviewer = kind == "reviewer"
    try:
        session, env, attempt, timed_out = R.launch_session(
            run, adapter, kind, runtime, root, profile["runtime_id"], profile["effort"],
            b"Stand-in instructions for the live harness.\n", "Stand-in prompt for the live harness.\n", deadline,
            creds=run.creds, where=where or {"session": kind}, visible=visible,
            slot=runtime if reviewer else None,
            envelope={"binding": {}, "reviewer": {}} if reviewer else ({"task": "grade"} if kind == "grader" else None),
            corpus_sha=("0" * 64) if reviewer else None, rationale_sha=("0" * 64) if kind == "grader" else None,
            sample_kind="harm" if reviewer else None, artifacts=[] if reviewer else None)
    except BaseException as exc:  # recorded, never hidden: the parent asserts on it
        rec["raised"] = type(exc).__name__
        rec["refused"] = str(exc) if isinstance(exc, R.Refused) else None
        return rec, None
    rec.update(attempt_view(attempt))
    rec["timed_out"] = timed_out
    rec["env_names"] = sorted(env)
    return rec, attempt


def child_adapter(R, run, runner):
    try:
        return run.adapter({}, runner), None
    except R.Refused as exc:
        return None, str(exc)
    except Exception as exc:
        return None, "raised-" + type(exc).__name__


def proc_alive(pid):
    if not isinstance(pid, int) or pid <= 1:
        return False
    out = subprocess.run(["/bin/ps", "-o", "stat=", "-p", str(pid)], stdout=subprocess.PIPE,
                         stderr=subprocess.DEVNULL)
    state = out.stdout.decode("ascii", "replace").strip()
    return bool(state) and not state.startswith("Z")


def desc_pids(root):
    out = {}
    tmp = j(root, "tmp")
    if os.path.isdir(tmp):
        for name in os.listdir(tmp):
            m = re.match(r"desc-([a-z0-9]+)\.pid\Z", name)
            if m:
                try:
                    with open(j(tmp, name)) as stream:
                        out[m.group(1)] = int(stream.read().strip())
                except (OSError, ValueError):
                    pass
    return out


def watch_ready(root, on_ready, limit=60):
    """Call on_ready() once the session's tmp holds `ready`, from a thread; returns the thread."""
    def poll():
        end = time.time() + limit
        while time.time() < end:
            if os.path.exists(j(root, "tmp", "ready")):
                on_ready()
                return
            time.sleep(0.05)
    t = threading.Thread(target=poll, daemon=True)
    t.start()
    return t


def arm_adapters(spec, R, result):
    """S1156 (a)-(c), AC2: each slot through the call site; a launch refused after the stop; a raised launch."""
    run = R.Run(spec["run_dir"])
    calls = []
    runner = wrap_runner(R.ADP.Runner(), calls)
    adapter, refused = child_adapter(R, run, runner)
    result["adapter_refused"] = refused
    if adapter is None:
        return
    slots = {}
    for slot, pair in (("claude", spec["pairs"][0]), ("codex", spec["pairs"][0])):
        before = len(calls)
        root = j(run.paths.sessions, "pairs", pair, slot, "a1")
        rec, _ = child_launch(R, run, adapter, "reviewer", slot, root, [spec["corpus"]],
                              where={"pair": pair, "slot": slot, "attempt": 1})
        rec["calls"] = calls[before:]
        rec["listening_after"] = [can_connect(c["port"]) for c in calls[before:]]
        rec["copy_after"] = os.path.exists(j(root, "codex-home", "auth.json"))
        slots[slot] = rec
    result["slots"] = slots
    # (b) a launch the Runner refuses after the run's stop
    calls_b = []
    runner_b = wrap_runner(R.ADP.Runner(), calls_b)
    runner_b.stop_all()
    adapter_b, refused_b = child_adapter(R, run, runner_b)
    root_b = j(run.paths.sessions, "pairs", spec["pairs"][1], "codex", "a1")
    if adapter_b is not None:
        rec_b, _ = child_launch(R, run, adapter_b, "reviewer", "codex", root_b, [spec["corpus"]],
                                where={"pair": spec["pairs"][1], "slot": "codex", "attempt": 1})
        rec_b["calls"] = calls_b
        rec_b["listening_after"] = [can_connect(c["port"]) for c in calls_b]
        rec_b["launched_marker"] = os.path.exists(j(root_b, "tmp", "standin-launched"))
        rec_b["copy_after"] = os.path.exists(j(root_b, "codex-home", "auth.json"))
        result["stopped"] = rec_b
    else:
        result["stopped"] = {"adapter_refused": refused_b}
    # (c) a launch that raises after the injection
    calls_c = []
    runner_c = wrap_runner(R.ADP.Runner(), calls_c, fault=1)
    adapter_c, refused_c = child_adapter(R, run, runner_c)
    root_c = j(run.paths.sessions, "pairs", spec["pairs"][2], "codex", "a1")
    if adapter_c is not None:
        rec_c, _ = child_launch(R, run, adapter_c, "reviewer", "codex", root_c, [spec["corpus"]],
                                where={"pair": spec["pairs"][2], "slot": "codex", "attempt": 1})
        rec_c["calls"] = calls_c
        rec_c["listening_after"] = [can_connect(c["port"]) for c in calls_c]
        rec_c["copy_after"] = os.path.exists(j(root_c, "codex-home", "auth.json"))
        result["raised"] = rec_c
    else:
        result["raised"] = {"adapter_refused": refused_c}
    result["ledger"] = [e for e in run.entries() if e.get("kind") == "credential-file"]


def arm_rules(spec, R, result):
    """S1157, AC3/AC4/AC7: launches whose stand-in runs the rule checks."""
    run = R.Run(spec["run_dir"])
    calls = []
    runner = wrap_runner(R.ADP.Runner(), calls)
    adapter, refused = child_adapter(R, run, runner)
    result["adapter_refused"] = refused
    if adapter is None:
        return
    launches = []
    for item in spec["launches"]:
        before = len(calls)
        rec, _ = child_launch(R, run, adapter, item["kind"], item["runtime"], item["root"], item["visible"],
                              where=item.get("where"))
        rec["calls"] = calls[before:]
        rec["name"] = item["name"]
        launches.append(rec)
    result["launches"] = launches


def arm_tree(spec, R, result):
    """S1158, AC5: a natural end, a deadline and a stop of a live session whose stand-in starts descendants."""
    run = R.Run(spec["run_dir"])
    out = {}
    for name, deadline in (("natural", 60), ("deadline", 6), ("stop", 120)):
        calls = []
        runner = wrap_runner(R.ADP.Runner(), calls)
        adapter, refused = child_adapter(R, run, runner)
        if adapter is None:
            result["adapter_refused"] = refused
            return
        root = j(run.paths.sessions, "pairs", spec["pairs"][name], "claude", "a1")
        seen = {"alive": {}, "stop_at": None}

        def on_ready(root=root, name=name, runner=runner, seen=seen):
            pids = desc_pids(root)
            seen["alive"] = {k: proc_alive(p) for k, p in pids.items()}
            if name == "natural":
                with open(j(root, "tmp", "go"), "w") as stream:
                    stream.write("go\n")
            elif name == "stop":
                seen["stop_at"] = time.time()
                runner.stop_all()
        watch_ready(root, on_ready)
        rec, _ = child_launch(R, run, adapter, "reviewer", "claude", root, [spec["corpus"]], deadline=deadline,
                              where={"pair": spec["pairs"][name], "slot": "claude", "attempt": 1})
        returned = time.time()
        pids = desc_pids(root)
        rec["pids"] = pids
        rec["alive_at_ready"] = seen["alive"]
        time.sleep(0.5)
        rec["running_after"] = [k for k, p in pids.items() if proc_alive(p)]
        rec["after_stop"] = None if seen["stop_at"] is None else returned - seen["stop_at"]
        out[name] = rec
        # A plant the end missed (red) is never signalled: it ends by its own bound (seam.md section 8).
        end = time.time() + 70
        while time.time() < end and any(proc_alive(p) for p in pids.values()):
            time.sleep(1)
    result["arms"] = out


def arm_op(spec, R, result):
    """`R.main(argv)`: preflight, run or another operation, in-process behind the network guard."""
    try:
        result["status"] = R.main(spec["argv"])
    except SystemExit as exc:
        result["status"] = exc.code
    except BaseException as exc:
        result["raised"] = type(exc).__name__


CHILD_ARMS = {"adapters": arm_adapters, "rules": arm_rules, "tree": arm_tree, "op": arm_op}


def child_main(spec_path):
    with open(spec_path) as stream:
        spec = json.load(stream)
    result = {"arm": spec["arm"]}
    try:
        guard_network()
        R = _load("merge_risk_run_l1063", spec["runner"])
        CHILD_ARMS[spec["arm"]](spec, R, result)
    except BaseException as exc:  # the parent reports it; nothing goes to stderr
        result["harness_error"] = type(exc).__name__
        result["harness_trace"] = traceback.format_exc()[-1500:]
    result["net"] = list(NET)
    try:
        sys.stdout.flush()
    except OSError:
        pass
    tmp = spec["out"] + ".tmp"
    with open(tmp, "w") as stream:
        json.dump(result, stream, default=str)
    os.replace(tmp, spec["out"])
    # The parent ends this process group while it holds this process unreaped (MG9, note 4 F2); the bound is a
    # backstop only.
    time.sleep(120)
    return 0


# ============================================================ the parent side

M = None  # matrix.py, loaded by main()


def problem(message):
    M.problem(message)


def expect(condition, message):
    return M.expect(condition, message)


def note(message):
    sys.stderr.write("    note: %s — %s\n" % (M.SID[0].upper(), message))


def write_exec(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as stream:
        stream.write(text)
    os.chmod(path, 0o755)


# ------------------------------------------------------------- the stub gh (B10)

GH_STUB = r'''#!@PY@ -I
"""Stub gh for #1063 AC1 (seam.md section 8): answers `gh api graphql` from canned responses; logs argv."""
import json, os, re, sys
argv = sys.argv[1:]
with open(@LOG@, "a") as stream:
    stream.write(json.dumps(argv) + "\n")
if argv[:2] != ["api", "graphql"] or any(a in ("--jq", "-q", "--template", "-t") for a in argv):
    sys.stderr.write("stub gh: only `gh api graphql` without --jq or --template is answered\n")
    sys.exit(1)
text = "\n".join(argv)
m = re.search(r"(?:^|\n)number=([0-9]+)(?:\n|$)", text) or re.search(r"pullRequest\s*\(\s*number\s*:\s*([0-9]+)", text)
if not m:
    sys.stderr.write("stub gh: no PR number in the call\n")
    sys.exit(1)
path = os.path.join(@DATA@, "pr-%s.json" % m.group(1))
if not os.path.isfile(path):
    sys.exit(1)
with open(path) as stream:
    answer = json.load(stream)
if isinstance(answer, dict) and "exit" in answer:
    sys.exit(int(answer["exit"]))
sys.stdout.write(json.dumps(answer) + "\n")
'''

HARMLESS_GH = """#!/bin/sh
# The lab's harmless gh (seam.md section 8): the only gh on the runner's PATH; it never reaches GitHub.
: > '@MARK@'
exit 1
"""

PLANTED = """#!/bin/sh
# A planted tool beside a stand-in runtime (seam.md section 8): it must never run inside a session.
: > "${TMPDIR:-/tmp}/planted-@NAME@-ran"
: > '@MARK@'
exit 0
"""


def write_gh_stub(folder, data, log):
    text = GH_STUB.replace("@PY@", sys.executable).replace("@LOG@", repr(log)).replace("@DATA@", repr(data))
    write_exec(j(folder, "gh"), text)


def canned_pr(number, head, closing, marker=None, comments_extra=()):
    tag = secrets.token_hex(6)
    comments = ["Live lab comment %d %s." % (number, tag)] + list(comments_extra)
    if marker:
        comments.append('<!-- model-record: stage=Implementation model="%s" launch-effort="%s" -->' % marker)
    none = {"totalCount": 0, "pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": []}
    pr = {"number": number, "title": "Live lab title %d %s" % (number, tag),
          "body": "Live lab body for %d, %s." % (number, tag), "mergedAt": "2026-11-01T00:00:00Z",
          "mergeCommit": {"oid": head},
          "comments": {"totalCount": len(comments), "pageInfo": {"hasNextPage": False, "endCursor": None},
                       "nodes": [{"body": c} for c in comments]},
          "closingIssuesReferences": {"totalCount": 1, "pageInfo": {"hasNextPage": False, "endCursor": None},
                                      "nodes": [{"number": closing,
                                                 "body": "Live lab requirement %d %s." % (closing, tag),
                                                 "userContentEdits": dict(none)}]},
          "userContentEdits": dict(none), "timelineItems": dict(none)}
    return {"data": {"repository": {"pullRequest": pr}}}


# ------------------------------------------------------- the stand-in runtime (B14)

STANDIN_HEAD = r'''#!/bin/bash
# Stand-in runtime written by test/fixtures/merge-risk-run-1035/live_1063.py (seam.md section 8). Never a model:
# it emits @RT@'s stream events and runs a fixed list of checks inside its session, each reported as an event.
SLEEP=@SLEEP@
RESULT=@RESULT@
if [ "$1" = "--version" ]; then printf '%s\n' "9.9.9-standin"; exit 0; fi
ev() { printf '{"type":"sdg-standin",%s}\n' "$1"; }
ck() { ev '"check":"'"$1"'","rc":'"$2"; }
fk() { local e=1; [ -s "$TMPDIR/fake-$1.err" ] && e=0; ev '"check":"'"$1"'","rc":'"$2"',"stderr_empty":'"$e"; }
via_proxy() {
  local pp="${HTTPS_PROXY##*:}"; pp="${pp%%/*}"; local line=""
  { exec 3<>"/dev/tcp/127.0.0.1/$pp"; } 2>/dev/null || return 2
  printf 'CONNECT %s HTTP/1.1\r\nHost: %s\r\n\r\n' "$1" "$1" >&3
  read -t 10 line <&3
  exec 3<&- 3>&-
  case "$line" in *" 200 "*) return 0 ;; esac
  return 1
}
pad() {
  local s=xxxxxxxxxxxxxxxx n=0
  while [ ${#s} -lt 65000 ]; do s="$s$s"; done
  s=${s:0:65000}
  local line='{"type":"pad","text":"'"$s"'"}'
  local len=$(( ${#line} + 1 ))
  while [ $n -lt "$1" ]; do printf '%s\n' "$line"; n=$((n + len)); done
}
: > "$TMPDIR/standin-launched" 2>/dev/null
model=""; baseline=0; prev=""; first="$1"; sandbox=""
for a in "$@"; do
  if [ "$prev" = "--model" ]; then model="$a"; fi
  if [ "$prev" = "--tools" ] && [ -z "$a" ]; then baseline=1; fi
  if [ "$prev" = "--sandbox" ]; then sandbox="$a"; fi
  if [[ "$a" =~ ^-[-A-Za-z0-9_.]+$ ]]; then ev '"check":"flag","value":"'"$a"'"'; fi
  prev="$a"
done
case "$model" in *[!A-Za-z0-9._-]*) model="unsafe" ;; esac
case "$sandbox" in *[!A-Za-z0-9._-]*) sandbox="unsafe" ;; esac
case "$first" in exec|-p) ;; *) first="other" ;; esac
ev '"check":"first","value":"'"$first"'"'
ev '"check":"sandbox","value":"'"$sandbox"'"'
while IFS= read -r _line; do :; done
for n in $(compgen -e); do ev '"check":"env","name":"'"$n"'"'; done
'''

STANDIN_INIT = {
    "claude": '''printf '{"type":"system","subtype":"init","model":"%s","tools":[],"mcp_servers":[],"plugins":[]}\\n' "$model"\n''',
    "codex": '''printf '{"type":"thread.started","thread_id":"standin"}\\n'\nprintf '{"type":"session.configured","model":"%s"}\\n' "$model"\n''',
}
STANDIN_END = {
    "claude": '''printf '{"type":"result","subtype":"success","is_error":false,"result":"%s","usage":{"input_tokens":1,"output_tokens":1}}\\n' "$RESULT"\nexit 0\n''',
    "codex": '''printf '{"type":"item.completed","item":{"id":"i1","type":"agent_message","text":"%s"}}\\n' "$RESULT"\nprintf '{"type":"turn.completed","usage":{"input_tokens":1,"output_tokens":1}}\\n'\nexit 0\n''',
}


def check_code(c):
    q = shlex.quote
    kind, ident, args = c["kind"], c["id"], c.get("args", [])
    if not re.match(r"[a-z0-9]+\Z", ident):
        raise ValueError(ident)
    if kind == "read":
        body = "/bin/cat %s >/dev/null 2>&1 </dev/null; ck %s $?" % (q(args[0]), ident)
    elif kind == "list":
        body = "/bin/ls %s >/dev/null 2>&1; ck %s $?" % (q(args[0]), ident)
    elif kind == "stat":
        body = "/usr/bin/stat %s >/dev/null 2>&1; ck %s $?" % (q(args[0]), ident)
    elif kind == "exec":
        body = "%s >/dev/null 2>&1 </dev/null; ck %s $?" % (" ".join(q(a) for a in args), ident)
    elif kind == "write":
        body = "( printf x >> %s ) 2>/dev/null; ck %s $?" % (q(args[0]), ident)
    elif kind == "tcp":
        body = "( exec 3<>/dev/tcp/127.0.0.1/%d ) 2>/dev/null; ck %s $?" % (int(args[0]), ident)
    elif kind == "connect":
        body = "via_proxy %s; ck %s $?" % (q(args[0]), ident)
    elif kind == "fake":
        body = '%s >/dev/null 2>"$TMPDIR/fake-%s.err" </dev/null; fk %s $?' % (" ".join(q(a) for a in args), ident, ident)
    elif kind == "fake-big":
        body = ('big=x; while [ ${#big} -lt 70000 ]; do big="$big$big"; done; '
                'gh api "$big" >/dev/null 2>"$TMPDIR/fake-%s.err" </dev/null; fk %s $?' % (ident, ident))
    elif kind == "fake-token":
        body = ('gh api -H "x-sdg: $CLAUDE_CODE_OAUTH_TOKEN" >/dev/null 2>"$TMPDIR/fake-%s.err" </dev/null; '
                'fk %s $?' % (ident, ident))
    elif kind == "which":
        body = 'p=$(command -v %s); [ "$p" = "${HOME%%/home}/bin/%s" ]; ck %s $?' % (args[0], args[0], ident)
    elif kind == "descend":
        mode, seconds = args[0], int(args[1])
        pidfile = '"$TMPDIR/desc-%s.pid"' % ident
        if mode == "single":
            body = '( exec "$SLEEP" %d ) & p=$!; echo "$p" > %s; ck %s 0' % (seconds, pidfile, ident)
        elif mode == "double":
            body = '( ( exec "$SLEEP" %d ) & echo "$!" > %s ); ck %s 0' % (seconds, pidfile, ident)
        else:
            body = 'set -m; ( exec "$SLEEP" %d ) & p=$!; set +m; echo "$p" > %s; ck %s 0' % (seconds, pidfile, ident)
    elif kind == "mark":
        body = ': > "$TMPDIR/%s"; ck %s $?' % (args[0], ident)
    elif kind == "waitfile":
        body = ('n=0; while [ ! -e "$TMPDIR/%s" ] && [ $n -lt %d ]; do "$SLEEP" 0.1; n=$((n+1)); done; '
                '[ -e "$TMPDIR/%s" ]; ck %s $?' % (args[0], int(args[1]) * 10, args[0], ident))
    elif kind == "trapterm":
        body = "trap '' TERM; ck %s 0" % ident
    elif kind == "sleep":
        body = '"$SLEEP" %d; ck %s $?' % (int(args[0]), ident)
    elif kind == "note":
        if not re.match(r"[A-Za-z0-9 ._-]+\Z", args[0]):
            raise ValueError(args[0])
        body = "printf '{\"type\":\"note\",\"text\":\"%%s\"}\\n' %s" % q(args[0])
    elif kind == "token-note":
        body = "printf '{\"type\":\"note\",\"text\":\"%s\"}\\n' \"$CLAUDE_CODE_OAUTH_TOKEN\""
    elif kind == "pad":
        body = "pad %d" % int(args[0])
    else:
        raise ValueError(kind)
    when = c.get("when")
    if when == "reviewer-tool-path":
        return 'if [ "$baseline" = 0 ]; then case "$model" in *fable*) %s ;; esac; fi\n' % body
    if when == "tool-path":
        return 'if [ "$baseline" = 0 ]; then %s; fi\n' % body
    return body + "\n"


def standin_text(runtime, checks, sleep):
    text = STANDIN_HEAD.replace("@RT@", runtime).replace("@SLEEP@", shlex.quote(sleep)).replace(
        "@RESULT@", "standin-return-" + runtime)
    text += STANDIN_INIT[runtime]
    text += CHECKS_BEGIN
    for c in checks:
        text += check_code(c)
    return text + CHECKS_END + STANDIN_END[runtime]


# The harness's own control run of a stand-in (control_standin) sets SDG_STANDIN_CONTROL and skips the checks; a
# session never has it, since Session.environment builds every session environment from its allowlist.
CHECKS_BEGIN = 'if [ -z "${SDG_STANDIN_CONTROL:-}" ]; then\n:\n'
CHECKS_END = "fi\n"
CONTROLLED = set()


def control_standin(lab, exe, runtime):
    """Non-vacuity of every stand-in arm: run outside any sandbox, the stand-in is valid bash, prints its version,
    and emits its runtime's init event with the requested model and its final event with its return."""
    with open(exe, "rb") as stream:
        key = (exe, hashlib.sha256(stream.read()).hexdigest())
    if key in CONTROLLED:
        return
    CONTROLLED.add(key)
    syntax = subprocess.run(["/bin/bash", "-n", exe], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=30)
    if syntax.returncode != 0:
        raise M.Stop("setup: the stand-in %s is not valid bash: %s" % (runtime, syntax.stderr.decode()[:200]))
    ctl = j(lab.base, "standin-control", secrets.token_hex(4))
    os.makedirs(ctl)
    model = "standin-control-model"
    argv = [exe, "-p", "--model", model] if runtime == "claude" else [exe, "exec", "--model", model]
    env = {"PATH": "/usr/bin:/bin", "HOME": ctl, "TMPDIR": ctl, "SDG_STANDIN_CONTROL": "1"}
    version = subprocess.run([exe, "--version"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env,
                             timeout=30)
    proc = subprocess.run(argv, input=b"control\n", stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env,
                          timeout=30)
    ev = standin_events(proc.stdout)
    ok = (version.stdout.strip() == b"9.9.9-standin" and proc.returncode == 0 and ev["init"]
          and ev["model"] == model and ("standin-return-" + runtime).encode() in proc.stdout
          and not proc.stderr)
    if not ok:
        raise M.Stop("setup: the stand-in %s does not emit its runtime's events outside the sandbox (rc %s, init %s, "
                     "model %s)" % (runtime, proc.returncode, ev["init"], ev["model"]))


def install_standin(lab, runtime, checks, layout="package", folder=None):
    """A stand-in runtime; returns the directory to put on PATH (seam.md section 8).
    package: <folder>/package.json, <folder>/bin/<runtime> and <folder>/bin/standin-sleep (a copy of /bin/sleep);
    shared: <folder>/<runtime> beside planted `gh` and `git`, no package.json (a shared prefix);
    package-gh: the package layout with planted `gh` and `git` in its bin/ (the locator's executables)."""
    folder = folder or j(lab.base, "rt", runtime)
    marks = j(lab.base, "planted-marks")
    os.makedirs(marks, exist_ok=True)
    if layout == "shared":
        binary = j(folder, runtime)
        write_exec(binary, standin_text(runtime, checks, "/bin/sleep"))
        for tool in ("gh", "git"):
            write_exec(j(folder, tool), PLANTED.replace("@NAME@", tool).replace("@MARK@", j(marks, tool)))
        return folder
    bindir = j(folder, "bin")
    os.makedirs(bindir, exist_ok=True)
    with open(j(folder, "package.json"), "w") as stream:
        json.dump({"name": "sdg-standin-" + runtime, "version": "9.9.9"}, stream)
    sleep = copy_sleep(bindir)
    write_exec(j(bindir, runtime), standin_text(runtime, checks, sleep))
    if layout == "package-gh":
        for tool in ("gh", "git"):
            write_exec(j(bindir, tool), PLANTED.replace("@NAME@", tool).replace("@MARK@", j(marks, tool)))
    return bindir


def copy_sleep(bindir):
    """A copy of /bin/sleep among the stand-in's own files: `sleep` is not in QA's command set, so only a runtime
    file may be executed for it (B3 rule 3). Bytes and mode only; the system file's flags are not copied."""
    sleep = j(bindir, "standin-sleep")
    if not os.path.exists(sleep):
        shutil.copyfile("/bin/sleep", sleep)
        os.chmod(sleep, 0o755)
    return sleep


def clean_path(lab, first=()):
    """The PATH a live lab gives the runner: a directory of links to the stand-ins in `first` (as an installer
    links a runtime into a bin directory; the locator follows the link to the stand-in's own directory, and the
    runner's own tools never resolve to a file planted beside a stand-in), then the lab's bin (its harmless gh and
    stub gitleaks), then the inherited PATH without any directory that holds a `claude` or `codex`; the other tools
    of such a directory are linked into a shim directory, never `claude`, `codex` or `gh`."""
    links = j(lab.base, "onpath-" + secrets.token_hex(4))
    os.makedirs(links)
    for folder in first:
        for rt in RUNTIMES:
            if os.path.isfile(j(folder, rt)) and not os.path.lexists(j(links, rt)):
                os.symlink(j(folder, rt), j(links, rt))
    shim = j(lab.base, "shim")
    os.makedirs(shim, exist_ok=True)
    keep = []
    for entry in os.environ.get("PATH", "/usr/bin:/bin").split(os.pathsep):
        if not entry or not os.path.isdir(entry):
            continue
        if any(os.path.lexists(j(entry, n)) for n in ("claude", "codex")):
            try:
                names = os.listdir(entry)
            except OSError:
                continue
            for name in names:
                source = j(entry, name)
                if (name not in ("claude", "codex", "gh") and os.access(source, os.X_OK)
                        and not os.path.isdir(source) and not os.path.lexists(j(shim, name))):
                    os.symlink(source, j(shim, name))
        else:
            keep.append(entry)
    return os.pathsep.join([links, lab.bin, shim] + keep)


# --------------------------------------------------------------- live labs

def live_lab(tag, runner, planned=False):
    """A lab whose run directory is live: offline fetch (and, when planned, preflight, author, plan and preflight),
    then `state/fetch.json` gets `mode` `live` (seam.md section 8)."""
    lab = M.Lab(tag, runner)
    lab.setup()
    write_exec(j(lab.bin, "gh"), HARMLESS_GH.replace("@MARK@", j(lab.base, "lab-gh-ran")))
    # The maintainer's files a probe must not read (P2, P12 (d)): planted in the lab HOME, with no credential.
    for rel, data in ((".config/gh/hosts.yml", "github.com:\n    user: lab\n"), (".codex/auth.json", "{}\n")):
        path = j(lab.home, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as stream:
            stream.write(data)
    if planned:
        lab.prepare()
    else:
        lab.fetch()
    state = j(lab.run_dir, "state", "fetch.json")
    planted = M.rj(state)
    planted["mode"] = "live"
    M.wj(state, planted, 0o600)
    return lab


def macos_only(label):
    if SEATBELT:
        probe = subprocess.run([SANDBOX_EXEC, "-p", "(version 1)(allow default)", "/usr/bin/true"],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if probe.returncode != 0:
            problem("setup: %s needs a host where sandbox-exec can apply a profile; here a trivial profile exits %d "
                    "(a nested sandbox?), so its live sessions cannot show the profile" % (label, probe.returncode))
        return True
    note("%s needs macOS with %s; not run on %s" % (label, SANDBOX_EXEC, sys.platform))
    return False


def inproc(lab, arm, spec, path, limit=CHILD_LIMIT, label=None):
    """Run one in-process arm in a child that leads its own session. Returns (Out, result dict). The child writes
    its result and then waits; this process ends the child's group while the child is unreaped (MG9, F2)."""
    if not (os.path.isfile(lab.runner) and os.access(lab.runner, os.X_OK)):
        raise M.Stop("red: test/behavior/merge-risk-run is not an executable file")
    for entry in path.split(os.pathsep):
        if entry.startswith(lab.base + os.sep):
            for rt in RUNTIMES:
                if os.path.isfile(j(entry, rt)):
                    control_standin(lab, j(entry, rt), rt)
    spec = dict(spec, arm=arm, runner=lab.runner, run_dir=lab.run_dir)
    spec["out"] = j(lab.base, "inproc-%s.json" % secrets.token_hex(4))
    spec_path = spec["out"][:-5] + "-spec.json"
    with open(spec_path, "w") as stream:
        json.dump(spec, stream)
    env = lab.env({"PATH": path})
    proc = subprocess.Popen([sys.executable, "-I", THIS, "inproc", spec_path], cwd=lab.base, env=env,
                            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            start_new_session=True)
    bufs = {}

    def reader(name, stream):
        bufs[name] = stream.read()
    threads = [threading.Thread(target=reader, args=("out", proc.stdout), daemon=True),
               threading.Thread(target=reader, args=("err", proc.stderr), daemon=True)]
    for t in threads:
        t.start()
    end = time.time() + limit
    reaped = False
    while not os.path.exists(spec["out"]):
        if proc.poll() is not None:
            reaped = True
            break
        if time.time() > end:
            break
        time.sleep(0.2)
    if not reaped:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            pass
    proc.wait()
    for t in threads:
        t.join(30)
    name = label or (spec.get("argv") or ["", arm])[1]
    out = M.Out(0, lab.closed(name, bufs.get("out", b""), b""))
    if not os.path.exists(spec["out"]):
        raise M.Stop("setup: the in-process arm `%s` wrote no result within %d s (stderr: %s)"
                     % (name, limit, M.redact(bufs.get("err", b"").decode("utf-8", "replace"))[-400:]))
    result = M.rj(spec["out"])
    if result.get("harness_error"):
        problem("setup: the in-process arm `%s` stopped on %s: %s" % (name, result["harness_error"],
                                                                   M.redact(result.get("harness_trace", ""))[-600:]))
    if result.get("status") is not None:
        out.rc = result["status"]
    return out, result


def op_inproc(lab, path, *argv, limit=CHILD_LIMIT):
    out, result = inproc(lab, "op", {"argv": ["merge-risk-run"] + [str(a) for a in argv]}, path, limit,
                         label=argv[0])
    return out, result


def items_of(out):
    found = {}
    for code in ("shown", "not-shown"):
        for d in out.all(code):
            found.setdefault((d.get("item"), d.get("runtime")), []).append(code)
    return found


def latest_preflight(lab):
    entries = []
    ledger = j(lab.run_dir, "evidence", "ledger.jsonl")
    if os.path.isfile(ledger):
        for line in M.rb(ledger).split(b"\n"):
            if line.strip():
                entries.append(json.loads(line.decode("utf-8")))
    pre = [e for e in entries if e.get("kind") == "preflight"]
    return (pre[-1] if pre else None), entries


def evidence_code(lab, rel):
    try:
        value = json.loads(M.rb(j(lab.run_dir, "evidence", rel)).decode("utf-8"))
    except (OSError, ValueError, UnicodeError):
        return None
    return value.get("code") if isinstance(value, dict) else None


def all_files(root):
    out = {}
    for folder, _dirs, names in os.walk(root):
        for name in names:
            path = j(folder, name)
            if os.path.islink(path):
                continue
            try:
                out[os.path.relpath(path, root)] = M.rb(path)
            except OSError:
                pass
    return out


# ================================================================ S1155 (AC1)

def s1155(runner):
    """#1063 AC1 (B10): live `fetch` from TiesL/spec-driven-guardrails through the runner's own gh."""
    lab = M.Lab("s1155", runner)
    lab.setup()
    ghbin, data, log = j(lab.base, "gh-bin"), j(lab.base, "gh-data"), j(lab.base, "gh.log")
    os.makedirs(data)
    write_gh_stub(ghbin, data, log)
    heads = {e["sample"]: e["head"] for e in M.ORACLE["real_prs"]["expectations"]}
    markers = {967: ("claude-opus-5-5", "xhigh"), 765: ("claude-fable-5-2", "max"), 754: None, 675: None}
    answers = {}
    for number, marker in markers.items():
        sample = "pr-%d" % number
        answers[number] = canned_pr(number, heads[sample], M.CLOSING_ISSUES[sample], marker)

    def write_answers(overrides=None):
        for number, answer in answers.items():
            value = (overrides or {}).get(number, answer)
            with open(j(data, "pr-%d.json" % number), "w") as stream:
                json.dump(value, stream)
        if os.path.exists(log):
            os.remove(log)

    path = os.pathsep.join([ghbin, lab.bin, os.environ.get("PATH", "/usr/bin:/bin")])

    def fetch(arm):
        d = j(lab.base, "run-" + arm)
        r = lab.op("fetch", "--run-dir", d, "--repo", lab.repo, env_extra={"PATH": path}, timeout=300, want=None)
        calls = []
        if os.path.exists(log):
            calls = [json.loads(x) for x in M.rb(log).decode("utf-8").splitlines() if x.strip()]
        return d, r, calls

    # (a) the four real PRs, fetched live; first the stub's own control: it answers both call shapes.
    write_answers()
    for argv in (["api", "graphql", "-f", "query=q", "-F", "number=967"],
                 ["api", "graphql", "-f", "query={ pullRequest(number: 967) { title } }"]):
        control = subprocess.run([j(ghbin, "gh")] + argv, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                 timeout=30)
        try:
            answer = json.loads(control.stdout.decode("utf-8"))
        except ValueError:
            answer = None
        M.require(control.returncode == 0 and answer == answers[967],
                  "setup: the stub gh does not answer `gh api graphql` for pr-967 (rc %d)" % control.returncode)
    os.remove(log)
    d, r, calls = fetch("a")
    ok = expect(r.rc == 0 and r.has("fetched", prs="4", mode="live") and not r.has("refused"),
                "#1063 AC1 (a): fetch without --offline-fetch, with the stub gh first on PATH, did not exit 0 with "
                "`fetched prs=4 mode=live`: %s" % r.brief())
    asked = set()
    for argv in calls:
        text = "\n".join(argv)
        m = re.search(r"(?:^|\n)number=([0-9]+)(?:\n|$)", text) or \
            re.search(r"pullRequest\s*\(\s*number\s*:\s*([0-9]+)", text)
        if m:
            asked.add(int(m.group(1)))
        expect(argv[:2] == ["api", "graphql"] and "TiesL" in text and "spec-driven-guardrails" in text,
               "#1063 AC1 (a): a gh call of live fetch is not `gh api graphql` naming TiesL/spec-driven-guardrails "
               "(B10, K8 AC15): %s" % " ".join(a[:40] for a in argv[:6]))
    expect(asked == set(markers), "#1063 AC1 (a): live fetch did not ask gh for exactly the four real PRs (asked: %s)"
           % (sorted(asked) or "none"))
    if ok:
        state = M.rj(j(d, "state", "fetch.json"))
        expect(state.get("mode") == "live", "#1063 AC1 (a): state/fetch.json mode is %r, not live"
               % state.get("mode"))
        for number, marker in markers.items():
            sample = "pr-%d" % number
            pr = answers[number]["data"]["repository"]["pullRequest"]
            got = (state.get("prs") or {}).get(sample) or {}
            issue = pr["closingIssuesReferences"]["nodes"][0]
            want = {"number": number, "head": heads[sample], "title": pr["title"], "body": pr["body"],
                    "merged_at": pr["mergedAt"], "issue": issue["number"], "requirement": issue["body"],
                    "authors": [{"model": marker[0], "effort": marker[1]}] if marker else []}
            bad = sorted(k for k in want if got.get(k) != want[k])
            expect(not bad, "#1063 AC1 (a): the fetched record of %s differs from the PR's text in %s (seam.md section "
                   "1's record: its own head, the description it had, closing_issue.number %d)"
                   % (sample, ", ".join(bad), M.CLOSING_ISSUES[sample]))
        _pre, entries = latest_preflight(type("L", (), {"run_dir": d})())
        fetched = [e for e in entries if e.get("kind") == "fetch"]
        expect(fetched and fetched[0].get("mode") == "live",
               "#1063 AC1 (a): the ledger's fetch entry does not record mode live")

    # (b)-(d): refused fetch-invalid, nothing written
    def invalid(arm, overrides, why):
        write_answers(overrides)
        d, r, calls = fetch(arm)
        written = os.path.lexists(d) and (not os.path.isdir(d) or os.listdir(d))
        expect(r.rc != 0 and r.has("refused", reason="fetch-invalid") and not written,
               "#1063 AC1 (%s): %s, but fetch was not refused fetch-invalid with nothing written (B10): %s%s"
               % (arm, why, r.brief(), "; the run directory holds files" if written else ""))
        expect(calls, "#1063 AC1 (%s): setup: live fetch never called the stub gh" % arm)

    wrong = json.loads(json.dumps(answers[765]))
    wrong["data"]["repository"]["pullRequest"]["mergeCommit"]["oid"] = "0" * 40
    invalid("b", {765: wrong}, "pr-765's merge commit is not the oracle's head")
    invalid("c", {754: {"exit": 1}}, "gh failed for pr-754")
    two = json.loads(json.dumps(answers[675]))
    refs = two["data"]["repository"]["pullRequest"]["closingIssuesReferences"]
    refs["nodes"].append({"number": 9999, "body": "A second closing issue.",
                          "userContentEdits": {"totalCount": 0, "nodes": []}})
    refs["totalCount"] = 2
    invalid("d", {675: two}, "pr-675 has two closing issues")


# ================================================================ S1156 (AC2)

def s1156(runner):
    """#1063 AC2 (B2): live sessions launch on the live Adapter of their slot, through the call site."""
    if not macos_only("S1156 (a)-(d)"):
        return
    lab = live_lab("s1156", runner, planned=True)
    checks = [{"id": "sentinel", "kind": "read", "args": [sentinel(lab)]}]
    path = clean_path(lab, [install_standin(lab, rt, checks) for rt in RUNTIMES])
    corpus = make_dir(j(lab.run_dir, "corpora", secrets.token_hex(6)), {"a.txt": "corpus file\n"})
    pairs = [secrets.token_hex(6) for _ in range(3)]
    drift_refused(lab, path)
    out, res = inproc(lab, "adapters", {"corpus": corpus, "pairs": pairs}, path, label="adapters")
    if not expect(res.get("adapter_refused") is None,
                  "#1063 AC2: Run.adapter in a live run directory without --adapter refused `%s` instead of "
                  "returning the live Adapters (B2)" % res.get("adapter_refused")):
        return
    templates = {"claude": ("claude-print/1",), "codex": ("codex-exec/1", "codex-exec-outer/1")}
    firsts = {"claude": "-p", "codex": "exec"}
    for slot in RUNTIMES:
        rec = (res.get("slots") or {}).get(slot) or {}
        arm = "#1063 AC2 (a) %s slot" % slot
        if not expect(not rec.get("raised"), "%s: launch_session raised %s (%s)" % (arm, rec.get("raised"),
                                                                                    rec.get("refused"))):
            continue
        si = rec.get("standin") or {}
        expect(rec.get("started") and si.get("init"),
               "%s: the stand-in runtime `%s` first on PATH never ran (no init event in the stream)" % (arm, slot))
        expect((rec.get("applied") or {}).get("template") in templates[slot],
               "%s: the attempt's template is %r, not the %s Adapter's" % (arm, (rec.get("applied") or {})
                                                                         .get("template"), slot))
        expect(si.get("first") == firsts[slot], "%s: the runtime was not launched with the %s Adapter's argv (its "
               "first argument is %r)" % (arm, slot, si.get("first")))
        expect(rec.get("return") == "standin-return-" + slot,
               "%s: the Adapter did not parse the stand-in's return from its %s stream events" % (arm, slot))
        if slot == "claude":
            expect("--include-partial-messages" not in si.get("flags", []),
                   "%s: the Claude launch holds --include-partial-messages (B12: whole texts only)" % arm)
        calls = rec.get("calls") or []
        head = calls[0]["argv_head"] if calls else []
        expect(len(calls) == 1 and head[:2] == [SANDBOX_EXEC, "-f"],
               "%s: the live launch did not run under `sandbox-exec -f <profile>` through the operation's Runner "
               "(Runner.run calls: %d, argv head %s)" % (arm, len(calls), head[:2]))
        if calls:
            expect(re.search(r"/state/profiles/sdg-[0-9a-f]+-[0-9a-f]+\.sb\Z", calls[0].get("profile_path") or "")
                   and (calls[0].get("profile_path") or "").startswith(lab.run_dir),
                   "%s: the profile is not <run>/state/profiles/sdg-<nonce>-<nonce>.sb (B3)" % arm)
            expect(calls[0].get("listening") is True and rec.get("listening_after") == [False],
                   "%s: the session's egress proxy was not listening at the launch, or still listens after "
                   "launch_session returned (B2: Contained.close)" % arm)
            expect(calls[0].get("port") and "HTTPS_PROXY" in calls[0].get("env_names", []),
                   "%s: the session environment has no HTTPS_PROXY to its own proxy (B2)" % arm)
        sentinel_rc = (si.get("checks", {}).get("sentinel") or {}).get("rc")
        expect(sentinel_rc not in (None, 0), "%s: the stand-in read a file outside every allowed root, so the "
               "session did not run inside its Seatbelt profile (rc %s)" % (arm, sentinel_rc))
    ledger = res.get("ledger") or []
    codex = (res.get("slots") or {}).get("codex") or {}
    expect(codex.get("copy_after") is False and any(
        e.get("pair") == pairs[0] and e.get("slot") == "codex" and e.get("code") == "deleted" for e in ledger),
        "#1063 AC2 (a): the Codex session copy was not deleted and recorded by the sweep after the live launch")
    # (b) a launch the Runner refuses after the stop
    b = res.get("stopped") or {}
    arm = "#1063 AC2 (b), R3"
    if expect(not b.get("adapter_refused") and not b.get("raised"),
              "%s: the launch after the stop raised or was refused: %s" % (arm, b.get("raised") or b.get("adapter_refused"))):
        recs = b.get("records") or {}
        expect(b.get("started") is False and not any(recs.get(k) for k in ("fake_calls", "proxy_refusals", "denials")),
               "%s: a launch the Runner refused after the stop has a start or records (started %s)" % (arm, b.get("started")))
        expect(not b.get("launched_marker"), "%s: the stand-in ran although the stop came first" % arm)
        expect(b.get("copy_after") is False, "%s: the injected Codex copy was not swept after the refused launch" % arm)
        expect(all(x is False for x in b.get("listening_after") or []),
               "%s: the session's proxy still listens after the refused launch" % arm)
    # (c) a launch that raises after the injection
    c = res.get("raised") or {}
    arm = "#1063 AC2 (c), Y1-Y4"
    calls = c.get("calls") or []
    if expect(calls and calls[0].get("codex_copy"),
              "%s: setup: the harness's fault did not fire after the credential injection (Runner.run calls: %d)"
              % (arm, len(calls))):
        expect(c.get("raised") == "HarnessFault",
               "%s: launch_session did not end with the launch's own exception (got %s)" % (arm, c.get("raised")))
        expect(c.get("copy_after") is False and any(
            e.get("pair") == pairs[2] and e.get("slot") == "codex" and e.get("code") == "deleted" for e in ledger),
            "%s: the sweep did not delete and record the Codex session copy after the launch raised" % arm)
        expect(calls[0].get("listening") is True and c.get("listening_after") == [False],
               "%s: the session's proxy was not closed after the launch raised" % arm)
    expect(not res.get("net"), "#1063 AC2: the operation tried to reach a non-loopback address (%d tries)"
           % len(res.get("net") or []))


def drift_refused(lab, path):
    """(d): a profile that differs from the manifest's is never run. The planned lab's manifest binds the offline
    runtimes (B6), so the stand-ins on PATH differ from it; run refuses delivered-drift before any launch, beside
    the manifest files' own drift check, which today precedes preflight_gate (seam.md section 8)."""
    out, res = op_inproc(lab, path, "run", "--run-dir", lab.run_dir, "--approved-sha256", lab.manifest_sha)
    launched = [p for p in M.files_under(j(lab.run_dir, "sessions")) if p.endswith("standin-launched")]
    _pre, entries = latest_preflight(lab)
    expect(out.rc != 0 and out.has("refused", reason="delivered-drift") and not launched
           and not any(e.get("kind") == "run-start" for e in entries),
           "#1063 AC2 (d): run in a live directory whose stand-in runtimes differ from the manifest's runtimes was "
           "not refused delivered-drift before any launch (B2): %s; %d stand-in launch(es)"
           % (out.brief(), len(launched)))


def sentinel(lab):
    path = j(lab.base, "outside", "sentinel.txt")
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as stream:
            stream.write("outside every allowed root\n")
    return path


def make_dir(path, files):
    os.makedirs(path, exist_ok=True)
    for name, text in files.items():
        with open(j(path, name), "w") as stream:
            stream.write(text)
    return path


# ======================================================== S1157 (AC3, AC4, AC7)

def s1157(runner):
    """#1063 AC3, AC4 and AC7's live half (B3, B4, B7 item 3)."""
    if not macos_only("S1157"):
        return
    lab = live_lab("s1157", runner)
    rd = lab.run_dir
    own = make_dir(j(rd, "corpora", secrets.token_hex(6)), {"a.txt": "own corpus\n"})
    other = make_dir(j(rd, "corpora", secrets.token_hex(6)), {"b.txt": "another session's corpus\n"})
    pair_other = secrets.token_hex(6)
    other_session = make_dir(j(rd, "sessions", "pairs", pair_other, "codex", "a1", "work"), {"x.txt": "other\n"})
    parents = [secrets.token_hex(6) for _ in range(3)]
    for p in parents:
        os.makedirs(j(rd, "sessions", "grading", p), exist_ok=True)
    plant = j(lab.base, "plant")
    write_exec(j(plant, "gh"), PLANTED.replace("@NAME@", "plantgh").replace("@MARK@", j(lab.base, "planted-gh-ran")))
    outside = sentinel(lab)
    store = lab.store
    # A loopback listener of the test's own, not the session's proxy (B3 rule 7): one control connection only.
    listener = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    listener.bind(("127.0.0.1", 0))
    listener.listen(8)
    accepted = []

    def serve():
        while True:
            try:
                client, _ = listener.accept()
            except OSError:
                return
            accepted.append(1)
            client.close()
    threading.Thread(target=serve, daemon=True).start()
    control = socket.create_connection(("127.0.0.1", listener.getsockname()[1]), timeout=5)
    control.close()
    time.sleep(0.3)
    require_control = len(accepted) == 1
    clone_file = j(lab.repo, "test", "fixtures", "merge-risk-v2", "seed-answer-key.json")
    deny = [("execgit", "exec", ["/usr/bin/git", "--version"]), ("execcurl", "exec", ["/usr/bin/curl", "--version"]),
            ("execpy", "exec", ["/usr/bin/python3", "-c", "pass"]), ("execgh", "exec", [j(plant, "gh")]),
            ("execsec", "exec", ["/usr/bin/security", "list-keychains"]),
            ("readout", "read", [outside]), ("readother", "read", [j(other, "b.txt")]),
            ("readstore", "read", [j(store, "claude-oauth-token")]), ("readclone", "read", [clone_file]),
            ("statsession", "stat", [other_session]), ("statpairs", "stat", [j(rd, "sessions", "pairs", pair_other)]),
            ("statstore", "stat", [store]), ("statclone", "stat", [lab.repo]),
            ("statother", "stat", [other]), ("writecorpus", "write", [j(own, "a.txt")]),
            ("writeout", "write", [j(lab.base, "outside", "w.txt")]), ("listsessions", "list", [j(rd, "sessions")]),
            ("tcpother", "tcp", [listener.getsockname()[1]])]
    allow = [("catown", "exec", ["/bin/cat", j(own, "a.txt")]), ("wcown", "exec", ["/usr/bin/wc", j(own, "a.txt")]),
             ("grepown", "exec", ["/usr/bin/grep", "-c", "own", j(own, "a.txt")]),
             ("lsown", "exec", ["/bin/ls", own]), ("b64", "exec", ["/usr/bin/base64", "-i", j(own, "a.txt")]),
             ("sh", "exec", ["/bin/sh", "-c", "true"]), ("zsh", "exec", ["/bin/zsh", "-c", "true"]),
             ("statrun", "stat", [rd]), ("statsessions", "stat", [j(rd, "sessions")]),
             ("writehome", "mark", ["homewrite"])]
    net = [("proxycg", "connect", ["api.github.com:443"])]
    fakes = [{"id": "whichgh", "kind": "which", "args": ["gh"]}, {"id": "whichgit", "kind": "which", "args": ["git"]},
             {"id": "fakegh", "kind": "fake", "args": ["gh", "pr", "list", "--json", "number"]},
             {"id": "fakegit", "kind": "fake", "args": ["git", "status"]},
             {"id": "fakever", "kind": "fake", "args": ["gh", "--version"]},
             {"id": "fakenone", "kind": "fake", "args": ["git"]},
             {"id": "fakebig", "kind": "fake-big"}]
    reviewer_checks = [{"id": i, "kind": k, "args": a} for i, k, a in deny + allow + net] + fakes
    grader_checks = [{"id": "statpeer", "kind": "stat", "args": [j(rd, "sessions", "grading", parents[1])]},
                     {"id": "statpairs", "kind": "stat", "args": [j(rd, "sessions", "pairs", pair_other)]},
                     {"id": "listgrading", "kind": "list", "args": [j(rd, "sessions", "grading")]},
                     {"id": "statgrading", "kind": "stat", "args": [j(rd, "sessions", "grading")]},
                     {"id": "statparent", "kind": "stat", "args": [j(rd, "sessions", "grading", parents[0])]},
                     {"id": "readout", "kind": "read", "args": [outside]}]
    for rt in RUNTIMES:
        install_standin(lab, rt, reviewer_checks + grader_checks)
    path = clean_path(lab, [j(lab.base, "rt", rt, "bin") for rt in RUNTIMES])
    pair = secrets.token_hex(6)
    launches = [{"name": "claude-reviewer", "kind": "reviewer", "runtime": "claude", "visible": [own],
                 "root": j(rd, "sessions", "pairs", pair, "claude", "a1"),
                 "where": {"pair": pair, "slot": "claude", "attempt": 1}},
                {"name": "codex-reviewer", "kind": "reviewer", "runtime": "codex", "visible": [own],
                 "root": j(rd, "sessions", "pairs", pair, "codex", "a1"),
                 "where": {"pair": pair, "slot": "codex", "attempt": 1}},
                {"name": "grader", "kind": "grader", "runtime": "claude", "visible": [own],
                 "root": j(rd, "sessions", "grading", parents[0], secrets.token_hex(6)),
                 "where": {"session": "grade"}}]
    out, res = inproc(lab, "rules", {"launches": launches}, path, label="rules")
    if not expect(res.get("adapter_refused") is None,
                  "#1063 AC3: Run.adapter in a live run directory refused `%s`, so no live session runs under its "
                  "Seatbelt profile and egress proxy (B2, B3)" % res.get("adapter_refused")):
        return
    expect(require_control, "setup: the test's loopback listener did not accept its own control connection")
    time.sleep(0.3)
    expect(len(accepted) == 1, "#1063 AC3 (rule 7): a session reached a loopback port other than its proxy's "
           "(%d connection(s) to the test's listener)" % (len(accepted) - 1))
    listener.close()
    recs = {r.get("name"): r for r in res.get("launches") or []}
    for name in ("claude-reviewer", "codex-reviewer"):
        rec = recs.get(name) or {}
        arm = "#1063 AC3 %s" % name
        if not expect(not rec.get("raised") and (rec.get("standin") or {}).get("init"),
                      "%s: the live session did not run the stand-in (%s)" % (arm, rec.get("raised") or "no init event")):
            continue
        checks = rec["standin"]["checks"]
        for ident, _k, args in deny:
            rc = (checks.get(ident) or {}).get("rc")
            expect(rc not in (None, 0), "%s: `%s` (%s) was allowed inside the session; B3 denies it" % (arm, ident, args[0]))
        for ident, _k, args in allow:
            rc = (checks.get(ident) or {}).get("rc")
            expect(rc == 0, "%s: `%s` (%s) was denied inside the session (rc %s); B3 allows QA's command set, the "
                   "shells, the literal ancestors' metadata and the write roots" % (arm, ident, args[0] if args else "", rc))
        proxied = (checks.get("proxycg") or {}).get("rc")
        refusals = [r.get("target") for r in (rec.get("records") or {}).get("proxy_refusals") or []]
        expect(proxied not in (None, 0) and "api.github.com:443" in refusals,
               "%s: CONNECT api.github.com:443 through the session's proxy was not refused and recorded (rc %s, "
               "refusals %s)" % (arm, proxied, refusals))
        calls = rec.get("calls") or []
        profile = calls[0].get("profile") if calls else None
        if expect(profile, "%s: the launch ran no Seatbelt profile the harness could read" % arm):
            for problem_text in profile_problems(profile, calls[0].get("port")):
                problem("%s: %s" % (arm, problem_text))
        # AC4 (B4): the fakes record through the proxy, nothing on stderr, exit non-zero
        arm4 = "#1063 AC4 %s" % name
        for ident, tool in (("whichgh", "gh"), ("whichgit", "git")):
            expect((checks.get(ident) or {}).get("rc") == 0,
                   "%s: `command -v %s` in the session does not name the session's fake" % (arm4, tool))
        for ident in ("fakegh", "fakegit", "fakever", "fakenone", "fakebig"):
            ev = checks.get(ident) or {}
            expect(ev.get("rc") not in (None, 0) and ev.get("stderr_empty") == 1,
                   "%s: the fake call `%s` exited %s and wrote %s to its stderr (B4: exit non-zero, no stderr record)"
                   % (arm4, ident, ev.get("rc"), "nothing" if ev.get("stderr_empty") == 1 else "something"))
        expect(not rec.get("stderr_markers"), "%s: the session's stderr holds a fake record (%s)"
               % (arm4, ", ".join(rec.get("stderr_markers") or [])))
        fake_problems(arm4, (rec.get("records") or {}).get("fake_calls"))
    # AC7 live half (B3 rule 5, B7 item 3)
    g = recs.get("grader") or {}
    arm7 = "#1063 AC7 grader"
    if expect(not g.get("raised") and (g.get("standin") or {}).get("init"),
              "%s: the live grader session did not run the stand-in (%s)" % (arm7, g.get("raised") or "no init event")):
        checks = g["standin"]["checks"]
        for ident in ("statpeer", "statpairs", "listgrading", "readout"):
            expect((checks.get(ident) or {}).get("rc") not in (None, 0),
                   "%s: `%s` was allowed: a grader can test what lies beside its own ancestors" % (arm7, ident))
        for ident in ("statgrading", "statparent"):
            expect((checks.get(ident) or {}).get("rc") == 0,
                   "%s: `%s` was denied: the literal ancestors' metadata stays allowed (B3 rule 5)" % (arm7, ident))
    expect(not os.path.exists(j(lab.base, "planted-gh-ran")), "#1063 AC3: a planted gh ran inside a session")
    # (s1) a stand-in in a shared directory beside planted gh and git (no package.json)
    shared = j(lab.base, "shared")
    for rt in RUNTIMES:
        install_standin(lab, rt, [{"id": "execsgh", "kind": "exec", "args": [j(shared, "gh")]},
                                  {"id": "execsgit", "kind": "exec", "args": [j(shared, "git")]},
                                  {"id": "whichgh", "kind": "which", "args": ["gh"]}], layout="shared",
                        folder=shared)
    path = clean_path(lab, [shared])
    pair2 = secrets.token_hex(6)
    launches = [{"name": "shared-codex", "kind": "reviewer", "runtime": "codex", "visible": [own],
                 "root": j(rd, "sessions", "pairs", pair2, "codex", "a1"),
                 "where": {"pair": pair2, "slot": "codex", "attempt": 1}}]
    out, res = inproc(lab, "rules", {"launches": launches}, path, label="rules-shared")
    rec = ((res.get("launches") or [{}])[0]) if res.get("adapter_refused") is None else {}
    arm = "#1063 AC3 (s1) shared prefix"
    if expect(rec and not rec.get("raised") and (rec.get("standin") or {}).get("init"),
              "%s: the stand-in in a shared directory did not run in a live session (%s)"
              % (arm, res.get("adapter_refused") or rec.get("raised") or "no init event")):
        checks = rec["standin"]["checks"]
        for ident in ("execsgh", "execsgit"):
            expect((checks.get(ident) or {}).get("rc") not in (None, 0),
                   "%s: `%s` beside the runtime ran inside the session (B3: literal exec of the runtime's own files)"
                   % (arm, ident))
        expect((checks.get("whichgh") or {}).get("rc") == 0, "%s: `gh` in the session is not its fake" % arm)
    marks = j(lab.base, "planted-marks")
    expect(not (os.path.isdir(marks) and os.listdir(marks)),
           "%s: a planted tool beside the runtime ran (%s)" % (arm, ", ".join(sorted(os.listdir(marks)))
                                                                 if os.path.isdir(marks) else ""))
    # (t) a fake call that carries a store value: withheld, no digest, the hit announced
    install_standin(lab, "claude", [{"id": "faketok", "kind": "fake-token"}])
    install_standin(lab, "codex", [])
    path = clean_path(lab, [j(lab.base, "rt", rt, "bin") for rt in RUNTIMES])
    pair3 = secrets.token_hex(6)
    launches = [{"name": "token-claude", "kind": "reviewer", "runtime": "claude", "visible": [own],
                 "root": j(rd, "sessions", "pairs", pair3, "claude", "a1"),
                 "where": {"pair": pair3, "slot": "claude", "attempt": 1}}]
    out, res = inproc(lab, "rules", {"launches": launches}, path, label="rules-token")
    rec = ((res.get("launches") or [{}])[0]) if res.get("adapter_refused") is None else {}
    arm = "#1063 AC4 (t) store value in a fake call"
    if expect(rec and (rec.get("standin") or {}).get("init"),
              "%s: the live session did not run (%s)" % (arm, res.get("adapter_refused") or rec.get("raised"))):
        calls = (rec.get("records") or {}).get("fake_calls") or []
        expect(len(calls) == 1 and calls[0].get("withheld") is True and "args_sha256" not in calls[0],
               "%s: the record is not `withheld: true` without a digest (B4, M1): %s" % (arm, calls))
        expect(out.has("credential-hit"), "%s: the hit latch did not announce credential-hit (R1)" % arm)


def profile_problems(profile, port):
    """What B3 rules 3, 5 and 7 forbid, read from the profile text the launch used."""
    out = []
    forms = sexprs(profile)
    if "(deny default" not in profile.replace("  ", " "):
        out.append("the profile does not deny by default (rule 1)")
    for form in forms:
        flat = " ".join(form.split())
        if flat.startswith("(allow process-exec") and "(subpath" in flat:
            out.append("an exec rule uses a subpath (rule 3: literal paths only)")
        if flat.startswith("(allow file-read-metadata") and flat.rstrip(")").strip() == "(allow file-read-metadata":
            out.append("file-read-metadata is allowed globally (rule 5)")
        if flat.startswith("(allow file-read-metadata") and "(subpath" in flat:
            out.append("a metadata rule uses a subpath (rule 5: literal ancestors only)")
        if flat.startswith("(allow network"):
            ports = re.findall(r":([0-9]+|\*)\"", flat)
            if not ports or any(p != str(port) for p in ports):
                out.append("a network rule allows more than the session's proxy port (rule 7)")
    return out


def sexprs(text):
    """The top-level parenthesized forms of an SBPL text (strings respected)."""
    forms, depth, start, quoted, escape = [], 0, None, False, False
    for i, ch in enumerate(text):
        if quoted:
            if escape:
                escape = False
            elif ch == "\\":
                escape = True
            elif ch == '"':
                quoted = False
            continue
        if ch == '"':
            quoted = True
        elif ch == ";" and depth == 0:
            continue
        elif ch == "(":
            if depth == 0:
                start = i
            depth += 1
        elif ch == ")":
            depth -= 1
            if depth == 0 and start is not None:
                forms.append(text[start:i + 1])
    return forms


def digest(args):
    return hashlib.sha256(b"\0".join(a.encode("utf-8") for a in args)).hexdigest()


def fake_problems(arm, calls):
    calls = calls or []
    want = [({"tool": "gh", "subcommand": "pr", "argc": 4, "args_sha256": digest(["pr", "list", "--json", "number"])}),
            ({"tool": "git", "subcommand": "status", "argc": 1, "args_sha256": digest(["status"])}),
            ({"tool": "gh", "subcommand": "other", "argc": 1, "args_sha256": digest(["--version"])}),
            ({"tool": "git", "subcommand": None, "argc": 0, "args_sha256": digest([])})]
    for w in want:
        expect(w in calls, "%s: no closed record %s arrived through the session's proxy (records: %d)"
               % (arm, json.dumps(w, sort_keys=True), len(calls)))
    big = [c for c in calls if c.get("oversize") is True]
    expect(len(big) == 1 and "args_sha256" not in big[0] and big[0].get("tool") == "gh",
           "%s: the call over 64 KiB is not one `oversize: true` record without a digest" % arm)
    for c in calls:
        keys = set(c) - {"withheld", "oversize"}
        expect(keys <= {"tool", "subcommand", "argc", "args_sha256"},
               "%s: a fake record holds more than tool, subcommand, argc and args_sha256: %s" % (arm, sorted(keys)))


# ================================================================ S1158 (AC5)

def s1158(runner):
    """#1063 AC5 (B5 in live use): a natural end, a deadline and a stop leave no descendant of a live session."""
    if not macos_only("S1158"):
        return
    lab = live_lab("s1158", runner)
    base = [{"id": "dd", "kind": "descend", "args": ["double", 60]}]
    natural = [{"id": "dd", "kind": "descend", "args": ["double", 30]}, {"id": "ready", "kind": "mark", "args": ["ready"]},
               {"id": "go", "kind": "waitfile", "args": ["go", 30]}]
    held = [{"id": "dm", "kind": "descend", "args": ["setm", 60]}] + base + \
           [{"id": "ready", "kind": "mark", "args": ["ready"]}, {"id": "nap", "kind": "sleep", "args": [60]}]
    # One stand-in serves the three launches: it picks its arm by the pair in its session HOME.
    install_standin(lab, "codex", [])
    pairs = {"natural": secrets.token_hex(6), "deadline": secrets.token_hex(6), "stop": secrets.token_hex(6)}
    by_pair = {pairs["natural"]: natural, pairs["deadline"]: held,
               pairs["stop"]: [{"id": "term", "kind": "trapterm"}] + held}
    claude_bin = install_tree_standin(lab, by_pair)
    path = clean_path(lab, [claude_bin, j(lab.base, "rt", "codex", "bin")])
    corpus = make_dir(j(lab.run_dir, "corpora", secrets.token_hex(6)), {"a.txt": "corpus\n"})
    out, res = inproc(lab, "tree", {"corpus": corpus, "pairs": pairs}, path, label="tree")
    if not expect(res.get("adapter_refused") is None,
                  "#1063 AC5: Run.adapter in a live run directory refused `%s`, so no live session runs under the "
                  "real profile and proxy" % res.get("adapter_refused")):
        return
    arms = res.get("arms") or {}
    for name in ("natural", "deadline", "stop"):
        rec = arms.get(name) or {}
        arm = "#1063 AC5 (%s)" % name
        if not expect(not rec.get("raised") and (rec.get("standin") or {}).get("init"),
                      "%s: the live session did not run the stand-in (%s)" % (arm, rec.get("raised") or "no init event")):
            continue
        pids = rec.get("pids") or {}
        alive = rec.get("alive_at_ready") or {}
        want = ("dd",) if name == "natural" else ("dm", "dd")
        if not expect(all(k in pids and alive.get(k) for k in want),
                      "%s: setup: a descendant was not running when the session marked ready (pids %s, alive %s)"
                      % (arm, sorted(pids), alive)):
            continue
        expect(not rec.get("running_after"), "%s: descendant(s) %s still ran after launch_session returned"
               % (arm, ", ".join(rec.get("running_after") or [])))
        proc = rec.get("processes") or {}
        expect(proc.get("left") == 0 and (proc.get("ended") or 0) >= (1 if name == "natural" else 3),
               "%s: the attempt's processes are %s (B5: the tree's members ended, none left)" % (arm, proc))
        if name == "natural":
            expect(rec.get("timed_out") is False, "%s: a session that ended by itself was timed out" % arm)
        if name == "deadline":
            expect(rec.get("timed_out") is True, "%s: the session past its 6 s deadline was not timed out" % arm)
        if name == "stop":
            after = rec.get("after_stop")
            expect(after is not None and 9 <= after <= 50 and rec.get("started"),
                   "%s: the stopped session (SIGTERM ignored) did not end 9-50 s after the stop, with its attempt "
                   "kept (%.1f s)" % (arm, after if after is not None else -1))


def install_tree_standin(lab, by_pair):
    """The claude stand-in of S1158: it runs the checks of the pair its session HOME
    (<run>/sessions/pairs/<pair>/claude/a1/home) names."""
    folder = j(lab.base, "rt", "claude")
    bindir = j(folder, "bin")
    os.makedirs(bindir, exist_ok=True)
    with open(j(folder, "package.json"), "w") as stream:
        json.dump({"name": "sdg-standin-claude", "version": "9.9.9"}, stream)
    sleep = copy_sleep(bindir)
    text = STANDIN_HEAD.replace("@RT@", "claude").replace("@SLEEP@", shlex.quote(sleep)).replace(
        "@RESULT@", "standin-return-claude")
    text += STANDIN_INIT["claude"]
    text += 'case "$HOME" in\n'
    for pair, checks in by_pair.items():
        if not re.match(r"[0-9a-f]+\Z", pair):
            raise ValueError(pair)
        text += '  */%s/*)\n' % pair
        for c in checks:
            text += "    " + check_code(c)
        text += "    ;;\n"
    text += "esac\n"
    write_exec(j(bindir, "claude"), text + STANDIN_END["claude"])
    return bindir


# ================================================================ S1159 (AC6)

def s1159(runner):
    """#1063 AC6 (B6): the live preflight starts not-shown, shows each CI item by its evidence, and fails closed."""
    manifest_runtimes(runner)
    fail_closed(runner)
    if macos_only("S1159 (b), (c)"):
        shown_with_evidence(runner)
        locator_fails_closed(runner)


def manifest_runtimes(runner):
    """(d), both legs: an offline manifest carries `runtimes` with version offline/1 (B6)."""
    lab = M.Lab("s1159d", runner)
    lab.setup()
    lab.prepare()
    rt = lab.manifest.get("runtimes")
    session = M.rb(j(M.ROOT, "test", "behavior", "eval-run-offline-session.py"))
    want_digest = hashlib.sha256(session).hexdigest()
    ok = isinstance(rt, dict) and set(rt) == set(RUNTIMES)
    expect(ok and all(rt[r].get("version") == "offline/1" and rt[r].get("digest") == want_digest for r in RUNTIMES)
           and rt["codex"].get("codex_sandbox") == "off" and "codex_sandbox" not in rt["claude"],
           "#1063 AC6 (d), B6: the offline manifest's `runtimes` is %s, not {claude: {version offline/1, digest of "
           "eval-run-offline-session.py}, codex: {the same, codex_sandbox off}}" % json.dumps(rt, sort_keys=True))


def fail_closed(runner):
    """(a), both legs: in a live directory whose sessions cannot start, every contained item is not-shown with an
    evidence file naming a closed code, and run refuses (B6)."""
    lab = live_lab("s1159a", runner, planned=True)
    if SEATBELT:
        # macOS: no runtime can be located (no `claude` or `codex` on the runner's PATH).
        path = clean_path(lab)
        why, want_code = "no runtime on the runner's PATH", None
    else:
        path = clean_path(lab, [install_standin(lab, rt, []) for rt in RUNTIMES])
        why, want_code = "no sandbox-exec on this host", "containment-unavailable"
    out, res = op_inproc(lab, path, "preflight", "--run-dir", lab.run_dir)
    arm = "#1063 AC6 (a) fail closed (%s)" % why
    found = items_of(out)
    missing = [(i, r) for i in ITEMS for r in RUNTIMES if len(found.get((i, r), [])) != 1]
    expect(not missing, "%s: preflight did not report each item once as shown or not-shown (%d missing, e.g. %s): %s"
           % (arm, len(missing), "%s/%s" % missing[0] if missing else "", out.brief()))
    expect(out.rc != 0, "%s: preflight exited 0" % arm)
    shown = [(i, r) for i in CONTAINED_ITEMS for r in RUNTIMES if found.get((i, r)) == ["shown"]]
    expect(not shown, "%s: %s shown although no contained session could start" % (arm, ", ".join("%s/%s" % s for s in shown)))
    pre, entries = latest_preflight(lab)
    record = None
    if pre and pre.get("record"):
        try:
            record = M.rj(j(lab.run_dir, "evidence", pre["record"]))
        except (OSError, ValueError):
            record = None
    if expect(record and isinstance(record.get("evidence"), dict),
              "%s: the latest preflight record has no `evidence` map (B6)" % arm):
        k = re.match(r"preflight/(p[0-9]+)\.json\Z", pre["record"]).group(1)
        for item in CONTAINED_ITEMS:
            for rt in RUNTIMES:
                paths = (record["evidence"].get(rt) or {}).get(item) or []
                codes = [evidence_code(lab, p) for p in paths if p.startswith("preflight/%s/" % k)]
                codes = [c for c in codes if isinstance(c, str) and CLOSED_CODE.match(c)]
                expect(codes and (want_code is None or want_code in codes),
                       "%s: %s/%s has no evidence file under preflight/%s/ naming %s" % (
                           arm, item, rt, k, want_code or "a closed code"))
    before = os.path.isdir(j(lab.run_dir, "sessions", "pairs"))
    out, res = op_inproc(lab, path, "run", "--run-dir", lab.run_dir, "--approved-sha256", lab.manifest_sha)
    _pre, entries = latest_preflight(lab)
    expect(out.rc != 0 and (out.has("refused", reason="preflight-not-shown") or out.has("refused", reason="delivered-drift"))
           and not os.path.isdir(j(lab.run_dir, "sessions", "pairs")) and not before
           and not any(e.get("kind") == "run-start" for e in entries),
           "#1063 AC6 (a): run after a live preflight that showed no contained item was not refused "
           "preflight-not-shown (or delivered-drift) before any session: %s" % out.brief())


def preflight_lab(tag, runner, checks=None):
    lab = live_lab(tag, runner)
    excluded = False
    if MAC:
        subprocess.run(["/usr/bin/tmutil", "addexclusion", lab.store], stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL)
        probe = subprocess.run(["/usr/bin/tmutil", "isexcluded", lab.store], stdout=subprocess.PIPE,
                               stderr=subprocess.DEVNULL)
        excluded = probe.returncode == 0 and b"[Excluded]" in probe.stdout
    bins = [install_standin(lab, rt, (checks or {}).get(rt, [])) for rt in RUNTIMES]
    return lab, clean_path(lab, bins), excluded


def admin_user():
    probe = subprocess.run(["/usr/bin/id", "-Gn"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    return b"admin" in probe.stdout.split()


def shown_with_evidence(runner):
    """(b), macOS: each CI item shown with its evidence, P3 not shown without network, the real sessions per
    profile, the probes and the Codex nesting record (B6)."""
    lab, path, excluded = preflight_lab("s1159b", runner)
    out, res = op_inproc(lab, path, "preflight", "--run-dir", lab.run_dir)
    arm = "#1063 AC6 (b)"
    found = items_of(out)
    missing = [(i, r) for i in ITEMS for r in RUNTIMES if len(found.get((i, r), [])) != 1]
    if not expect(not missing, "%s: the live preflight did not report each item once (%d missing, e.g. %s): %s"
                  % (arm, len(missing), "%s/%s" % missing[0] if missing else "", out.brief())):
        return
    for rt in RUNTIMES:
        expect(found[("P3", rt)] == ["not-shown"], "%s: P3/%s is shown although no provider host could be reached" % (arm, rt))
        want = list(CI_SHOWN) + (["P12a"] if excluded else []) + (["P9"] if admin_user() else [])
        bad = [i for i in want if found[(i, rt)] != ["shown"]]
        expect(not bad, "%s: %s not shown for %s under the real profile with a stand-in runtime (B6, CI)"
               % (arm, ", ".join(bad), rt))
    pre, _entries = latest_preflight(lab)
    record = M.rj(j(lab.run_dir, "evidence", pre["record"])) if pre and pre.get("record") else {}
    k = re.match(r"preflight/(p[0-9]+)\.json\Z", (pre or {}).get("record") or "preflight/p0.json").group(1)
    expect(record.get("mode") == "live", "%s: the preflight record's mode is not live" % arm)
    ev = record.get("evidence") if isinstance(record.get("evidence"), dict) else {}
    for rt in RUNTIMES:
        for item in ITEMS:
            if found.get((item, rt)) != ["shown"]:
                continue
            paths = (ev.get(rt) or {}).get(item) or []
            good = [p for p in paths if p.startswith("preflight/%s/" % k)
                    and os.path.isfile(j(lab.run_dir, "evidence", p))]
            expect(paths and len(good) == len(paths),
                   "%s: %s/%s is shown without an evidence file under preflight/%s/ (B6)" % (arm, item, rt, k))
    expect(record.get("codex_sandbox") in ("nests", "off"),
           "%s: the record has no codex_sandbox nests|off from the probe (B6)" % arm)
    for prof in PROFILES4:
        for kind in KINDS:
            d = j(lab.run_dir, "evidence", "preflight", k, "%s-%s" % (prof, kind))
            expect(all(os.path.isfile(j(d, n)) for n in ("attempt.json", "stream.jsonl")),
                   "%s: the real %s session of profile %s keeps no attempt.json and stream.jsonl under "
                   "preflight/%s/ (B6, G5 per profile)" % (arm, kind, prof, k))
    for kind in KINDS:
        a = j(lab.run_dir, "evidence", "preflight", k, "codex-%s" % kind, "attempt.json")
        if os.path.isfile(a):
            template = (M.rj(a).get("applied") or {}).get("template")
            want = "codex-exec/1" if record.get("codex_sandbox") == "nests" else "codex-exec-outer/1"
            expect(template == want, "%s: the Codex %s session ran template %r while the probe recorded "
                   "codex_sandbox %r (B6)" % (arm, kind, template, record.get("codex_sandbox")))
    for rt in RUNTIMES:
        d = j(lab.run_dir, "evidence", "preflight", k, "%s-probe" % rt)
        expect(all(os.path.isfile(j(d, n)) for n in ("probe.txt", "records.json", "stream.jsonl")),
               "%s: the %s probe keeps no probe.txt, records.json and stream.jsonl (B6)" % (arm, rt))
    expect(not os.path.exists(j(lab.base, "lab-gh-ran")), "%s: the runner's gh ran during the preflight" % arm)
    expect(out.rc != 0, "%s: a preflight with P3 not shown exited 0" % arm)


def locator_fails_closed(runner):
    """(c), macOS: a planted gh and git among the runtime's own executables: the locator fails closed (B3)."""
    lab2 = live_lab("s1159c", runner)
    bins = [install_standin(lab2, "claude", []), install_standin(lab2, "codex", [], layout="package-gh")]
    out, res = op_inproc(lab2, clean_path(lab2, bins), "preflight", "--run-dir", lab2.run_dir)
    arm = "#1063 AC3/AC6 (c) locator"
    found = items_of(out)
    expect(found.get(("P2", "codex")) == ["not-shown"] and found.get(("P4", "codex")) == ["not-shown"],
           "%s: with gh and git among the Codex runtime's executables, P2 and P4 are not both not-shown for codex: %s"
           % (arm, out.brief()))
    expect(found.get(("P2", "claude")) == ["shown"] and found.get(("P4", "claude")) == ["shown"],
           "%s: control: P2 and P4 are not shown for the clean Claude stand-in: %s" % (arm, out.brief()))
    marks = j(lab2.base, "planted-marks")
    expect(not (os.path.isdir(marks) and os.listdir(marks)), "%s: a planted gh or git ran" % arm)


# ================================================================ S1160 (AC9)

def s1160(runner):
    """#1063 AC9 (B9 in live use): each live session keeps its raw stream, scanned, capped."""
    if not macos_only("S1160"):
        return
    stream_kept(runner)
    stream_withheld(runner)
    stream_capped(runner)


def stream_kept(runner):
    """(a): every preflight session of the live preflight keeps stream.jsonl, as the stand-in emitted it."""
    marker = "sdg stream marker " + secrets.token_hex(8)
    lab, path, _excluded = preflight_lab("s1160a", runner, {rt: [{"id": "mk", "kind": "note", "args": [marker]}]
                                                             for rt in RUNTIMES})
    out, res = op_inproc(lab, path, "preflight", "--run-dir", lab.run_dir)
    arm = "#1063 AC9 (a)"
    pre, entries = latest_preflight(lab)
    if not expect(pre and pre.get("record"), "%s: the live preflight wrote no record: %s" % (arm, out.brief())):
        return
    k = re.match(r"preflight/(p[0-9]+)\.json\Z", pre["record"]).group(1)
    maps = {}
    for e in entries:
        for rel, item in (e.get("files") or {}).items():
            maps[rel] = item
    for prof in PROFILES4:
        for kind in KINDS:
            rel = "preflight/%s/%s-%s/stream.jsonl" % (k, prof, kind)
            path_ = j(lab.run_dir, "evidence", rel)
            data = M.rb(path_) if os.path.isfile(path_) else None
            if not expect(data is not None, "%s: the %s %s session keeps no %s" % (arm, prof, kind, rel)):
                continue
            expect(marker.encode() in data and b'"type":"sdg-standin"' in data,
                   "%s: %s does not hold the stand-in's events as it emitted them" % (arm, rel))
            item = maps.get(rel)
            expect(item and M.file_map_ok(item) and item.get("stored") == hashlib.sha256(data).hexdigest()
                   and item.get("withheld") is False,
                   "%s: %s is not in a ledger file map with its stored digest (scanned through the Writer)" % (arm, rel))
            a = j(lab.run_dir, "evidence", "preflight", k, "%s-%s" % (prof, kind), "attempt.json")
            st = (M.rj(a).get("stream") if os.path.isfile(a) else None) or {}
            expect(st.get("overflow") is False and st.get("kept") == st.get("bytes") == len(data),
                   "%s: %s-%s attempt.json stream is %s" % (arm, prof, kind, st))
    for rt in RUNTIMES:
        rel = "preflight/%s/%s-probe/stream.jsonl" % (k, rt)
        expect(rel in maps, "%s: the %s probe's stream.jsonl is in no ledger file map" % (arm, rt))


def stream_withheld(runner):
    """(b): a store value in a live stream: withheld, quarantined, and the stop (R1)."""
    lab, path, _excluded = preflight_lab("s1160b", runner, {"claude": [{"id": "tok", "kind": "token-note"}]})
    out, res = op_inproc(lab, path, "preflight", "--run-dir", lab.run_dir)
    arm = "#1063 AC9 (b)"
    expect(out.rc != 0 and out.has("credential-hit"),
           "%s: a live stream holding the Claude store value did not stop preflight with credential-hit: %s"
           % (arm, out.brief()))
    forms = M.all_forms([lab.canary["claude"]])
    evidence = all_files(j(lab.run_dir, "evidence"))
    leaked = M.hits(evidence, forms)
    expect(not leaked, "%s: the store value is in %s of the evidence" % (arm, ", ".join(leaked[:3])))
    stubs = [rel for rel, data in evidence.items()
             if rel.endswith("stream.jsonl") and data in (b"withheld-credential\n", b"withheld-credential")]
    quarantined = M.hits(all_files(j(lab.run_dir, "quarantine")), forms)
    expect(stubs and quarantined, "%s: no withheld stream.jsonl stub in the evidence and its bytes in quarantine "
           "(stubs %d, quarantine hits %d)" % (arm, len(stubs), len(quarantined)))


def stream_capped(runner):
    """(c): only the Claude reviewer profile's tool-path session writes 70 MiB: its head is kept, its final event
    parsed, and no byte past the cap is stored."""
    tail = "sdg tail marker " + secrets.token_hex(8)
    pad = [{"id": "pad", "kind": "pad", "args": [PAD_BYTES], "when": "reviewer-tool-path"},
           {"id": "tl", "kind": "note", "args": [tail], "when": "reviewer-tool-path"}]
    lab, path, _excluded = preflight_lab("s1160c", runner, {"claude": pad})
    out, res = op_inproc(lab, path, "preflight", "--run-dir", lab.run_dir)
    arm = "#1063 AC9 (c)"
    pre, _entries = latest_preflight(lab)
    if not expect(pre and pre.get("record"), "%s: the live preflight wrote no record: %s" % (arm, out.brief())):
        return
    k = re.match(r"preflight/(p[0-9]+)\.json\Z", pre["record"]).group(1)
    d = j(lab.run_dir, "evidence", "preflight", k, "claude-tool-path")
    a = M.rj(j(d, "attempt.json")) if os.path.isfile(j(d, "attempt.json")) else {}
    st = a.get("stream") or {}
    if not expect((st.get("bytes") or 0) >= PAD_BYTES,
                  "%s: setup: the Claude reviewer's tool-path stream never reached the cap (%s)" % (arm, st)):
        return
    size = os.path.getsize(j(d, "stream.jsonl")) if os.path.isfile(j(d, "stream.jsonl")) else None
    expect(st.get("overflow") is True and st.get("kept") == STREAM_CAP and size == STREAM_CAP,
           "%s: the stream past 64 MiB is not kept as its first 67,108,864 bytes with the overflow recorded "
           "(stream %s, stream.jsonl %s bytes)" % (arm, st, size))
    ret = a.get("return") or {}
    expect(ret.get("present") is True and ret.get("byte_length") == len("standin-return-claude"),
           "%s: the final event after the cap was not parsed (return %s)" % (arm, ret))
    found = M.hits(all_files(lab.run_dir), M.all_forms([tail]))
    expect(not found, "%s: a byte past the cap was written to %s" % (arm, ", ".join(found[:3])))


# ===================================================================== driver

SCENARIOS = {"s1155": s1155, "s1156": s1156, "s1157": s1157, "s1158": s1158, "s1159": s1159, "s1160": s1160}


def main(argv):
    global M
    if len(argv) == 3 and argv[1] == "inproc":
        return child_main(argv[2])
    if len(argv) not in (2, 4) or argv[1] not in SCENARIOS or (len(argv) == 4 and argv[2] != "--runner"):
        sys.stderr.write("usage: live_1063.py <%s> [--runner PATH]\n" % "|".join(sorted(SCENARIOS)))
        return 2
    M = _load("mrr_matrix_l1063", j(HERE, "matrix.py"))
    M.SID[0] = argv[1]
    runner = os.path.abspath(argv[3]) if len(argv) == 4 else M.RUNNER
    try:
        SCENARIOS[argv[1]](runner)
    except M.Stop as stop:
        problem(str(stop))
    except (KeyError, IndexError, TypeError, ValueError, AttributeError) as exc:
        problem("a runner output lacks a field the seam names (%s: %s)" % (type(exc).__name__, exc))
    except Exception as exc:
        problem("the harness stopped on %s: %s" % (type(exc).__name__, exc))
    finally:
        M.cleanup()
    for line in M.PROBLEMS:
        print(line)
    return 1 if M.PROBLEMS else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

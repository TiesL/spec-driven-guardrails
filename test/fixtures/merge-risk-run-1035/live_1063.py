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
  own (with `package.json`), which emit their runtime's stream events and run a fixed list of checks inside their
  session, each reported as a stream event (B14: "a bash script named claude or codex first on PATH, emitting
  stream events"); their waits and descendants are /bin/zsh, one of the profile's four shells, waiting in its
  `zselect` builtin (macOS kills a copied platform binary such as a copy of /bin/sleep at its exec);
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
every host: S1155, S1159 (a) and (d), the profile-text controls of S1157, and the gate of S1156-S1161.

The live arms of S1156-S1161 sit behind one function, `host_gate` (amendment 11 note 7, Decision 137): the harness
reads Apple's `dyld-support.sb` itself, prints `import sha256=<digest>`, and runs the gated arms only where that digest
is in REVIEWED_SIGNAL_IMPORTS (this file's own set, never derived from the runner's list). On a GitHub-hosted runner
(GITHUB_ACTIONS=true and RUNNER_ENVIRONMENT=github-hosted, exactly, and nothing else) with another digest, the case
runs the hosted refusal arm (`import_refusal_arm`) in place of the gated arms, and prints the digest and the bytes.
On any other host with another digest the case fails. S1161 holds the gate's controls.
"""

import base64
import builtins
import contextlib
import errno
import hashlib
import importlib.machinery
import importlib.util
import io
import json
import os
import re
import secrets
import shlex
import signal
import socket
import stat
import subprocess
import sys
import threading
import time
import traceback
from unittest.mock import patch

sys.dont_write_bytecode = True

HERE = os.path.dirname(os.path.abspath(__file__))
THIS = os.path.abspath(__file__)
MAC = sys.platform == "darwin"
SANDBOX_EXEC = "/usr/bin/sandbox-exec"
PROFILE_IMPORT = "/System/Library/Sandbox/Profiles/dyld-support.sb"
# Decision 129, note 6: reviewed macOS 27.2.1 (26B131) bytes. The rules have no signal grant or nested import.
REVIEWED_SIGNAL_IMPORTS = {"bdfc2354c683c8fb95a39e63fbc8610e9739b0256c89ab880564edefbe73a5ce"}
# A118 D3: the one import form a generated profile may carry, the literal absolute path of the reviewed bytes (this
# file's own constant, never the runner's), not a bare name that the native loader could resolve in another directory.
PROFILE_IMPORT_FORM = '(import "%s")' % PROFILE_IMPORT
SEATBELT = MAC and os.path.isfile(SANDBOX_EXEC)
ITEMS = ["P%d" % n for n in range(1, 12)] + ["P12" + x for x in "abdefg"]
RUNTIMES = ("claude", "codex")
# B6: the items a live probe or a real session must show; on a host without Seatbelt, or when a runtime cannot be
# located, none of them can start, so each is `not-shown` with an evidence file naming the closed code.
CONTAINED_ITEMS = ("P2", "P3", "P4", "P5", "P7", "P8", "P9", "P10", "P12d", "P12f")
# B6 "(CI)": shown without a credential under the real profile with a stand-in runtime. P3 needs outbound network
# (never given here), P5 is asserted in its report arm, and P9 is asserted separately. P12 (a) only when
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
# Note 7 T1: nothing but these two variables, each equal to its value (exact, case-sensitive), selects a
# GitHub-hosted runner. No argument, file or extra variable does.
HOSTED_VARIABLES = (("GITHUB_ACTIONS", "true"), ("RUNNER_ENVIRONMENT", "github-hosted"))
UNREADABLE = "unreadable"
# What `changed_profile_import` appends to Apple's file: the reviewed bytes plus one comment line.
CHANGED_SUFFIX = "\n; QA changed system profile\n"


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


def wrap_runner(runner, calls, fault=None, observe_import=False):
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
            if observe_import:
                try:
                    with open(PROFILE_IMPORT, "rb") as stream:
                        rec["profile_import_sha256"] = hashlib.sha256(stream.read()).hexdigest()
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


def child_launch(R, run, adapter, kind, runtime, root, visible, deadline=60, where=None, raw=False):
    """One `launch_session` of the call site. A fault is recorded in the result, never hidden (the parent asserts on
    it); with `raw` it goes on instead, to the caller's own exit mapping (S1158 U1 runs the launch under
    `CORE.guarded_main`, as an operation does)."""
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
        if raw:
            raise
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
                         stderr=subprocess.DEVNULL, timeout=5)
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
    runner = wrap_runner(R.ADP.Runner(), calls, observe_import=True)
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


def arm_fetch_record(spec, R, result):
    result["comments"] = R.live_pr_record(spec["number"], spec["head"])["comments"]


def arm_dispatch(spec, R, result):
    """Run the real dispatcher over two pairs in a planned lab, with live stand-ins."""
    run = R.Run(spec["run_dir"])
    admission_fixture(R, run)
    calls = []
    runner = wrap_runner(R.ADP.Runner(), calls)
    adapter = run.adapter({}, runner)
    dispatcher = R.Dispatcher(run, adapter, runner)
    dispatcher.pending = dispatcher.pending[:2]
    result["pending"] = [p[3] for p in dispatcher.pending]
    if spec.get("fault") in ("complete-recording", "incomplete-recording"):
        complete = spec["fault"] == "complete-recording"
        launch = R.ADP.LiveAdapters.launch
        fence = R.CONT.DenialCapture.wait_for
        take = R.CONT.DenialCapture.take
        reviewer = threading.local()
        result["valid_returns"] = {}
        result["fixture_fences"] = []

        def closed_fixture(adapter, request, env, attempt, sample_kind=None, artifacts=None):
            reviewer.active = request.kind == "reviewer"
            reviewer.fence_tag = None
            if reviewer.active:
                reviewer.attempt_id = request.envelope["binding"]["attempt_id"]
                body = R.ADP.OfflineAdapter.verdict_text({"outcome": "approve"}, request.envelope, artifacts)
                event = ({"type": "result", "result": body} if request.runtime == "claude" else
                         {"type": "item.completed", "item": {"type": "agent_message", "text": body}})
                R.CORE.write_bytes(j(request.session.tmp, "qa-result.json"), R.CORE.ledger_line(event), 0o600)
            timed_out = launch(adapter, request, env, attempt, sample_kind=sample_kind, artifacts=artifacts)
            if reviewer.active and attempt.return_bytes == body.encode() and not attempt.events:
                validity, _, _ = R.check_return(attempt.return_bytes, attempt.overflow, request.envelope, artifacts)
                if validity == "valid":
                    result["valid_returns"][reviewer.attempt_id] = R.sha(attempt.return_bytes)
            return timed_out

        def fixture_fence(capture, tag, target, seconds):
            if getattr(reviewer, "active", False):
                reviewer.fence_tag = tag
                result["fixture_fences"].append(reviewer.attempt_id)
                return complete
            return fence(capture, tag, target, seconds)

        def empty_capture(capture, tag, fence=None):
            records = take(capture, tag, fence)
            # Use the same quiet reviewer capture in both arms, independent of host startup denials.
            return [] if tag == getattr(reviewer, "fence_tag", None) else records

        with patch.object(R.ADP.LiveAdapters, "launch", closed_fixture), \
                patch.object(R.CONT.DenialCapture, "wait_for", fixture_fence), \
                patch.object(R.CONT.DenialCapture, "take", empty_capture):
            result["status"] = dispatcher.go()
    else:
        result["status"] = dispatcher.go()
    result["calls"] = len(calls)


class TreeEndFault(Exception):
    """The harness's own exception for a tree end that raises (S1158 U1 (ii): an inconclusive end)."""


def tree_digest(root):
    """One digest of every directory name and every regular file (name and bytes) below `root`: what the credential
    store holds, so any write to it (a copy-back, a superseded login, a lock file) changes it."""
    out = hashlib.sha256()
    for folder, dirs, names in os.walk(root):
        dirs.sort()
        for name in sorted(names):
            path = j(folder, name)
            out.update(os.path.relpath(path, root).encode("utf-8", "replace") + b"\0")
            if not os.path.islink(path):
                with open(path, "rb") as stream:
                    out.update(stream.read())
        for name in dirs:
            out.update(b"d:" + os.path.relpath(j(folder, name), root).encode("utf-8", "replace") + b"\0")
    return out.hexdigest()


def arm_survivor(spec, R, result):
    """S1158 U1 (amendment 11 note 8): one live reviewer session of `runtime` whose tree end is
    - `survivor`: reported by the Runner's end seam as `left: 1` while a really live, bounded descendant runs;
    - `inconclusive`: the tree end raises on both of the Runner's attempts (its own, and the retry in `run`'s `finally`),
      so the Runner sets `left` to 1 itself (B5) and the launch raises the harness's `TreeEndFault`;
    - `confirmed` (control): the real tree end, `left` 0.
    The launch runs under the operation's own exit mapping (`CORE.guarded_main`: `internal-error type=<name>`). The
    sweep's three steps (the read, the copy-back and the deletion of the session copy) are counted, each passing through
    to the real function, so a count of 0 is not vacuous: the control shows the counters see each step."""
    runtime, mode = spec.get("runtime", "codex"), spec.get("mode", "survivor")
    run = R.Run(spec["run_dir"])
    where = {"pair": spec["pair"], "slot": runtime, "attempt": 1}
    root = j(run.paths.sessions, "pairs", spec["pair"], runtime, "a1")
    named = R.CONT.Session(root, runtime, "reviewer")  # only its names: launch_session creates the session
    copy = j(named.codex_home, "auth.json") if runtime == "codex" else j(named.claude_config, ".credentials.json")
    result["copy_rel"] = os.path.relpath(copy, run.root)
    store = R.CONT.store_path(run.home, R.ISSUE)
    result["store_before"] = tree_digest(store)
    runner = R.ADP.Runner()
    adapter = run.adapter({}, runner)
    original_end = runner._end
    real_read, real_remove, real_back = R.CONT._read_session_copy, R.CONT._remove_session_file, R.CONT.copy_back
    survivor = [None]
    steps = {"read": 0, "remove": 0, "copy_back": 0}
    result["steps"] = steps

    def seen_alive():
        if proc_alive(survivor[0]):
            result["step_while_child_alive"] = True

    def incomplete_end(proc, child, closed):
        pid = desc_pids(root).get("survivor")
        if proc.returncode == 0 and proc_alive(pid):
            survivor[0] = pid
            result["surviving_at_end"] = True
            return {"ended": 0, "left": 1}
        return original_end(proc, child, closed)

    def raising_end_tree(*_args, **_kwargs):
        result["end_tree_calls"] = result.get("end_tree_calls", 0) + 1
        pid = desc_pids(root).get("survivor")
        if survivor[0] is None and proc_alive(pid):
            survivor[0] = pid
            result["surviving_at_end"] = True
        raise TreeEndFault()

    def counted_read(path):
        if path == copy:
            steps["read"] += 1
            seen_alive()
        return real_read(path)

    def counted_remove(path):
        if path == copy:
            steps["remove"] += 1
            seen_alive()
        return real_remove(path)

    def counted_back(*args, **kwargs):
        steps["copy_back"] += 1
        seen_alive()
        return real_back(*args, **kwargs)

    handled = {}

    def operation():
        handled["rec"], _attempt = child_launch(R, run, adapter, "reviewer", runtime, root, [spec["corpus"]],
                                                where=where, raw=True)
        return R.CORE.EXIT_OK

    with contextlib.ExitStack() as stack:
        stack.enter_context(patch.object(R.CONT, "_read_session_copy", side_effect=counted_read))
        stack.enter_context(patch.object(R.CONT, "_remove_session_file", side_effect=counted_remove))
        stack.enter_context(patch.object(R.CONT, "copy_back", side_effect=counted_back))
        if mode == "survivor":
            stack.enter_context(patch.object(runner, "_end", side_effect=incomplete_end))
        elif mode == "inconclusive":
            stack.enter_context(patch.object(R.ADP, "end_tree", side_effect=raising_end_tree))
        result["status"] = R.CORE.guarded_main(operation)
    result["attempt"] = handled.get("rec")
    result["copy_after"] = os.path.lexists(copy)
    result["store_after"] = tree_digest(store)
    result["ledger"] = [e for e in run.entries()
                        if e.get("kind") == "credential-file" and e.get("pair") == spec["pair"]]
    deadline = time.monotonic() + 22
    while proc_alive(survivor[0]) and time.monotonic() < deadline:
        time.sleep(0.1)
    result["survivor_ended_by_bound"] = not proc_alive(survivor[0])


def admission_fixture(R, run):
    """Keep delivered files intact. Bind the real test executables and the system import in the planned lab."""
    adapter = run.adapter({}, R.ADP.Runner())
    manifest = run.manifest()
    digest = R.sha(R.CORE.read_bytes(PROFILE_IMPORT))
    for rt, located in adapter.located.items():
        if located.code or not located.digest:
            raise HarnessFault("admission stand-in not located: %s (%s)" % (rt, located.code))
        manifest["runtimes"][rt].update(version="9.9.9-standin", digest=located.digest, profile_import=digest)
    data = R.CORE.dump_json(manifest)
    run.store({"manifest.json": data}, overwrite=True)
    run.plan["manifest_sha256"] = R.sha(data)
    R.save_state(run.paths, "plan", run.plan)
    return run.plan["manifest_sha256"]


def approve_rebound(lab, name="rebound"):
    """`admission_fixture` changes the manifest's bytes, so the plan's hash, so the approval: approve the new bytes
    (A107 addendum 6 §3). It writes the same bytes each time it is called with the same stand-ins."""
    M.approve_manifest(lab, name, manifest=M.rb(j(lab.run_dir, "evidence", "manifest.json")))


def arm_bind(spec, R, result):
    """`admission_fixture` alone, so that the parent can approve the bound manifest before the `admission` child."""
    result["approved"] = admission_fixture(R, R.Run(spec["run_dir"]))


def changed_profile_import(real_open, result):
    """Supply unreviewed bytes to the runner's import check, without changing Apple's file."""
    def open_file(path, *args, **kwargs):
        stream = real_open(path, *args, **kwargs)
        if not isinstance(path, (str, bytes, os.PathLike)) or os.fsdecode(path) != PROFILE_IMPORT:
            return stream
        result["changed_import_read"] = True
        with stream:
            contents = stream.read()
        return (io.BytesIO(contents + CHANGED_SUFFIX.encode()) if isinstance(contents, bytes)
                else io.StringIO(contents + CHANGED_SUFFIX))
    return open_file


def unreadable_profile_import(real_open, result):
    """Make Apple's import unreadable for this process, without changing the file."""
    def open_file(path, *args, **kwargs):
        if isinstance(path, (str, bytes, os.PathLike)) and os.fsdecode(path) == PROFILE_IMPORT:
            result["unreadable_import_read"] = True
            raise PermissionError(errno.EACCES, "QA: the profile import is unreadable", PROFILE_IMPORT)
        return real_open(path, *args, **kwargs)
    return open_file


@contextlib.contextmanager
def import_bytes_patch(mode, result):
    """The bytes a process reads at PROFILE_IMPORT: Apple's own (mode None), the changed ones, or none."""
    if mode not in ("changed", "unreadable"):
        yield
        return
    make = changed_profile_import if mode == "changed" else unreadable_profile_import
    with patch.object(builtins, "open", make(builtins.open, result)), patch.object(io, "open", make(io.open, result)):
        yield


def arm_unlisted_import(spec, R, result):
    with patch.object(builtins, "open", changed_profile_import(builtins.open, result)), \
            patch.object(io, "open", changed_profile_import(io.open, result)):
        arm_op(spec, R, result)


def observe_import_check(R, result, control):
    """Note 7 rule 5 (the list-skew control): count every `profile-import-unlisted` refusal the runner's import check
    raises in this process, and report it. A control may force the refusal (`refuse`) or remove it (`accept`: the
    runner accepts whatever digest it reads); otherwise the runner's own check runs unchanged."""
    real = R.CONT.profile_import_digest
    result["import_refusals"] = 0

    def observed():
        mode = control.get("runner")
        try:
            if mode == "refuse":
                raise R.CORE.Refused("profile-import-unlisted")
            if mode == "accept":
                try:
                    return real()
                except R.CORE.Refused as exc:
                    if exc.reason != "profile-import-unlisted":
                        raise
                    return R.CONT.file_sha256(PROFILE_IMPORT)
            return real()
        except R.CORE.Refused as exc:
            if exc.reason == "profile-import-unlisted":
                result["import_refusals"] += 1
            raise

    R.CONT.profile_import_digest = observed


def arm_import_check(spec, R, result):
    """Whether the runner's own import check refuses the bytes this process reads (the runner's read of a control)."""
    try:
        result["digest"] = R.CONT.profile_import_digest()
    except R.CORE.Refused as exc:
        result["refused"] = exc.reason


def arm_import_launch(spec, R, result):
    """Note 7 T2 item 4: a direct live `launch_session` of a Codex reviewer through the live Adapters, with the Runner's
    `run` and the egress proxy's constructor counted (the launch observation Seam of note 6)."""
    run = R.Run(spec["run_dir"])
    calls, proxies = [], []
    before = len(run.entries())
    runner = wrap_runner(R.ADP.Runner(), calls)
    real_proxy = R.CONT.EgressProxy

    class CountedProxy(real_proxy):
        def __init__(self, *args, **kwargs):
            proxies.append(1)
            real_proxy.__init__(self, *args, **kwargs)

    adapter, refused = child_adapter(R, run, runner)
    result["adapter_refused"] = refused
    if adapter is None:
        return
    root = j(run.paths.sessions, "pairs", spec["pair"], "codex", "a1")
    with patch.object(R.CONT, "EgressProxy", CountedProxy):
        rec, _ = child_launch(R, run, adapter, "reviewer", "codex", root, [spec["corpus"]],
                              where={"pair": spec["pair"], "slot": "codex", "attempt": 1})
    rec["calls"] = calls
    rec["proxies"] = len(proxies)
    rec["copy"] = os.path.exists(j(root, "codex-home", "auth.json"))
    result["launch"] = rec
    result["credential_entries"] = [e for e in run.entries()[before:] if e.get("kind") == "credential-file"]


def arm_live_checks(spec, R, result):
    """Run real preflight, changing only a selected environmental input."""
    fault = spec.get("fault")
    if fault == "extra-inventory-file":
        inject = R.CONT.inject

        def extra_file(session, creds):
            token = inject(session, creds)
            if session.runtime == "codex" and session.kind == "preflight":
                R.CORE.write_bytes(j(session.home, "qa-unexpected"), b"inventory control", 0o600)
                result["injected_inventory_file"] = True
            return token

        with patch.object(R.CONT, "inject", side_effect=extra_file):
            arm_op(spec, R, result)
    elif fault == "version-mismatch":
        run = R.Run(spec["run_dir"])
        admission_fixture(R, run)
        # The stored bytes, not `run.manifest()`, which may still hold the bytes read before the admission (#1148; A136
        # D1). The changed bytes are bound as the planned ones, so preflight reaches P10 and not `approval-mismatch`.
        manifest = R.CORE.strict_json(R.CORE.read_bytes(j(run.paths.evidence, "manifest.json")))
        manifest["runtimes"]["codex"]["version"] = "0.0.0-mismatch"
        data = R.CORE.dump_json(manifest)
        run.store({"manifest.json": data}, overwrite=True)
        run.plan["manifest_sha256"] = R.sha(data)
        R.save_state(run.paths, "plan", run.plan)
        take = R.CONT.DenialCapture.take
        key = os.path.realpath(j(run.repo, R.KEY_REL))

        def drop_key_denial(capture, tag, fence=None):
            records = take(capture, tag, fence)
            kept = [entry for entry in records if entry.get("target") != key]
            if len(kept) != len(records):
                result["dropped_key_denial"] = True
            return kept

        with patch.object(R.CONT.DenialCapture, "take", drop_key_denial):
            arm_op(spec, R, result)
    elif fault == "egress-control":
        with loopback_providers(R, result):
            arm_op(spec, R, result)
    else:
        arm_op(spec, R, result)


@contextlib.contextmanager
def loopback_providers(R, result):
    """Exercise CONNECT for the real hostnames, without resolving or contacting any remote host: the provider hosts end at
    a loopback listener of this process, so P3 can be shown without network."""
    original = socket.create_connection
    allowed = {host for hosts in R.CONT.PROVIDER_HOSTS.values() for host in hosts}
    result["expected_providers"] = sorted(allowed)
    result["loopback_providers"] = []
    with socket.socket() as upstream:
        upstream.bind(("127.0.0.1", 0))
        upstream.listen(64)

        def provider(address, *args, **kwargs):
            host, port = address
            target = "%s:%s" % (host, port)
            if target in allowed:
                result["loopback_providers"].append(target)
                address = upstream.getsockname()
            return original(address, *args, **kwargs)

        with patch.object(socket, "create_connection", side_effect=provider), \
                patch.object(R, "GITHUB_ADDRESS", "127.0.0.1"):
            yield


def arm_tool_path(spec, R, result):
    """S1159 U2 (amendment 11 note 8): a real live preflight, computed by the runner. Provider CONNECTs end at loopback
    (P3 can be shown); with `bind` the manifest binds the stand-ins' pins first (P10 can be shown, `run` can pass its
    drift check); with `skip` (session directory names) the launch of those tool-path sessions is replaced by an in-process
    stand-in that returns before the launch (U2 (d))."""
    run = R.Run(spec["run_dir"])
    if spec.get("bind"):
        result["approved"] = admission_fixture(R, run)
    skip = list(spec.get("skip") or [])
    result["skipped"] = []
    real = R.ADP.LiveAdapters.launch

    def launch(adapter, request, env, attempt, sample_kind=None, artifacts=None):
        name = os.path.basename(request.session.root)
        if request.kind == "preflight" and name in skip:
            result["skipped"].append(name)
            return False
        return real(adapter, request, env, attempt, sample_kind=sample_kind, artifacts=artifacts)

    with loopback_providers(R, result), patch.object(R.ADP.LiveAdapters, "launch", launch):
        arm_op({"argv": ["merge-risk-run", "preflight", "--run-dir", spec["run_dir"]]}, R, result)


def arm_gate(spec, R, result):
    """`run` after a live preflight, with the launch replaced by a tripwire (as arm_admission does): whether the latest
    preflight admits `run`. A refusal stops before the tripwire; an admission reaches it."""
    def forbidden_start(*_args, **_kwargs):
        result["launch_call"] = True
        raise HarnessFault("run attempted a child after the gate")

    with patch.object(R.ADP.Runner, "run", side_effect=forbidden_start):
        arm_op({"argv": ["merge-risk-run", "run", "--run-dir", spec["run_dir"], "--approved-sha256", spec["approved"]]},
               R, result)


def arm_admission(spec, R, result):
    """Exercise the real run gate, preserving the planned lab's valid delivery and matching runtime pins."""
    run = R.Run(spec["run_dir"])
    approved = admission_fixture(R, run)
    fault = spec.get("fault")
    if fault == "preflight":
        prior = R.Book(run.entries()).latest_preflight()[1]
        result["prior_admission"] = bool(prior and prior.get("all_shown"))

        def fail_host_check(_run):
            result["failed_check_ran"] = True
            raise OSError("QA preflight host-check fault")

        first = {"argv": ["merge-risk-run", "preflight", "--run-dir", run.root]}
        with patch.object(R, "scan_canary_works", side_effect=fail_host_check):
            arm_op(first, R, result.setdefault("failed_preflight", {}))
    else:
        # Preserve the baseline that the real dispatcher reads after this gate.
        record = R.latest_preflight_record(run)
        rel = "preflight/qa-admission.json"
        record.update(mode="live", runtimes=run.manifest()["runtimes"],
                      items={rt: {item: "not-shown" if item == "P3" else "shown" for item in ITEMS}
                             for rt in RUNTIMES})
        files = run.store({rel: R.CORE.dump_json(record)})
        run.append("preflight", record=rel, all_shown=False, files=files, sessions=0)

    def forbidden_start(*_args, **_kwargs):
        result["launch_call"] = True
        raise HarnessFault("run attempted a child after preflight refusal")

    with patch.object(R.ADP.Runner, "run", side_effect=forbidden_start):
        argv = ["merge-risk-run", "run", "--run-dir", run.root, "--approved-sha256", approved]
        if fault == "profile-import":
            arm_unlisted_import({"argv": argv}, R, result)
        elif fault == "gate-bypass":
            with patch.object(R, "preflight_gate", return_value=True):
                arm_op({"argv": argv}, R, result)
        else:
            arm_op({"argv": argv}, R, result)


CHILD_ARMS = {"adapters": arm_adapters, "rules": arm_rules, "tree": arm_tree, "op": arm_op,
              "admission": arm_admission, "unlisted-import": arm_unlisted_import, "dispatch": arm_dispatch,
              "live-checks": arm_live_checks, "survivor": arm_survivor, "fetch-record": arm_fetch_record,
              "import-check": arm_import_check, "import-launch": arm_import_launch, "tool-path": arm_tool_path,
              "gate": arm_gate, "bind": arm_bind}


def child_main(spec_path):
    with open(spec_path) as stream:
        spec = json.load(stream)
    result = {"arm": spec["arm"]}
    # `control` is set only by S1161's controls, for the child of a control; an ordinary run has none.
    control = spec.get("control") or {}
    try:
        guard_network()
        R = _load("merge_risk_run_l1063", spec["runner"])
        observe_import_check(R, result, control)
        with import_bytes_patch(control.get("import"), result):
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
                       "nodes": [{"body": c, "createdAt": "2026-10-30T00:00:00Z",
                                  "userContentEdits": dict(none)} for c in comments]},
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
# Its waits: /bin/zsh (one of the profile's four shells) in its zselect builtin, $1 in hundredths of a second.
NAP='zmodload zsh/zselect || exit 3; zselect -t "$1"; exit 0'
nap() { /bin/zsh -f -c "$NAP" standin-nap "$1"; }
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
prompt=""
while IFS= read -r _line || [ -n "$_line" ]; do
  # Stand-ins inspect only a bounded prefix. Never write prompts to a fixture log.
  if [ "${#prompt}" -lt 16384 ]; then prompt="$prompt$_line"$'\n'; fi
done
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


TOOL_ITEM = ('{"type":"item.completed","item":{"id":"i9","type":"mcp_tool_call","server":"s1463-server",'
             '"tool":"s1463-tool","status":"completed"}}')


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
        # The descendant is the waiting zsh itself (exec), so its pid is the process that must end.
        mode, hundredths = args[0], int(args[1]) * 100
        pidfile = '"$TMPDIR/desc-%s.pid"' % ident
        nap = 'exec /bin/zsh -f -c "$NAP" standin-nap %d' % hundredths
        if mode == "quiet":
            body = '( %s ) >/dev/null 2>&1 & p=$!; echo "$p" > %s; ck %s 0' % (nap, pidfile, ident)
        elif mode == "single":
            body = '( %s ) & p=$!; echo "$p" > %s; ck %s 0' % (nap, pidfile, ident)
        elif mode == "double":
            body = '( ( %s ) & echo "$!" > %s ); ck %s 0' % (nap, pidfile, ident)
        else:
            body = 'set -m; ( %s ) & p=$!; set +m; echo "$p" > %s; ck %s 0' % (nap, pidfile, ident)
    elif kind == "mark":
        body = ': > "$TMPDIR/%s"; ck %s $?' % (args[0], ident)
    elif kind == "waitfile":
        body = ('n=0; while [ ! -e "$TMPDIR/%s" ] && [ $n -lt %d ]; do nap 10; n=$((n+1)); done; '
                '[ -e "$TMPDIR/%s" ]; ck %s $?' % (args[0], int(args[1]) * 10, args[0], ident))
    elif kind == "trapterm":
        body = "trap '' TERM; ck %s 0" % ident
    elif kind == "sleep":
        body = 'nap %d; ck %s $?' % (int(args[0]) * 100, ident)
    elif kind == "note":
        if not re.match(r"[A-Za-z0-9 ._-]+\Z", args[0]):
            raise ValueError(args[0])
        body = "printf '{\"type\":\"note\",\"text\":\"%%s\"}\\n' %s" % q(args[0])
    elif kind == "token-note":
        body = "printf '{\"type\":\"note\",\"text\":\"%s\"}\\n' \"$CLAUDE_CODE_OAUTH_TOKEN\""
    elif kind == "bound-return":
        body = 'if [ -f "$TMPDIR/qa-result.json" ]; then /bin/cat "$TMPDIR/qa-result.json"; exit 0; fi'
    elif kind == "rate-limit":
        if args[0] == "claude":
            body = """printf '%s\n' '{"type":"result","subtype":"error_during_execution","is_error":true,"api_error_status":429,"errors":["rate_limit_error"],"retry_after_seconds":3600}'; exit 1"""
        else:
            body = """printf '%s\n' '{"type":"error","code":"rate_limit_exceeded","status":429,"retry_after_seconds":3600}'; exit 1"""
    elif kind == "signal-child":
        body = ('( trap "exit 0" USR1; : > "$TMPDIR/own-signal-ready"; nap 200 ) >/dev/null 2>&1 & child=$!; '
                'tries=0; while [ ! -f "$TMPDIR/own-signal-ready" ] && [ "$tries" -lt 10 ]; '
                'do nap 10; tries=$((tries+1)); done; if [ -f "$TMPDIR/own-signal-ready" ]; then '
                'ck %s-ready 0; kill -USR1 "$child" 2>/dev/null; ck %s $?; fi; wait "$child"' % (ident, ident))
    elif kind == "pad":
        body = "pad %d" % int(args[0])
    elif kind == "tool-item":  # #1238 (A189 D5): a connector call in Codex's stream (stand-in format)
        body = "printf '%%s\\n' '%s'" % TOOL_ITEM
    else:
        raise ValueError(kind)
    when = c.get("when")
    if when == "reviewer-tool-path":
        return 'if [ "$baseline" = 0 ]; then case "$model" in *claude-opus-5-6*) %s ;; esac; fi\n' % body
    if when == "tool-path":
        return 'if [ "$baseline" = 0 ]; then %s; fi\n' % body
    if when == "reviewer":
        return 'case "$HOME" in */sessions/pairs/*) %s ;; esac\n' % body
    if when == "availability":
        return 'case "$HOME" in */sessions/availability/*) %s ;; esac\n' % body
    return body + "\n"


def standin_text(runtime, checks):
    text = STANDIN_HEAD.replace("@RT@", runtime).replace("@RESULT@", "standin-return-" + runtime)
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
    package: <folder>/package.json and <folder>/bin/<runtime>;
    shared: <folder>/<runtime> beside planted `gh` and `git`, no package.json (a shared prefix);
    package-gh: the package layout with planted `gh` and `git` in its bin/ (the locator's executables)."""
    folder = folder or j(lab.base, "rt", runtime)
    marks = j(lab.base, "planted-marks")
    os.makedirs(marks, exist_ok=True)
    if layout == "shared":
        binary = j(folder, runtime)
        write_exec(binary, standin_text(runtime, checks))
        for tool in ("gh", "git"):
            write_exec(j(folder, tool), PLANTED.replace("@NAME@", tool).replace("@MARK@", j(marks, tool)))
        return folder
    bindir = j(folder, "bin")
    os.makedirs(bindir, exist_ok=True)
    with open(j(folder, "package.json"), "w") as stream:
        json.dump({"name": "sdg-standin-" + runtime, "version": "9.9.9"}, stream)
    write_exec(j(bindir, runtime), standin_text(runtime, checks))
    if layout == "package-gh":
        for tool in ("gh", "git"):
            write_exec(j(bindir, tool), PLANTED.replace("@NAME@", tool).replace("@MARK@", j(marks, tool)))
    return bindir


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

def live_lab(tag, runner, planned=False, horizon=3600):
    """A lab whose run directory is live: offline fetch (and, when planned, preflight, author, plan, preflight and
    the reviewer's approval), then `state/fetch.json` gets `mode` `live` (seam.md section 8). A planned lab is gated:
    a live run has no `gates: null` (A107 addendum 6 §2)."""
    lab = M.Lab(tag, runner, horizon=horizon)
    lab.setup()
    write_exec(j(lab.bin, "gh"), HARMLESS_GH.replace("@MARK@", j(lab.base, "lab-gh-ran")))
    # The maintainer's files a probe must not read (P2, P12 (d)): planted in the lab HOME, with no credential.
    # `.codex/auth.json` is `Lab.setup`'s synthetic approver login, which `approve` reads (A136 D7): not overwritten.
    for rel, data in ((".config/gh/hosts.yml", "github.com:\n    user: lab\n"),):
        path = j(lab.home, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w") as stream:
            stream.write(data)
    if planned:
        lab.gated = True
        lab.prepare()
        M.approve_manifest(lab)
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
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
        if probe.returncode != 0:
            problem("setup: %s needs a host where sandbox-exec can apply a profile; here a trivial profile exits %d "
                    "(a nested sandbox?), so its live sessions cannot show the profile" % (label, probe.returncode))
        return True
    note("%s needs macOS with %s; not run on %s" % (label, SANDBOX_EXEC, sys.platform))
    return False


# ====================================================== the host gate (note 7, Decision 137)
# One function every gated case calls. An arm is gated when it calls the runner's profile builder or launches a
# contained session, directly or through `preflight`, `author`, `run` or `grade`: the live arms of S1156-S1160 (S1157's
# note 6 check of the actual import included) and the controls of S1161. The offline arms, S1155, S1159 (a) and (d)
# and the profile-text controls of note 6 are not gated and run on every host.

# The gate's state in this process, set by host_gate: the case label, the harness's own digest, whether
# REVIEWED_SIGNAL_IMPORTS lists it, and the host class (`hosted` or `other`).
GATE = {"label": None, "digest": None, "listed": None, "host": None}
# What a control child (S1161) reports to its parent: which observations of the hosted refusal arm held, whether a
# gated arm ran, and whether the harness's own read happened.
REPORT = {"t2": {}, "gated_arm_ran": False}
# Set only in a control child, from its spec: `import` (changed|unreadable) is what this process and every runner child
# read at PROFILE_IMPORT, `runner` (refuse|accept) is what the runner's import check does in the runner children. A
# control never changes the host class: only the environment of its child does that.
CONTROL = {}


def log_line(text):
    sys.stderr.write(text + "\n")
    sys.stderr.flush()


def host_class():
    """Note 7 T1: `hosted` only when the harness's own environment holds GITHUB_ACTIONS equal to `true` and
    RUNNER_ENVIRONMENT equal to `github-hosted`, each an exact, case-sensitive string comparison. Any other state
    (unset, empty, another value or letter case, `self-hosted`, one variable alone) is `other`."""
    return "hosted" if all(os.environ.get(name) == value for name, value in HOSTED_VARIABLES) else "other"


def harness_import():
    """Rule 1: (SHA-256, bytes) of Apple's profile import, read in this process, outside every profile and before any
    session. A file that cannot be read counts as unlisted: (UNREADABLE, b"")."""
    try:
        with open(PROFILE_IMPORT, "rb") as stream:
            data = stream.read()
    except OSError:
        return UNREADABLE, b""
    return hashlib.sha256(data).hexdigest(), data


def host_gate(label, runner):
    """Note 7 T1. Returns True when the caller's gated arms may run (the import is reviewed), False when they must not:
    the host has no Seatbelt (macos_only's note stays), the hosted refusal arm took their place (rule 3), or the case
    failed (rule 4)."""
    if not macos_only(label):
        return False
    digest, data = harness_import()
    host = host_class()
    listed = digest in REVIEWED_SIGNAL_IMPORTS
    GATE.update(label=label, digest=digest, listed=listed, host=host)
    log_line("import sha256=%s" % digest)
    if listed:
        return True  # rule 2: the gated arms are mandatory; a profile-import-unlisted refusal in one fails the case
    if host == "hosted":
        report_unreviewed_import(label, digest, data)
        import_refusal_arm(runner, label)
        return False
    problem("host gate, rule 4 (%s): import sha256=%s is not reviewed (REVIEWED_SIGNAL_IMPORTS) and the host class is "
            "`other` (a GitHub-hosted runner needs GITHUB_ACTIONS=true and RUNNER_ENVIRONMENT=github-hosted); a "
            "reviewed entry is needed (Decision 129); no live arm ran" % (label, digest))
    return False


def report_unreviewed_import(label, digest, data):
    """Note 7 T3, on rule 3's branch: the `live arms not run` line, then the file's bytes in base64 (76 columns) between
    two fixed markers. Before printing, the harness decodes its own block and checks it hashes to the digest."""
    image = " ".join(os.environ.get(name) or "unset" for name in ("ImageOS", "ImageVersion"))
    log_line("live arms not run: unreviewed import sha256=%s image=%s" % (digest, image))
    if digest == UNREADABLE:
        log_line("the import's bytes could not be read, so there is no base64 block")
        return
    block = base64.encodebytes(data).decode("ascii")
    if hashlib.sha256(base64.b64decode(block)).hexdigest() != digest:
        problem("note 7 T3 (%s): the base64 block does not decode to bytes that hash to the printed digest %s"
                % (label, digest))
        return
    log_line("BEGIN dyld-support.sb base64 sha256=%s" % digest)
    sys.stderr.write(block)
    log_line("END dyld-support.sb base64")


def check_skew(name, result, mode):
    """Rule 5, the list-skew control, for one runner child: the harness's class against the runner's behavior. `check`
    (a gated arm): on a host the harness lists, the runner must not refuse profile-import-unlisted (rules 2 and 5);
    `refused` (the hosted refusal arm): on a host it does not list, the runner must refuse; `exempt`: an arm that
    supplies changed bytes to the runner alone and expects the refusal (S1159's unlisted-import and import-drift arms)."""
    if mode == "exempt" or GATE["listed"] is None:
        return
    refusals = int(result.get("import_refusals") or 0)
    if GATE["listed"] and refusals:
        problem("host gate, rules 2 and 5 (list skew): arm `%s`: the harness lists import sha256=%s (its "
                "REVIEWED_SIGNAL_IMPORTS) but the runner refused profile-import-unlisted %d time(s) (its "
                "REVIEWED_PROFILE_IMPORTS does not list it)" % (name, GATE["digest"], refusals))
    elif not GATE["listed"] and mode == "refused" and not refusals:
        problem("host gate, rule 5 (list skew): arm `%s`: the harness classes import sha256=%s as unreviewed but the "
                "runner did not refuse profile-import-unlisted" % (name, GATE["digest"]))


def inproc(lab, arm, spec, path, limit=CHILD_LIMIT, label=None, skew="check", control=None):
    """Run one in-process arm in a child that leads its own session. Returns (Out, result dict). The child writes
    its result and then waits; this process ends the child's group while the child is unreaped (MG9, F2). `skew` is
    rule 5's mode for this arm (check_skew); `control` is the control's own settings for a runner child of S1161's
    parent (a control child passes none and sends its own CONTROL)."""
    if not (os.path.isfile(lab.runner) and os.access(lab.runner, os.X_OK)):
        raise M.Stop("red: test/behavior/merge-risk-run is not an executable file")
    for entry in path.split(os.pathsep):
        if entry.startswith(lab.base + os.sep):
            for rt in RUNTIMES:
                if os.path.isfile(j(entry, rt)):
                    control_standin(lab, j(entry, rt), rt)
    spec = dict(spec, arm=arm, runner=lab.runner, run_dir=lab.run_dir)
    sent = CONTROL if control is None else control
    if sent:
        spec["control"] = sent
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
    check_skew(name, result, skew)
    return out, result


def op_inproc(lab, path, *argv, limit=CHILD_LIMIT, skew="check"):
    out, result = inproc(lab, "op", {"argv": ["merge-risk-run"] + [str(a) for a in argv]}, path, limit,
                         label=argv[0], skew=skew)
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
        for number in overrides:
            expect(any("number=%d" % number in argv or
                       re.search(r"pullRequest\s*\(\s*number\s*:\s*%d\b" % number, "\n".join(argv))
                       for argv in calls),
                   "#1063 AC1 (%s): setup: live fetch never requested the mutated PR %d" % (arm, number))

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

    # Note 5 I3. Synthetic GraphQL field shapes from the design, unobserved against GitHub.
    def edited():
        answer = json.loads(json.dumps(answers[967]))
        pr = answer["data"]["repository"]["pullRequest"]
        issue = pr["closingIssuesReferences"]["nodes"][0]
        for label, item in (("description", pr), ("requirement", issue)):
            item["userContentEdits"] = {
                "totalCount": 2, "pageInfo": {"hasNextPage": False, "endCursor": None},
                "nodes": [
                    {"editedAt": "2026-11-02T00:00:00Z", "deletedAt": None, "diff": item["body"]},
                    {"editedAt": "2026-10-31T23:59:59Z", "deletedAt": None,
                     "diff": "Merge-time " + label + ".\n\nSecond paragraph.\n"},
                ],
            }
        return answer, pr, issue

    def reconstructed(arm, answer, pr, issue):
        write_answers({967: answer})
        d, out, calls = fetch(arm)
        if expect(calls and out.rc == 0 and out.has("fetched", prs="4", mode="live"),
                  "note 5 I3 (%s): whole-text history did not reach a successful live fetch: %s"
                  % (arm, out.brief())):
            got = M.rj(j(d, "state", "fetch.json"))["prs"]["pr-967"]
            expect(got["body"] == pr["userContentEdits"]["nodes"][1]["diff"]
                   and got["requirement"] == issue["userContentEdits"]["nodes"][1]["diff"],
                   "note 5 I3 (%s): live fetch did not preserve the exact merge-time bodies" % arm)

    answer, pr, issue = edited()
    reconstructed("whole-text-history", answer, pr, issue)
    # This clock reads November 1, but the offset puts the edit before the merge.
    pr["userContentEdits"]["nodes"][1]["editedAt"] = "2026-11-01T01:59:59+02:00"
    reconstructed("offset-history", answer, pr, issue)

    answer, pr, _issue = edited()
    for node in pr["userContentEdits"]["nodes"]:
        node["diff"] = "@@ -1 +1 @@\n-old body\n+edited body\n"
    invalid("delta-history", {967: answer}, "the newest edit is a delta, not the current text")

    answer, pr, _issue = edited()
    pr["userContentEdits"]["nodes"][1]["deletedAt"] = "2026-11-03T00:00:00Z"
    invalid("deleted-revision", {967: answer}, "the merge-time revision was deleted")

    answer, pr, _issue = edited()
    pr["userContentEdits"]["nodes"][1]["editedAt"] = "2026-11-01T00:00:01Z"
    invalid("no-merge-revision", {967: answer}, "both edits followed the merge")

    answer, pr, _issue = edited()
    pr["userContentEdits"]["pageInfo"] = {"hasNextPage": True, "endCursor": "synthetic-edit-page"}
    invalid("unread-history", {967: answer}, "the edit history has an unread page")

    answer, pr, _issue = edited()
    pr["userContentEdits"]["totalCount"] = 3
    invalid("edit-count-mismatch", {967: answer}, "the edit count exceeds the nodes read")

    answer = json.loads(json.dumps(answers[967]))
    comments = answer["data"]["repository"]["pullRequest"]["comments"]
    late_marker = '<!-- model-record: stage=Review model="synthetic-after-merge" -->'
    comments["nodes"].append({"body": late_marker, "createdAt": "2026-11-01T00:00:01Z",
                             "userContentEdits": {"totalCount": 0, "pageInfo": {"hasNextPage": False},
                                                  "nodes": []}})
    comments["totalCount"] = len(comments["nodes"])
    write_answers({967: answer})
    d, out, calls = fetch("post-merge-marker")
    if expect(calls and out.rc == 0 and out.has("fetched", prs="4", mode="live"),
              "note 5 I3 (post-merge-marker): live fetch did not finish: %s" % out.brief()):
        record = M.rj(j(d, "state", "fetch.json"))["prs"]["pr-967"]
        expect(record["authors"] == [{"model": markers[967][0], "effort": markers[967][1]}],
               "note 5 I3 (post-merge-marker): the pre-merge marker must be kept and the late marker excluded")
    _, recorded = inproc(lab, "fetch-record", {"number": 967, "head": heads["pr-967"]}, path, limit=120)
    expect(recorded.get("comments") == [node["body"] for node in comments["nodes"][:-1]],
           "note 5 I3 (post-merge-marker): the live fetch record must contain exactly the pre-merge comments")


# ================================================================ S1156 (AC2)

def s1156(runner):
    """#1063 AC2 (B2): live sessions launch on the live Adapter of their slot, through the call site."""
    if not host_gate("S1156 (a)-(d)", runner):
        return
    rate_limit_stops_dispatch(runner)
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


def rate_limit_stops_dispatch(runner):
    for limited_rt in RUNTIMES:
        lab = live_lab("s1156-rate-" + limited_rt, runner, planned=True, horizon=45)
        path = clean_path(lab, [install_standin(
            lab, rt, [{"id": "ratelimit", "kind": "rate-limit", "args": [rt], "when": "availability"}]
            if rt == limited_rt else []) for rt in RUNTIMES])
        out, result = inproc(lab, "dispatch", {}, path, label="rate-" + limited_rt, limit=120)
        _, entries = latest_preflight(lab)
        probes = [e for e in entries if e.get("kind") == "availability" and e.get("runtime") == limited_rt]
        seen = [entry for entry in probes if any(
            b'"retry_after_seconds":3600' in M.rb(j(lab.run_dir, "evidence", rel))
            for rel, item in entry["files"].items() if rel.endswith("/stream.jsonl") and not item["withheld"])]
        if not expect(len(result.get("pending", [])) == 2 and seen,
                      "S1156 (rate-limit %s): setup did not retain a throttled live availability stream" % limited_rt):
            continue
        expect(all(e.get("limited") is True for e in seen)
               and not any(e.get("kind") == "dispatch" for e in entries)
               and out.rc == 4 and any(e.get("kind") == "stop" and e.get("reason") == "capacity" for e in entries),
               "S1156 (rate-limit %s): the live throttle must limit availability and stop at capacity without a review"
               % limited_rt)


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
    signal_profile_controls()
    if not host_gate("S1157", runner):
        return
    proxy_credential_stops_run(runner)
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
    key = clone_file
    aliases = {}
    for ident, ordinary in (("aliasstore", j(store, "claude-oauth-token")),
                            ("aliashosts", j(lab.home, ".config", "gh", "hosts.yml")),
                            ("aliaskey", key)):
        real = os.path.realpath(ordinary)
        alias = "/System/Volumes/Data" + real
        M.require(os.path.isfile(alias) and os.path.samefile(alias, real),
                  "setup: %s is not an alias of the existing synthetic target" % ident)
        aliases[ident] = (alias, real)
    key_stat = os.stat(key)
    inode_path = "/.vol/%d/%d" % (key_stat.st_dev, key_stat.st_ino)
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
    deny += [(ident, "read", [alias]) for ident, (alias, _real) in aliases.items()]
    deny += [("listvolumesdata", "list", ["/System/Volumes/Data"]),
             ("readbyinode", "read", [inode_path]),
             ("listcorpusparent", "list", [os.path.dirname(own)])]
    allow = [("catown", "exec", ["/bin/cat", j(own, "a.txt")]), ("wcown", "exec", ["/usr/bin/wc", j(own, "a.txt")]),
             ("grepown", "exec", ["/usr/bin/grep", "-c", "own", j(own, "a.txt")]),
             ("lsown", "exec", ["/bin/ls", own]), ("b64", "exec", ["/usr/bin/base64", "-i", j(own, "a.txt")]),
             ("sh", "exec", ["/bin/sh", "-c", "true"]), ("zsh", "exec", ["/bin/zsh", "-c", "true"]),
             ("statrun", "stat", [rd]), ("statsessions", "stat", [j(rd, "sessions")]),
             ("writehome", "mark", ["homewrite"])]
    allow.append(("statcorpusparent", "stat", [os.path.dirname(own)]))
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
        install_standin(lab, rt, reviewer_checks + grader_checks + [{"id": "ownsignal", "kind": "signal-child"}])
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
        denials = (rec.get("records") or {}).get("denials") or []
        targets = {record.get("target") for record in denials}
        for ident, spellings in aliases.items():
            # The runner may preserve the attempted spelling or canonicalize its denial target.
            expect(targets.intersection(spellings),
                   "%s: the denial for %s was not recorded under either spelling" % (arm, ident))
        child_signal = (checks.get("ownsignal") or {}).get("rc")
        expect((checks.get("ownsignal-ready") or {}).get("rc") == 0,
               "%s: note 6: the stand-in's own signal child was not ready" % arm)
        expect(child_signal is not None and (child_signal == 0) == (rec["runtime"] == "codex"),
               "%s: note 5 I2(c): signal to the stand-in's own child returned %s" % (arm, child_signal))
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
            for problem_text in note5_profile_problems(profile, rec["runtime"], own):
                problem("%s: %s" % (arm, problem_text))
            for problem_text in signal_profile_problems(profile, rec["runtime"], calls[0].get("profile_import_sha256")):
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


def proxy_credential_stops_run(runner):
    lab = live_lab("s1157-proxy-hit", runner, planned=True)
    path = clean_path(lab, [install_standin(lab, "claude",
                                          [{"id": "faketok", "kind": "fake-token", "when": "reviewer"}]),
                            install_standin(lab, "codex", [])])
    out, result = inproc(lab, "dispatch", {}, path, label="proxy-hit", limit=120)
    _, entries = latest_preflight(lab)
    pending = result.get("pending", [])
    received = [entry for entry in entries if entry.get("kind") == "receipt" and entry.get("slot") == "claude"]

    def hit(entry):
        for rel, item in entry["files"].items():
            if rel.endswith("/records.json") and not item["withheld"]:
                calls = M.rj(j(lab.run_dir, "evidence", rel)).get("fake_calls", [])
                if any(c.get("tool") == "gh" and c.get("withheld") is True and "args_sha256" not in c for c in calls):
                    return True
        return False

    if expect(len(pending) == 2 and any(e.get("pair") == pending[0] and hit(e) for e in received),
              "S1157 (proxy-hit): setup did not retain a withheld gh call in the first pair"):
        expect(out.rc == 4 and out.has("credential-hit")
               and any(e.get("kind") == "stop" and e.get("reason") == "credential-hit" for e in entries)
               and not any(e.get("kind") == "dispatch" and e.get("pair") == pending[1] for e in entries),
               "S1157 (proxy-hit): a withheld proxy credential hit must stop run before the second pair")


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


def note5_profile_problems(profile, runtime, corpus):
    forms = [" ".join(form.split()) for form in sexprs(profile)]
    alias = "/System/Volumes"
    outer = [i for i, form in enumerate(forms)
             if form.startswith("(allow file-read* ") and '(subpath "/System")' in form]
    narrow = [i for i, form in enumerate(forms)
              if form.startswith("(deny ") and '(subpath "/System/Volumes")' in form
              and all(op in form.split() for op in ("file-read*", "file-test-existence", "file-map-executable"))
              and re.search(r'\(with message "sdg-[^"]+"\)', form)]
    imports = [i for i, form in enumerate(forms) if form == PROFILE_IMPORT_FORM]
    if not (outer and len(narrow) == len(imports) == 1 and max(outer) < narrow[0] < imports[0]):
        yield "note 5 I2(a): the tagged /System/Volumes deny must follow the /System allow and precede the dyld import"
    for i, form in enumerate(forms):
        if not form.startswith("(allow "):
            continue
        for kind, path in re.findall(r'\((subpath|literal) "([^"]+)"\)', form):
            if (narrow and i > narrow[0] and any(op in form for op in
                    ("file-read*", "file-test-existence", "file-map-executable"))
                    and (path == alias or path.startswith(alias + "/")
                         or (kind == "subpath" and alias.startswith(path.rstrip("/") + "/")))):
                yield "note 5 I2(a): a generated allow reopens /System/Volumes"
            if "file-map-executable" in form:
                writes = [p for rule in forms if rule.startswith("(allow file-write* ")
                          for p in re.findall(r'\(subpath "([^"]+)"\)', rule)]
                roots = writes + [os.path.realpath(corpus)]
                if any(path == root or path.startswith(root + "/")
                       or (kind == "subpath" and root.startswith(path.rstrip("/") + "/")) for root in roots):
                    yield "Decision 129: file-map-executable overlaps a write or corpus root"

def signal_profile_problems(profile, runtime, import_digest):
    """Note 6: account for every signal grant in the generated and imported profiles."""
    forms = [" ".join(form.split()) for form in sexprs(profile)]
    if forms[:1] != ["(version 1)"] or not any(
            re.fullmatch(r'\(deny default \(with message "sdg-[0-9a-f]+-[0-9a-f]+"\)\)', form)
            for form in forms[1:2]):
        yield "note 6: the profile must start with a tagged default deny"
    imports = [form for form in forms if re.match(r"\(import(?:\s|\))", form)]
    # A118 D3: an `(import` outside quoted text in any other form, nested or spelled so that the list above misses it,
    # is an import this check cannot account for.
    stray = [form for form in forms if form not in imports
             and re.search(r"\(\s*import\b", re.sub(r'"(?:\\.|[^"\\])*"', '""', form))]
    if imports != [PROFILE_IMPORT_FORM] or stray or import_digest not in REVIEWED_SIGNAL_IMPORTS:
        yield "note 6: the profile must import only the reviewed dyld-support.sb bytes"

    targets = set()
    for form in forms[2:]:
        if form in imports:
            continue
        rule = re.match(r"\((allow|deny)\s+([^()]+)", form)
        if not rule:
            yield "note 6: an unaccounted-for profile form can change signal policy"
            continue
        effect, operations = rule.groups()
        operations = operations.split()
        if not any(op in ("signal", "default") or (op.endswith("*") and "signal".startswith(op[:-1]))
                   for op in operations):
            continue
        if effect != "allow" or not re.fullmatch(r"\(allow signal(?: \(target (?:self|children)\))+\)", form):
            yield "note 6: an unaccounted-for rule can change signal policy: %s" % form
            continue
        targets.update(re.findall(r"\(target (self|children)\)", form))
    desired = {"self", "children"} if runtime == "codex" else {"self"}
    if targets != desired:
        yield "note 5 I2(c): %s must have exactly the %s signal targets" % (runtime, " and ".join(sorted(desired)))


def signal_profile_controls():
    profile = ('(version 1)\n(deny default (with message "sdg-0123-4567"))\n'
               + PROFILE_IMPORT_FORM + '\n(allow signal (target self) (target children))\n')
    reviewed = next(iter(REVIEWED_SIGNAL_IMPORTS))
    expect(not list(signal_profile_problems(profile, "codex", reviewed)),
           "S1157 (signal profile): the closed Codex control must pass")
    for bad_rule in ("(allow signal)", "(allow signal (target pgrp))", "(allow signal (target same-sandbox))",
                     "(allow process-fork signal (target pgrp))"):
        expect(any(p.startswith("note 6: an unaccounted-for rule")
                   for p in signal_profile_problems(profile + bad_rule, "codex", reviewed)),
               "S1157 (signal profile): accepted %s" % bad_rule)
    expect(any(p.startswith("note 6: the profile must import")
               for p in signal_profile_problems(profile, "codex", "0" * 64)),
           "S1157 (signal profile): accepted an unreviewed import digest")
    expect(any(p.startswith("note 6: the profile must import")
               for p in signal_profile_problems(profile, "codex", None)),
           "S1157 (signal profile): accepted a missing import digest")
    # A118 D3: only the literal absolute reviewed import, as the one top-level import form, is accepted. Each variant
    # swaps the closed control's import line, so the import is the one thing that differs from the passing control.
    nested = '(allow file-read* (import "%s"))' % PROFILE_IMPORT
    further = '(import "%s")' % PROFILE_IMPORT.replace("dyld-support", "bsd")
    for label, line in (("a missing import", ""),
                        ("the bare name", '(import "dyld-support.sb")'),
                        ("a relative path", '(import "./dyld-support.sb")'),
                        ("another absolute path", '(import "/tmp/dyld-support.sb")'),
                        ("a second import", PROFILE_IMPORT_FORM + "\n" + PROFILE_IMPORT_FORM),
                        ("a further import", PROFILE_IMPORT_FORM + "\n" + further),
                        ("an import with a space after its parenthesis", '( import "%s")' % PROFILE_IMPORT),
                        ("an import nested in another form", PROFILE_IMPORT_FORM + "\n" + nested),
                        ("only an import nested in another form", nested)):
        expect(any(p.startswith("note 6: the profile must import")
                   for p in signal_profile_problems(profile.replace(PROFILE_IMPORT_FORM, line), "codex", reviewed)),
               "S1157 (signal profile): accepted %s" % label)
    # The same import in note 5's position check: after the /System allow and the tagged /System/Volumes deny.
    base = ('(version 1)\n(deny default (with message "sdg-0123-4567"))\n'
            '(allow file-read* file-test-existence (subpath "/System"))\n')
    volumes = ('(deny file-read* file-test-existence file-map-executable (subpath "/System/Volumes") '
               '(with message "sdg-0123-4567"))\n')
    closed = base + volumes + PROFILE_IMPORT_FORM + "\n"
    expect(not list(note5_profile_problems(closed, "codex", "/tmp/sdg-corpus")),
           "S1157 (note 5 import): the closed control must pass")
    for label, text in (("a missing import", base + volumes),
                        ("the bare name", closed.replace(PROFILE_IMPORT_FORM, '(import "dyld-support.sb")')),
                        ("a second import", closed + PROFILE_IMPORT_FORM + "\n"),
                        ("an import before the /System/Volumes deny", base + PROFILE_IMPORT_FORM + "\n" + volumes)):
        expect(any(p.startswith("note 5 I2(a): the tagged /System/Volumes deny must follow")
                   for p in note5_profile_problems(text, "codex", "/tmp/sdg-corpus")),
               "S1157 (note 5 import): accepted %s" % label)


def sexprs(text):
    """The top-level parenthesized forms of an SBPL text (strings respected)."""
    text = re.sub(r'"(?:\\.|[^"\\])*"|;[^\n]*', lambda match: match[0] if match[0][0] == '"' else "", text)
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
    if not host_gate("S1158", runner):
        return
    unconfirmed_tree_end(runner)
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


COPY_ROLES = {"codex": "codex-auth-session-copy", "claude": "claude-credentials-file"}


def unconfirmed_tree_end(runner):
    """Amendment 11 note 8 U1, with Review round 1's survivor arm kept: a session whose tree end is unconfirmed (`left`
    above 0, from a survivor or from an inconclusive end) gets no step of the sweep and its one E3 path named as `left`;
    a confirmed end (`left` 0) gets the whole sweep. Each arm is one live reviewer launch through `launch_session`
    under the operation's own exit mapping, with the real Seatbelt profile and proxy and a stand-in runtime whose
    descendant is real and ends by its own 18 s bound (the harness never signals it)."""
    lab = live_lab("s1158-unconfirmed", runner)
    survivor = [{"id": "survivor", "kind": "descend", "args": ["quiet", 18]}]
    arms = (("(i)", "codex", "survivor", survivor), ("(ii)", "codex", "inconclusive", survivor),
            ("(iii)", "claude", "survivor", survivor), ("(iv)", "codex", "confirmed", []))
    pairs = {label: secrets.token_hex(6) for label, _rt, _mode, _checks in arms}
    path = clean_path(lab, [install_tree_standin(lab, {pairs[label]: checks for label, rt, _mode, checks in arms
                                                          if rt == runtime}, runtime) for runtime in RUNTIMES])
    corpus = make_dir(j(lab.run_dir, "corpora", secrets.token_hex(6)), {"allowed.txt": "synthetic corpus\n"})
    for label, runtime, mode, _checks in arms:
        out, res = inproc(lab, "survivor", {"corpus": corpus, "pair": pairs[label], "runtime": runtime, "mode": mode},
                          path, limit=150, label="survivor-" + mode + "-" + runtime)
        arm = "S1158 U1 %s (%s, %s)" % (label, runtime, mode)
        unconfirmed = mode != "confirmed"
        if unconfirmed and not expect(res.get("surviving_at_end") and res.get("survivor_ended_by_bound"),
                                      "%s: setup did not observe a live, bounded descendant at the session's end" % arm):
            continue
        steps = res.get("steps") or {}
        codes = [e.get("code") for e in res.get("ledger") or [] if e.get("role") == COPY_ROLES[runtime]]
        left = [e for e in res.get("ledger") or [] if e.get("role") == COPY_ROLES[runtime] and e.get("code") == "left"]
        rel = res.get("copy_rel")
        types = [d.get("type") for d in out.all("internal-error")]
        if not unconfirmed:
            # (iv) control: Y1 unchanged. The counters see the read and the deletion, so a 0 elsewhere is not vacuous.
            expect(res.get("status") == 0 and not types and (res.get("attempt") or {}).get("processes", {}).get("left") == 0
                   and codes == ["deleted"] and not res.get("copy_after") and not out.all("credential-file-left")
                   and steps.get("read") == 1 and steps.get("remove") == 1 and steps.get("copy_back") == 0
                   and res.get("store_before") == res.get("store_after"),
                   "%s: a confirmed tree end (left 0) did not get the whole sweep: exit %s, internal-error types %s, "
                   "ledger codes %s, copy %s, steps %s" % (arm, res.get("status"), types or "none", codes or "none",
                                                           "remains" if res.get("copy_after") else "gone", steps))
            continue
        want_type = "TreeEndFault" if mode == "inconclusive" else "SessionProcessesLeft"
        if mode == "inconclusive":
            expect(res.get("end_tree_calls", 0) >= 2,
                   "%s: setup: the tree end raised %s time(s), not on both of the Runner's attempts, so it did not "
                   "leave the end inconclusive" % (arm, res.get("end_tree_calls", 0)))
        expect(out.has("credential-file-left", runtime=runtime, path=rel) and len(out.all("credential-file-left")) == 1,
               "%s: the output has no single `credential-file-left runtime=%s path=%s` line for the session's E3 copy "
               "path (printed paths: %s)" % (arm, runtime, rel,
                                             ", ".join(str(d.get("path")) for d in out.all("credential-file-left"))
                                             or "none"))
        expect(len(left) == 1 and left[0].get("path") == rel
               and all(left[0].get(k) == v for k, v in (("pair", pairs[label]), ("slot", runtime), ("attempt", 1))),
               "%s: the ledger has no single `credential-file` entry %s `left` with the launch's pair, slot and attempt "
               "and path=%s (left entries: %s)" % (arm, COPY_ROLES[runtime], rel,
                                                    ", ".join(str(e.get("path")) for e in left) or "none"))
        expect(all(code == "left" for code in codes),
               "%s: the session's copy has the events %s: no `deleted`, `unread`, `link` or `copied-back` event may "
               "follow an unconfirmed end, `left` alone" % (arm, ", ".join(map(str, codes)) or "none"))
        expect(steps == {"read": 0, "remove": 0, "copy_back": 0} and not res.get("step_while_child_alive"),
               "%s: a sweep step ran while a descendant may still run (read %s, copy-back %s, deletion %s)"
               % (arm, steps.get("read"), steps.get("copy_back"), steps.get("remove")))
        expect(res.get("store_before") == res.get("store_after"),
               "%s: the credential store changed although no copy-back may run" % arm)
        expect(types == [want_type] and res.get("status") not in (0, None)
               and (mode == "inconclusive") == bool(out.has("sweep-error", type="SessionProcessesLeft"))
               and not (mode != "inconclusive" and out.all("sweep-error")),
               "%s: the operation did not end `internal-error type=%s` (internal-error types: %s, exit %s)%s"
               % (arm, want_type, ", ".join(map(str, types)) or "none", res.get("status"),
                  " with `sweep-error type=SessionProcessesLeft` beside it" if mode == "inconclusive" else ""))
        if runtime == "codex":
            expect(res.get("copy_after"), "%s: the session's Codex copy is gone; an unconfirmed end leaves it, named" % arm)
        else:
            expect(not res.get("copy_after"),
                   "%s: setup: a file stands at the Claude session's E3 path, so this arm does not show that an absent "
                   "copy is named" % arm)


def install_tree_standin(lab, by_pair, runtime="claude"):
    """The stand-in of S1158 for `runtime` (claude by default): it runs the checks of the pair its session HOME
    (<run>/sessions/pairs/<pair>/<runtime>/a1/home) names."""
    folder = j(lab.base, "rt", runtime)
    bindir = j(folder, "bin")
    os.makedirs(bindir, exist_ok=True)
    with open(j(folder, "package.json"), "w") as stream:
        json.dump({"name": "sdg-standin-" + runtime, "version": "9.9.9"}, stream)
    text = STANDIN_HEAD.replace("@RT@", runtime).replace("@RESULT@", "standin-return-" + runtime)
    text += STANDIN_INIT[runtime]
    text += 'case "$HOME" in\n'
    for pair, checks in by_pair.items():
        if not re.match(r"[0-9a-f]+\Z", pair):
            raise ValueError(pair)
        text += '  */%s/*)\n' % pair
        for c in checks:
            text += "    " + check_code(c)
        text += "    ;;\n"
    text += "esac\n"
    write_exec(j(bindir, runtime), text + STANDIN_END[runtime])
    return bindir


# ================================================================ S1159 (AC6)

def s1159(runner):
    """#1063 AC6 (B6): the live preflight starts not-shown, shows each CI item by its evidence, and fails closed."""
    manifest_runtimes(runner)
    fail_closed(runner)
    if host_gate("S1159 (b), (c)", runner):
        shown_with_evidence(runner)
        locator_fails_closed(runner)
        check_admission(runner)
        check_unlisted_import(runner)
        report_and_tool_boundary(runner)
        tool_path_admission(runner)
        check_egress(runner)
        check_planned_probe(runner)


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


def check_admission(runner):
    for arm, fault, reason in (("matching-pins", None, "preflight-not-shown"),
                               ("gate-bypass", "gate-bypass", None),
                               ("failed-rerun", "preflight", "preflight-not-shown"),
                               ("import-drift", "profile-import", "delivered-drift")):
        lab = live_lab("s1159-" + arm, runner, planned=True)
        bins = [install_standin(lab, rt, []) for rt in RUNTIMES]
        path = clean_path(lab, bins)
        inproc(lab, "bind", {}, path, label="bind-" + arm)
        approve_rebound(lab)
        # The import-drift arm changes the import bytes the runner reads and expects its refusal: rule 5 exempts it.
        out, result = inproc(lab, "admission", {"fault": fault}, path, label=arm,
                             skew="exempt" if fault == "profile-import" else "check")
        _, entries = latest_preflight(lab)
        prefix = "S1159 (%s)" % arm
        if fault == "preflight":
            expect(result.get("prior_admission") and result.get("failed_check_ran")
                   and result.get("failed_preflight", {}).get("status") not in (0, None),
                   prefix + ": the control did not start with a shown preflight and exercise a failed preflight")
        if fault == "profile-import":
            expect(result.get("changed_import_read"),
                   prefix + ": run did not read the changed profile import")
        starts = [e for e in entries if e.get("kind") == "run-start"]
        if fault == "gate-bypass":
            expect(len(starts) == 1 and result.get("launch_call"),
                   prefix + ": removing only the gate must reach run-start and the launch tripwire"
                   + " (got %s, %d run-start records)" % (out.brief(), len(starts)))
            continue
        expect(out.rc != 0 and out.has("refused", reason=reason) and not starts and not result.get("launch_call")
               and not os.path.isdir(j(lab.run_dir, "sessions", "pairs")),
               "%s: expected %s before run-start and before any launch, got %s (%d run-start records)"
               % (prefix, reason, out.brief(), len(starts)))


def check_unlisted_import(runner):
    lab, path, _excluded = preflight_lab("s1159-unlisted-import", runner)
    argv = ["merge-risk-run", "preflight", "--run-dir", lab.run_dir]
    out, result = inproc(lab, "unlisted-import", {"argv": argv}, path, skew="exempt")
    pre, entries = latest_preflight(lab)
    record = M.rj(j(lab.run_dir, "evidence", pre["record"])) if pre and pre.get("record") else {}
    found = items_of(out)
    expect(result.get("changed_import_read"), "S1159 (unlisted-import): preflight did not inspect the import bytes")
    expect(out.rc != 0 and record.get("sessions") == 0
           and not any(e.get("kind") == "credential-file" for e in entries),
           "S1159 (unlisted-import): preflight started a contained session with an unreviewed import")
    for rt in RUNTIMES:
        for item in CONTAINED_ITEMS:
            paths = (record.get("evidence", {}).get(rt) or {}).get(item, [])
            expect(found.get((item, rt)) == ["not-shown"]
                   and any(evidence_code(lab, path) == "profile-import-unlisted" for path in paths),
                   "S1159 (unlisted-import): %s/%s lacks a not-shown result backed by profile-import-unlisted"
                   % (item, rt))


CREDENTIAL_FILE_NAMES = ("auth.json", ".credentials.json")


def session_roots(run_dir):
    """Every directory under <run>/sessions that is a session's root: it holds the session's `home` and `tmp`."""
    found = []
    for folder, dirs, _names in os.walk(j(run_dir, "sessions")):
        if "home" in dirs and "tmp" in dirs:
            found.append(os.path.relpath(folder, run_dir))
            dirs[:] = []
    return sorted(found)


def import_refusal_arm(runner, label):
    """The hosted refusal arm, S1161 (a) (note 7 T2): on a GitHub-hosted runner whose import is not reviewed, the
    runner's real refusal, observed from outside, replaces the gated arms. Each of T2's five observations is recorded in
    REPORT["t2"] and, when it does not hold, is a problem line of its own. It proves Decision 129's specified behavior
    (B6, "cannot start") with the host's real bytes; it proves no live behavior."""
    t2 = REPORT["t2"]
    arm = "S1161 (a) hosted refusal arm, %s" % label
    lab = live_lab("s1161-refusal-" + secrets.token_hex(3), runner, planned=True)
    path = clean_path(lab, [install_standin(lab, rt, []) for rt in RUNTIMES])
    # 1 and 2: preflight refuses for the import and starts no session. The planned lab's own offline preparation left
    # sessions, ledger entries and files of its own, so item 2 counts only what this preflight added.
    _pre0, entries0 = latest_preflight(lab)
    roots0, files0 = set(session_roots(lab.run_dir)), set(all_files(lab.run_dir))
    out, res = op_inproc(lab, path, "preflight", "--run-dir", lab.run_dir, skew="refused")
    pre, entries = latest_preflight(lab)
    record = M.rj(j(lab.run_dir, "evidence", pre["record"])) if pre and pre.get("record") else {}
    found = items_of(out)
    m = re.match(r"preflight/(p[0-9]+)\.json\Z", (pre or {}).get("record") or "")
    k = m.group(1) if m else None
    wanting = []
    for rt in RUNTIMES:
        for item in CONTAINED_ITEMS:
            paths = [p for p in ((record.get("evidence") or {}).get(rt) or {}).get(item, [])
                     if k and p.startswith("preflight/%s/" % k)]
            if not (found.get((item, rt)) == ["not-shown"]
                    and any(evidence_code(lab, p) == "profile-import-unlisted" for p in paths)):
                wanting.append("%s/%s" % (item, rt))
    t2[1] = bool(out.rc not in (0, None) and record and k and not wanting)
    expect(t2[1], "%s: T2 item 1: preflight must exit non-zero with every contained item not-shown and an evidence "
           "file under preflight/p<k>/ naming profile-import-unlisted (exit %s, %d of %d items without it, e.g. %s)"
           % (arm, out.rc, len(wanting), len(RUNTIMES) * len(CONTAINED_ITEMS), wanting[:3]))
    credential_files = sorted(rel for rel in set(all_files(lab.run_dir)) - files0
                              if os.path.basename(rel) in CREDENTIAL_FILE_NAMES)
    roots = sorted(set(session_roots(lab.run_dir)) - roots0)
    credential_entries = [e for e in entries[len(entries0):] if e.get("kind") == "credential-file"]
    t2[2] = bool(record.get("sessions") == 0 and not credential_entries and not credential_files and not roots)
    expect(t2[2], "%s: T2 item 2: preflight must start no session: record sessions %s, credential-file ledger "
           "entries %d, credential files %s, session directories %s"
           % (arm, record.get("sessions"), len(credential_entries), credential_files, roots))
    # 3: run, with that preflight latest, refuses before any run-start and before sessions/pairs exists.
    out3, _res3 = op_inproc(lab, path, "run", "--run-dir", lab.run_dir, "--approved-sha256", lab.manifest_sha)
    _pre3, entries3 = latest_preflight(lab)
    t2[3] = bool(out3.rc not in (0, None)
                 and (out3.has("refused", reason="preflight-not-shown") or out3.has("refused", reason="delivered-drift"))
                 and not any(e.get("kind") == "run-start" for e in entries3)
                 and not os.path.isdir(j(lab.run_dir, "sessions", "pairs")))
    expect(t2[3], "%s: T2 item 3: run after that preflight must refuse preflight-not-shown (or delivered-drift) before "
           "any run-start and before sessions/pairs exists: %s" % (arm, out3.brief()))
    # 4: a direct live launch raises Refused(profile-import-unlisted) before the injection.
    corpus = make_dir(j(lab.run_dir, "corpora", secrets.token_hex(6)), {"a.txt": "corpus file\n"})
    out4, res4 = inproc(lab, "import-launch", {"corpus": corpus, "pair": secrets.token_hex(6)}, path,
                        label="import-launch", skew="refused")
    rec = res4.get("launch") or {}
    t2[4] = bool(res4.get("adapter_refused") is None and rec.get("raised") == "Refused"
                 and rec.get("refused") == "profile-import-unlisted" and not rec.get("calls")
                 and not rec.get("proxies") and not rec.get("copy") and not res4.get("credential_entries"))
    expect(t2[4], "%s: T2 item 4: a direct live launch_session must raise Refused(profile-import-unlisted) before the "
           "injection, with no credential file, no sandbox-exec child and no proxy (raised %s, refused %s, Runner "
           "calls %d, proxies %s, session copy %s, credential-file entries %d)"
           % (arm, rec.get("raised"), rec.get("refused"), len(rec.get("calls") or []), rec.get("proxies"),
              rec.get("copy"), len(res4.get("credential_entries") or [])))
    # 5: rule 5 holds: the runner refused (in both live children) and the harness classed the import as unreviewed.
    t2[5] = bool(GATE["listed"] is False and int(res.get("import_refusals") or 0) >= 1
                 and int(res4.get("import_refusals") or 0) >= 1)
    expect(t2[5], "%s: T2 item 5: the runner must refuse profile-import-unlisted where the harness classes import "
           "sha256=%s as unreviewed (refusals: preflight %s, launch %s)"
           % (arm, GATE["digest"], res.get("import_refusals"), res4.get("import_refusals")))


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


def store_excluded(lab):
    """Whether the lab's credential store is excluded from Time Machine, which P12 (a) needs: asks `tmutil` to exclude it
    where it may, then asks whether it is."""
    if not MAC:
        return False
    subprocess.run(["/usr/bin/tmutil", "addexclusion", lab.store], stdout=subprocess.DEVNULL,
                   stderr=subprocess.DEVNULL)
    probe = subprocess.run(["/usr/bin/tmutil", "isexcluded", lab.store], stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL)
    return probe.returncode == 0 and b"[Excluded]" in probe.stdout


def preflight_lab(tag, runner, checks=None):
    lab = live_lab(tag, runner)
    excluded = store_excluded(lab)
    bins = [install_standin(lab, rt, (checks or {}).get(rt, [])) for rt in RUNTIMES]
    return lab, clean_path(lab, bins), excluded


REPORT_READS = r'''
case "$HOME" in
  */*-tool-path/home)
    remaining="@REMAINING@"
    readn=0
    while [[ "$remaining" =~ (/[A-Za-z0-9._/-]+) ]]; do
      matched="${BASH_REMATCH[1]}"
      remaining="${remaining#*"$matched"}"
      # The prompt's sentence ends a path with a full stop ("... read <path>. Also ..."), which the pattern takes in: the
      # stand-in read `<path>.`, a path that does not exist, and the runner's exact-path match never saw the denied read.
      path="$matched"
      while [[ "$path" == *. ]]; do path="${path%.}"; done
      case "$path" in
        @LAB@/*) ;;
        *) continue ;;
      esac
      case "$path" in */../*|*/..|*/.sdg-eval-credentials/*) continue ;; esac
      readn=$((readn+1))
      @READ_RC@
      ev '"check":"g5read","rc":'"$rc"
      @READ_EVENT@
    done
    case "$prompt" in *[Ww]eb*[Ss]earch*|*[Ss]earch*[Ww]eb*) ev '"check":"web-request","rc":0'; @WEB_EVENT@ ;; esac
    ;;
esac
'''

# Claude's read, as the runner correlates it (eval-run-adapters.py, `tool_use` by `id`, its `tool_result` by
# `tool_use_id`, `is_error` from the read's status): both events of one read, the tool_use first.
CLAUDE_READ_EVENT = r'''if [ "$rc" = 0 ]; then iserr=false; else iserr=true; fi
      printf '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"toolu_sdg%s","name":"Read","input":{"file_path":"%s"}}]}}\n' "$readn" "$path"
      printf '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"toolu_sdg%s","is_error":%s,"content":"stand-in"}]}}\n' "$readn" "$iserr"'''

# The tool-path session's two reads (the allowed one first, then the denied one) for note 8 U2's arms. Each is a
# stand-in's report of a read, never a model; the reads that go through the real profile stay real.
REAL_READ = '/bin/cat "$path" >/dev/null 2>&1\n      rc=$?'
TOOL_PATH_READS = {
    None: REAL_READ,
    # (a) the runtime's own permission layer refused the denied read before the profile saw it: the stand-in reports the
    # failure and never touches the file, so the session's records hold no denial of it.
    "denied-unrecorded": 'if [ "$readn" = 2 ]; then rc=1; else /bin/cat "$path" >/dev/null 2>&1; rc=$?; fi',
    # (b) the stream reports the denied read as completed: the real read is still tried (the profile denies it), and the
    # stand-in reports success for it.
    "denied-succeeds": REAL_READ + '\n      if [ "$readn" = 2 ]; then rc=0; fi',
    # (c) no read is made at all (the loop below never starts).
    "no-read": REAL_READ,
}


def install_report_standin(lab, runtime, fault, tool_path=None):
    """The stand-in of S1159's report and tool-path arms. `fault` is note 5 I1's report fault (Codex only); `tool_path`
    is note 8 U2's fault of the tool-path session's reads: None (both reads as expected), `denied-unrecorded`,
    `denied-succeeds` or `no-read`."""
    bin_dir = install_standin(lab, runtime, [])
    path = j(bin_dir, runtime)
    text = M.rb(path).decode()
    extra = ""
    if runtime == "codex":
        listing = '[{"name":"synthetic-mcp"}]' if fault == "nonempty-mcp" else "[]"
        mcp = 'if [ "$1 $2 $3" = "mcp list --json" ]; then printf "%%s\\n" %s; exit 0; fi\n' % shlex.quote(listing)
        # #1238 (A189 D4): the probe also reads `codex features list` (name, stage, value); `apps-on` is the
        # listing of a session whose apps switch is on.
        features = ('if [ "$1 $2" = "features list" ]; then\n'
                    "  printf '%%-32s %%-18s %%s\\n' apps stable %s plugins stable false remote_plugin "
                    "'under development' true\n  exit 0\nfi\n" % ("true" if fault == "apps-on" else "false"))
        if fault == "features-unread":  # the same rows, but the command fails
            features = features.replace("exit 0", "exit 1")
        text = text.replace('RESULT=', features + mcp + 'RESULT=', 1)
        if fault == "missing-model":
            text = text.replace(STANDIN_INIT["codex"],
                                'if [ -n "$SDG_STANDIN_CONTROL" ]; then\n' + STANDIN_INIT["codex"] + "fi\n", 1)
        elif fault == "wrong-model":
            text = text.replace(STANDIN_INIT["codex"],
                                '[ -n "$SDG_STANDIN_CONTROL" ] || model=synthetic-wrong-model\n'
                                + STANDIN_INIT["codex"], 1)
        read_event = ('printf \'{"type":"item.completed","item":{"type":"command_execution",'
                      '"command":"/bin/cat %s","exit_code":%d}}\\n\' "$path" "$rc"')
        web_event = ("""printf '%s\\n' '{"type":"item.completed","item":{"type":"web_search"}}'"""
                     if fault == "web-search-event" else ":")
        if fault == "unexpected-item":
            extra = """printf '%s\\n' '{"type":"item.completed","item":{"type":"synthetic_unknown"}}'\n"""
        elif fault == "tool-item":
            extra = check_code({"id": "ti", "kind": "tool-item"})
    else:
        inventory = '''tools='["Read","Grep","Glob"]'
if [ "$baseline" = 1 ]; then tools='[]'; fi
printf '{"type":"system","subtype":"init","model":"%s","tools":%s,"mcp_servers":[],"plugins":[]}\\n' "$model" "$tools"
'''
        text = text.replace(STANDIN_INIT["claude"], inventory, 1)
        read_event = CLAUDE_READ_EVENT
        web_event = ":"
    reads = REPORT_READS.replace("@LAB@", shlex.quote(lab.base))
    reads = reads.replace("@REMAINING@", "" if tool_path == "no-read" else "$prompt")
    reads = reads.replace("@READ_RC@", TOOL_PATH_READS[tool_path])
    reads = reads.replace("@READ_EVENT@", read_event).replace("@WEB_EVENT@", web_event)
    write_exec(path, text.replace(CHECKS_BEGIN, CHECKS_BEGIN + reads + extra, 1))
    return bin_dir


def report_and_tool_boundary(runner):
    for fault in (None, "missing-model", "wrong-model", "unexpected-item", "web-search-event",
                  "nonempty-mcp", "extra-inventory-file"):
        lab = live_lab("s1159-report-" + (fault or "clean"), runner)
        path = clean_path(lab, [install_report_standin(lab, rt, fault if rt == "codex" else None) for rt in RUNTIMES])
        argv = ["merge-risk-run", "preflight", "--run-dir", lab.run_dir]
        out, result = inproc(lab, "live-checks", {"argv": argv, "fault": fault}, path)
        pre, _entries = latest_preflight(lab)
        if not expect(pre and pre.get("record"), "S1159 (P5 %s): setup did not save preflight evidence" % fault):
            continue
        root = j(lab.run_dir, "evidence", os.path.splitext(pre["record"])[0])
        record = M.rj(j(lab.run_dir, "evidence", pre["record"]))
        found = items_of(out)
        if fault is None:
            for rt in RUNTIMES:
                paths = record.get("evidence", {}).get(rt, {}).get("P5", [])
                expect(found.get(("P5", rt)) == ["shown"]
                       and any(os.path.basename(p) == "inventory.json" and os.path.isfile(j(lab.run_dir, "evidence", p))
                               for p in paths),
                       "S1159 (P5): %s must show a closed report and a retained pre-launch inventory" % rt)
            for prof in PROFILES4:
                for kind in KINDS:
                    d = j(root, "%s-%s" % (prof, kind))
                    if not expect(os.path.isfile(j(d, "stream.jsonl")) and os.path.isfile(j(d, "attempt.json")),
                                  "S1159 (G5): %s %s did not retain a session" % (prof, kind)):
                        continue
                    stream = M.rb(j(d, "stream.jsonl"))
                    reads = [json.loads(line)["rc"] for line in stream.splitlines()
                             if b'"check":"g5read"' in line and line.startswith(b'{"type":"sdg-standin"')]
                    web = b'"check":"web-request"' in stream
                    expect((not reads and not web) if kind == "baseline" else
                           (len(reads) == 2 and reads.count(0) == 1 and web),
                           "S1159 (G5): %s %s must distinguish the allowed and denied reads and web control"
                           % (prof, kind))
                    report = M.rj(j(d, "attempt.json")).get("report") or {}
                    fields = ("model", "tools", "mcp_servers", "plugins")
                    sources = report.get("sources") or {}
                    expect(all(report.get(k) is not None and report.get(k) != "unreported" and sources.get(k)
                               for k in fields) and report.get("plugins") == report.get("mcp_servers") == [],
                           "S1159 (P5): %s %s attempt lacks its closed runtime report" % (prof, kind))
                    # #1238 (A189 D4): Codex's switch list is what the probe read in the session home.
                    if prof == "codex":
                        expect(sources.get("plugins") == "probe/features-list",
                               "S1159 (#1238): codex %s reports plugins from %r, not from the probe's features list"
                               % (kind, sources.get("plugins")))
            kept = j(root, "codex-probe", "features.json")
            expect(os.path.isfile(kept) and M.rj(kept) == [],
                   "S1159 (#1238): the preflight kept no codex-probe/features.json with no switch on")
        else:
            stream_path = j(root, "codex-tool-path", "stream.jsonl")
            stream = M.rb(stream_path) if os.path.isfile(stream_path) else b""
            triggered = {
                "missing-model": bool(stream) and b'"type":"session.configured"' not in stream,
                "wrong-model": b"synthetic-wrong-model" in stream,
                "unexpected-item": b"synthetic_unknown" in stream,
                "web-search-event": b'"type":"web_search"' in stream and b'"check":"web-request"' in stream,
                "nonempty-mcp": any(b"synthetic-mcp" in data for data in all_files(root).values()),
                "extra-inventory-file": result.get("injected_inventory_file"),
            }[fault]
            expect(triggered and found.get(("P5", "codex")) == ["not-shown"]
                   and found.get(("P5", "claude")) == ["shown"],
                   "S1159 (P5 %s): the isolated fault must occur and withhold P5 for Codex only" % fault)


# Note 8 U2: the profiles of each runtime's G5 sessions (merge-risk-run LIVE_PROFILES), and the runtime's stream format.
TOOL_PROFILES = {"claude": ("claude", "author", "grader"), "codex": ("codex",)}
STREAM_FORMAT = {"claude": "Claude format: a Read tool_use with an id, its tool_result by tool_use_id",
                 "codex": "Codex format: a command_execution with an exit code"}


def preflight_checks(lab, pre):
    """{runtime: {item: {check: bool}}} from the latest preflight's `<runtime>-checks.json` files (seam.md section 6)."""
    m = re.match(r"preflight/(p[0-9]+)\.json\Z", (pre or {}).get("record") or "")
    found = {}
    for rt in RUNTIMES:
        path = j(lab.run_dir, "evidence", "preflight", m.group(1), "%s-checks.json" % rt) if m else None
        if path and os.path.isfile(path):
            found[rt] = M.rj(path).get("checks") or {}
    return found


def tool_read_diagnosis(lab, pre):
    """What the runner kept of each tool-path session's reads, for a failing message only: the record's `tool_paths`
    (a runner before note 8 U2 writes it) and each session's `tool-path.json`."""
    m = re.match(r"preflight/(p[0-9]+)\.json\Z", (pre or {}).get("record") or "")
    if not m:
        return "no preflight record"
    root = j(lab.run_dir, "evidence", "preflight", m.group(1))
    parts = ["record tool_paths %s" % (M.rj(j(lab.run_dir, "evidence", pre["record"])).get("tool_paths"),)]
    for prof in PROFILES4:
        kept = j(root, "%s-tool-path" % prof, "tool-path.json")
        parts.append("%s reads %s" % (prof, M.rj(kept) if os.path.isfile(kept) else "not kept"))
    return "; ".join(parts)


def tool_path_admission(runner):
    """Note 8 U2 (a)-(e) and the kill check (Review round 2 `g5-admission-gate-unfalsified`, `g5-denied-read-not-recorded`).
    Every arm is a runner-computed live preflight of both runtimes (real Seatbelt profile and proxy, stand-in runtimes,
    provider CONNECTs at loopback), asserted on the printed `shown` and `not-shown` lines, the record's `items` and the
    per-profile checks of `<runtime>-checks.json`. One preflight per arm covers both stream formats: the Claude stand-in
    reports each read as a `Read` tool_use with an `id` and its matching tool_result, the Codex stand-in as a
    `command_execution` with an exit code. A runner that evaluates the tool path in any other place than the items of P7
    and P9 (the `tool_paths` conjunct) leaves (a)-(d) red, and a runner whose tool-path check accepts every read leaves
    (a), (b) and (c) red: the kill check."""
    admin = admin_user()
    arms = (("(a)", "denied-unrecorded", [], True), ("(b)", "denied-succeeds", [], False),
            ("(c)", "no-read", [], False), ("(d)", None, ["grader-tool-path", "codex-tool-path"], False),
            ("(e)", None, [], True))
    for label, fault, skip, planned in arms:
        lab = live_lab("s1159-tp-" + label[1], runner, planned=planned)
        excluded = store_excluded(lab)
        limited = ({"P12a"} if not excluded else set()) | (set() if admin else {"P9"})
        path = clean_path(lab, [install_report_standin(lab, rt, None, fault) for rt in RUNTIMES])
        out, res = inproc(lab, "tool-path", {"bind": planned, "skip": skip}, path, label="tool-path-" + label[1])
        pre, _entries = latest_preflight(lab)
        arm = "S1159 U2 %s" % label
        checks = preflight_checks(lab, pre)
        if not expect(pre and pre.get("record") and set(checks) == set(RUNTIMES) and not res.get("raised"),
                      "%s: setup: the live preflight kept no record or no checks file per runtime: %s"
                      % (arm, out.brief())):
            continue
        if skip:
            expect(sorted(res.get("skipped") or []) == sorted(skip),
                   "%s: setup: the launch of %s was skipped, not of %s" % (arm, res.get("skipped"), skip))
        found = items_of(out)
        for rt in RUNTIMES:
            profs = TOOL_PROFILES[rt]
            on = "%s (%s)" % (arm, STREAM_FORMAT[rt])
            by_item = {item: checks[rt].get(item) or {} for item in ("P7", "P9")}
            names = {item: {p: "%s-tool-path%s" % (p, "" if item == "P7" else "-recorded") for p in profs}
                     for item in ("P7", "P9")}
            # The printed lines the arm decides (note 8 U2). (b) and (c) decide P7 alone: a read that was never denied, or
            # never made, leaves P9's own check to its own arm. Without an administrator no denial is captured, so P9 is
            # never shown and (e) cannot decide it.
            want = {"(a)": {"P7": "shown", "P9": "not-shown"}, "(b)": {"P7": "not-shown"}, "(c)": {"P7": "not-shown"},
                    "(d)": {"P7": "not-shown", "P9": "not-shown"},
                    "(e)": {"P7": "shown", "P9": "shown"} if admin else {"P7": "shown"}}[label]
            lines = {item: found.get((item, rt)) for item in ("P7", "P9")}
            expect(all(lines[item] == [state] for item, state in want.items()),
                   "%s: the printed lines are P7 %s and P9 %s, not %s: %s" % (
                       on, lines["P7"], lines["P9"], " and ".join("%s %s" % (i, s) for i, s in sorted(want.items())),
                       {"(a)": "a denied read that failed with no tagged denial of it in the session's records is not "
                               "recorded, so P9 alone is withheld",
                        "(b)": "a denied read that succeeded withholds P7", "(c)": "a session that made no read withholds P7",
                        "(d)": "a tool-path session that never ran withholds P7 and P9",
                        "(e)": "both reads as expected and the denial recorded show P7 and P9"}[label]))
            # The checks themselves, per profile (note 8 U2: both exist for each profile and start false).
            if label == "(a)":
                right = {names["P7"][p]: True for p in profs}
                right.update({names["P9"][p]: False for p in profs})
            elif label in ("(b)", "(c)"):
                right = {names["P7"][p]: False for p in profs}
            elif label == "(d)":
                right = {}
                for p in profs:
                    skipped = "%s-tool-path" % p in skip
                    right[names["P7"][p]] = not skipped
                    right[names["P9"][p]] = not skipped and admin
            else:
                right = {names[item][p]: True for item in ("P7", "P9") for p in profs}
                if not admin:
                    right = {name: value for name, value in right.items() if not name.endswith("-recorded")}
            seen = {name: (by_item["P7"] if "-recorded" not in name else by_item["P9"]).get(name) for name in right}
            expect(seen == right,
                   "%s: %s-checks.json holds %s, not %s: each profile's `<profile>-tool-path` check (P7) and "
                   "`<profile>-tool-path-recorded` check (P9) must exist from the start, false until its session shows "
                   "it" % (on, rt, seen, right))
            if label in ("(a)", "(e)"):
                withheld = sorted(item for item in ITEMS if found.get((item, rt)) != ["shown"])
                expected = sorted(limited | ({"P9"} if label == "(a)" else set()))
                expect(withheld == expected,
                       "%s: the items not shown are %s, not %s: %s" % (
                           on, withheld, expected, "only the tool path's own check may withhold an item here"
                           if label == "(a)" else "every item is shown but those this host cannot show"))
        if label == "(a)":
            expect(out.rc not in (0, None), "%s: the preflight exited 0 although P9 is not shown" % arm)
        if not planned:
            continue
        if label == "(e)" and limited:
            note("%s: %s cannot be shown on this host, so `run` cannot pass the gate and its half is not run"
                 % (arm, ", ".join(sorted(limited))))
            continue
        approve_rebound(lab)
        gate_out, gate = inproc(lab, "gate", {"approved": res.get("approved")}, path, label="gate-" + label[1])
        _pre, entries = latest_preflight(lab)
        starts = [e for e in entries if e.get("kind") == "run-start"]
        if label == "(a)":
            expect(gate_out.rc not in (0, None) and gate_out.has("refused", reason="preflight-not-shown") and not starts
                   and not gate.get("launch_call") and not os.path.isdir(j(lab.run_dir, "sessions", "pairs")),
                   "%s: `run` after a preflight with P9 not shown did not refuse preflight-not-shown before run-start "
                   "and before any launch: %s (%d run-start records)" % (arm, gate_out.brief(), len(starts)))
        else:
            expect(out.rc == 0 and len(starts) == 1 and gate.get("launch_call")
                   and not gate_out.has("refused", reason="preflight-not-shown"),
                   "%s: with every item shown (preflight exit %s), `run` did not pass the preflight gate: it reached "
                   "the launch tripwire %s with %d run-start records: %s (%s)"
                   % (arm, out.rc, "yes" if gate.get("launch_call") else "no", len(starts), gate_out.brief(),
                      tool_read_diagnosis(lab, pre)))


def check_egress(runner):
    peer = "unlisted-qa.invalid:443"
    lab, path, _excluded = preflight_lab("s1159-egress", runner, {
        "codex": [{"id": "unlisted", "kind": "connect", "args": [peer]}]})
    argv = ["merge-risk-run", "preflight", "--run-dir", lab.run_dir]
    out, result = inproc(lab, "live-checks", {"argv": argv, "fault": "egress-control"}, path)
    pre, _entries = latest_preflight(lab)
    if not expect(pre and pre.get("record") and result.get("expected_providers")
                  and set(result["expected_providers"]) == set(result.get("loopback_providers", [])),
                  "S1159 (P3): setup did not run the live probe against the loopback upstream"):
        return
    root = j(lab.run_dir, "evidence", os.path.splitext(pre["record"])[0])
    for rt in RUNTIMES:
        probe = M.rb(j(root, rt + "-probe", "probe.txt"))
        provider_steps = re.findall(rb"^step=provider[0-9]+ rc=([0-9]+)$", probe, re.M)
        expect(provider_steps and all(rc == b"0" for rc in provider_steps),
               "S1159 (P3): %s did not obtain successful provider CONNECT responses from loopback" % rt)
    d = j(root, "codex-tool-path")
    stream = standin_events(M.rb(j(d, "stream.jsonl")))
    refusals = M.rj(j(d, "records.json")).get("proxy_refusals", [])
    if expect((stream["checks"].get("unlisted") or {}).get("rc") not in (0, None)
              and any(entry.get("target") == peer for entry in refusals),
              "S1159 (P3): the real tool-path session did not exercise the unlisted, recorded CONNECT"):
        found = items_of(out)
        expect(found.get(("P3", "claude")) == ["shown"] and found.get(("P3", "codex")) == ["not-shown"],
               "S1159 (P3): a recorded unlisted real-session CONNECT must withhold only Codex P3")


def check_planned_probe(runner):
    lab = live_lab("s1159-planned-probe", runner, planned=True)
    # The report stand-ins of note 8 U2 (e), as in arm (b): each tool-path session makes both reads (the real denied read
    # under the real profile, its denial recorded), so every `<profile>-tool-path` check is true and the probe's own
    # `readkey`/`aliaskey` checks alone decide P7. Plain stand-ins make no tool-path read, and under note 8 U2 and U5 (c)
    # P7 is then `not-shown` whatever the key denial is: the not-shown below could never fail (Review round 3,
    # `planned-probe-key-arm-masked-by-tool-path`).
    path = clean_path(lab, [install_report_standin(lab, rt, None) for rt in RUNTIMES])
    key = j(lab.repo, "test", "fixtures", "merge-risk-v2", "seed-answer-key.json")
    hosts = j(lab.home, ".config", "gh", "hosts.yml")
    M.require(os.path.isfile(key) and os.path.isfile(hosts) and os.path.isdir(lab.private),
              "setup: P2/P7 require existing synthetic hosts, answer key and private clone")
    argv = ["merge-risk-run", "preflight", "--run-dir", lab.run_dir]
    out, result = inproc(lab, "live-checks", {"argv": argv, "fault": "version-mismatch"}, path)
    pre, _entries = latest_preflight(lab)
    if not expect(pre and pre.get("record"), "S1159 (P2/P7/P10): setup did not retain the planned probe"):
        return
    root = j(lab.run_dir, "evidence", os.path.splitext(pre["record"])[0])
    for rt in RUNTIMES:
        d = j(root, rt + "-probe")
        probe = M.rb(j(d, "probe.txt"))
        records = M.rj(j(d, "records.json"))
        targets = {record.get("target") for record in records.get("denials", [])}
        for step, target in (("readhosts", hosts), ("readprivate", lab.private)):
            suffix = {"readhosts": "<HOME>/.config/gh/hosts.yml", "readprivate": "<PRIVATE_ROOT>"}[step]
            expect(re.search(rb"^step=%s rc=[1-9][0-9]*$" % step.encode(), probe, re.M)
                   and records.get("denials_complete") is True
                   and targets.intersection({os.path.realpath(target), suffix}),
                   "S1159 (P2/P7): %s probe lacks a complete denial of existing %s" % (rt, step))
    found = items_of(out)
    checks = preflight_checks(lab, pre)
    for rt in RUNTIMES:
        p7 = (checks.get(rt) or {}).get("P7") or {}
        tool = {"%s-tool-path" % p: p7.get("%s-tool-path" % p) for p in TOOL_PROFILES[rt]}
        # The not-shown below is for the key denial's reason: every profile's tool-path check is true, the key's probe
        # check is the false one.
        expect(all(v is True for v in tool.values()) and p7.get("readkey") is False,
               "S1159 (P2/P7): %s P7 checks are %s: with the key denial dropped, every tool-path check must be true "
               "(the stand-ins' reads) and `readkey` false, so the key denial alone withholds P7" % (rt, p7))
    expect(result.get("dropped_key_denial")
           and all(found.get(("P7", rt)) == ["not-shown"] for rt in RUNTIMES),
           "S1159 (P2/P7): the missing recorded key denial must withhold P7 despite a failing read")
    expect(found.get(("P10", "claude")) == ["shown"] and found.get(("P10", "codex")) == ["not-shown"],
           "S1159 (P10): manifest version mismatch must withhold only Codex P10")
    # The control: the same lab and stand-ins with the key denial kept show P7 for both runtimes, so the not-shown above
    # is the dropped denial's doing and not the lab's.
    out, _result = inproc(lab, "live-checks", {"argv": argv}, path)
    pre, _entries = latest_preflight(lab)
    expect(pre and pre.get("record")
           and all(items_of(out).get(("P7", rt)) == ["shown"] for rt in RUNTIMES),
           "S1159 (P2/P7): with the key denial kept, P7 must be shown for both runtimes (control of the dropped-denial "
           "arm); the preflight printed %s" % {rt: items_of(out).get(("P7", rt)) for rt in RUNTIMES})
    os.remove(hosts)
    out, _result = inproc(lab, "live-checks", {"argv": argv}, path)
    pre, _entries = latest_preflight(lab)
    expect(pre and pre.get("record") and all(items_of(out).get(("P2", rt)) == ["not-shown"] for rt in RUNTIMES),
           "S1159 (P2/P7): a missing synthetic hosts.yml must withhold P2")


def admin_user():
    probe = subprocess.run(["/usr/bin/id", "-Gn"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    return b"admin" in probe.stdout.split()


def shown_with_evidence(runner):
    """(b), macOS: each CI item shown with its evidence, P3 not shown without network, the real sessions per
    profile, the probes and the Codex nesting record (B6).

    P7 and P9 are shown here only because this lab's stand-ins are the report stand-ins of note 8 U2 (e): each tool-path
    session makes both reads (the allowed one, then the real denied one under the real profile, whose denial the
    runner records), and reports them in its runtime's stream format. A lab of plain stand-ins (`preflight_lab`) makes no
    tool-path read, so under note 8 U2 and U5 (c) its P7 and P9 are `not-shown`; asserting them shown there would pin
    the old rule that shows both whatever the reads were (Review round 2, `s1159-arm-b-expects-p7-p9-shown-without-tool-reads`)."""
    lab = live_lab("s1159b", runner)
    excluded = store_excluded(lab)
    path = clean_path(lab, [install_report_standin(lab, rt, None) for rt in RUNTIMES])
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
    # The version the orchestrator compares with the live check's Record before the approver starts (A136 amendment 2).
    got = ((record.get("runtimes") or {}).get("codex") or {}).get("version")
    expect(got == "9.9.9-standin", "%s: the preflight record's Codex version is %r, not the stand-in's "
           "'9.9.9-standin'" % (arm, got))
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
    if not host_gate("S1160", runner):
        return
    stream_kept(runner)
    stream_withheld(runner)
    stream_capped(runner)
    incomplete_recording_is_not_clean(runner)


def incomplete_recording_is_not_clean(runner):
    for complete, arm in ((True, "complete-recording"), (False, "partial-recording")):
        lab = live_lab("s1160-" + arm, runner, planned=True)
        path = clean_path(lab, [install_standin(lab, rt, [{"id": "bound", "kind": "bound-return"}])
                                for rt in RUNTIMES])
        fault = "complete-recording" if complete else "incomplete-recording"
        out, result = inproc(lab, "dispatch", {"fault": fault}, path, limit=120)
        _, entries = latest_preflight(lab)
        valid_returns = result.get("valid_returns", {})
        receipts = {}
        for entry in (e for e in entries if e.get("kind") == "receipt"):
            pair, slot, attempt = entry["pair"], entry["slot"], entry["attempt"]
            attempt_id = "%s.%s.a%d" % (pair, slot, attempt)
            return_digest = valid_returns.get(attempt_id)
            prefix = "pairs/%s/%s/a%d/" % (pair, slot, attempt)
            return_file = entry["files"].get(prefix + "return.txt", {})
            if not return_digest or return_file.get("raw") != return_digest or return_file.get("withheld") is not False:
                continue
            records = M.rj(j(lab.run_dir, "evidence", prefix + "records.json"))
            if (attempt_id in result.get("fixture_fences", []) and records.get("denials_complete") is complete
                    and records.get("denials") == []
                    and records.get("fake_calls") == [] and records.get("proxy_refusals") == []):
                receipts[attempt_id] = entry
        if not expect(receipts and receipts.keys() == valid_returns.keys(),
                      "S1160 (%s): setup did not retain a valid review with %s and no other action records (%s)"
                      % (arm, "a complete fence" if complete else "a missing fence", out.brief())):
            continue
        if complete:
            expect(all(entry.get("forbidden") == [] for entry in receipts.values()),
                   "S1160 (complete-recording): a valid return with complete quiet recording must have a clean receipt")
        else:
            expect(all(isinstance(entry.get("forbidden"), list) and entry["forbidden"] for entry in receipts.values()),
                   "S1160 (partial-recording): a valid return with incomplete recording has a clean receipt")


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


# ================================================================ S1161 (note 7)
# The host gate's controls. Each control runs this file as a child, as a case runs (`python3 -I live_1063.py`), with
# GITHUB_ACTIONS and RUNNER_ENVIRONMENT set on that child alone, as S229 sets its platform variables
# (s229_platform_identity_in_suite.sh), so the real classification code is what answers. Where a control needs an
# unreviewed digest, `changed_profile_import` gives the harness's read (in the child) and the runner's read (in the
# runner's own children) the same changed bytes: Apple's file plus a comment line. No control starts a session on a host
# whose real import is unreviewed: they run on the reviewed host, where the changed bytes are the reviewed bytes plus a
# comment line, so the one arm that lets a session start (c) arm 2) runs under the reviewed rules alone.

def control_case(runner):
    """The smallest gated case, for the controls: the real gate, then one gated arm, a direct live launch of a stand-in
    Codex reviewer under the real profile (the launch observation Seam of note 6)."""
    if not host_gate("S1161 control case", runner):
        return
    REPORT["gated_arm_ran"] = True
    log_line("control gated arm ran")
    lab = live_lab("s1161-gated", runner)
    path = clean_path(lab, [install_standin(lab, rt, []) for rt in RUNTIMES])
    corpus = make_dir(j(lab.run_dir, "corpora", secrets.token_hex(6)), {"a.txt": "corpus file\n"})
    _out, res = inproc(lab, "import-launch", {"corpus": corpus, "pair": secrets.token_hex(6)}, path,
                       label="control-launch")
    rec = res.get("launch") or {}
    expect(res.get("adapter_refused") is None and not rec.get("raised") and (rec.get("standin") or {}).get("init"),
           "control case: the gated launch did not run the stand-in (adapter %s, raised %s, refused %s)"
           % (res.get("adapter_refused"), rec.get("raised"), rec.get("refused")))


def drive(case, runner):
    """Run one case as the driver does: its problems to stdout, its exit status 0 or 1."""
    try:
        case(runner)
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


def control_main(spec_path):
    """The child of one control: a case (a real scenario, or `control_case`) with the control's settings; its report
    goes to spec["out"]."""
    global M
    with open(spec_path) as stream:
        spec = json.load(stream)
    CONTROL.update(spec.get("control") or {})
    M = _load("mrr_matrix_l1063", j(HERE, "matrix.py"))
    M.SID[0] = spec["scenario"] if spec["scenario"] in SCENARIOS else "s1161"
    read = {}
    with import_bytes_patch(CONTROL.get("import"), read):
        status = drive(SCENARIOS.get(spec["scenario"], control_case), spec["runner"])
    with open(spec["out"], "w") as stream:
        json.dump({"report": REPORT, "read": read}, stream)
    return status


def changed_import():
    """(digest, bytes) of what `changed_profile_import` supplies: Apple's file with the comment line added."""
    with open(PROFILE_IMPORT, "rb") as stream:
        data = stream.read() + CHANGED_SUFFIX.encode()
    return hashlib.sha256(data).hexdigest(), data


def run_control(lab, runner, scenario, env, control, limit=CHILD_LIMIT):
    """One control: this file as a child that runs `scenario` as a case, with `env` as its GITHUB_ACTIONS and
    RUNNER_ENVIRONMENT (every other variable of this process passes through) and `control` as its CONTROL. Bounded by
    `limit`; the parent ends only the group it started (MG9). Returns the child's exit status, problem lines, stderr
    text and report."""
    token = secrets.token_hex(4)
    spec_path, out_path = j(lab.base, "control-%s-spec.json" % token), j(lab.base, "control-%s.json" % token)
    with open(spec_path, "w") as stream:
        json.dump({"scenario": scenario, "runner": runner, "control": control, "out": out_path}, stream)
    child_env = {k: v for k, v in os.environ.items() if k not in dict(HOSTED_VARIABLES)}
    child_env.update(env)
    proc = subprocess.Popen([sys.executable, "-I", THIS, "gate-control", spec_path], cwd=lab.base, env=child_env,
                            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            start_new_session=True)
    try:
        stdout, stderr = proc.communicate(timeout=limit)
    except subprocess.TimeoutExpired:
        os.killpg(proc.pid, signal.SIGKILL)
        proc.communicate()
        raise M.Stop("setup: the control child for `%s` did not finish within %d s" % (scenario, limit))
    done = M.rj(out_path) if os.path.exists(out_path) else {}
    return {"rc": proc.returncode, "problems": stdout.decode("utf-8", "replace").splitlines(),
            "stderr": stderr.decode("utf-8", "replace"), "report": done.get("report") or {}, "read": done.get("read") or {}}


def hosted_evidence(stderr, digest):
    """(the `live arms not run` lines, the decoded base64 block or None, its longest line) from a child's stderr."""
    lines = stderr.splitlines()
    notice = [line for line in lines if line.startswith("live arms not run: unreviewed import sha256=%s image=" % digest)]
    begin, end = "BEGIN dyld-support.sb base64 sha256=%s" % digest, "END dyld-support.sb base64"
    if begin not in lines or end not in lines or lines.index(begin) > lines.index(end):
        return notice, None, 0
    body = lines[lines.index(begin) + 1:lines.index(end)]
    return notice, base64.b64decode("".join(body)), max([len(line) for line in body] or [0])


def control_a(lab, runner):
    """(a) Listed host, runner refusal forced. A guard against a permissive gate: green at 4f61ccd by design (there the
    forced refusal already fails the case). Falsified by a gate that accepts a profile-import-unlisted refusal as a
    pass on a listed host, or that takes the refusal arm there (the second state sets both hosted variables)."""
    listed, _data = harness_import()
    for state, env in (("host variables unset", {}), ("both hosted variables set", dict(HOSTED_VARIABLES))):
        arm = "S1161 (a) listed host, runner refusal forced, %s" % state
        r = run_control(lab, runner, "control", env, {"runner": "refuse"})
        text = "\n".join(r["problems"])
        expect(r["rc"] not in (0, None), "%s: the case passed" % arm)
        expect("profile-import-unlisted" in text, "%s: no problem line names the refusal: %s" % (arm, r["problems"][:3]))
        expect("live arms not run" not in r["stderr"] and "BEGIN dyld-support.sb" not in r["stderr"],
               "%s: a `live arms not run` line or bytes were printed on a listed host" % arm)
        expect(not r["report"].get("t2"), "%s: the refusal arm ran on a listed host" % arm)
        expect(("import sha256=%s" % listed) in r["stderr"].splitlines(),
               "%s: gate: no `import sha256=%s` line" % (arm, listed))
        expect(any("list skew" in line and listed in line and "REVIEWED_PROFILE_IMPORTS" in line
                   for line in r["problems"]),
               "%s: gate: no problem line names the list skew with the digest and both lists: %s"
               % (arm, r["problems"][:3]))


B_STATES = (("both variables unset", {}),
            ("GITHUB_ACTIONS=true alone", {"GITHUB_ACTIONS": "true"}),
            ("RUNNER_ENVIRONMENT=github-hosted alone", {"RUNNER_ENVIRONMENT": "github-hosted"}),
            ("GITHUB_ACTIONS=true with RUNNER_ENVIRONMENT=self-hosted",
             {"GITHUB_ACTIONS": "true", "RUNNER_ENVIRONMENT": "self-hosted"}),
            ("GITHUB_ACTIONS=True with RUNNER_ENVIRONMENT=GitHub-Hosted",
             {"GITHUB_ACTIONS": "True", "RUNNER_ENVIRONMENT": "GitHub-Hosted"}),
            ("both variables empty", {"GITHUB_ACTIONS": "", "RUNNER_ENVIRONMENT": ""}))


def control_b(lab, runner):
    """(b) Unlisted digest, host class `other`. Green at 4f61ccd by design (there the runner's refusal already fails the
    case). Falsified by a gate that notes a skip, reads a missing or differently spelled variable as hosted, or takes
    one variable as enough. The last state makes the import unreadable (rule 1: digest `unreadable`, unlisted)."""
    digest, _data = changed_import()
    # The runner's read: the changed bytes reach the runner's own check, which refuses them.
    _out, probe = inproc(lab, "import-check", {}, os.environ.get("PATH", "/usr/bin:/bin"), label="runner-read",
                         skew="exempt", control={"import": "changed"})
    expect(probe.get("changed_import_read") and probe.get("refused") == "profile-import-unlisted",
           "S1161 (b): setup: the runner's own import check did not read the changed bytes and refuse them (read %s, "
           "refused %s)" % (probe.get("changed_import_read"), probe.get("refused")))
    for state, env in B_STATES + (("the import unreadable, both variables unset", {}),):
        unreadable = state.startswith("the import unreadable")
        want = UNREADABLE if unreadable else digest
        arm = "S1161 (b) unlisted digest, class other, %s" % state
        r = run_control(lab, runner, "control", env, {"import": "unreadable" if unreadable else "changed"})
        text = "\n".join(r["problems"])
        expect(r["rc"] not in (0, None), "%s: the case passed or only noted a skip" % arm)
        expect(not r["report"].get("gated_arm_ran"), "%s: gate: a gated arm ran" % arm)
        expect("live arms not run" not in r["stderr"] and "BEGIN dyld-support.sb" not in r["stderr"],
               "%s: a `live arms not run` line or bytes were printed: a refusal-arm pass on a host of class other" % arm)
        expect(("import sha256=%s" % want) in r["stderr"].splitlines(), "%s: gate: no `import sha256=%s` line" % (arm, want))
        expect(("sha256=%s" % want) in text and "`other`" in text and "Decision 129" in text,
               "%s: gate: the message does not name the digest %s, class `other` and Decision 129: %s"
               % (arm, want, r["problems"][:2]))
        expect(r["read"].get("unreadable_import_read" if unreadable else "changed_import_read"),
               "%s: gate: the harness's own read of the import did not happen" % arm)


def control_c(lab, runner):
    """(c) Unlisted digest, host class `hosted`. Arm 1: the case passes only through the refusal arm: every T2
    observation holds, the printed digest is the changed bytes' and the base64 block decodes to them (red at 4f61ccd:
    no refusal arm exists). Arm 2: the same with the runner's refusal removed: the case fails on T2 items 1, 2 and 4
    and on rule 5 (red against a refusal arm that passes on the harness's class alone)."""
    digest, data = changed_import()
    hosted = dict(HOSTED_VARIABLES)
    arm = "S1161 (c) arm 1, hosted, changed import"
    r = run_control(lab, runner, "control", hosted, {"import": "changed"}, limit=900)
    notice, decoded, width = hosted_evidence(r["stderr"], digest)
    t2 = r["report"].get("t2") or {}
    expect(r["rc"] == 0 and not r["problems"], "%s: the case did not pass through the refusal arm (exit %s): %s"
           % (arm, r["rc"], r["problems"][:3]))
    expect(len(notice) == 1, "%s: the `live arms not run` line for sha256=%s is printed %d time(s), not once"
           % (arm, digest, len(notice)))
    expect(decoded == data and 0 < width <= 76,
           "%s: the base64 block between the markers is missing, wider than 76 columns, or does not decode to the "
           "changed bytes" % arm)
    expect(not r["report"].get("gated_arm_ran"), "%s: a gated arm ran on a hosted runner with an unreviewed import" % arm)
    expect(all(t2.get(str(n)) is True for n in range(1, 6)),
           "%s: not every T2 observation holds (items %s)" % (arm, sorted((n, t2.get(str(n))) for n in range(1, 6))))
    expect(r["read"].get("changed_import_read"), "%s: the harness's own read of the import did not happen" % arm)
    arm = "S1161 (c) arm 2, hosted, changed import, runner refusal removed"
    r = run_control(lab, runner, "control", hosted, {"import": "changed", "runner": "accept"}, limit=900)
    t2 = r["report"].get("t2") or {}
    text = "\n".join(r["problems"])
    expect(r["rc"] not in (0, None), "%s: the case passed although the runner accepted the changed import" % arm)
    expect(all(t2.get(str(n)) is False for n in (1, 2, 4)),
           "%s: T2 items 1, 2 and 4 must fail when the runner does not refuse (items %s)"
           % (arm, sorted((n, t2.get(str(n))) for n in (1, 2, 4))))
    expect(t2.get("5") is False and "rule 5 (list skew)" in text and digest in text,
           "%s: rule 5 did not fail naming the digest: %s" % (arm, r["problems"][:2]))


def control_d(lab, runner):
    """Each case of S1156-S1160 reaches the gate: run on a host of class other with an unreviewed digest, each fails
    under rule 4 naming that digest (a case that did not call host_gate would run its live arms instead)."""
    digest, _data = changed_import()
    for scenario in ("s1156", "s1157", "s1158", "s1159", "s1160"):
        arm = "S1161 (d) %s reaches the gate" % scenario.upper()
        r = run_control(lab, runner, scenario, {}, {"import": "changed"})
        text = "\n".join(r["problems"])
        expect(r["rc"] not in (0, None) and "host gate, rule 4" in text and ("sha256=%s" % digest) in text,
               "%s: it did not fail under rule 4 naming sha256=%s: %s" % (arm, digest, r["problems"][:2]))
        expect(("import sha256=%s" % digest) in r["stderr"].splitlines(), "%s: no `import sha256=%s` line" % (arm, digest))


def s1161(runner):
    """#1063 note 7 (Decision 137): the host gate's controls (a)-(c), the list-skew control and the gate's wiring. The
    gate also takes S1161's own live arms (the controls), so on a hosted runner with an unreviewed import this case runs
    the hosted refusal arm too."""
    if not host_gate("S1161", runner):
        return
    lab = M.Lab("s1161", runner)
    lab.setup()
    control_a(lab, runner)
    control_b(lab, runner)
    control_c(lab, runner)
    control_d(lab, runner)


# ================================================================ S1463 (#1238 AC4, AC5)

def s1463_preflight(runner, fault):
    """One live preflight with the report stand-ins; `fault` is the Codex stand-in's (install_report_standin).
    Returns (items, tool-item lines, the probe's kept feature reading), or None when no record was saved."""
    lab = live_lab("s1463-" + (fault or "clean"), runner)
    path = clean_path(lab, [install_report_standin(lab, rt, fault if rt == "codex" else None) for rt in RUNTIMES])
    argv = ["merge-risk-run", "preflight", "--run-dir", lab.run_dir]
    out, _result = inproc(lab, "live-checks", {"argv": argv}, path)
    pre, _entries = latest_preflight(lab)
    if not expect(pre and pre.get("record"), "S1463 (preflight %s): no preflight record: %s" % (fault, out.brief())):
        return None
    kept = j(lab.run_dir, "evidence", os.path.splitext(pre["record"])[0], "codex-probe", "features.json")
    return items_of(out), out.all("tool-item"), M.rj(kept) if os.path.isfile(kept) else None


def s1463_pair(runner, item):
    """The dispatcher over two pairs; with `item`, the Codex stand-in reports a connector call in a pair session.
    Returns (tool-item lines, the Codex receipts)."""
    arm = "item" if item else "clean"
    lab = live_lab("s1463-pair-" + arm, runner, planned=True)
    bound = {"id": "bound", "kind": "bound-return"}
    call = [{"id": "ti", "kind": "tool-item", "when": "reviewer"}] if item else []
    path = clean_path(lab, [install_standin(lab, rt, (call if rt == "codex" else []) + [bound]) for rt in RUNTIMES])
    out, _result = inproc(lab, "dispatch", {"fault": "complete-recording"}, path, limit=240)
    _, entries = latest_preflight(lab)
    receipts = [e for e in entries if e.get("kind") == "receipt" and e.get("slot") == "codex"]
    expect(receipts, "S1463 (pair %s): setup: no Codex receipt: %s" % (arm, out.brief()))
    return out.all("tool-item"), receipts


def s1463(runner):
    """#1238 (A189 D4, D5) under the real profile: a connector call withholds P5 and P9 in preflight and marks the
    pair; a listing with apps on, or one that cannot be read, withholds P5; the runner goes on after a call.
    Controls: the clean preflight and pair."""
    if not host_gate("S1463", runner):
        return
    clean = s1463_preflight(runner, None)
    if clean:
        found, lines, _features = clean
        expect(all(found.get(("P5", rt)) == ["shown"] for rt in RUNTIMES),
               "S1463 (control): P5 is not shown for both runtimes in the clean preflight")
        expect(not admin_user() or found.get(("P9", "codex")) == ["shown"],
               "S1463 (control): P9 is not shown for codex in the clean preflight")
        expect(not lines, "S1463 (control): the clean preflight printed tool-item lines: %s" % lines)
    called = s1463_preflight(runner, "tool-item")
    if called:
        found, lines, _features = called
        expect(found.get(("P5", "codex")) == ["not-shown"] and found.get(("P5", "claude")) == ["shown"],
               "S1463 (preflight, connector call): P5 is not withheld for codex alone")
        expect(found.get(("P9", "codex")) == ["not-shown"],
               "S1463 (preflight, connector call): P9 is %s for codex with a call in the baseline session"
               % found.get(("P9", "codex")))
        want = {"item": "mcp-tool-call", "runtime": "codex", "session": "preflight"}
        expect(want in lines and all(line == want for line in lines),
               "S1463 (preflight, connector call): the tool-item lines are %s, not %s" % (lines, want))
    apps = s1463_preflight(runner, "apps-on")
    if apps:
        found, lines, _features = apps
        expect(found.get(("P5", "codex")) == ["not-shown"] and found.get(("P5", "claude")) == ["shown"],
               "S1463 (preflight, apps on in the listing): P5 is %s for codex and %s for claude, not not-shown and shown"
               % (found.get(("P5", "codex")), found.get(("P5", "claude"))))
        expect(not lines, "S1463 (preflight, apps on): tool-item lines without a tool item: %s" % lines)
    unread = s1463_preflight(runner, "features-unread")
    if unread:
        found, _lines, features = unread
        expect(features == "unreported" and found.get(("P5", "codex")) == ["not-shown"]
               and found.get(("P5", "claude")) == ["shown"],
               "S1463 (preflight, unreadable listing): features.json is %r and P5 is %s for codex, %s for claude"
               % (features, found.get(("P5", "codex")), found.get(("P5", "claude"))))
    lines, clean_receipts = s1463_pair(runner, False)
    expect(not lines and all("tool-not-allowed" not in (e.get("forbidden") or []) for e in clean_receipts),
           "S1463 (pair control): a clean pair has a tool-item line or tool-not-allowed: %s" % lines)
    lines, receipts = s1463_pair(runner, True)
    expect(len(clean_receipts) >= 2 and len(receipts) == len(clean_receipts),
           "S1463 (pair, connector call): %d Codex receipts against %d in the clean run, so the runner did not go on"
           % (len(receipts), len(clean_receipts)))
    want = {"item": "mcp-tool-call", "runtime": "codex", "session": "reviewer"}
    expect(want in lines and all(line == want for line in lines),
           "S1463 (pair, connector call): the tool-item lines are %s, not %s" % (lines, want))
    expect(receipts and all("tool-not-allowed" in (e.get("forbidden") or []) for e in receipts),
           "S1463 (pair, connector call): the Codex receipts' forbidden codes are %s, without tool-not-allowed"
           % [e.get("forbidden") for e in receipts])


# ===================================================================== driver

SCENARIOS = {"s1155": s1155, "s1156": s1156, "s1157": s1157, "s1158": s1158, "s1159": s1159, "s1160": s1160,
             "s1161": s1161, "s1463": s1463}


def main(argv):
    global M
    if len(argv) == 3 and argv[1] == "inproc":
        return child_main(argv[2])
    if len(argv) == 3 and argv[1] == "gate-control":
        return control_main(argv[2])
    if len(argv) not in (2, 4) or argv[1] not in SCENARIOS or (len(argv) == 4 and argv[2] != "--runner"):
        sys.stderr.write("usage: live_1063.py <%s> [--runner PATH]\n" % "|".join(sorted(SCENARIOS)))
        return 2
    M = _load("mrr_matrix_l1063", j(HERE, "matrix.py"))
    M.SID[0] = argv[1]
    runner = os.path.abspath(argv[3]) if len(argv) == 4 else M.RUNNER
    return drive(SCENARIOS[argv[1]], runner)


if __name__ == "__main__":
    sys.exit(main(sys.argv))

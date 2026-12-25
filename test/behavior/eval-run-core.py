"""Shared runner core: A107 D1 Module 1 (with A107 addendum 1 E4 and addendum 2).

Loaded by path by an exercise family's command (the merge-risk family is
test/behavior/merge-risk-run). It owns what every family needs and must not
repeat:

* closed output: every stdout line is `<code>` or `<code> <key>=<value> ...`
  (A56 addendum 9 section 4); a family never prints anything else and never
  prints exception text, arguments or native diagnostics, from any thread
  (A107 addendum 5 K8 AC14);
* strict JSON reading (no duplicate key, finite numbers) and canonical writing;
* location rules: run directory, run clone and private clone resolve outside
  each other, symlinks resolved (A56 addendum 9 section 1);
* the seeded order `fy-sha256/1` and the blinding `hmac-sha256-12/1`
  (seam.md section 5);
* the exact-value credential scan (addendum 1 E4, with JSON escapes: A107
  addendum 5 amendment 2 M2) and the private writer with A56 addendum 9
  section 3's strip rules, a withheld stub with no digest (amendment 2 M1)
  and the quarantine;
* the append-only, hash-chained ledger (seam.md section 6);
* seal, push preconditions and the remote-seal check (A56 addendum 9 section 2,
  A107 D3);
* a closed-schema validator for the public files and the check-public entry
  that ./check runs (A107 D7, addendum 2 G1.3).

Python 3.9 compatible: the macOS leg runs /usr/bin/python3.
"""

import base64
import hashlib
import hmac
import json
import math
import os
import re
import signal
import stat
import subprocess
import sys
import threading

CLOSED_WORD = re.compile(r"[a-z0-9][a-z0-9-]*\Z")
CLOSED_VALUE = re.compile(r"[A-Za-z0-9._:/=+-]*\Z")
HEX64 = re.compile(r"[0-9a-f]{64}\Z")
HEX40 = re.compile(r"[0-9a-f]{40}\Z")
ZERO64 = "0" * 64

# Exit statuses. The Seam fixes only zero or non-zero (A107 addendum 2 G1);
# this numbering is the runner's own and stays fixed.
EXIT_OK = 0
EXIT_REFUSED = 2      # an operation refused before or instead of its work
EXIT_NOT_SHOWN = 3    # preflight: an item is not shown
EXIT_STOPPED = 4      # run ended by a stop, drift or credential hit
EXIT_INVALID = 5      # check-public, author checks, verify mismatch
EXIT_USAGE = 64       # unknown operation or argument
EXIT_INTERNAL = 70    # an unexpected error; the code is printed, never its text


# --------------------------------------------------------------- closed output

class Refused(Exception):
    """Ends an operation with `refused reason=<code>`."""

    def __init__(self, reason, status=EXIT_REFUSED):
        Exception.__init__(self, reason)
        self.reason = reason
        self.status = status


class Ended(Exception):
    """Ends an operation with a status after its codes were printed."""

    def __init__(self, status):
        Exception.__init__(self, "ended")
        self.status = status


_OUTPUT = threading.Lock()   # one line at a time, from any thread
_HIT = threading.Lock()
_hit_announced = [False]


def emit(code, /, **values):
    """Print one closed line, whole and flushed. A value outside the grammar is never printed. `code` is positional
    only, so a line may carry a `code=` value of its own."""
    if not CLOSED_WORD.match(code):
        code = "internal-error"
        values = {}
    parts = [code]
    for key in sorted(values):
        value = str(values[key])
        if not CLOSED_WORD.match(key.replace("_", "-")):
            continue
        if not CLOSED_VALUE.match(value):
            value = "invalid"
        parts.append("%s=%s" % (key.replace("_", "-"), value))
    with _OUTPUT:
        sys.stdout.write(" ".join(parts) + "\n")
        sys.stdout.flush()


def announce_hit():
    """The process's one hit latch (A107 addendum 5 amendment 6 R1). Every place that finds a store value
    calls it at once, before any further write, ledger append or launch: it prints `credential-hit` and
    `revoke-due`, once per process, and from then on the process exits non-zero (guarded_main)."""
    with _HIT:
        if _hit_announced[0]:
            return
        _hit_announced[0] = True
        emit("credential-hit")
        emit("revoke-due")


def hit_announced():
    """Whether this process announced a hit (announce_hit)."""
    with _HIT:
        return _hit_announced[0]


_LED = [False]

# Note 3 E1: what the relay forwards. SIGINT, SIGQUIT and SIGHUP go to the operation's group, as a terminal sends them
# to the whole job; SIGTERM goes to the operation's pid only, as a caller's `kill <pid>` reached the runner alone.
_TO_GROUP = (signal.SIGINT, signal.SIGQUIT, signal.SIGHUP)


def _no_op(_signum, _frame):
    """SIGCHLD's handler while the relay waits: a blocked signal whose action is to ignore it can be dropped when it
    is sent (BSD), so it gets a handler; sigwait takes it before the handler runs."""


def _forward(pid, sig):
    """The relay's one forward of sig (note 3 E1): to the operation's group, or to its pid for SIGTERM."""
    try:
        if sig in _TO_GROUP:
            os.killpg(pid, sig)
        else:
            os.kill(pid, sig)
    except OSError:
        pass


def _read_all(fd):
    """Every byte of a pipe up to its end of file; an error ends the read. Closes fd."""
    data = b""
    try:
        while True:
            chunk = os.read(fd, 64)
            if not chunk:
                break
            data += chunk
    except OSError:
        pass
    finally:
        os.close(fd)
    return data


def _write_once(fd, data):
    """One write to a pipe whose reader may be gone; closes fd."""
    try:
        os.write(fd, data)
    except OSError:
        pass
    finally:
        os.close(fd)


def _relay(pid, watched, done, held):
    """Note 3 E1 case 3, the original process: it prints nothing, never sweeps, forwards the signals it is sent, and
    exits with the operation's status (128 + N for signal N) by os._exit, so no `finally` of the operation runs here.
    It forwards only while the operation is not reaped, so a signal never reaches a reused pid (MG9).

    Note 4 F1, the hand-over: both processes start with the forwarded signals blocked. The fork enters its own group
    and then reports what it holds (held). Only after that report does the relay take every forwarded signal pending
    in itself, forward each one the fork did not report, and then send done; the fork starts the operation only after
    it has read done. So every signal sent to either process before the operation starts reaches it once, as for one
    process with the signal blocked.

    Limit L2 (#1148 A136): a SIGKILL of this process cannot be forwarded and leaves the operation running."""
    code = EXIT_INTERNAL
    try:
        try:
            os.setpgid(pid, pid)  # as the fork does, so a signal forwarded at once finds the group
        except OSError:
            pass
        theirs = set(_read_all(held))
        for sig in sorted(signal.sigpending() & (watched - {signal.SIGCHLD})):
            signal.sigwait({sig})
            if int(sig) not in theirs:
                _forward(pid, sig)
        _write_once(done, b"d")
        while True:
            sig = signal.sigwait(watched)
            if sig == signal.SIGCHLD:
                done, status = os.waitpid(pid, os.WNOHANG)
                if done:
                    break
                continue
            _forward(pid, sig)
        if os.WIFSIGNALED(status):
            code = 128 + os.WTERMSIG(status)
        elif os.WIFEXITED(status):
            code = os.WEXITSTATUS(status)
    finally:
        os._exit(code)


def lead_process_group():
    """A107 D5 "Stop" with addendum 5 K8 AC7, as amendment 11 B5 extends it to every operation that launches a
    session: before any child starts, the operation leads a process group it created, so a signal to that group
    reaches only the operation and its children, never the caller (MG9), and its strays are its own. No child starts
    in a new session or group. Prints `process-group id=<n>` first.

    Note 3 E1: (1) a runner that does not lead its group calls setpgid(0, 0); (2) a session leader already leads a
    group that holds only its own descendants; (3) a group leader that is not a session leader (a job-control shell's
    `runner | tee`, whose group holds the caller's `tee`) cannot leave that group, so it flushes and forks once,
    before any thread or child starts. The fork calls setpgid(0, 0) and is the operation from here on; a failed
    setpgid, or a hand-over channel that closes without the relay's done (note 4 F1 step 4), fails it before any
    session starts. The original process only relays (`_relay`) and never returns.

    Stop rule (#1148 A136 D12; the form is #1156 A136 D15): stop by `kill -TERM <id>`, not to the group, where `<id>`
    is the printed `process-group id`, the operation's own pid; then wait for the process to end. Its session gets 10 s
    before it is killed. Only if the process does not end, `kill -KILL -- -<id>`, which is no stop and sweeps nothing.
    Do not stop with Ctrl-C or by closing the terminal.

    Limit L2 (#1148 A136): in case (3), a SIGKILL of the relay alone, or of the launching shell's group, leaves the
    operation running, because SIGKILL cannot be forwarded."""
    me = os.getpid()
    if os.getpgrp() != me:
        os.setpgid(0, 0)
    elif os.getsid(0) != me:
        sys.stdout.flush()
        sys.stderr.flush()
        watched = set(_TO_GROUP) | {signal.SIGTERM, signal.SIGCHLD}
        # Blocked before the fork, so no signal and no exit of the fork is missed before the relay waits.
        previous = signal.signal(signal.SIGCHLD, _no_op)
        mask = signal.pthread_sigmask(signal.SIG_BLOCK, watched)
        pipes = []
        try:
            pipes.append(os.pipe())  # the relay's done to the fork
            pipes.append(os.pipe())  # what the fork holds, to the relay
            pid = os.fork()
        except BaseException:
            for fd in [fd for pair in pipes for fd in pair]:
                os.close(fd)
            signal.signal(signal.SIGCHLD, previous)
            signal.pthread_sigmask(signal.SIG_SETMASK, mask)
            raise
        (done_r, done_w), (held_r, held_w) = pipes
        if pid != 0:
            os.close(done_r)
            os.close(held_w)
            _relay(pid, watched, done_w, held_r)
        os.close(done_w)
        os.close(held_r)
        try:
            os.setpgid(0, 0)
        finally:
            # The hand-over (_relay, note 4 F1): after the group change, still blocked, tell the relay what this
            # process holds, then wait for its done; only then unblock, and so start the operation.
            held = signal.sigpending() & (watched - {signal.SIGCHLD})
            _write_once(held_w, bytes(sorted(int(sig) for sig in held)))
            done = _read_all(done_r)
            signal.signal(signal.SIGCHLD, previous)
            signal.pthread_sigmask(signal.SIG_SETMASK, mask)
        if done != b"d":
            raise BrokenPipeError("the relay is gone")  # F1 step 4: no done, so no operation
    _LED[0] = True
    emit("process-group", id=os.getpgrp())


def leads_process_group():
    """Whether this operation made itself lead its process group (lead_process_group)."""
    return _LED[0] and os.getpgrp() == os.getpid()


def type_name(exc):
    """The one part of an exception that output may carry: its type name, closed."""
    return re.sub(r"[^A-Za-z0-9]", "", type(exc).__name__)[:40] or "unknown"


def _silent_thread_exception(_args):
    """Backstop for a thread body that is not run through guarded_thread: print nothing."""


def guarded_thread(body, args=(), on_error=None):
    """A thread whose body cannot reach the output (A107 addendum 5 K8 AC14).

    Every worker and slot thread of a family runs through here. An exception
    in body prints nothing: its type name goes to on_error, which hands the
    failure to the main thread, and the main thread ends the operation with
    `internal-error type=<name>`.
    """
    def run():
        try:
            body(*args)
        except BaseException as exc:  # the type name only, never its text
            if on_error is not None:
                on_error(type_name(exc))
    return threading.Thread(target=run, daemon=True)


def guarded_main(handler):
    """Run handler(); map every outcome to closed output and an exit status. After a hit the status is
    non-zero in every case: EXIT_STOPPED with no other failure, else the failure's own (amendment 6 R1)."""
    threading.excepthook = _silent_thread_exception
    try:
        status = handler()
    except Refused as refusal:
        emit("refused", reason=refusal.reason)
        status = refusal.status
    except Ended as end:
        status = end.status
    except KeyboardInterrupt:
        emit("stopped")
        status = EXIT_STOPPED
    except Exception as exc:  # the type name only, never its text (A56 addendum 9 section 4)
        emit("internal-error", type=type_name(exc))
        status = EXIT_INTERNAL
    status = status if isinstance(status, int) else EXIT_OK
    with _HIT:
        if _hit_announced[0] and status == EXIT_OK:
            status = EXIT_STOPPED
    return status


# ------------------------------------------------------------------ JSON, hash

class JsonInvalid(ValueError):
    pass


def _no_duplicates(pairs):
    out = {}
    for key, value in pairs:
        if key in out:
            raise JsonInvalid("duplicate-key")
        out[key] = value
    return out


def _finite(value):
    if isinstance(value, float):
        return math.isfinite(value)
    if isinstance(value, dict):
        return all(_finite(v) for v in value.values())
    if isinstance(value, list):
        return all(_finite(v) for v in value)
    return True


def strict_json(data):
    """One JSON value: UTF-8, no duplicate key, finite, no trailing data."""
    if isinstance(data, bytes):
        data = data.decode("utf-8", "strict")
    value = json.loads(data, object_pairs_hook=_no_duplicates,
                       parse_constant=lambda name: (_ for _ in ()).throw(JsonInvalid("constant")))
    if not _finite(value):
        raise JsonInvalid("non-finite")
    return value


def dump_json(value):
    """The runner's one file encoding: sorted keys, indent 1, newline-terminated."""
    return (json.dumps(value, indent=1, sort_keys=True, ensure_ascii=True) + "\n").encode("utf-8")


def ledger_line(value):
    return (json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=True) + "\n").encode("utf-8")


def sha256(data):
    if isinstance(data, str):
        data = data.encode("utf-8")
    return hashlib.sha256(data).hexdigest()


def read_bytes(path):
    with open(path, "rb") as stream:
        return stream.read()


def read_json(path):
    return strict_json(read_bytes(path))


def write_bytes(path, data, mode=0o600):
    """Write a runner-internal file (state, never evidence) atomically."""
    parent = os.path.dirname(path)
    if parent:
        os.makedirs(parent, mode=0o700, exist_ok=True)
    temp = path + ".tmp-%d" % os.getpid()
    fd = os.open(temp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, mode)
    with os.fdopen(fd, "wb") as stream:
        stream.write(data)
    os.replace(temp, path)


def write_json(path, value, mode=0o600):
    write_bytes(path, dump_json(value), mode)


# ------------------------------------------------------------------- locations

def resolved(path):
    return os.path.realpath(os.path.abspath(path))


def inside(path, root):
    path, root = resolved(path), resolved(root)
    return path == root or path.startswith(root.rstrip(os.sep) + os.sep)


def apart(*paths):
    """True when no path resolves inside another (A56 addendum 9 section 1)."""
    real = [resolved(p) for p in paths if p]
    for i, a in enumerate(real):
        for k, b in enumerate(real):
            if i != k and inside(a, b):
                return False
    return True


def git_dir_above(path):
    """True when a .git entry exists in path or any directory up to /."""
    path = resolved(path)
    while True:
        if os.path.lexists(os.path.join(path, ".git")):
            return True
        parent = os.path.dirname(path)
        if parent == path:
            return False
        path = parent


# ----------------------------------------------------------- order, blinding

ORDER_ALGORITHM = "fy-sha256/1"
BLINDING = "hmac-sha256-12/1"


def canonical_tuples(sample_ids, repetitions):
    ordered = sorted(sample_ids, key=lambda s: s.encode("utf-8"))
    return [(s, r) for s in ordered for r in range(1, repetitions + 1)]


def fy_order(seed_hex, sample_ids, repetitions):
    """seam.md section 5: Fisher-Yates driven by SHA-256(seed || counter)."""
    tuples = canonical_tuples(sample_ids, repetitions)
    seed = bytes.fromhex(seed_hex)
    counter = 0
    for i in range(len(tuples) - 1, 0, -1):
        draw = int.from_bytes(hashlib.sha256(seed + counter.to_bytes(8, "big")).digest(), "big")
        counter += 1
        k = draw % (i + 1)
        tuples[i], tuples[k] = tuples[k], tuples[i]
    return tuples


def blind(seed_hex, sample, repetition):
    message = ("%s:%d" % (sample, repetition)).encode("utf-8")
    return hmac.new(bytes.fromhex(seed_hex), message, hashlib.sha256).hexdigest()[:12]


# ------------------------------------------------------ exact-value scan (E4)

_BACKSLASH = rb"\\"  # one literal backslash, as a regex


def _hex_digits(code):
    """The four hex digits of one UTF-16 code unit, each letter in either case, as a regex."""
    out = b""
    for digit in "%04x" % code:
        out += ("[%s%s]" % (digit, digit.upper())).encode("ascii") if digit in "abcdef" else digit.encode("ascii")
    return out


def _form_unit(ch, first):
    """One character of a scan form, as a regex: the character as written, or as a JSON string escape
    (A107 addendum 5 amendment 2 M2). An escape is one or more backslashes, then `u` and the four hex
    digits of each UTF-16 code unit of the character, or, for `"`, `\\` and `/`, the character itself.
    One or more backslashes covers a JSON text nested in a JSON string at any depth."""
    run = _BACKSLASH + b"+"
    lead = run
    if first:
        # A match never starts inside a run of backslashes: if one did, the escape that starts at the
        # run's first backslash would match too. So each run is tried once, never once per backslash.
        lead = _BACKSLASH + b"(?<!" + _BACKSLASH + _BACKSLASH + b")" + _BACKSLASH + b"*"
    units = ch.encode("utf-16-be")
    escape = b"".join((lead if i == 0 else run) + b"u" + _hex_digits(int.from_bytes(units[i:i + 2], "big"))
                      for i in range(0, len(units), 2))
    alternatives = [re.escape(ch.encode("utf-8")), escape]
    if ch in "\"\\/":
        alternatives.append(lead + re.escape(ch.encode("ascii")))
    return b"(?:" + b"|".join(alternatives) + b")"


# E3's reader and E4's scan set have one domain (A107 addendum 5 amendment 3 N3, finding 7): the reader
# refuses a shorter value with credential-format, and the scan set holds every value the reader accepts.
# Scanning very short values would withhold ordinary bytes, so the rule sits on the reader side.
CREDENTIAL_MIN_LENGTH = 8


def credential_value_ok(value):
    """The one length rule for a credential value, read by the store reader and the scan set alike."""
    return isinstance(value, str) and len(value) >= CREDENTIAL_MIN_LENGTH


def store_value_ok(value):
    """What the store reader accepts as a value, for the Claude token and for every value the scan set takes
    from a Codex login: the length rule, and printable ASCII without white space (0x21-0x7E). In that domain
    JSON's escapes are exactly the forms the scan set matches (A107 addendum 5 amendment 4 P5)."""
    return credential_value_ok(value) and all(0x21 <= ord(c) <= 0x7E for c in value)


class ScanSet(object):
    """Credential values held in memory only: never written, hashed or printed.

    Each value is found as its raw bytes and as its base64 at the three
    alignments (addendum 1 E4), each form also with any of its characters
    written as a JSON string escape (A107 addendum 5 amendment 2 M2): the
    runner decodes JSON from captured bytes, so a value must be found in the
    bytes it is decoded from. The writer, the fixture scan, the push object
    scan, `report` and P12 (g) all scan through `hit`. A value that a session
    re-encodes by its own choice is not found (M2's stated residual).
    """

    def __init__(self):
        self._patterns = []  # each form as written
        self._escaped = []   # each form with JSON escapes, one compiled pattern per form

    def add(self, value):
        if not credential_value_ok(value):
            return
        raw = value.encode("utf-8")
        forms = [(raw, value)]
        for skip in (0, 1, 2):
            part = raw[skip:]
            part = part[: len(part) - len(part) % 3]
            if len(part) >= 6:
                encoded = base64.b64encode(part)
                forms.append((encoded, encoded.decode("ascii")))
        for form, text in forms:
            if form not in self._patterns:
                self._patterns.append(form)
                self._escaped.append(re.compile(b"".join(_form_unit(ch, n == 0) for n, ch in enumerate(text))))

    def add_auth(self, data):
        """Each token-valued field of a Codex auth.json (E4)."""
        for value in auth_token_values(data):
            self.add(value)

    def hit(self, data):
        if isinstance(data, str):
            data = data.encode("utf-8", "surrogateescape")
        if any(p in data for p in self._patterns):
            return True
        # Every escaped form holds a backslash, so bytes without one can hold a form only as written.
        return b"\\" in data and any(p.search(data) is not None for p in self._escaped)

    def empty(self):
        return not self._patterns


def auth_token_values(data):
    try:
        obj = strict_json(data)
    except (ValueError, UnicodeError):
        return []
    out = []
    tokens = obj.get("tokens") if isinstance(obj, dict) else None
    if isinstance(tokens, dict):
        for key in ("id_token", "access_token", "refresh_token"):
            if isinstance(tokens.get(key), str):
                out.append(tokens[key])
    if isinstance(obj, dict) and isinstance(obj.get("OPENAI_API_KEY"), str):
        out.append(obj["OPENAI_API_KEY"])
    return out


# ------------------------------------------------------------ private writer

# The closed stub in a withheld file's place: one line, no digest (A107 addendum 5 amendment 2 M1).
WITHHELD_STUB = b"withheld-credential\n"


class Withheld(Exception):
    """The writer withheld a file (E4). It ends the operation that wrote it: no caller uses, passes on or
    launches a session with the bytes, and the operation starts no further session (A107 addendum 5
    amendment 4 P3). `files` is the batch's ledger file map, for the caller that records the withheld
    attempt; that caller handles it explicitly, every other caller does not see it. It carries no duty to
    report: the writer's latch announced the hit before the batch was written (amendment 6 R1)."""

    def __init__(self, files):
        Exception.__init__(self, "withheld")
        self.files = files


class Writer(object):
    """The one function that writes private files (A56 addendum 9 section 3).

    Rules, in this order, before any byte is written:
    1. never recorded: callers pass no environment, argv, header or credential
       file (the writer cannot tell; the callers are reviewed for it);
    2. known local values replaced: the private root, the home directory, the
       working directory and the Git user.email become placeholders; the
       ledger records the count per placeholder, every placeholder named,
       zero included (A107 addendum 5 K8 AC13);
    3. secrets are not redacted: Gitleaks at push decides;
    4. the exact-value scan (addendum 1 E4): a hit writes the closed stub
       `withheld-credential` in the file's place and keeps the raw bytes, mode
       0400, under quarantine/. A withheld file leaves no digest of its bytes:
       its `raw` is null and the stub carries none, since a digest of a file
       that holds a value confirms that value (A107 addendum 5 amendment 2 M1).

    `write_all` is the Interface for a batch: every file is written or
    withheld, and then a withheld file raises Withheld (A107 addendum 5
    amendment 4 P3). `write` is the one-file step beneath it. `on_hit` is
    the process's hit latch, called once the batch scan finds a value and
    before any file is written (amendment 6 R1); a scratch writer whose
    value is a canary gets none.
    """

    def __init__(self, root, quarantine, scan, replacements, placeholders=(), on_hit=None):
        self.root = root
        self.quarantine = quarantine
        self.scan = scan
        self.on_hit = on_hit
        # Longest value first, so a value that contains another is replaced whole.
        self.replacements = sorted(((v, p) for v, p in replacements if v), key=lambda x: -len(x[0]))
        # A placeholder whose value is unknown yet (the private root before `plan`) is still counted, as 0.
        self.placeholders = sorted(set(placeholders) | {p for _v, p in self.replacements})

    def zero_counts(self):
        return {p: 0 for p in self.placeholders}

    def strip(self, data):
        counts = self.zero_counts()
        for value, placeholder in self.replacements:
            needle = value.encode("utf-8")
            n = data.count(needle)
            if n:
                data = data.replace(needle, placeholder.encode("utf-8"))
                counts[placeholder] += n
        return data, counts

    def write(self, rel, data, overwrite=False, hit=None):
        """Returns {"raw", "stored", "counts", "withheld"} for the ledger's file map; `raw` is None for a
        withheld file (A107 addendum 5 amendment 2 M1). `hit` is the scan's answer when the caller has it."""
        if isinstance(data, str):
            data = data.encode("utf-8")
        target = os.path.join(self.root, rel)
        if os.path.lexists(target) and not overwrite:
            raise Refused("write-once")
        if hit is None:
            hit = self.scan.hit(data)
        if hit:
            held =os.path.join(self.quarantine, rel)
            os.makedirs(os.path.dirname(held), mode=0o700, exist_ok=True)
            if os.path.lexists(held):
                os.chmod(held, 0o600)
                os.remove(held)
            fd = os.open(held, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o400)
            with os.fdopen(fd, "wb") as stream:
                stream.write(data)
            os.chmod(held, 0o400)
            self._put(target, WITHHELD_STUB, overwrite)
            return {"raw": None, "stored": sha256(WITHHELD_STUB), "counts": self.zero_counts(), "withheld": True}
        stored, counts = self.strip(data)
        self._put(target, stored, overwrite)
        return {"raw": sha256(data), "stored": sha256(stored), "counts": counts, "withheld": False}

    def write_all(self, files, overwrite=False):
        """Write {rel: bytes} in name order; returns {rel: file map}. The whole batch is scanned first, and a
        value found is announced then (amendment 6 R1). If any file holds a value, raises Withheld with the
        map once the batch is written; a write that fails raises its own failure."""
        data = {rel: files[rel].encode("utf-8") if isinstance(files[rel], str) else files[rel] for rel in files}
        held = {rel: self.scan.hit(data[rel]) for rel in data}
        if any(held.values()) and self.on_hit is not None:
            self.on_hit()
        out = {rel: self.write(rel, data[rel], overwrite, hit=held[rel]) for rel in sorted(data)}
        if any(held.values()):
            raise Withheld(out)
        return out

    def _put(self, target, data, overwrite):
        os.makedirs(os.path.dirname(target), mode=0o700, exist_ok=True)
        if overwrite and os.path.lexists(target):
            os.chmod(target, 0o600)
            os.remove(target)
        fd = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o400)
        with os.fdopen(fd, "wb") as stream:
            stream.write(data)
        os.chmod(target, 0o400)


# -------------------------------------------------------------------- ledger

class Ledger(object):
    """Append-only JSON lines; `prev` is the SHA-256 of the previous line."""

    def __init__(self, path, scan):
        self.path = path
        self.scan = scan

    def lines(self):
        if not os.path.exists(self.path):
            return []
        return read_bytes(self.path).split(b"\n")[:-1]

    def head(self):
        lines = self.lines()
        return sha256(lines[-1] + b"\n") if lines else ZERO64

    def entries(self):
        return [strict_json(line) for line in self.lines()]

    def append(self, kind, **fields):
        entry = dict(fields)
        entry["kind"] = kind
        entry["prev"] = self.head()
        line = ledger_line(entry)
        if self.scan.hit(line):  # a ledger entry holds codes and digests only
            raise Refused("ledger-credential")
        os.makedirs(os.path.dirname(self.path), mode=0o700, exist_ok=True)
        if os.path.exists(self.path):
            os.chmod(self.path, 0o600)
        with open(self.path, "ab") as stream:
            stream.write(line)
        os.chmod(self.path, 0o400)
        return entry


def ledger_chain_ok(data):
    prev = ZERO64
    for line in data.split(b"\n")[:-1]:
        try:
            entry = strict_json(line)
        except (ValueError, UnicodeError):
            return False
        if not isinstance(entry, dict) or entry.get("prev") != prev:
            return False
        prev = sha256(line + b"\n")
    return data.endswith(b"\n") or data == b""


# ----------------------------------------------------------------------- git

# A107 addendum 5 amendment 11 note 1 C2: the runner's own git starts no detached process (no automatic gc or
# maintenance, no fsmonitor daemon), so every stray of the runner's process group comes from a session. The three
# settings are given as `-c` gives them, in git's command scope, through GIT_CONFIG_COUNT (git 2.31), so the argv
# stays `git <command> ...`.
GIT_SETTINGS = (("gc.auto", "0"), ("maintenance.auto", "false"), ("core.fsmonitor", "false"))


def git_settings(env):
    """env with C2's settings added after any command-scope settings it already holds."""
    env = dict(os.environ if env is None else env)
    try:
        n = int(env.get("GIT_CONFIG_COUNT") or 0)
    except ValueError:
        n = 0
    for key, value in GIT_SETTINGS:
        env["GIT_CONFIG_KEY_%d" % n], env["GIT_CONFIG_VALUE_%d" % n] = key, value
        n += 1
    env["GIT_CONFIG_COUNT"] = str(n)
    return env


def git(args, cwd, env=None, data=None):
    proc = subprocess.run(["git"] + list(args), cwd=cwd, env=git_settings(env), input=data,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return proc


def git_ok(args, cwd, env=None, data=None, reason="git"):
    proc = git(args, cwd, env, data)
    if proc.returncode != 0:
        raise Refused(reason)
    return proc.stdout


def git_env(extra=None):
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    env["GIT_TERMINAL_PROMPT"] = "0"
    if extra:
        env.update(extra)
    return env


def tree_files(repo, revision):
    """{path: bytes} of every blob in revision, read with one cat-file process."""
    listing = git(["ls-tree", "-r", "-z", "--full-tree", revision], repo, git_env())
    if listing.returncode != 0:
        return None
    names, oids = [], []
    for record in listing.stdout.split(b"\0"):
        if not record:
            continue
        meta, name = record.split(b"\t", 1)
        _mode, kind, oid = meta.split(b" ")
        if kind == b"blob":
            names.append(name.decode("utf-8", "surrogateescape"))
            oids.append(oid.decode("ascii"))
    if not oids:
        return {}
    cat = git(["cat-file", "--batch"], repo, git_env(), ("\n".join(oids) + "\n").encode("ascii"))
    data, pos, out = cat.stdout, 0, {}
    for name in names:
        end = data.index(b"\n", pos)
        size = int(data[pos:end].split(b" ")[2])
        out[name] = data[end + 1: end + 1 + size]
        pos = end + 1 + size + 1
    return out


def closure_objects(repo, commit):
    """A107 addendum 5 amendment 3 N2: the raw bytes of every object `commit` reaches, {object id: bytes}.

    The objects are those `git rev-list --objects <commit>` lists, with no exclusion: every commit, tree
    and blob, so messages, identities and file names too, read with one cat-file process. A push of that
    one commit sends a subset of them, whatever the remote or the local tracking refs hold, so no fetch
    comes first. A listing or an object that cannot be read refuses `push-refused`.
    """
    env = git_env()
    listing = git_ok(["rev-list", "--objects", commit], repo, env, reason="push-refused")
    oids = [line.split(b" ", 1)[0].decode("ascii") for line in listing.split(b"\n") if line]
    if not oids:
        return {}
    data = git_ok(["cat-file", "--batch"], repo, env, ("\n".join(oids) + "\n").encode("ascii"),
                  reason="push-refused")
    out, pos = {}, 0
    for oid in oids:
        end = data.find(b"\n", pos)
        header = data[pos:end].split(b" ") if end != -1 else []
        if len(header) != 3 or header[0].decode("ascii", "replace") != oid:
            raise Refused("push-refused")
        size = int(header[2])
        out[oid] = data[end + 1: end + 1 + size]
        pos = end + 1 + size + 1
    return out


def seal_tree(private, branch, prefix, staged_root, message):
    """Copy the staged evidence into the private clone and commit it on branch.

    Files a human committed on the branch (calibration reads) stay. Returns
    the commit ID of the branch head.
    """
    env = git_env()
    git(["fetch", "-q", "origin"], private, env)
    has_local = git(["rev-parse", "-q", "--verify", "refs/heads/" + branch], private, env).returncode == 0
    has_remote = git(["rev-parse", "-q", "--verify", "refs/remotes/origin/" + branch], private, env).returncode == 0
    current = git(["symbolic-ref", "-q", "--short", "HEAD"], private, env).stdout.decode().strip()
    if current != branch:
        if has_local:
            git_ok(["checkout", "-q", branch], private, env, reason="seal-checkout")
        elif has_remote:
            git_ok(["checkout", "-q", "-b", branch, "origin/" + branch], private, env, reason="seal-checkout")
        else:
            git_ok(["checkout", "-q", "-b", branch], private, env, reason="seal-checkout")
    if has_remote:
        # A human may have pushed calibration reads from another clone.
        git(["merge", "-q", "--ff-only", "origin/" + branch], private, env)
    target_root = os.path.join(private, prefix)
    for folder, _dirs, names in os.walk(staged_root):
        for name in names:
            source = os.path.join(folder, name)
            rel = os.path.relpath(source, staged_root)
            target = os.path.join(target_root, rel)
            data = read_bytes(source)
            if os.path.isfile(target) and read_bytes(target) == data:
                continue
            os.makedirs(os.path.dirname(target), exist_ok=True)
            if os.path.lexists(target):
                os.chmod(target, 0o600)
                os.remove(target)
            fd = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o400)
            with os.fdopen(fd, "wb") as stream:
                stream.write(data)
    git_ok(["add", "-A", "--", prefix], private, env, reason="seal-add")
    if git(["diff", "--cached", "--quiet"], private, env).returncode != 0:
        git_ok(["commit", "-q", "-m", message], private, env, reason="seal-commit")
    return git_ok(["rev-parse", "HEAD"], private, env).decode().strip()


def push_preconditions(private, hook_target):
    """A56 addendum 9 section 2: refuse unless the scan can and must run."""
    if os.environ.get("CLAUDE_WORKFLOW_GUARDRAILS_OFF"):
        return False
    if not any(os.access(os.path.join(d, "gitleaks"), os.X_OK)
               for d in os.environ.get("PATH", "").split(os.pathsep) if d):
        return False
    # A107 addendum 5 K7 and amendment 3 N2: with the push's environment, neither core.hooksPath nor
    # remote.origin.mirror has a value at any scope; any value, whatever it says, refuses (exit 1 is "not
    # set"; 0 is a value, anything else an error). How Git combines a mirror setting with a refspec is not
    # relied on.
    for key in ("core.hooksPath", "remote.origin.mirror"):
        if git(["config", "--get", key], private, git_env()).returncode != 1:
            return False
    hook = os.path.join(private, ".git", "hooks", "pre-push")
    if not os.path.islink(hook):
        return False
    # A107 addendum 5 amendment 4 P6: Git ignores a hook it cannot execute (githooks(5)), so the target must
    # be a regular file that this user can execute; a dangling link is none.
    target = resolved(hook)
    return target == resolved(hook_target) and os.path.isfile(target) and os.access(target, os.X_OK)


def push_commit(private, commit, branch):
    """Plain git push, never --no-verify and never a force flag, with the required-scan mode set (A56
    addendum 9 section 2). It sends the one commit the scan read, by one refspec that resolves no name,
    and nothing Git would add: no tag (--no-follow-tags) and no submodule (A107 addendum 5 amendment 3 N2).
    A refspec on the command line makes Git ignore remote.origin.push."""
    env = git_env({"CLAUDE_WORKFLOW_PUSH_SCAN_REQUIRED": "1"})
    proc = git(["push", "-q", "--no-follow-tags", "--recurse-submodules=no", "origin",
                "%s:refs/heads/%s" % (commit, branch)], private, env)
    return proc.returncode == 0


def remote_head(private, branch):
    env = git_env()
    git(["fetch", "-q", "origin"], private, env)
    proc = git(["rev-parse", "-q", "--verify", "refs/remotes/origin/" + branch], private, env)
    return proc.stdout.decode().strip() if proc.returncode == 0 else None


# ------------------------------------------------------- closed public schema
#
# A spec is one of:
#   dict                         a closed object: exactly these keys
#   [spec]                       an array of spec
#   ("enum", (values...))        a string literal from the set
#   ("const", value)             exactly value (type included)
#   ("map", keyspec, valuespec)  an object whose keys match keyspec
#   ("nullable", spec)           null or spec
#   ("pattern", regex)           a string matching regex in full
#   ("sorted-set", spec)         an array of unique, sorted strings
#   "count"                      an int >= 0 (bool is not an int)
#   "number"                     a finite int or float >= 0 (a table score)
#   "positive"                   an int >= 1
#   "bool"                       true or false
#   "sha256", "sha40"            lowercase hex

def _int(value):
    return type(value) is int


def conforms(value, spec):
    if isinstance(spec, dict):
        return isinstance(value, dict) and set(value) == set(spec) and all(conforms(value[k], spec[k]) for k in spec)
    if isinstance(spec, list):
        return isinstance(value, list) and all(conforms(v, spec[0]) for v in value)
    if isinstance(spec, tuple):
        kind = spec[0]
        if kind == "enum":
            return isinstance(value, str) and value in spec[1]
        if kind == "const":
            return type(value) is type(spec[1]) and value == spec[1]
        if kind == "map":
            return isinstance(value, dict) and all(conforms(k, spec[1]) and conforms(v, spec[2]) for k, v in value.items())
        if kind == "nullable":
            return value is None or conforms(value, spec[1])
        if kind == "pattern":
            return isinstance(value, str) and re.fullmatch(spec[1], value) is not None
        if kind == "sorted-set":
            return (isinstance(value, list) and all(conforms(v, spec[1]) for v in value)
                    and value == sorted(set(value)))
        return False
    if spec == "count":
        return _int(value) and value >= 0
    if spec == "number":
        return type(value) in (int, float) and math.isfinite(value) and value >= 0
    if spec == "positive":
        return _int(value) and value >= 1
    if spec == "bool":
        return type(value) is bool
    if spec == "sha256":
        return isinstance(value, str) and HEX64.match(value) is not None
    if spec == "sha40":
        return isinstance(value, str) and HEX40.match(value) is not None
    return False


def check_public(repo, manifest_rel, results_rel, results_md_rel, manifest_valid, results_valid, render):
    """addendum 2 G1.3: exit 0 with no public file, a valid manifest alone, or
    all three valid with results.md equal to its rendering. Otherwise one
    `public-invalid file=<name>` line per invalid or missing file."""
    paths = [os.path.join(repo, r) for r in (manifest_rel, results_rel, results_md_rel)]
    present = [os.path.lexists(p) for p in paths]
    if not any(present):
        return []
    bad = []
    manifest = _load_valid(paths[0], manifest_valid)
    if manifest is None:
        bad.append("manifest.json")
    if present[1] or present[2]:
        results = _load_valid(paths[1], results_valid)
        if results is None:
            bad.append("results.json")
        if not present[2] or results is None or not os.path.isfile(paths[2]) or read_bytes(paths[2]) != render(results):
            bad.append("results.md")
    return bad


def _load_valid(path, validate):
    if not os.path.isfile(path) or os.path.islink(path):
        return None
    try:
        value = strict_json(read_bytes(path))
    except (ValueError, UnicodeError):
        return None
    return value if validate(value) else None

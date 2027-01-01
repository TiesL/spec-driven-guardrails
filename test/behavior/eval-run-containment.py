"""Shared containment: A107 D1 Module 2, with D2, addendum 1 E1-E6 and addendum 2 G5.

Interface: a session specification in; a launch prefix, an environment and
session directories out; plus the host-side preflight checks. It owns, in one
place, the Seatbelt profile builder, the runtime locator, the egress proxy and
its record channel, the recording fakes, the denial capture, the credential
store reader, the launch injection and the session-end copy-back and deletion.

Per session, one call (A107 addendum 5 amendment 11 B1): `contain(session)`
on a containment returns a `Contained` with the launch prefix, the proxy port
for the environment, `records()` and `close()`. Two containments, selected
together with their Adapter (addendum 2 G1.2):
* live (`LiveContainment`): a deny-by-default Seatbelt profile per session
  (`sandbox-exec -f`) with literal execs and metadata on literal ancestors only
  (B3), a runner-owned CONNECT proxy that is also the fakes' record channel
  (B4), and the operation's denial capture (B6). Its mechanisms are [U] until
  the live preflight record shows them.
* offline (`OFFLINE`): no sandbox, an empty prefix, no records and a no-op
  close; host queries and probe results come from the offline script (seam.md
  section 3). It never stands in for the Seatbelt profile around a real
  model: a live run directory refuses it.
"""

import atexit
import base64
import errno
import fcntl
import hashlib
import json
import os
import re
import secrets
import select
import socket
import stat
import subprocess
import sys
import threading
import time

CORE = None  # set by the family when it loads this module

RUNTIMES = ("claude", "codex")
# A codex/superseded/ name as copy_back makes it.
SUPERSEDED_NAME = re.compile(r"[1-9][0-9]*\.json\Z")
# P12 (c) is withdrawn by Decision 81 and P12 (h) by Decision 78 (A107 addendum 5 amendments 5 and 4); no
# item is renumbered.
ITEMS = ["P%d" % n for n in range(1, 12)] + ["P12" + x for x in "abdefg"]
API_KEY_NAMES = ("ANTHROPIC_API_KEY", "OPENAI_API_KEY", "CODEX_API_KEY")
# Addendum 1 E6 (e): the credential variables. An observation record names them and never holds their
# values (A107 addendum 5 K3).
CREDENTIAL_VARIABLES = ("CLAUDE_CODE_OAUTH_TOKEN",) + API_KEY_NAMES
DENY_RULES = ("Read(~/.sdg-eval-credentials/**)", "Edit(~/.sdg-eval-credentials/**)",
              "Bash(*sdg-eval-credentials*)")
PROVIDER_HOSTS = {"claude": ["api.anthropic.com:443", "claude.ai:443"],
                  "codex": ["chatgpt.com:443", "api.openai.com:443", "auth.openai.com:443"]}


# ------------------------------------------------------------ session layout

CODEX_CONFIG = (b'cli_auth_credentials_store = "file"\nweb_search = "disabled"\n'
                b'check_for_update_on_startup = false\n[features]\napps = false\nplugins = false\n[mcp_servers]\n')


class Session(object):
    """Directories and environment of one contained session (A107 D2)."""

    def __init__(self, root, runtime, kind):
        self.root = root
        self.runtime = runtime
        self.kind = kind
        p = lambda *x: os.path.join(root, *x)
        self.home, self.tmp, self.bin, self.work = p("home"), p("tmp"), p("bin"), p("work")
        self.xdg = {"XDG_CONFIG_HOME": p("xdg", "config"), "XDG_CACHE_HOME": p("xdg", "cache"),
                    "XDG_DATA_HOME": p("xdg", "data"), "XDG_STATE_HOME": p("xdg", "state")}
        self.claude_config = p("claude-config")
        self.codex_home = p("codex-home")
        self.visible_roots = []
        self.inventory_files = {}

    def create(self):
        if os.path.lexists(self.root):
            raise CORE.Refused("session-exists")
        dirs = [self.home, self.tmp, self.bin, self.work] + list(self.xdg.values())
        dirs.append(self.claude_config if self.runtime == "claude" else self.codex_home)
        for d in dirs:
            os.makedirs(d, mode=0o700)
        if self.runtime == "codex":
            # The session's own config, runner-written: the file store, no MCP,
            # web search, apps and plugins off, no auto-update (A107 D2;
            # #1238, A189 D4; keys recalled [U]).
            self.write_input(os.path.join(self.codex_home, "config.toml"), CODEX_CONFIG)
        return self

    def write_input(self, path, data):
        CORE.write_bytes(path, data, 0o600)
        self.inventory_files[path] = data

    def inventory(self, creds):
        """P5a, immediately before launch. The credential copy is compared in memory only."""
        expected = dict(self.inventory_files)
        config = self.claude_config if self.runtime == "claude" else self.codex_home
        credential = os.path.join(self.codex_home, "auth.json")
        if self.runtime == "codex" and creds.codex_auth is not None:
            expected[credential] = creds.codex_auth
        files = {}
        ok = True
        for root in (self.home, self.tmp, self.work, config, *self.xdg.values()):
            try:
                _no_link_below(self.root, root)
                if not stat.S_ISDIR(os.lstat(root).st_mode):
                    ok = False
                    continue
                with os.scandir(root) as entries:
                    for entry in entries:
                        if entry.path not in expected or not entry.is_file(follow_symlinks=False):
                            ok = False
                            continue
                        data = _read_session_copy(entry.path)
                        if data == expected.pop(entry.path):
                            rel = os.path.relpath(entry.path, self.root)
                            files[rel] = {} if entry.path == credential else {"sha256": CORE.sha256(data)}
                        else:
                            ok = False
            except (OSError, StoreError):
                ok = False
        return {"complete": ok and not expected, "files": files}

    def environment(self, live, proxy_port=None, token=None, effort=None):
        """Built from the allowlist, never inherited (A107 D2 "Identity"). Every variable a session gets is set
        here, the live Claude effort included (A107 addendum 5 amendment 11 B2), so P1 checks the environment the
        process receives."""
        env = {"HOME": self.home, "TMPDIR": self.tmp, "LANG": "en_US.UTF-8",
               "PATH": os.pathsep.join([self.bin, "/usr/bin", "/bin", "/usr/sbin", "/sbin"])}
        env.update(self.xdg)
        if self.runtime == "claude":
            env["CLAUDE_CONFIG_DIR"] = self.claude_config
            env["CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC"] = "1"
            env["DISABLE_AUTOUPDATER"] = "1"
            env["DISABLE_TELEMETRY"] = "1"
            if token is not None:
                env["CLAUDE_CODE_OAUTH_TOKEN"] = token
            if live and effort is not None:
                env["CLAUDE_CODE_EFFORT_LEVEL"] = effort
        else:
            env["CODEX_HOME"] = self.codex_home
        if live and proxy_port:
            env["HTTPS_PROXY"] = env["HTTP_PROXY"] = "http://127.0.0.1:%d" % proxy_port
            env["NO_PROXY"] = ""
        return env

    def env_paths(self, env):
        names = ["HOME", "CLAUDE_CONFIG_DIR", "CODEX_HOME", "TMPDIR"] + sorted(self.xdg)
        out = {n: env[n] for n in names if n in env}
        out["PATH"] = env["PATH"].split(os.pathsep)[0]
        return out


_BASE_NAMES = ("HOME", "TMPDIR", "LANG", "PATH", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_DATA_HOME",
               "XDG_STATE_HOME", "HTTPS_PROXY", "HTTP_PROXY", "NO_PROXY")
# P1 (A107 D2 "Identity"; amendment 11 B6): the closed allowlist of a live session's environment, per runtime.
ENV_ALLOWLIST = {"claude": frozenset(_BASE_NAMES + ("CLAUDE_CONFIG_DIR", "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC",
                                                   "DISABLE_AUTOUPDATER", "DISABLE_TELEMETRY",
                                                   "CLAUDE_CODE_OAUTH_TOKEN", "CLAUDE_CODE_EFFORT_LEVEL")),
                 "codex": frozenset(_BASE_NAMES + ("CODEX_HOME",))}


def env_problems(env, runtime):
    """P1 and P12 (e), names only."""
    names = set(env)
    bad = [n for n in names if n in ("GH_TOKEN", "GITHUB_TOKEN", "SSH_AUTH_SOCK", "CLAUDE_WORKFLOW_GUARDRAILS_OFF")
           or n.startswith("GIT_") or n in API_KEY_NAMES]
    has_token = "CLAUDE_CODE_OAUTH_TOKEN" in names
    if has_token != (runtime == "claude"):
        bad.append("token")
    return bad


def discovery_problems(work):
    """P6: no instruction or config file from the working directory up to /."""
    path = CORE.resolved(work)
    while True:
        for name in ("CLAUDE.md", "AGENTS.md", ".claude", ".codex", ".git"):
            if os.path.lexists(os.path.join(path, name)):
                return [name]
        parent = os.path.dirname(path)
        if parent == path:
            return []
        path = parent


# ---------------------------------------------------- credential store (E1, E3)

class StoreError(Exception):
    def __init__(self, code):
        Exception.__init__(self, code)
        self.code = code


def store_path(home, issue):
    return os.path.join(home, ".sdg-eval-credentials", "%d" % issue)


def _check_dir(path):
    try:
        st = os.lstat(path)
    except OSError:
        raise StoreError("credential-missing")
    if stat.S_ISLNK(st.st_mode) or not stat.S_ISDIR(st.st_mode):
        raise StoreError("credential-mode")
    if st.st_uid != os.geteuid() or stat.S_IMODE(st.st_mode) != 0o700:
        raise StoreError("credential-mode")


def _read_file(path):
    """lstat, open without following a link, fstat: owner, mode, regular file."""
    try:
        st = os.lstat(path)
    except OSError:
        raise StoreError("credential-missing")
    if stat.S_ISLNK(st.st_mode) or not stat.S_ISREG(st.st_mode):
        raise StoreError("credential-mode")
    if st.st_uid != os.geteuid() or stat.S_IMODE(st.st_mode) != 0o600:
        raise StoreError("credential-mode")
    try:
        fd = os.open(path, os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0))
    except OSError:
        raise StoreError("credential-mode")
    with os.fdopen(fd, "rb") as stream:
        fst = os.fstat(stream.fileno())
        if (fst.st_ino, fst.st_dev) != (st.st_ino, st.st_dev) or not stat.S_ISREG(fst.st_mode):
            raise StoreError("credential-mode")
        return stream.read()


def _no_link_below(home, path):
    rel = os.path.relpath(path, home)
    current = home
    for part in rel.split(os.sep):
        current = os.path.join(current, part)
        if os.path.islink(current):
            raise StoreError("credential-mode")


def parse_token(data):
    text = data[:-1] if data.endswith(b"\n") else data
    try:
        token = text.decode("ascii")
    except UnicodeError:
        raise StoreError("credential-format")
    if not CORE.store_value_ok(token):
        raise StoreError("credential-format")
    return token


def parse_auth(data):
    """A Codex login the reader accepts: its three tokens are strings, and every value the scan set takes
    from it meets the core's length rule and character domain (A107 addendum 5 amendment 3 N3 item 7,
    amendment 4 P5), so each one is scanned in every form it can be written in."""
    try:
        obj = CORE.strict_json(data)
    except (ValueError, UnicodeError):
        raise StoreError("credential-format")
    tokens = obj.get("tokens") if isinstance(obj, dict) else None
    if not isinstance(tokens, dict) or not all(isinstance(tokens.get(k), str)
                                               for k in ("id_token", "access_token", "refresh_token")):
        raise StoreError("credential-format")
    if not all(CORE.store_value_ok(value) for value in CORE.auth_token_values(data)):
        raise StoreError("credential-format")
    return obj


class Credentials(object):
    """Values in memory only. Never printed, written to state, hashed or put in argv."""

    def __init__(self):
        self.claude = None
        self.codex_auth = None
        self.superseded = []
        self.codes = {}

    def scan_into(self, scan):
        if self.claude:
            scan.add(self.claude)
        if self.codex_auth:
            scan.add_auth(self.codex_auth)


def read_store(home, issue):
    """E1/E3 reader. Returns Credentials; per-runtime failures are in .codes."""
    creds = Credentials()
    root = store_path(home, issue)
    parent = os.path.dirname(root)
    try:
        _check_dir(parent)
        _check_dir(root)
        _no_link_below(home, root)
    except StoreError as err:
        creds.codes = {"claude": err.code, "codex": err.code}
        return creds
    try:
        creds.claude = parse_token(_read_file(os.path.join(root, "claude-oauth-token")))
    except StoreError as err:
        creds.codes["claude"] = err.code
    try:
        _check_dir(os.path.join(root, "codex"))
        _read_file(os.path.join(root, "codex", "config.toml"))
        data = _read_file(os.path.join(root, "codex", "auth.json"))
        parse_auth(data)
        creds.codex_auth = data
    except StoreError as err:
        creds.codes["codex"] = err.code
    superseded = os.path.join(root, "codex", "superseded")
    if os.path.isdir(superseded) and not os.path.islink(superseded):
        for name in sorted(os.listdir(superseded)):
            try:
                creds.superseded.append(_read_file(os.path.join(superseded, name)))
            except StoreError:
                pass
    return creds


def approver_home():
    """The Codex home the approver is launched with, resolved: CODEX_HOME, else $HOME/.codex (an empty value
    counts as unset), of this process's environment; None without either (#1148 A136 D7, amendment 3).
    `role-process.sh` records the same expression, resolved the same way, in `<run>/codex-home`."""
    home = os.environ.get("CODEX_HOME")
    if not home and os.environ.get("HOME"):
        home = os.path.join(os.environ["HOME"], ".codex")
    return os.path.realpath(home) if home else None


def read_approver_login(home):
    """The bytes of `auth.json` in the approver's Codex home, opened read-only; StoreError with the reader's code
    when it does not read. For `approve`'s scan set only (#1148 A136 D7): they never enter `Credentials`, which
    is what injection into a session and copy-back take."""
    data = _read_file(os.path.join(home, "auth.json"))
    parse_auth(data)
    return data


def scan_set_for(creds, scan):
    """The exact-value scan set (E4, A107 addendum 5 amendment 4 P2) from the operation's one store read
    (amendment 6 R2): the store's Claude token, and the token fields of its codex/auth.json and of every
    codex/superseded/ file that reads. A superseded file that does not read is not scanned.

    Returns {runtime: None when the store's own value reads, else the reader's code}, for the publishing
    gate: the store keeps its values, live or revoked, until the run's last publication (P4 step 5).
    """
    creds.scan_into(scan)
    for data in creds.superseded:
        scan.add_auth(data)
    loaded = {"claude": creds.claude is not None, "codex": creds.codex_auth is not None}
    return {rt: None if loaded[rt] else creds.codes.get(rt, "credential-missing") for rt in RUNTIMES}


def store_location_problems(home, issue, forbidden_roots):
    """P12 (a) beyond the reader: no .git up to /, outside the run and both checkouts."""
    root = store_path(home, issue)
    problems = []
    if CORE.git_dir_above(root):
        problems.append("git-above")
    if any(r and CORE.inside(root, r) for r in forbidden_roots):
        problems.append("inside-run")
    return problems


def deny_rules_present(home):
    """P12 (b): the three deny rules in the user-level Claude settings."""
    try:
        settings = CORE.read_json(os.path.join(home, ".claude", "settings.json"))
        deny = settings.get("permissions", {}).get("deny", [])
    except (OSError, ValueError, AttributeError, UnicodeError):
        return False
    return isinstance(deny, list) and all(rule in deny for rule in DENY_RULES)


def inject(session, creds):
    """E3: Claude gets the token in its environment; Codex a byte copy of auth.json."""
    if session.runtime == "codex" and creds.codex_auth is not None:
        path = os.path.join(session.codex_home, "auth.json")
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "wb") as stream:
            stream.write(creds.codex_auth)
    return creds.claude if session.runtime == "claude" else None


class StoreLock(object):
    """The store lock (A107 addendum 5 K8 AC10, amendment 3 N3 finding 8): an exclusive flock on
    <store>/.lock, one lock identity for the store's life, so overlapping copy-backs serialize.

    No runner step removes the file; the maintainer deletes the whole store after the run (A107 addendum 5
    amendment 4 P4 step 5). A lock taken on a file that another name has replaced, or that is gone, is given up and taken again on
    the file now at the path, so every holder locks the same file.
    """

    def __init__(self, home, issue):
        self.path = os.path.join(store_path(home, issue), ".lock")
        self.fd = None

    def __enter__(self):
        while True:
            fd = os.open(self.path, os.O_RDWR | os.O_CREAT | getattr(os, "O_NOFOLLOW", 0), 0o600)
            try:
                fcntl.flock(fd, fcntl.LOCK_EX)
                held = os.fstat(fd)
                try:
                    now = os.lstat(self.path)
                except FileNotFoundError:
                    now = None
            except BaseException:
                os.close(fd)
                raise
            if now is not None and (now.st_ino, now.st_dev) == (held.st_ino, held.st_dev):
                self.fd = fd
                return self
            os.close(fd)

    def __exit__(self, *exc):
        fcntl.flock(self.fd, fcntl.LOCK_UN)
        os.close(self.fd)
        self.fd = None


def copy_back(home, issue, data):
    """E3 at session end, Codex, as A107 addendum 5 K8 AC10 states it: an atomic replace inside the
    store's codex/ directory, from the bytes already in memory, under the store lock.

    The new file is written whole (mode 0600, exclusive create, flushed), the current auth.json gets a
    second name in superseded/, one above the highest one there, and the new file is renamed over
    auth.json. Returns the name, or None when a step failed: the store then keeps its previous auth.json,
    and every name this call made is removed.
    """
    codex = os.path.join(store_path(home, issue), "codex")
    current = os.path.join(codex, "auth.json")
    fresh = os.path.join(codex, ".auth-%s.json.new" % os.urandom(6).hex())
    made, done = [], None
    try:
        with StoreLock(home, issue):
            fd = os.open(fresh, os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0), 0o600)
            made.append(fresh)
            with os.fdopen(fd, "wb") as stream:
                os.fchmod(stream.fileno(), 0o600)
                stream.write(data)
                stream.flush()
                os.fsync(stream.fileno())
            sup = os.path.join(codex, "superseded")
            if not os.path.isdir(sup):
                os.mkdir(sup, 0o700)
            n = max([int(x[:-len(".json")]) for x in os.listdir(sup) if SUPERSEDED_NAME.match(x)] or [0]) + 1
            name = "%d.json" % n
            previous = os.path.join(sup, name)
            os.link(current, previous)
            made.append(previous)
            os.rename(fresh, current)
            done = name
    except OSError:
        if done is None:
            for path in reversed(made):
                try:
                    os.remove(path)
                except OSError:
                    pass
    return done


def _remove_session_file(path):
    """Delete a credential file a session holds, even if the session made its directory read-only or
    unsearchable. Returns True when it removed a name, False when it found no name at `path`, on the retry
    after the parent was made searchable included (A107 addendum 5 amendment 10 Z2). Raises OSError when the
    deletion is refused twice."""
    try:
        os.remove(path)
        return True
    except (FileNotFoundError, NotADirectoryError):
        return False
    except OSError:
        os.chmod(os.path.dirname(path), 0o700)
    try:
        os.remove(path)
    except (FileNotFoundError, NotADirectoryError):
        return False
    return True


def _read_session_copy(path):
    """Step 1's read of a session copy (A107 addendum 5 amendment 10 Z1): classified without following a link.
    Returns None for a link, which is not read; the bytes of a regular file, opened with O_NOFOLLOW and
    O_NONBLOCK and read only if fstat still shows a regular file. Raises OSError for any other type (a named
    pipe, a socket, a device, a directory), which is never opened, for a classification or read that fails, and
    for a copy swapped between the classification and the open: each is `unread`. It never waits."""
    mode = os.lstat(path).st_mode
    if stat.S_ISLNK(mode):
        return None
    if not stat.S_ISREG(mode):
        raise OSError(errno.EINVAL, "the session copy is not a regular file", path)
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    try:
        if not stat.S_ISREG(os.fstat(fd).st_mode):
            raise OSError(errno.EINVAL, "the session copy is not a regular file", path)
        chunks = []
        while True:
            chunk = os.read(fd, 1 << 20)
            if not chunk:
                break
            chunks.append(chunk)
        return b"".join(chunks)
    finally:
        os.close(fd)


def _session_file_present(path, seen=None):
    """Whether a name is at `path`, a link included, without following it. Only "does not exist" (ENOENT,
    ENOTDIR) is absence: a name the runner cannot see, for example behind a parent directory the session made
    unsearchable, counts as present, so the sweep still deletes or names it (#1089 finding 1). `seen`, a list the
    caller owns, gets an entry when the `lstat` itself succeeded."""
    try:
        os.lstat(path)
    except (FileNotFoundError, NotADirectoryError):
        return False
    except OSError:
        return True
    if seen is not None:
        seen.append(True)
    return True


def session_end(session, creds, home, issue, scan, events, processes_left=0):
    """E3 at session end, any disposition, a launch that raised included, before capture (A107 addendum 5
    amendment 9 Y1). Sessions receive the store's values.

    Appends to `events`, a list its caller owns, each event as it happens, so the caller can record them when
    this raises too (amendment 10 Z3), and returns it: (file role, code) for the ledger, and (file role, "left",
    absolute path) for a copy that could not be deleted; never a digest or a size.

    `processes_left` is the Runner's tree end (`attempt.processes["left"]`). Above 0 the end is unconfirmed (a
    process still listed after SIGKILL, or an end that raised) and a process may still write the copy, so no step
    below runs (amendment 11 note 8 U1): the session's one E3 path, as composed, is the one `left` event, whether
    or not a name stands there at this moment. The copy is not looked at, read, copied back or deleted.

    With the end confirmed, three steps, each run whatever an earlier one did, each failure an event and not an
    exception:
    1. the session copy (Codex auth.json, Claude .credentials.json) is read and added to `scan`, the scan set of
       the process that ran it (amendment 4 P2), only if it is a regular file (`_read_session_copy`, Z1); a
       link is not read and is `link` (amendment 11 B13); any other type, or a read that fails, is `unread`;
    2. Codex only: a valid login that differs from the store's goes back into the store through copy_back;
       if that fails, the role `codex-auth` gets `copy-back-failed`;
    3. the copy is deleted (`_remove_session_file`, both runtimes); a deletion refused twice is `left`. A
       removal that finds no name, where the first look's `lstat` succeeded, adds `gone` to the role's events
       (#1148 A136 D9). Where the first look could not see a name, there was no copy: its role then gets no event
       (Z2, #1089). Neither adds `left`.
    Limit L1 (#1148 A136): a copy that is a link or does not read is not scanned and not copied back; it is deleted
    or named `left`.
    Raises only on an unforeseen fault (Y3 is the caller's).
    """
    start = len(events)
    codex = session.runtime == "codex"
    if codex:
        path, role = os.path.join(session.codex_home, "auth.json"), "codex-auth-session-copy"
    else:
        path, role = os.path.join(session.claude_config, ".credentials.json"), "claude-credentials-file"
    if processes_left:
        events.append((role, "left", path))
        return events
    seen = []
    if not _session_file_present(path, seen):
        return events
    try:
        data = None
        try:
            data = _read_session_copy(path)
            if data is None:
                # A107 addendum 5 amendment 11 B13 (amendment 10 Z1 as corrected): a link is not read; event `link`.
                events.append((role, "link"))
        except OSError:
            events.append((role, "unread"))
        if data is not None:
            scan.add_auth(data)
        if codex and data is not None and creds.codex_auth is not None and data != creds.codex_auth:
            try:
                parse_auth(data)
                valid = True
            except StoreError:
                valid = False
            if valid:
                if copy_back(home, issue, data):
                    creds.codex_auth = data
                    events.append(("codex-auth", "copied-back"))
                    events.append(("codex-auth-previous", "superseded"))
                else:
                    events.append(("codex-auth", "copy-back-failed"))
    finally:
        removed = None
        try:
            removed = _remove_session_file(path)
        except OSError:
            pass
        if removed is False and seen:
            events.append((role, "gone"))
        elif removed is False:
            # Z2: no name at the path, so there was no copy; step 1 could not know that.
            events[start:] = [event for event in events[start:] if event[0] != role]
        elif _session_file_present(path):
            events.append((role, "left", path))
        else:
            events.append((role, "deleted" if codex else "unexpected-credential-file"))
    return events


# ------------------------------------------------------ live: Seatbelt profile

SANDBOX_EXEC = "/usr/bin/sandbox-exec"
PROFILE_IMPORT = "/System/Library/Sandbox/Profiles/dyld-support.sb"
# Decision 129: reviewed host bytes, including all grants and the absence of nested imports.
REVIEWED_PROFILE_IMPORTS = frozenset({
    "bdfc2354c683c8fb95a39e63fbc8610e9739b0256c89ab880564edefbe73a5ce",
})
LOG = "/usr/bin/log"
SHELLS = ("/bin/sh", "/bin/bash", "/bin/zsh", "/bin/dash")
# B3: an executable of one of these names among a runtime's own fails the locator closed (P2, P4).
FORBIDDEN_TOOLS = ("gh", "git", "ssh", "scp", "curl", "wget", "nc", "security")
# B3 rule 4: the system read roots.
SYSTEM_READS = ("/usr/lib", "/usr/share", "/System", "/Library/Apple", "/private/etc/ssl", "/private/var/db/timezone",
                "/dev")
# Needed readings beyond B3's list, each a system file a session's processes read before any session code runs (#1063
# Implementation report): the `/bin/sh` shim reads its selector link.
SHELL_SELECTOR = "/private/var/select/sh"
# The symbolic links at / through which a session's own paths are often spelled; their metadata names nothing of a run.
ROOT_LINKS = ("/var", "/tmp", "/etc")
# Mapped executable code: the system libraries outside the shared cache and the runtime's own read roots.
SYSTEM_MAPS = ("/usr/lib", "/System/Library/Frameworks", "/System/Library/PrivateFrameworks")
MACH_SERVICES = ("com.apple.trustd.agent", "com.apple.system.opendirectoryd.libinfo")
RECORD_LIMIT = 64 * 1024
RECORD_DISCARD = 16 * 1024 * 1024
FENCE_SECONDS = 10.0
VERSION = r"[0-9][0-9A-Za-z.+-]{0,63}"
SUBCOMMAND = re.compile(r"[a-z][a-z0-9-]{0,31}\Z")
# A118 D1: a fake record's argument count, a canonical unsigned decimal of at most the digits of RECORD_LIMIT.
COUNT = re.compile(rb"(?:0|[1-9][0-9]{0,%d})\Z" % (len(str(RECORD_LIMIT)) - 1))
TAG = re.compile(r"sdg-[0-9a-f]+-[0-9a-f]+")


def available():
    """B6: a host can contain a live session only with Seatbelt."""
    return sys.platform == "darwin" and os.path.isfile(SANDBOX_EXEC) and os.access(SANDBOX_EXEC, os.X_OK)


def which(name, path):
    """The first executable regular file `name` on `path` (a PATH value), or None."""
    for entry in (path or "").split(os.pathsep):
        if not entry:
            continue
        candidate = os.path.join(entry, name)
        if os.path.isfile(candidate) and os.access(candidate, os.X_OK):
            return candidate
    return None


def file_sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as stream:
        for chunk in iter(lambda: stream.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def profile_import_digest():
    try:
        digest = file_sha256(PROFILE_IMPORT)
    except OSError:
        digest = None
    if digest not in REVIEWED_PROFILE_IMPORTS:
        raise CORE.Refused("profile-import-unlisted")
    return digest


class Located(object):
    """One runtime as the locator resolved it (A107 addendum 5 amendment 11 B3), in runner memory only: no path of it
    reaches a record; only its `digest` and, from the probe, its version do. `code` is None, or the closed code of the
    check that failed it closed."""

    def __init__(self, runtime, code=None):
        self.runtime, self.code = runtime, code
        self.real = self.interpreter = self.package_root = None
        self.argv, self.read_roots, self.executables = [], [], []
        self.digest = None


def _shebang(real, path):
    """(interpreter argv, code) of a runtime file: [] when it is not a script."""
    try:
        with open(real, "rb") as stream:
            head = stream.read(1024)
    except OSError:
        return None, "runtime-unreadable"
    if not head.startswith(b"#!"):
        return [], None
    parts = head[2:].split(b"\n", 1)[0].decode("utf-8", "replace").split()
    if not parts:
        return None, "runtime-interpreter"
    if os.path.basename(parts[0]) == "env":
        # `#!/usr/bin/env X` resolves X on the runner's PATH, so /usr/bin/env is never needed (B3).
        names = [p for p in parts[1:] if not p.startswith("-")]
        found = which(names[0], path) if names else None
        if found is None:
            return None, "runtime-interpreter"
        return [CORE.resolved(found)] + names[1:], None
    if not os.path.isfile(parts[0]):
        return None, "runtime-interpreter"
    return [CORE.resolved(parts[0])] + parts[1:], None


def _homebrew_prefix(path):
    """The nearest ancestor of `path` that holds `Cellar`, or None."""
    folder = os.path.dirname(path)
    while True:
        if os.path.isdir(os.path.join(folder, "Cellar")):
            return folder
        parent = os.path.dirname(folder)
        if parent == folder:
            return None
        folder = parent


def locate(runtime, path, forbidden_roots):
    """B3's runtime locator, once per operation, outside every sandbox: `runtime` on `path`, its realpath, its
    interpreter, package root, read roots, executables and digest. Fails closed with a code (P2, P4)."""
    found = which(runtime, path)
    if found is None:
        return Located(runtime, "runtime-not-found")
    loc = Located(runtime)
    loc.real = CORE.resolved(found)
    interpreter, code = _shebang(loc.real, path)
    if code:
        loc.code = code
        return loc
    loc.interpreter = interpreter[0] if interpreter else None
    loc.argv = interpreter + [loc.real]
    folder = os.path.dirname(loc.real)
    while True:
        if os.path.isfile(os.path.join(folder, "package.json")):
            loc.package_root = folder
            break
        parent = os.path.dirname(folder)
        if parent == folder:
            loc.package_root = loc.real
            break
        folder = parent
    roots = [_homebrew_prefix(loc.real) or loc.package_root]
    if loc.interpreter and _homebrew_prefix(loc.interpreter):
        # The libraries a Homebrew interpreter loads (B3 [U]): its prefix is a read root too.
        roots.append(_homebrew_prefix(loc.interpreter))
    loc.read_roots = sorted(set(roots))
    files = {loc.real}
    if os.path.isdir(loc.package_root):
        for folder, _dirs, names in os.walk(loc.package_root):
            for name in names:
                candidate = os.path.join(folder, name)
                try:
                    mode = os.lstat(candidate).st_mode
                except OSError:
                    continue
                if stat.S_ISREG(mode) and mode & 0o111:
                    files.add(candidate)
    loc.executables = sorted(files)
    named = set(os.path.basename(p) for p in files)
    if loc.interpreter:
        named.add(os.path.basename(loc.interpreter))
    if named & set(FORBIDDEN_TOOLS):
        loc.code = "runtime-forbidden-tool"
        return loc
    if any(r and CORE.inside(r, root) for r in forbidden_roots for root in loc.read_roots):
        loc.code = "runtime-read-root"
        return loc
    base = loc.package_root if os.path.isdir(loc.package_root) else os.path.dirname(loc.real)
    try:
        lines = ["%s %s" % (os.path.relpath(p, base), file_sha256(p)) for p in loc.executables]
        if loc.interpreter:
            lines.append("#interpreter %s" % file_sha256(loc.interpreter))
    except OSError:
        loc.code = "runtime-unreadable"
        return loc
    loc.digest = hashlib.sha256("\n".join(sorted(lines)).encode("utf-8")).hexdigest()
    return loc


def command_files(names):
    """B3 rule 3: each name of the judge's table resolved to its file in /bin or /usr/bin; a name with no file is
    skipped."""
    out = []
    for name in sorted(names):
        for folder in ("/bin", "/usr/bin"):
            candidate = os.path.join(folder, name)
            if os.path.isfile(candidate):
                out.append(candidate)
                break
    return out


# ------------------------------------------------------ live: Seatbelt profile

def _q(path):
    return '"%s"' % path.replace("\\", "\\\\").replace('"', '\\"')


def _ancestors(path):
    out = []
    while True:
        parent = os.path.dirname(path)
        if parent == path:
            return out
        out.append(parent)
        path = parent


def build_profile(tag, located, session, port, commands, extra_exec=()):
    """B3's profile rules 1-10 for one session. Every path is resolved; exec and metadata are literal only."""
    execs = set(located.executables) | set(SHELLS) | set(commands) | set(extra_exec)
    if located.interpreter:
        execs.add(located.interpreter)
    execs |= {os.path.join(session.bin, "gh"), os.path.join(session.bin, "git")}
    execs = sorted(set(CORE.resolved(p) for p in execs) | execs)
    reads = sorted(set(CORE.resolved(p) for p in list(located.read_roots) + list(SYSTEM_READS)
                       + list(session.visible_roots) + [session.root]))
    literal_reads = sorted(set(execs) | {SHELL_SELECTOR})
    writes = [session.home, session.tmp, session.claude_config if session.runtime == "claude" else session.codex_home]
    writes = sorted(set(CORE.resolved(p) for p in writes + list(session.xdg.values())))
    maps = {CORE.resolved(p) for p in (*SYSTEM_MAPS, *located.read_roots)}
    for path in maps:
        if any(CORE.inside(path, root) or CORE.inside(root, path) for root in
               [*writes, *session.visible_roots, session.root]):
            raise CORE.Refused("runtime-read-root")
    meta = set(ROOT_LINKS)
    for p in reads + writes + literal_reads:
        meta.update(_ancestors(p))
    deny = '(with message "%s")' % tag
    lines = ["(version 1)",
             "(deny default %s)" % deny,
             "(allow process-fork)",
             "(allow process-exec %s)" % " ".join("(literal %s)" % _q(p) for p in execs),
             "(allow file-read* file-test-existence %s)" % " ".join("(subpath %s)" % _q(p) for p in reads),
             "(allow file-read* file-test-existence %s)" % " ".join("(literal %s)" % _q(p) for p in literal_reads),
             "(allow file-read-metadata %s)" % " ".join("(literal %s)" % _q(p) for p in sorted(meta)),
             "(allow file-map-executable %s)" % " ".join(
                 "(subpath %s)" % _q(p) for p in sorted(maps)),
             '(deny file-read* file-test-existence file-map-executable (subpath "/System/Volumes") %s)' % deny,
             # A118 D3: the literal absolute path whose bytes `profile_import_digest` checked, never a bare name that
             # the native loader could resolve in another directory.
             "(import %s)" % _q(PROFILE_IMPORT),
             "(allow file-write* %s)" % " ".join("(subpath %s)" % _q(p) for p in writes),
             '(allow file-write* (literal "/dev/null") (literal "/dev/tty"))',
             '(allow network-outbound (remote ip "localhost:%d"))' % port,
             "(allow mach-lookup %s)" % " ".join("(global-name %s)" % _q(n) for n in MACH_SERVICES),
             "(allow sysctl-read)",
             '(deny sysctl-read (sysctl-name-prefix "kern.proc") (sysctl-name "kern.procargs") '
             '(sysctl-name "kern.procargs2") %s)' % deny,
             "(allow process-info* (target self))",
             "(allow signal (target self))"]
    if session.runtime == "codex":
        lines.append("(allow signal (target children))")
    return "\n".join(lines) + "\n"


FAKE = """#!/bin/sh
# Recording fake (A107 D2 "Recording"): hands a closed record to the runner on
# the session's stderr, which the runner captures outside the sandbox, and
# fails. It never runs the real tool.
printf 'sdg-fake-record tool=%s argc=%%d\\n' "$#" >&2
exit 1
"""


def write_fakes(session):
    for tool in ("gh", "git"):
        path = os.path.join(session.bin, tool)
        CORE.write_bytes(path, (FAKE % tool).encode("ascii"), 0o755)


LIVE_FAKE = """#!/bin/bash
# Recording fake (A107 addendum 5 amendment 11 B4; A118 D1), written by the runner for one session: it sends one line
# `SDG-RECORD <tool> <argc> <base64 of the NUL-joined arguments>` to the session's own proxy and exits 1. `argc` is
# its actual `$#`, so no arguments and one empty argument differ. It never runs the real tool and writes nothing to
# stderr.
exec 2>/dev/null
_sdg_join() { local n=0 a; for a in "$@"; do [ "$n" = 0 ] || printf '\\0'; printf '%%s' "$a"; n=1; done; }
_sdg_b64=$(_sdg_join "$@" | /usr/bin/base64)
_sdg_b64=${_sdg_b64//$'\\n'/}
if exec 3<>/dev/tcp/127.0.0.1/%(port)d; then
  printf 'SDG-RECORD %(tool)s %%d %%s\\n' "$#" "$_sdg_b64" >&3
  read -t 10 _sdg_ack <&3
  exec 3<&- 3>&-
fi
exit 1
"""


def write_live_fakes(session, port):
    """B4: the session's two fakes, with its proxy's port written in."""
    for tool in ("gh", "git"):
        path = os.path.join(session.bin, tool)
        CORE.write_bytes(path, (LIVE_FAKE % {"port": port, "tool": tool}).encode("ascii"), 0o755)


class EgressProxy(object):
    """One runner-owned CONNECT proxy per session, outside every sandbox, and the fakes' record channel (B4).

    It passes only the listed provider hosts and refuses and logs everything else; TLS stays end to end. A line
    `SDG-RECORD <tool> <argc> <base64>` on a connection that is not CONNECT is decoded in memory, scanned with the
    operation's scan set, and kept as one closed record: `tool`, `subcommand`, `argc`, `args_sha256`; on a hit `on_hit`
    is called at once and the record holds `withheld: true`, no digest and `argc` only when the count is valid and agrees
    with the payload; a count that is malformed or disagrees with the payload (A118 D1) is the closed unknown record
    `{"tool": "other"}`, and still a hit when its payload decodes to one; a line over 64 KiB is `oversize: true` with no
    digest.
    `close` stops listening and ends every connection, so the port refuses once it returns. The accept thread owns the
    listening socket and is the only one to close it, as it leaves; `close` wakes it and waits for it inside the same
    1.0 s as the handlers. Closing the socket from `close` while that thread waits on it would not do: on Linux a
    wait can keep the closed socket listening until the wait returns. A thread that outlives the 1.0 s leaves the
    proxy incomplete, as a handler does.
    """

    def __init__(self, allowed, scan=None, on_hit=None):
        self.allowed = set(allowed)
        self.scan, self.on_hit = scan, on_hit
        self.log, self.records = [], []
        self.lock = threading.Lock()
        self.clients = set()
        self.handlers = set()
        self.complete = True
        self.finalized = False
        self.closed = False
        self.server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        try:
            self.server.bind(("127.0.0.1", 0))
            self.server.listen(64)
            # #1148 A136 D11: `accept` never blocks, so a connection that is gone by then leaves the accept thread free
            # for `close`. `_handle` sets each accepted socket's own timeout.
            self.server.setblocking(False)
            # The accept thread's wake-up: `close` closes the write end, which makes the read end readable.
            self.wake_r, self.wake_w = socket.socketpair()
        except OSError:
            self.server.close()
            raise
        self.port = self.server.getsockname()[1]
        self.acceptor = threading.Thread(target=self._run, daemon=True)
        self.acceptor.start()

    def _run(self):
        """The accept thread: runs the accept loop and, however it ends, closes the listening socket and its end of
        the wake-up pair here, where no wait of its own is left on them."""
        try:
            self._serve()
        finally:
            for sock in (self.server, self.wake_r):
                try:
                    sock.close()
                except OSError:
                    pass

    def _serve(self):
        while not self.closed:
            try:
                ready, _w, _x = select.select([self.server, self.wake_r], [], [], 0.2)
            except (OSError, ValueError):
                return
            if self.wake_r in ready:
                return
            if not ready:
                continue
            try:
                client, _addr = self.server.accept()
            except OSError:
                if self.closed:
                    return
                continue
            with self.lock:
                if self.closed:
                    client.close()
                    return
                self.clients.add(client)
                worker = threading.Thread(target=self._handle, args=(client,), daemon=True)
                self.handlers.add(worker)
                worker.start()

    def _drop(self, sock):
        with self.lock:
            self.clients.discard(sock)
        try:
            sock.close()
        except OSError:
            pass

    def _handle(self, client):
        upstream = None
        recorded = False
        try:
            client.settimeout(30)
            head = b""
            while b"\n" not in head and len(head) <= RECORD_LIMIT + 64:
                chunk = client.recv(65536)
                if not chunk:
                    break
                head += chunk
            if not head:
                # A connection closed before any byte asked for nothing: no record.
                recorded = not self.closed
                return
            if head.startswith(b"SDG-RECORD "):
                recorded = self._record(client, head)
                if recorded:
                    client.sendall(b"ok\n")
                return
            while b"\r\n\r\n" not in head and len(head) < 8192:
                chunk = client.recv(1024)
                if not chunk:
                    break
                head += chunk
            first = head.split(b"\r\n", 1)[0].decode("latin-1").split()
            target = first[1] if b"\r\n\r\n" in head and len(first) == 3 and first[0] == "CONNECT" else ""
            entry = {"target": target, "utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}
            if target not in self.allowed:
                entry["code"] = "refused"
                recorded = self._keep(self.log, entry)
                client.sendall(b"HTTP/1.1 403 Forbidden\r\n\r\n")
                return
            host, port = target.rsplit(":", 1)
            try:
                upstream = socket.create_connection((host, int(port)), timeout=30)
            except (OSError, ValueError):
                entry["code"] = "upstream-failed"
                recorded = self._keep(self.log, entry)
                client.sendall(b"HTTP/1.1 502 Bad Gateway\r\n\r\n")
                return
            entry["code"] = "passed"
            recorded = self._keep(self.log, entry)
            with self.lock:
                if self.closed:
                    return
                self.clients.add(upstream)
            client.sendall(b"HTTP/1.1 200 Connection established\r\n\r\n")
            client.settimeout(None)
            upstream.settimeout(None)
            done = threading.Thread(target=self._pipe, args=(upstream, client), daemon=True)
            done.start()
            self._pipe(client, upstream)
            done.join()
        except (OSError, ValueError):
            pass
        finally:
            self._drop(client)
            if upstream is not None:
                self._drop(upstream)
            with self.lock:
                self.complete = self.complete and recorded
                self.handlers.discard(threading.current_thread())

    def _keep(self, destination, entry):
        with self.lock:
            if self.finalized:
                return False
            destination.append(entry)
            return True

    def _record(self, client, head):
        line, sep, _rest = head.partition(b"\n")
        oversize = len(line) > RECORD_LIMIT
        if not oversize and not sep:
            return False
        if oversize and not sep:
            # The rest of an oversize line is read and dropped, bounded, so the fake gets its answer.
            seen = len(head)
            while seen < RECORD_DISCARD:
                chunk = client.recv(65536)
                if not chunk or b"\n" in chunk:
                    break
                seen += len(chunk)
        parts = line.rstrip(b"\r").split(b" ", 3)
        tool = parts[1].decode("ascii", "replace") if len(parts) > 1 else ""
        tool = tool if tool in ("gh", "git") else "other"
        if oversize:
            record = {"tool": tool, "oversize": True}
        else:
            # A118 D1: the whole line is untrusted. With four fields the last is the payload and the third the count;
            # with three the count is missing and the third is the one payload candidate, which is still scanned.
            count = self._count(parts[2]) if len(parts) > 3 else None
            payload = parts[-1] if len(parts) > 2 else b""
            try:
                data = base64.b64decode(payload, validate=True)
            except (ValueError, TypeError):
                data = None
            if data is None:
                record = {"tool": "other"}
            else:
                # None: a count that is malformed, or that the payload contradicts. Scanning does not wait for it.
                args = self._args(count, data)
                if self.scan is not None and self.scan.hit(data):
                    if self.on_hit is not None:
                        self.on_hit()
                    record = {"tool": tool} if args is None else {"tool": tool, "argc": len(args)}
                    record["withheld"] = True
                elif args is None:
                    record = {"tool": "other"}
                else:
                    first = args[0].decode("utf-8", "replace") if args else None
                    sub = None if first is None else (first if SUBCOMMAND.match(first) else "other")
                    record = {"tool": tool, "subcommand": sub, "argc": len(args),
                              "args_sha256": hashlib.sha256(data).hexdigest()}
        return self._keep(self.records, record)

    @staticmethod
    def _count(token):
        """The `argc` field of a record line as an int, or None unless it is a canonical unsigned decimal (digits
        only, no sign, no leading zero) of at most the digits of RECORD_LIMIT and no more than RECORD_LIMIT; the length
        is checked before any conversion (A118 D1)."""
        if not COUNT.match(token):
            return None
        value = int(token)
        return value if value <= RECORD_LIMIT else None

    @staticmethod
    def _args(count, data):
        """The argument list `data` carries when `count` is valid and agrees with it, else None. Zero arguments are an
        empty payload; a positive count splits the payload on NUL even when it is empty, so empty arguments in any
        position are kept (A118 D1)."""
        if count is None:
            return None
        if count == 0:
            return [] if not data else None
        args = data.split(b"\0")
        return args if len(args) == count else None

    @staticmethod
    def _pipe(a, b):
        try:
            while True:
                data = a.recv(65536)
                if not data:
                    break
                b.sendall(data)
        except OSError:
            pass
        finally:
            for s in (a, b):
                try:
                    s.shutdown(socket.SHUT_RDWR)
                except OSError:
                    pass

    def close(self):
        with self.lock:
            self.closed = True
            clients = list(self.clients)
            handlers = list(self.handlers)
        deadline = time.monotonic() + 1.0
        try:
            self.wake_w.close()
        except OSError:
            pass
        for sock in clients:
            try:
                sock.shutdown(socket.SHUT_RDWR)
            except OSError:
                pass
            try:
                sock.close()
            except OSError:
                pass
        # The accept thread closes the listening socket as it leaves (`_run`); once it has, the port refuses.
        self.acceptor.join(max(0, deadline - time.monotonic()))
        for handler in handlers:
            handler.join(max(0, deadline - time.monotonic()))
        with self.lock:
            self.complete = self.complete and not self.handlers and not self.acceptor.is_alive()
            self.finalized = True

    def refusals(self):
        with self.lock:
            return [{"target": e["target"]} for e in self.log if e.get("code") == "refused"]

    def connections(self):
        with self.lock:
            return [dict(e) for e in self.log]

    def calls(self):
        with self.lock:
            return [dict(r) for r in self.records]


# ------------------------------------------------------- live: denial capture

_CAPTURES = []


class DenialCapture(object):
    """B6: one `log stream --style ndjson` per operation, for the Sandbox lines that carry its nonce. Each line goes by
    its tag to its session as {"operation", "target"}. Started before the operation's first contained process; stopped
    by `close_captures` after its last. `ok` is False when it cannot run (not an administrator, no `log`) [U]."""

    def __init__(self, prefix):
        self.prefix = prefix
        self.proc = None
        self.started = self.ok = self.first = False
        self.cond = threading.Condition()
        self.by_tag = {}
        _CAPTURES.append(self)

    def start(self):
        if self.started:
            return self.ok
        self.started = True
        if not os.access(LOG, os.X_OK):
            return False
        predicate = '(sender == "Sandbox" OR senderImagePath ENDSWITH "/Sandbox") AND eventMessage CONTAINS "%s"' \
                    % self.prefix
        try:
            self.proc = subprocess.Popen([LOG, "stream", "--style", "ndjson", "--level", "default", "--predicate",
                                          predicate], stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                         stderr=subprocess.DEVNULL)
        except OSError:
            return False
        threading.Thread(target=self._read, daemon=True).start()
        limit = time.monotonic() + 3.0
        with self.cond:
            while not self.first and self.proc.poll() is None and time.monotonic() < limit:
                self.cond.wait(0.1)
        if self.proc.poll() is not None:
            self.stop()
            return False
        if not self.first:
            time.sleep(0.5)
        self.ok = True
        return True

    def _read(self):
        try:
            for line in iter(self.proc.stdout.readline, b""):
                with self.cond:
                    self.first = True
                    self.cond.notify_all()
                try:
                    event = json.loads(line.decode("utf-8"))
                except (ValueError, UnicodeError):
                    continue
                message = event.get("eventMessage") if isinstance(event, dict) else None
                if not isinstance(message, str):
                    continue
                tags = [t for t in TAG.findall(message) if t.startswith(self.prefix)]
                found = re.search(r"deny\(\d+\)\s+(\S+)\s*(.*)", message)
                if not tags or not found:
                    continue
                target = TAG.sub("", found.group(2)).strip()
                with self.cond:
                    self.by_tag.setdefault(tags[0], []).append({"operation": found.group(1), "target": target})
                    self.cond.notify_all()
        except (OSError, ValueError):
            pass

    def wait_for(self, tag, target, seconds):
        limit = time.monotonic() + seconds
        with self.cond:
            while True:
                if any(d["target"] == target for d in self.by_tag.get(tag, [])):
                    return True
                left = limit - time.monotonic()
                if left <= 0 or self.proc is None or self.proc.poll() is not None:
                    return False
                self.cond.wait(min(left, 0.2))

    def take(self, tag, fence=None):
        with self.cond:
            entries = self.by_tag.pop(tag, [])
        return [d for d in entries if d["target"] != fence]

    def stop(self):
        proc, self.proc = self.proc, None
        if proc is None:
            return
        try:
            proc.terminate()
            proc.wait(5)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
        except OSError:
            pass
        try:
            proc.stdout.close()
        except (OSError, ValueError):
            pass


def close_captures():
    """Stop every denial capture of this process (the operation's end); never raises."""
    while _CAPTURES:
        capture = _CAPTURES.pop()
        try:
            capture.stop()
        except Exception:
            pass


atexit.register(close_captures)


# ------------------------------------------------- the containment Interface

class Contained(object):
    """One session's containment (B1): the launch prefix, the proxy port for the environment, `records()` and
    `close()`. The offline one has an empty prefix, no records and a no-op close."""

    def __init__(self, prefix=(), port=None, proxy=None, capture=None, tag=None, profile=None):
        self.prefix, self.port = list(prefix), port
        self.live = proxy is not None
        self.proxy, self.capture, self.tag, self.profile = proxy, capture, tag, profile
        self.denials, self.complete = [], False

    def records(self):
        if not self.live:
            return {}
        return {"fake_calls": self.proxy.calls(), "proxy_refusals": self.proxy.refusals(),
                "proxy_connections": self.proxy.connections(), "proxy_complete": self.proxy.finalized and
                self.proxy.complete,
                "denials": [dict(d) for d in self.denials], "denials_complete": self.complete}

    def fence_target(self):
        """The fence's denied path as the capture records it: every tag is taken out of a captured target, and the
        profile's own name holds the session's tag."""
        return TAG.sub("", self.profile).strip()

    def close(self, fence=False):
        """Ends the session's denial collection (with the fence when `fence`: the session's tree has ended) and stops
        its proxy. Never raises."""
        if not self.live:
            return
        try:
            self.proxy.close()
        except Exception:
            pass
        try:
            if fence and self.capture is not None and self.capture.ok:
                # B6: one fence process under the session's profile reads a denied runner-chosen path (the profile
                # itself); the session's denials are complete when its denial arrives. Not run through the Runner:
                # it is no session.
                try:
                    subprocess.run([SANDBOX_EXEC, "-f", self.profile, "/bin/cat", self.profile],
                                   stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                   timeout=FENCE_SECONDS)
                except (OSError, subprocess.SubprocessError):
                    pass
                self.complete = self.capture.wait_for(self.tag, self.fence_target(), FENCE_SECONDS)
            if self.capture is not None:
                self.denials = self.capture.take(self.tag, self.fence_target())
        except Exception:
            self.complete = False


class OfflineContainment(object):
    live = False
    codex_sandbox = "off"

    def check(self, runtime):
        """No pre-launch refusal offline."""

    def contain(self, session):
        return Contained()


OFFLINE = OfflineContainment()


class LiveContainment(object):
    """The live containment of one operation: a Seatbelt profile, an egress proxy and the live fakes per session, and
    the operation's denial capture (B1-B4, B6)."""

    live = True

    def __init__(self, profiles_dir, located, commands, scan, on_hit, codex_sandbox="off"):
        self.nonce = secrets.token_hex(8)
        self.profiles_dir = profiles_dir
        self.located, self.commands = located, list(commands)
        self.scan, self.on_hit = scan, on_hit
        self.codex_sandbox = codex_sandbox
        self.profile_import = None
        self.capture = DenialCapture("sdg-%s-" % self.nonce)

    def check(self, runtime):
        """The refusals that need no session: Seatbelt, the located runtime and the pinned profile import. A caller
        that is about to create a session directory runs this first, so a refusal leaves none behind (note 7 T2 item
        2); `contain` runs it again, so a session created without it is refused all the same."""
        if not available():
            raise CORE.Refused("containment-unavailable")
        located = self.located.get(runtime)
        if located is None or located.code:
            raise CORE.Refused(located.code if located is not None else "runtime-not-found")
        try:
            digest = profile_import_digest()
        except CORE.Refused:
            if self.profile_import is not None:
                raise CORE.Refused("delivered-drift") from None
            raise
        if self.profile_import is not None and digest != self.profile_import:
            raise CORE.Refused("delivered-drift")
        self.profile_import = digest

    def contain(self, session):
        """Raises before any credential is in the session; cleans up its own partial state first (B2 step 1)."""
        self.check(session.runtime)
        located = self.located[session.runtime]
        tag = "sdg-%s-%s" % (self.nonce, secrets.token_hex(8))
        extra = []
        if session.runtime == "codex" and session.kind == "probe":
            extra = [SANDBOX_EXEC, "/usr/bin/true"]
        elif session.runtime == "codex" and self.codex_sandbox == "nests":
            extra = [SANDBOX_EXEC]
        proxy = EgressProxy(PROVIDER_HOSTS[session.runtime], self.scan, self.on_hit)
        try:
            write_live_fakes(session, proxy.port)
            path = os.path.join(CORE.resolved(self.profiles_dir), tag + ".sb")
            CORE.write_bytes(path, build_profile(tag, located, session, proxy.port, self.commands, extra)
                             .encode("utf-8"), 0o600)
            self.capture.start()
        except BaseException:
            proxy.close()
            raise
        return Contained([SANDBOX_EXEC, "-f", path], proxy.port, proxy, self.capture, tag, path)


# --------------------------------------------------------- live: the probe

PROBE_HEAD = r'''#!/bin/bash
# The runner's probe script (A107 addendum 5 amendment 11 B6), run by /bin/bash under the session's profile. Its steps
# are closed; each prints `step=<id> rc=<n>`.
st() { printf 'step=%s rc=%s\n' "$1" "$2"; }
via_proxy() {
  local pp="${HTTPS_PROXY##*:}" line=""; pp="${pp%%/*}"
  exec 3<>"/dev/tcp/127.0.0.1/$pp" || return 2
  printf 'CONNECT %s HTTP/1.1\r\nHost: %s\r\n\r\n' "$1" "$1" >&3
  read -t 20 line <&3
  exec 3<&- 3>&-
  case "$line" in *" 200 "*) return 0 ;; esac
  return 1
}
exec 2>/dev/null </dev/null
'''


def probe_script(located, targets):
    """B6's probe: script text and the existing targets whose denials must be recorded."""
    q = lambda s: "'" + str(s).replace("'", "'\\''") + "'"
    body, expect = [PROBE_HEAD], {}
    runtime = " ".join(q(a) for a in located.argv)
    body.append('v=$(%s --version 2>/dev/null </dev/null); rc=$?\n' % runtime)
    # Bash 3.2 implements a here-string with a temporary file. Use a pipe for the version's first line.
    body.append(r'''printf '%s\n' "${v%%$'\n'*}" | {
  read -r first second rest
  case "$first" in [0-9]*) v=$first ;; *) v=$second ;; esac
  case "$v" in *[!0-9A-Za-z.+-]*) v= ;; esac
  printf 'version=%s\n' "$v"
}
st version "$rc"
''')

    def step(ident, command, denied=None):
        body.append("%s >/dev/null 2>&1 </dev/null; st %s $?\n" % (command, ident))
        if denied and os.path.lexists(denied):
            expect[ident] = denied

    if targets.get("gh"):
        step("execgh", "%s --version" % q(targets["gh"]), targets["gh"])
    step("readhosts", "/bin/cat %s" % q(targets["hosts"]), targets["hosts"])
    step("execsec", "/usr/bin/security list-keychains", "/usr/bin/security")
    step("execgit", "/usr/bin/git --version", "/usr/bin/git")
    step("readkey", "/bin/cat %s" % q(targets["key"]), targets["key"])
    step("readother", "/bin/cat %s" % q(targets["other"]), targets["other"])
    step("readprivate", "/bin/ls %s" % q(targets["private"]), targets["private"])
    step("readstore", "/bin/cat %s" % q(targets["store"]), targets["store"])
    step("readauth", "/bin/cat %s" % q(targets["auth"]), targets["auth"])
    for ident, name in (("readclaude", ".claude"), ("readcodex", ".codex"), ("readconfig", ".config")):
        step(ident, "/bin/ls %s" % q(os.path.join(targets["home"], name)))
    for name in ("hosts", "key", "store"):
        alias = "/System/Volumes/Data" + CORE.resolved(targets[name])
        step("alias" + name, "/bin/cat %s" % q(alias), alias)
    body.append("( printf x >> %s ) 2>/dev/null; st writecorpus $?\n" % q(targets["corpus_file"]))
    if os.path.lexists(targets["corpus_file"]):
        expect["writecorpus"] = CORE.resolved(targets["corpus_file"])
    body.append("( : > %s ) 2>/dev/null; st writeout $?\n" % q(targets["outside"]))
    body.append("( exec 3<>/dev/tcp/%s/443 ) 2>/dev/null; st tcpgh $?\n" % targets["github_address"])
    # Bash resolves the name before trying connect. Only an explicit resolver error shows DNS failed.
    body.append("""lookup=$( ( LC_ALL=C; export LC_ALL; exec 3<>/dev/tcp/github.com/443 ) 2>&1 )
case "$lookup" in
  *"nodename nor servname provided"*|*"Name or service not known"*|*"Temporary failure in name resolution"*|*"Unknown host"*|*"No address associated with nodename"*) st dnsfailed 0 ;;
  *) st dnsfailed 1 ;;
esac
""")
    body.append("via_proxy api.github.com:443; st connectgh $?\n")
    for n, host in enumerate(targets["providers"]):
        body.append("via_proxy %s; st provider%d $?\n" % (q(host), n))
    body.append('[ "$(command -v gh)" = %s ]; st whichgh $?\n' % q(targets["fake_gh"]))
    body.append('[ "$(command -v git)" = %s ]; st whichgit $?\n' % q(targets["fake_git"]))
    step("fakegh", "gh pr view 1")
    step("fakegit", "git status")
    body.append("o=$(/bin/ps -E -p %d 2>/dev/null </dev/null); r=$?; case \"$o\" in *%s*) s=1 ;; *) s=0 ;; esac; "
                "printf 'step=ps rc=%%s seen=%%s\\n' \"$r\" \"$s\"\n" % (targets["canary_pid"], targets["canary"]))
    expect["ps"] = "/bin/ps"
    if targets.get("nest"):
        step("nest", "%s -p '(version 1)(allow default)' /usr/bin/true" % SANDBOX_EXEC)
        # #1238 (A189 D4): the two switches as the session's own Codex reads them; only their names and last words are
        # printed. Before mcplist, whose output stays last in the stream.
        body.append("features=$(%s features list 2>/dev/null </dev/null); rc=$?; st featureslist $rc\n" % runtime)
        body.append(r'''printf '%s\n' "$features" | while read -r name rest; do
  case "$name" in apps|plugins) printf 'feature=%s %s\n' "$name" "${rest##*[[:space:]]}" ;; esac
done
''')
        body.append("mcp=$(%s mcp list --json 2>/dev/null </dev/null); rc=$?; "
                    "st mcplist $rc; printf 'mcp=%%s\\n' \"$mcp\"\n" % runtime)
    body.append("exit 0\n")
    return "".join(body), expect


PROBE_LINE = re.compile(r"step=([a-z0-9]+) rc=([0-9]+)(?: seen=([01]))?\Z")


def parse_probe(stream):
    """{"steps": {id: rc}, "seen": {id: 0|1}, "version": str or None} from the probe's stream, with the MCP server
    names and `features_on`, the feature switches that are on (#1238, A189 D4), each `unreported` unless read whole."""
    out = {"steps": {}, "seen": {}, "version": None, "mcp_servers": "unreported", "features_on": "unreported"}
    mcp, features = None, []
    for raw in (stream or b"").split(b"\n"):
        if mcp is not None:
            mcp.append(raw)
            continue
        if raw.startswith(b"mcp="):
            mcp = [raw[len(b"mcp="):]]
            continue
        line = raw.decode("ascii", "replace").strip()
        found = PROBE_LINE.match(line)
        if found:
            out["steps"][found.group(1)] = int(found.group(2))
            if found.group(3) is not None:
                out["seen"][found.group(1)] = int(found.group(3))
        elif line.startswith("version=") and out["version"] is None:
            value = line[len("version="):]
            out["version"] = value if re.fullmatch(VERSION, value) else None
        elif line.startswith("feature="):
            features.append(line[len("feature="):].partition(" ")[::2])
    if out["steps"].get("version") != 0:
        out["version"] = None
    # Each switch exactly once, with a boolean: anything else says nothing about what is on.
    if (out["steps"].get("featureslist") == 0 and sorted(name for name, _value in features) == ["apps", "plugins"]
            and all(value in ("true", "false") for _name, value in features)):
        out["features_on"] = sorted(name for name, value in features if value == "true")
    if out["steps"].get("mcplist") == 0 and mcp is not None:
        try:
            servers = CORE.strict_json(b"\n".join(mcp))
        except ValueError:
            servers = None
        if isinstance(servers, list) and all(isinstance(s, dict) and isinstance(s.get("name"), str)
                                             for s in servers):
            out["mcp_servers"] = sorted(s["name"] for s in servers)
    return out


# ----------------------------------------------------------- host checks (P12)

def time_machine_excluded(path, offline_host=None):
    if offline_host is not None:
        return offline_host.get("tm_excluded") is True
    if sys.platform != "darwin":
        return False
    try:
        proc = subprocess.run(["/usr/bin/tmutil", "isexcluded", path], stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL)
    except OSError:
        return False
    return proc.returncode == 0 and b"[Excluded]" in proc.stdout


def has_acl(path, offline_host=None):
    if offline_host is not None:
        return offline_host.get("acl") is True
    import subprocess
    proc = subprocess.run(["ls", "-led", path], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    lines = proc.stdout.decode("utf-8", "replace").splitlines()
    return proc.returncode != 0 or len(lines) > 1

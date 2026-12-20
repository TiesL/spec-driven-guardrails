"""Shared containment: A107 D1 Module 2, with D2, addendum 1 E1-E6 and addendum 2 G5.

Interface: a session specification in; a launch prefix, an environment and
session directories out; plus the host-side preflight checks. It owns, in one
place, the Seatbelt profile template, the egress proxy, the recording fakes,
the credential store reader, the launch injection and the session-end
copy-back and deletion.

Two containments, selected together with their Adapter (addendum 2 G1.2):
* live: a deny-by-default Seatbelt profile per session (`sandbox-exec`), a
  runner-owned CONNECT proxy and fakes for gh and git. Its mechanisms are [U]
  until the live preflight record shows them. The live probes are not built
  here: they belong to the live-build item (#1063; A107 addendum 5 K1, K8
  AC3), and no live run directory reaches a probe today, because the live
  Adapter refuses `live-adapter-unbuilt`.
* offline: no sandbox; host queries and probe results come from the offline
  script (seam.md section 3). It never stands in for the Seatbelt profile
  around a real model: a live run directory refuses it.
"""

import errno
import fcntl
import json
import os
import re
import socket
import stat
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

    def create(self):
        if os.path.lexists(self.root):
            raise CORE.Refused("session-exists")
        dirs = [self.home, self.tmp, self.bin, self.work] + list(self.xdg.values())
        dirs.append(self.claude_config if self.runtime == "claude" else self.codex_home)
        for d in dirs:
            os.makedirs(d, mode=0o700)
        if self.runtime == "codex":
            # The session's own config, runner-written: the file store, no
            # MCP, web search off, no auto-update (A107 D2; keys recalled [U]).
            CORE.write_bytes(os.path.join(self.codex_home, "config.toml"),
                             b'cli_auth_credentials_store = "file"\nweb_search = "disabled"\n'
                             b'check_for_update_on_startup = false\n[mcp_servers]\n', 0o600)
        return self

    def environment(self, live, proxy_port=None, token=None):
        """Built from the allowlist, never inherited (A107 D2 "Identity")."""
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


def _session_file_present(path):
    """Whether a name is at `path`, a link included, without following it. Only "does not exist" (ENOENT,
    ENOTDIR) is absence: a name the runner cannot see, for example behind a parent directory the session made
    unsearchable, counts as present, so the sweep still deletes or names it (#1089 finding 1)."""
    try:
        os.lstat(path)
    except (FileNotFoundError, NotADirectoryError):
        return False
    except OSError:
        return True
    return True


def session_end(session, creds, home, issue, scan, events):
    """E3 at session end, any disposition, a launch that raised included, before capture (A107 addendum 5
    amendment 9 Y1). Sessions receive the store's values.

    Appends to `events`, a list its caller owns, each event as it happens, so the caller can record them when
    this raises too (amendment 10 Z3), and returns it: (file role, code) for the ledger, and (file role, "left",
    absolute path) for a copy that could not be deleted; never a digest or a size. Three steps, each run
    whatever an earlier one did, each failure an event and not an exception:
    1. the session copy (Codex auth.json, Claude .credentials.json) is read and added to `scan`, the scan set of
       the process that ran it (amendment 4 P2), only if it is a regular file (`_read_session_copy`, Z1); a
       link is not read and is `link` (amendment 11 B13); any other type, or a read that fails, is `unread`;
    2. Codex only: a valid login that differs from the store's goes back into the store through copy_back;
       if that fails, the role `codex-auth` gets `copy-back-failed`;
    3. the copy is deleted (`_remove_session_file`, both runtimes); a deletion refused twice is `left`. A
       removal that finds no name means the session had no copy: its role then gets no event (Z2).
    Raises only on an unforeseen fault (Y3 is the caller's).
    """
    start = len(events)
    codex = session.runtime == "codex"
    if codex:
        path, role = os.path.join(session.codex_home, "auth.json"), "codex-auth-session-copy"
    else:
        path, role = os.path.join(session.claude_config, ".credentials.json"), "claude-credentials-file"
    if not _session_file_present(path):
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
        if removed is False:
            # Z2: no name at the path, so there was no copy; step 1 could not know that.
            events[start:] = [event for event in events[start:] if event[0] != role]
        elif _session_file_present(path):
            events.append((role, "left", path))
        else:
            events.append((role, "deleted" if codex else "unexpected-credential-file"))
    return events


# ------------------------------------------------------ live: Seatbelt profile

def seatbelt_profile(session, runtime_install, proxy_port, corpus_roots):
    """Deny by default; the allowed set of A107 D2 "Boundary" [U]."""
    q = lambda p: '"%s"' % CORE.resolved(p).replace("\\", "\\\\").replace('"', '\\"')
    reads = [runtime_install, "/usr/lib", "/usr/share", "/System", "/Library/Apple",
             "/private/etc/ssl", "/private/var/db/timezone", "/dev"] + corpus_roots + [session.root]
    writes = [session.home, session.tmp, session.claude_config, session.codex_home] + list(session.xdg.values())
    lines = ["(version 1)", "(deny default)",
             "(allow process-fork)",
             "(allow process-exec (subpath %s) (subpath %s) (literal \"/bin/sh\") (literal \"/bin/bash\")"
             " (literal \"/bin/zsh\") (subpath \"/usr/bin\") (subpath \"/bin\"))" % (q(runtime_install), q(session.bin)),
             "(deny process-exec (literal \"/usr/bin/git\") (literal \"/usr/bin/ssh\") (literal \"/usr/bin/curl\")"
             " (literal \"/usr/bin/nc\") (literal \"/usr/bin/security\"))",
             "(allow file-read-metadata)",
             "(allow file-read* %s)" % " ".join("(subpath %s)" % q(p) for p in reads if p),
             "(allow file-write* %s)" % " ".join("(subpath %s)" % q(p) for p in writes if p),
             "(allow file-write-data (literal \"/dev/null\") (literal \"/dev/tty\"))",
             "(allow network-outbound (remote ip \"localhost:%d\"))" % proxy_port,
             "(allow mach-lookup (global-name \"com.apple.trustd.agent\") (global-name \"com.apple.system.opendirectoryd.libinfo\"))",
             "(allow sysctl-read)",
             "(allow process-info* (target self))",
             "(allow signal (target self))"]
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


class EgressProxy(object):
    """One runner-owned CONNECT proxy per session, outside every sandbox [U].

    It passes only the listed provider hosts and refuses and logs everything
    else. TLS stays end to end: it never sees a header beyond CONNECT. Its log
    holds host, port and times only (addendum 1 E3).
    """

    def __init__(self, allowed):
        self.allowed = set(allowed)
        self.log = []
        self.server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.server.bind(("127.0.0.1", 0))
        self.server.listen(16)
        self.port = self.server.getsockname()[1]
        self.closed = False
        threading.Thread(target=self._serve, daemon=True).start()

    def _serve(self):
        while not self.closed:
            try:
                client, _ = self.server.accept()
            except OSError:
                return
            threading.Thread(target=self._handle, args=(client,), daemon=True).start()

    def _handle(self, client):
        try:
            head = b""
            while b"\r\n\r\n" not in head and len(head) < 8192:
                chunk = client.recv(1024)
                if not chunk:
                    break
                head += chunk
            first = head.split(b"\r\n", 1)[0].decode("latin-1").split()
            target = first[1] if len(first) == 3 and first[0] == "CONNECT" else ""
            entry = {"target": target, "utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())}
            if target not in self.allowed:
                entry["code"] = "refused"
                self.log.append(entry)
                client.sendall(b"HTTP/1.1 403 Forbidden\r\n\r\n")
                client.close()
                return
            host, port = target.rsplit(":", 1)
            upstream = socket.create_connection((host, int(port)), timeout=30)
            entry["code"] = "passed"
            self.log.append(entry)
            client.sendall(b"HTTP/1.1 200 Connection established\r\n\r\n")
            for a, b in ((client, upstream), (upstream, client)):
                threading.Thread(target=self._pipe, args=(a, b), daemon=True).start()
        except (OSError, ValueError):
            try:
                client.close()
            except OSError:
                pass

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
        self.closed = True
        try:
            self.server.close()
        except OSError:
            pass

    def refusals(self):
        return [{"target": e["target"]} for e in self.log if e.get("code") == "refused"]


# ----------------------------------------------------------- host checks (P12)

def time_machine_excluded(path, offline_host=None):
    if offline_host is not None:
        return offline_host.get("tm_excluded") is True
    import subprocess
    proc = subprocess.run(["tmutil", "isexcluded", path], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    return proc.returncode == 0 and b"[Excluded]" in proc.stdout


def has_acl(path, offline_host=None):
    if offline_host is not None:
        return offline_host.get("acl") is True
    import subprocess
    proc = subprocess.run(["ls", "-led", path], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    lines = proc.stdout.decode("utf-8", "replace").splitlines()
    return proc.returncode != 0 or len(lines) > 1

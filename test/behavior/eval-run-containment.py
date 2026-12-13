"""Shared containment: A107 D1 Module 2, with D2, addendum 1 E1-E7 and addendum 2 G5.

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
STORES = ("real", "rehearsal")
# The parts of the scan set, (store, runtime) (A107 addendum 5 K4, amendment 3 N1).
PARTS = tuple((store, runtime) for store in STORES for runtime in RUNTIMES)
# A codex/superseded/ name as copy_back makes it.
SUPERSEDED_NAME = re.compile(r"[1-9][0-9]*\.json\Z")
ITEMS = ["P%d" % n for n in range(1, 12)] + ["P12" + x for x in "abcdefgh"]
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


def store_path(home, issue, rehearsal=False):
    return os.path.join(home, ".sdg-eval-credentials", "%d%s" % (issue, "-rehearsal" if rehearsal else ""))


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
    if not CORE.credential_value_ok(token) or any(c.isspace() or not (33 <= ord(c) <= 126) for c in token):
        raise StoreError("credential-format")
    return token


def parse_auth(data):
    """A Codex login the reader accepts: its three tokens are strings, and every value the scan set takes
    from it meets the core's length rule (A107 addendum 5 amendment 3 N3, finding 7), so each one is
    scanned."""
    try:
        obj = CORE.strict_json(data)
    except (ValueError, UnicodeError):
        raise StoreError("credential-format")
    tokens = obj.get("tokens") if isinstance(obj, dict) else None
    if not isinstance(tokens, dict) or not all(isinstance(tokens.get(k), str)
                                               for k in ("id_token", "access_token", "refresh_token")):
        raise StoreError("credential-format")
    if not all(CORE.credential_value_ok(value) for value in CORE.auth_token_values(data)):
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


def read_store(home, issue, rehearsal=False):
    """E1/E3 reader. Returns Credentials; per-runtime failures are in .codes."""
    creds = Credentials()
    root = store_path(home, issue, rehearsal)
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


def read_superseded(home, issue, rehearsal, name):
    """The E3 reader for one codex/superseded/ file of a store: None when it reads as a login, else the
    reader's code, `credential-missing`, `credential-mode` or `credential-format` (A107 addendum 5
    amendment 3 N1 (b))."""
    root = store_path(home, issue, rehearsal)
    try:
        _check_dir(os.path.dirname(root))
        _check_dir(root)
        _no_link_below(home, root)
        _check_dir(os.path.join(root, "codex"))
        _check_dir(os.path.join(root, "codex", "superseded"))
        parse_auth(_read_file(os.path.join(root, "codex", "superseded", name)))
    except StoreError as err:
        return err.code
    return None


def probe_logins(folder):
    """The Codex logins under one revocation probe directory: runner-written copies, read without
    following a link (A107 addendum 5 K4)."""
    found = []
    if not folder or os.path.islink(folder) or not os.path.isdir(folder):
        return found
    for parent, _dirs, names in os.walk(folder):
        for name in names:
            path = os.path.join(parent, name)
            if name == "auth.json" and not os.path.islink(path) and os.path.isfile(path):
                try:
                    found.append(CORE.read_bytes(path))
                except OSError:
                    pass
    return found


def scan_set_for(home, issue, scan, probe_dirs=None):
    """The exact-value scan set (E4, A107 addendum 5 K4): every value of both stores, their superseded
    logins, and the Codex logins in each store's revocation probe directory ({store: path}).

    Returns, for each (store, runtime), None when a current value loaded, else the reader's code. A
    current value is the store's own (the Claude token, codex/auth.json) or, for Codex, a probe copy:
    `codex-logout` deletes the store's auth.json, and the copy taken at `revoke prepare` then holds the
    last login. A superseded login is an older one: it is scanned, but it does not stand in for a current
    value that failed to load.
    """
    sources = {}
    for store in STORES:
        creds = read_store(home, issue, store == "rehearsal")
        creds.scan_into(scan)
        for data in creds.superseded:
            scan.add_auth(data)
        probed = False
        for data in probe_logins((probe_dirs or {}).get(store)):
            scan.add_auth(data)
            values = CORE.auth_token_values(data)
            probed = probed or (bool(values) and all(CORE.credential_value_ok(v) for v in values))
        sources[(store, "claude")] = None if creds.claude else creds.codes.get("claude", "credential-missing")
        sources[(store, "codex")] = (None if creds.codex_auth is not None or probed
                                     else creds.codes.get("codex", "credential-missing"))
    return sources


class PartRecord(object):
    """What this run directory's sessions received or produced for each part (store, runtime) since that
    part's last `revoked-shown`, or since the run began (A107 addendum 5 amendment 3 N1, replacing
    addendum 5 K4's seen record).

    Per part: `used` (a session received the part's current value; the E3 reader writes it before the
    launch that uses the value, so a failed write starts no launch), `kept` (the codex/superseded/ names
    this run's copy-backs made) and `lost` (a copy-back failed, so the session's refreshed login is in no
    source). A shown revocation empties the part, after E7 step 4's deletions.

    Runner-internal state, beside the fetch and plan state, not a Seam. It holds store and runtime names,
    superseded file names and flags only: no value, digest, size or encoding (E4). A record that cannot be
    read gives every part `incomplete` and none `revoked`, and is never overwritten.
    """

    SCHEMA = "merge-risk-parts/1"

    def __init__(self, path):
        self.path = path
        self.lock = threading.Lock()  # slot threads record kept and lost

    @staticmethod
    def _empty():
        return {"used": False, "kept": [], "lost": False}

    def read(self):
        """{part: {"used", "kept", "lost"}}, or None when the record cannot be read."""
        if not os.path.lexists(self.path):
            return {part: self._empty() for part in PARTS}
        try:
            value = CORE.read_json(self.path)
        except (OSError, ValueError, UnicodeError):
            return None
        parts = value.get("parts") if isinstance(value, dict) and value.get("schema") == self.SCHEMA else None
        if not isinstance(parts, dict) or set(parts) != {"%s/%s" % part for part in PARTS}:
            return None
        out = {}
        for part in PARTS:
            entry = parts["%s/%s" % part]
            if not (isinstance(entry, dict) and set(entry) == {"used", "kept", "lost"}
                    and type(entry["used"]) is bool and type(entry["lost"]) is bool
                    and isinstance(entry["kept"], list)
                    and all(isinstance(n, str) and SUPERSEDED_NAME.match(n) for n in entry["kept"])):
                return None
            out[part] = {"used": entry["used"], "kept": list(entry["kept"]), "lost": entry["lost"]}
        return out

    def _change(self, part, change, strict=True):
        """Read, change one part's entry, write. A record that cannot be read is left as it is; when
        `strict`, the change then refuses, so the step that needed it does not go on."""
        with self.lock:
            parts = self.read()
            if parts is None:
                if strict:
                    raise CORE.Refused("part-record-unreadable")
                return
            entry = change(dict(parts[part]))
            if entry != parts[part]:
                parts[part] = entry
                CORE.write_json(self.path, {"schema": self.SCHEMA,
                                            "parts": {"%s/%s" % p: parts[p] for p in PARTS}})

    def used(self, store, runtimes):
        for runtime in runtimes:
            self._change((store, runtime), lambda e: dict(e, used=True))

    def kept(self, store, name):
        self._change((store, "codex"),
                     lambda e: dict(e, used=True, kept=e["kept"] + ([] if name in e["kept"] else [name])))

    def lost(self, store):
        self._change((store, "codex"), lambda e: dict(e, used=True, lost=True))

    def shown(self, store, runtime):
        """The part's revocation is shown and its files are deleted: its record starts again."""
        self._change((store, runtime), lambda e: self._empty(), strict=False)

    def states(self, home, issue, sources, shown):
        """N1's states, {part: (state, causes)}.

        `sources` is scan_set_for's {part: None when a current value loads, else the reader's code}, and
        `shown` is {part: True when its revocation record holds revoked-shown}. A part is `incomplete` when
        it is used and (a) no current value loads, (b) a kept file does not read as a login, or (c) a
        copy-back failed; `causes` then lists, in that order, the code that names each. Otherwise it is
        `loaded` when a current value loads, `revoked` when not used, shown and no current value loads, and
        `unused` else. A part used after its revocation is used again, so that revocation no longer counts
        for it; a value that left every source keeps its part incomplete until a revocation of the part is
        shown.
        """
        parts = self.read()
        out = {}
        for part in PARTS:
            store, runtime = part
            if parts is None:
                out[part] = ("incomplete", ["part-record-unreadable"])
                continue
            entry, causes = parts[part], []
            if entry["used"]:
                found = ([sources[part]]
                         + [read_superseded(home, issue, store == "rehearsal", n) for n in entry["kept"]]
                         + (["copy-back-failed"] if entry["lost"] else []))
                for code in found:
                    if code and code not in causes:
                        causes.append(code)
            if causes:
                state = "incomplete"
            elif sources[part] is None:
                state = "loaded"
            elif shown[part]:
                state = "revoked"
            else:
                state = "unused"
            out[part] = (state, causes)
        return out


class RevokeDueMark(object):
    """A credential hit whose revocation is not shown yet (A107 addendum 5 amendment 2 M3.2).

    Runner-internal state, beside the part record. The runner sets it before every `credential-hit`
    it prints, and where the run's writer withholds a file (amendment 3 N3); while it is set, no
    operation that launches a session may start one. A `revoke verify`
    after which every part of the scan set is `revoked` or `unused` clears it. It holds a schema name
    only: no value, digest, size or encoding. A mark whose state cannot be read counts as set, so it can
    only stop a launch, never allow one.
    """

    def __init__(self, path):
        self.path = path

    def is_set(self):
        try:
            os.lstat(self.path)
        except FileNotFoundError:
            return False
        except OSError:
            return True
        return True

    def set(self):
        if not self.is_set():
            CORE.write_json(self.path, {"schema": "merge-risk-revoke-due/1"})

    def clear(self):
        try:
            os.remove(self.path)
        except FileNotFoundError:
            pass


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

    A copy-back never removes the file; only E7 step 4 does, with the empty store (delete_store_files).
    A lock taken on a file that another name has replaced, or that is gone, is given up and taken again on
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


def copy_back(home, issue, data, keep):
    """E3 at session end, Codex, as A107 addendum 5 K8 AC10 states it: an atomic replace inside the
    store's codex/ directory, from the bytes already in memory, under the store lock.

    The new file is written whole (mode 0600, exclusive create, flushed), the current auth.json gets a
    second name in superseded/, and the new file is renamed over auth.json. That name is one above the
    highest one there, and `keep(name)` records it in the part record before it is made (A107 addendum 5
    amendment 3 N1), so a superseded login this run made is never unrecorded. Returns the name, or None
    when a step failed: the store then keeps its previous auth.json, and every name this call made is
    removed.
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
            keep(name)
            previous = os.path.join(sup, name)
            os.link(current, previous)
            made.append(previous)
            os.rename(fresh, current)
            done = name
    except (OSError, CORE.Refused):
        if done is None:
            for path in reversed(made):
                try:
                    os.remove(path)
                except OSError:
                    pass
    return done


def _remove_session_file(path):
    """Delete a credential file a session holds, even if the session made its directory read-only."""
    try:
        os.remove(path)
    except OSError:
        os.chmod(os.path.dirname(path), 0o700)
        os.remove(path)


def session_end(session, creds, home, issue, scan, parts):
    """E3 at session end, any disposition, before capture. Sessions receive the real store's values.

    Returns [(file role, code)] for the ledger; never a digest or a size. A refreshed Codex login goes
    back into the store through copy_back, which records the superseded name in `parts` (the part record);
    if that fails, the role `codex-auth` gets `copy-back-failed` and the part record marks the real Codex
    part lost (A107 addendum 5 amendment 3 N1). The session's own auth.json is deleted in every case.
    """
    events = []
    if session.runtime == "codex":
        path = os.path.join(session.codex_home, "auth.json")
        if os.path.lexists(path):
            try:
                data = None
                if not os.path.islink(path):
                    try:
                        data = CORE.read_bytes(path)
                    except OSError:
                        data = None
                if data is not None:
                    scan.add_auth(data)
                if data is not None and creds.codex_auth is not None and data != creds.codex_auth:
                    try:
                        parse_auth(data)
                        valid = True
                    except StoreError:
                        valid = False
                    if valid:
                        if copy_back(home, issue, data, lambda name: parts.kept("real", name)):
                            creds.codex_auth = data
                            events.append(("codex-auth", "copied-back"))
                            events.append(("codex-auth-previous", "superseded"))
                        else:
                            events.append(("codex-auth", "copy-back-failed"))
                            parts.lost("real")
            finally:
                _remove_session_file(path)
            events.append(("codex-auth-session-copy", "deleted"))
    else:
        path = os.path.join(session.claude_config, ".credentials.json")
        if os.path.lexists(path):
            try:
                scan.add_auth(CORE.read_bytes(path))
            except OSError:
                pass
            os.remove(path)
            events.append(("claude-credentials-file", "unexpected-credential-file"))
    return events


CREDENTIAL_FILE_NAMES = ("auth.json", ".credentials.json")


def delete_credential_files(run_dir, keep=()):
    """E7: every auth.json or .credentials.json still under a session directory.

    `keep` names the revocation probe directories of runtimes whose revocation
    is not shown yet: their copy is what the next `revoke verify` probes with.
    """
    n = 0
    sessions = os.path.join(run_dir, "sessions")
    kept = [CORE.resolved(k) for k in keep]
    for folder, dirs, names in os.walk(sessions):
        if any(CORE.inside(folder, k) for k in kept):
            dirs[:] = []
            continue
        for name in names:
            if name in CREDENTIAL_FILE_NAMES:
                path = os.path.join(folder, name)
                try:
                    os.chmod(path, 0o600)
                except OSError:
                    pass
                os.remove(path)
                n += 1
    return n


def delete_store_files(home, issue, runtime, rehearsal):
    """E7 step 4: that runtime's store files, and the store once it is empty."""
    root = store_path(home, issue, rehearsal)
    counts = {}
    names = (["claude-oauth-token"] if runtime == "claude"
             else ["codex/auth.json", "codex/config.toml"])
    for rel in names:
        path = os.path.join(root, rel)
        if os.path.lexists(path):
            os.remove(path)
            counts[rel.replace("/", "-")] = counts.get(rel.replace("/", "-"), 0) + 1
    if runtime == "codex":
        sup = os.path.join(root, "codex", "superseded")
        if os.path.isdir(sup):
            for name in os.listdir(sup):
                os.remove(os.path.join(sup, name))
                counts["codex-superseded"] = counts.get("codex-superseded", 0) + 1
            os.rmdir(sup)
        codex = os.path.join(root, "codex")
        if os.path.isdir(codex) and not os.listdir(codex):
            os.rmdir(codex)
    lock = os.path.join(root, ".lock")
    if os.path.isdir(root) and os.listdir(root) in ([], [".lock"]):
        if os.path.exists(lock):
            os.remove(lock)
        os.rmdir(root)
        counts["store-directory"] = 1
    return counts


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

def foreign_codex_processes(offline_host=None):
    """P12 (c) under card option (a): a codex process outside this process group.

    A snapshot that lists and kills nothing (MG9)."""
    own = os.getpgrp()
    if offline_host is not None:
        procs = offline_host.get("processes", [])
        return [p for p in procs if p.get("name") == "codex" and p.get("pgid") != own]
    import subprocess
    proc = subprocess.run(["ps", "-A", "-o", "pid=,pgid=,comm="], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    found = []
    for line in proc.stdout.decode("utf-8", "replace").splitlines():
        parts = line.split(None, 2)
        if len(parts) == 3 and os.path.basename(parts[2]) == "codex" and int(parts[1]) != own:
            found.append({"pid": int(parts[0]), "pgid": int(parts[1]), "name": "codex"})
    return found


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

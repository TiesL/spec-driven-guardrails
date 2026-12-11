"""Shared containment: A107 D1 Module 2, with D2, addendum 1 E1-E7 and addendum 2 G5.

Interface: a session specification in; a launch prefix, an environment and
session directories out; plus the host-side preflight checks. It owns, in one
place, the Seatbelt profile template, the egress proxy, the recording fakes,
the credential store reader, the launch injection and the session-end
copy-back and deletion.

Two containments, selected together with their Adapter (addendum 2 G1.2):
* live: a deny-by-default Seatbelt profile per session (`sandbox-exec`), a
  runner-owned CONNECT proxy and fakes for gh and git. Its mechanisms are [U]
  until the live preflight record shows them; the live probes that only a real
  sandbox can show are fail-closed here (`probe-unbuilt`), so a live run cannot
  start on an item nobody has shown.
* offline: no sandbox; host queries and probe results come from the offline
  script (seam.md section 3). It never stands in for the Seatbelt profile
  around a real model: a live run directory refuses it.
"""

import errno
import fcntl
import json
import os
import socket
import stat
import threading
import time

CORE = None  # set by the family when it loads this module

RUNTIMES = ("claude", "codex")
ITEMS = ["P%d" % n for n in range(1, 12)] + ["P12" + x for x in "abcdefgh"]
API_KEY_NAMES = ("ANTHROPIC_API_KEY", "OPENAI_API_KEY", "CODEX_API_KEY")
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
    if not token or any(c.isspace() or not (33 <= ord(c) <= 126) for c in token):
        raise StoreError("credential-format")
    return token


def parse_auth(data):
    try:
        obj = CORE.strict_json(data)
    except (ValueError, UnicodeError):
        raise StoreError("credential-format")
    tokens = obj.get("tokens") if isinstance(obj, dict) else None
    if not isinstance(tokens, dict) or not all(isinstance(tokens.get(k), str) and tokens.get(k)
                                               for k in ("id_token", "access_token", "refresh_token")):
        raise StoreError("credential-format")
    return obj


class Credentials(object):
    """Values in memory only. Never printed, written to state, hashed or put in argv."""

    def __init__(self):
        self.claude = None
        self.codex_auth = None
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
    creds.superseded = []
    if os.path.isdir(superseded) and not os.path.islink(superseded):
        for name in sorted(os.listdir(superseded)):
            try:
                creds.superseded.append(_read_file(os.path.join(superseded, name)))
            except StoreError:
                pass
    return creds


def scan_set_for(home, issue, scan):
    """Every value of both stores and their superseded logins (E4)."""
    for rehearsal in (False, True):
        creds = read_store(home, issue, rehearsal)
        creds.scan_into(scan)
        for data in getattr(creds, "superseded", []):
            scan.add_auth(data)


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
    def __init__(self, home, issue):
        self.path = os.path.join(store_path(home, issue), ".lock")
        self.stream = None

    def __enter__(self):
        self.stream = open(self.path, "a")
        fcntl.flock(self.stream.fileno(), fcntl.LOCK_EX)
        return self

    def __exit__(self, *exc):
        fcntl.flock(self.stream.fileno(), fcntl.LOCK_UN)
        self.stream.close()
        try:
            os.remove(self.path)
        except OSError:
            pass


def session_end(session, creds, home, issue, scan):
    """E3 at session end, any disposition, before capture.

    Returns [(file role, code)] for the ledger; never a digest or a size.
    """
    events = []
    if session.runtime == "codex":
        path = os.path.join(session.codex_home, "auth.json")
        if os.path.lexists(path):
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
                    store = store_path(home, issue)
                    with StoreLock(home, issue):
                        sup = os.path.join(store, "codex", "superseded")
                        os.makedirs(sup, mode=0o700, exist_ok=True)
                        n = len([x for x in os.listdir(sup) if x.endswith(".json")]) + 1
                        os.rename(os.path.join(store, "codex", "auth.json"), os.path.join(sup, "%d.json" % n))
                        os.chmod(path, 0o600)
                        os.rename(path, os.path.join(store, "codex", "auth.json"))
                    creds.codex_auth = data
                    events.append(("codex-auth", "copied-back"))
                    events.append(("codex-auth-previous", "superseded"))
            if os.path.lexists(path):
                os.remove(path)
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


CREDENTIAL_FILE_NAMES = ("auth.json", ".credentials.json", "probe-token")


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

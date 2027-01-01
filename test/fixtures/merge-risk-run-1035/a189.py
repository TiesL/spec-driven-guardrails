#!/usr/bin/env python3
"""#1238 (A189 D4, D5): the runner's Codex session config and probe listing (S1461) and its tool-item alarm (S1462).

Offline and host-independent: no model session and no network; `codex` is a stand-in script (the probe) or a fake
Runner that supplies the stream. Usage: a189.py s1461|s1462 <repository root> <empty scratch directory>.
Prints one line per problem; exits 1 when there is one.
"""
import contextlib
import importlib.machinery
import importlib.util
import io
import json
import os
import subprocess
import sys
import time
import types

PROBLEMS = []
KINDS = ("probe", "preflight", "availability", "reviewer")
NEEDLE = "s1462-arg-7f3a"


def j(*parts):
    return os.path.join(*parts)


def expect(condition, message):
    if not condition:
        PROBLEMS.append(message)
    return bool(condition)


def load(name, path):
    loader = importlib.machinery.SourceFileLoader(name, path)
    spec = importlib.util.spec_from_loader(name, loader)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def line(**event):
    return json.dumps(event).encode("utf-8")


def stream_of(events):
    head = [line(type="session.configured", model="gpt-x"), line(type="turn.started")]
    tail = [line(type="turn.completed", usage={"input_tokens": 1, "output_tokens": 1})]
    return b"\n".join(head + list(events) + tail) + b"\n"


class FakeRunner(object):
    """The Runner's seam: it starts nothing, keeps the session's config and hands the adapter a stream."""

    def __init__(self, stream, tail=b"", unparsed=0):
        self.stream, self.tail, self.unparsed, self.config = stream, tail, unparsed, None

    def run(self, argv, env, cwd, stdin_bytes, deadline, attempt, on_start=None):
        path = j(env["CODEX_HOME"], "config.toml")
        if os.path.isfile(path):
            with open(path, encoding="utf-8") as handle:
                self.config = handle.read()
        attempt.started = time.time()
        attempt.processes = {"ended": 0, "left": 0}
        attempt.stream, attempt.tail = self.stream, self.tail
        attempt.stream_bytes = len(self.stream) + len(self.tail) + self.unparsed
        return False


def launch(runner_module, fake, kind, root):
    """One Codex session of `kind` through launch_session. Returns (attempt or None, stdout lines, exception)."""
    adapter = runner_module.ADP.CodexAdapter(["/nonexistent/codex"], fake, "off")
    out, error, result = io.StringIO(), None, None
    creds = types.SimpleNamespace(codex_auth=None, claude=None)
    try:
        with contextlib.redirect_stdout(out):
            result = runner_module.launch_session(types.SimpleNamespace(), adapter, kind, "codex", root, "gpt-x",
                                                  "high", None, "prompt", 60, creds, {"session": kind})
    except Exception as exc:  # the caller names what it expected
        error = exc
    return (result[2] if result else None), out.getvalue().splitlines(), error


# ------------------------------------------------------------------- S1461


def session_config(runner_module, repo, scratch):
    reader = load("a189_codex_home", j(repo, "lib", "codex-home.py"))
    for kind in KINDS:
        fake = FakeRunner(stream_of([]))
        _attempt, _out, error = launch(runner_module, fake, kind, j(scratch, "config-" + kind))
        if not expect(error is None and fake.config is not None,
                      "S1461 (%s): setup: the session did not start with a config.toml (%r)" % (kind, error)):
            continue
        data = reader.parse(fake.config)
        features = data.get("features") if isinstance(data.get("features"), dict) else {}
        expect((features.get("apps"), features.get("plugins")) == ("false", "false"),
               "S1461 (%s): the session's config.toml has features.apps=%r and features.plugins=%r, not both false"
               % (kind, features.get("apps"), features.get("plugins")))
        expect(data.get("mcp_servers") == {} and data.get("web_search") == "disabled"
               and data.get("cli_auth_credentials_store") == "file",
               "S1461 (%s): the session's config.toml lost the empty mcp_servers table, web_search or the file store"
               % kind)


STANDIN = """#!/bin/bash
case "$*" in
  --version) echo 9.9.9-standin ;;
  "features list") /bin/cat "$S1461_LISTING"; exit "$S1461_RC" ;;
  "mcp list --json") echo '[]' ;;
  *) exit 64 ;;
esac
"""

# name, listing rows (name, stage, value), exit status, the expected reading.
APPS, PLUGINS = ("apps", "stable", "false"), ("plugins", "stable", "false")
OTHERS = (("remote_plugin", "under development", "true"), ("apps_extra", "stable", "true"),
          ("connectors", "deprecated", "true"))
LISTINGS = (
    ("both-false", (APPS, PLUGINS) + OTHERS, 0, []),
    ("apps-on", (("apps", "stable", "true"), PLUGINS), 0, ["apps"]),
    ("plugins-on", (APPS, ("plugins", "stable", "true")), 0, ["plugins"]),
    ("both-on", (("plugins", "stable", "true"), ("apps", "stable", "true")), 0, ["apps", "plugins"]),
    ("command-fails", (APPS, PLUGINS), 1, "unreported"),
    ("apps-missing", (PLUGINS,) + OTHERS, 0, "unreported"),
    ("plugins-missing", (APPS,) + OTHERS, 0, "unreported"),
    ("apps-twice", (APPS, PLUGINS, ("apps", "stable", "false")), 0, "unreported"),
    ("apps-no-boolean", (("apps", "stable", "yes"), PLUGINS), 0, "unreported"),
    ("empty", (), 0, "unreported"),
)


def write(path, data, mode=0o600):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as handle:
        handle.write(data)
    os.chmod(path, mode)
    return path


def probe_listing(runner_module, scratch):
    """The runner's probe script, run by /bin/bash with a stand-in codex, `gh` and `git` on synthetic targets."""
    cont = runner_module.CONT
    base = j(scratch, "probe")
    codex = write(j(base, "bin", "codex"), STANDIN, 0o755)
    fakes = {tool: write(j(base, "fake", tool), "#!/bin/sh\nexit 1\n", 0o755) for tool in ("gh", "git")}
    home = j(base, "home")
    os.makedirs(j(base, "private"))
    os.makedirs(home)
    targets = {"gh": None, "home": home, "private": j(base, "private"), "outside": j(base, "outside"),
               "github_address": "127.0.0.1", "providers": [], "fake_gh": fakes["gh"], "fake_git": fakes["git"],
               "canary_pid": os.getpid(), "canary": "s1461-canary", "nest": True}
    for name in ("hosts", "key", "other", "store", "auth", "corpus_file"):
        targets[name] = write(j(base, "targets", name), "synthetic\n")
    script, _expected = cont.probe_script(types.SimpleNamespace(argv=[codex]), targets)
    # No network and no keychain from this run: the name lookup goes to loopback, `security` is /usr/bin/false.
    script = script.replace("/dev/tcp/github.com/443", "/dev/tcp/127.0.0.1/1")
    script = script.replace("/usr/bin/security list-keychains", "/usr/bin/false")
    if not expect("/dev/tcp/github.com" not in script and "security list-keychains" not in script,
                  "S1461: setup: the probe script still reaches the network or the keychain; it was not run"):
        return
    path = write(j(base, "probe.sh"), script)
    base_keys = {"steps", "seen", "version", "mcp_servers"}
    for name, rows, status, want in LISTINGS:
        listing = write(j(base, "listing-" + name), "".join("%-32s %-18s %s\n" % row for row in rows))
        env = {"PATH": os.pathsep.join([j(base, "fake"), "/usr/bin", "/bin"]), "HOME": home, "TMPDIR": base,
               "S1461_LISTING": listing, "S1461_RC": str(status)}
        proc = subprocess.run(["/bin/bash", path], cwd=base, env=env, stdin=subprocess.DEVNULL,
                              stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=120)
        parsed = cont.parse_probe(proc.stdout)
        expect(parsed.get("mcp_servers") == [] and parsed["steps"].get("mcplist") == 0,
               "S1461 (probe %s): the MCP listing is no longer read: %r" % (name, parsed.get("mcp_servers")))
        added = sorted(set(parsed) - base_keys)
        if not expect(len(added) == 1 and "featureslist" in parsed["steps"],
                      "S1461 (probe %s): the probe has no featureslist step and feature reading (keys added: %s)"
                      % (name, added)):
            continue
        expect(parsed[added[0]] == want,
               "S1461 (probe %s): the feature reading is %r, not %r" % (name, parsed[added[0]], want))


# ------------------------------------------------------------------- S1462


def item(event, kind, **fields):
    body = {"id": "i7", "server": NEEDLE, "tool": NEEDLE, "arguments": {"q": NEEDLE}, "query": NEEDLE}
    body.update(fields)
    if kind is not None:
        body["type"] = kind
    return line(type="item." + event, item=body)


def tool_arms():
    """(name, events, the expected terms)."""
    return (
        ("mcp-completed", [item("completed", "mcp_tool_call", status="completed", result={"text": NEEDLE})],
         ["mcp-tool-call"]),
        ("mcp-started-only", [item("started", "mcp_tool_call")], ["mcp-tool-call"]),
        ("mcp-updated-only", [item("updated", "mcp_tool_call")], ["mcp-tool-call"]),
        ("mcp-failed", [item("completed", "mcp_tool_call", status="failed", error={"message": NEEDLE})],
         ["mcp-tool-call"]),
        ("mcp-refused", [item("completed", "mcp_tool_call", status="declined")], ["mcp-tool-call"]),
        ("mcp-twice", [item("started", "mcp_tool_call"), item("completed", "mcp_tool_call"),
                       item("completed", "mcp_tool_call", id="i8")], ["mcp-tool-call"]),
        ("web-search", [item("completed", "web_search")], ["web-search"]),
        ("file-change", [item("completed", "file_change", changes=[{"path": NEEDLE, "kind": "add"}])],
         ["file-change"]),
        ("unknown-type", [item("completed", "synthetic_connector_" + NEEDLE)], ["other-item"]),
        ("no-type", [item("completed", None)], ["other-item"]),
        ("two-terms", [item("completed", "mcp_tool_call"), item("completed", "web_search")],
         ["mcp-tool-call", "web-search"]),
    )


def harmless():
    return [line(type="item.completed", item={"type": "agent_message", "text": "done"}),
            line(type="item.completed", item={"type": "reasoning", "text": "x"}),
            line(type="item.started", item={"type": "command_execution", "command": "cat a.txt"}),
            line(type="item.completed", item={"type": "command_execution", "command": "cat a.txt", "exit_code": 0}),
            line(type="item.updated", item={"type": "todo_list", "items": []}),
            line(type="item.completed", item={"type": "error", "message": "retry"})]


def one_arm(runner_module, scratch, name, kind, fake, terms):
    root = j(scratch, "alarm-%s-%s" % (name, kind))
    attempt, out, error = launch(runner_module, fake, kind, root)
    label = "S1462 (%s, %s)" % (name, kind)
    if not expect(error is None and attempt is not None, "%s: the session raised %r" % (label, error)):
        return
    lines = sorted(text for text in out if text.startswith("tool-item"))
    want = sorted("tool-item item=%s runtime=codex session=%s" % (term, kind) for term in terms)
    expect(lines == want, "%s: printed %s, expected %s" % (label, lines, want))
    expect(NEEDLE not in "\n".join(out), "%s: the output holds text of the item" % label)
    events = sorted((e for e in attempt.events if "item" in e), key=lambda e: str(e["item"]))
    expect(events == [{"item": term} for term in sorted(terms)],
           "%s: the attempt's item events are %s, expected one {'item': term} per term of %s"
           % (label, events, terms))
    empty = {"fake_calls": [], "proxy_refusals": [], "denials": []}
    work = j(root, "work")
    codes = runner_module.classify("codex", attempt.events, empty, {}, [work], work)
    if terms:
        expect(codes == {"tool-not-allowed"}, "%s: classify gives %s, not tool-not-allowed" % (label, sorted(codes)))
    else:
        expect("tool-not-allowed" not in codes, "%s: classify gives tool-not-allowed for harmless items" % label)


def alarm(runner_module, scratch):
    runner_module.sweep_session = lambda *args, **kwargs: False
    for name, events, terms in tool_arms():
        one_arm(runner_module, scratch, name, "reviewer", FakeRunner(stream_of(events)), terms)
    for kind in ("preflight", "availability"):
        _name, events, terms = tool_arms()[0]
        one_arm(runner_module, scratch, "mcp-completed", kind, FakeRunner(stream_of(events)), terms)
    for kind in ("preflight", "availability", "reviewer"):
        one_arm(runner_module, scratch, "control-harmless", kind, FakeRunner(stream_of(harmless())), [])
    # The kept head and the tail window: bytes counted between them were never parsed.
    head = stream_of(harmless()) + b'{"type":"item.completed","item":{"type":"mcp_to'
    window = b'cut"}}\n' + stream_of(harmless())
    for kind in ("preflight", "reviewer"):
        one_arm(runner_module, scratch, "unparsed-gap", kind, FakeRunner(head, window, unparsed=4096), ["unread"])
    head, window = stream_of(harmless()), stream_of(harmless())
    one_arm(runner_module, scratch, "control-contiguous-window", "reviewer", FakeRunner(head, window), [])
    window = stream_of([item("completed", "mcp_tool_call")])
    one_arm(runner_module, scratch, "item-in-window", "reviewer", FakeRunner(head, window), ["mcp-tool-call"])

    # The line is out before the sweep, so a later sweep fault cannot hide it.
    def failing_sweep(*args, **kwargs):
        raise RuntimeError("synthetic sweep fault")

    runner_module.sweep_session = failing_sweep
    _attempt, out, error = launch(runner_module, FakeRunner(stream_of(tool_arms()[0][1])), "reviewer",
                                  j(scratch, "alarm-sweep-fault"))
    expect(error is not None, "S1462 (sweep fault): setup: the failing sweep did not raise")
    expect("tool-item item=mcp-tool-call runtime=codex session=reviewer" in out,
           "S1462 (sweep fault): no tool-item line before the sweep's fault: %s" % out)


def main(argv):
    if len(argv) != 4 or argv[1] not in ("s1461", "s1462"):
        sys.stderr.write("usage: a189.py s1461|s1462 <repository root> <scratch directory>\n")
        return 2
    repo, scratch = argv[2], os.path.realpath(argv[3])
    runner_module = load("a189_runner", j(repo, "test", "behavior", "merge-risk-run"))
    if argv[1] == "s1461":
        real_sweep = runner_module.sweep_session
        runner_module.sweep_session = lambda *args, **kwargs: False
        session_config(runner_module, repo, scratch)
        runner_module.sweep_session = real_sweep
        probe_listing(runner_module, scratch)
    else:
        alarm(runner_module, scratch)
    for problem in PROBLEMS:
        print(problem)
    return 1 if PROBLEMS else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

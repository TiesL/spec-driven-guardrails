"""The offline Adapter's session process (seam.md section 3, A107 D1 Module 3).

A real child process in the runner's process group, so deadlines, stops and
process-group checks act on it as on a runtime. It reads its plan from stdin
(never from a file), and replays it: optional sleep, files the runtime would
write (a Claude credentials file, a refreshed Codex login), stderr text, and an
event stream on stdout in the offline stream format:

    {"type": "model", "model": M, "effort": E}
    {"type": "tool", "tool": T, "input": {...}} | {"type": "command", "command": C}
    {"type": "usage", "input_tokens": n, "output_tokens": n}
    {"type": "pad", "text": "x..."}           (stream_bytes, #1096)
    <each stream_lines text, as given>         (#1096)
    {"type": "error", "error": "transport"}
    {"type": "final", "text": TEXT}

It executes no event: events are records only. For #1096 (A107 addendum 5
amendment 11 B5) it can also ignore SIGTERM and start a descendant that keeps
its stdout and stderr open (seam.md section 3 `descendant`, `ignore_term`).
"""

import json
import os
import signal
import sys
import time

PAD_LINE = 65536


def descendant(spec):
    """Start the descendant (seam.md section 3 `descendant`): the session's own child, or with `double` a grandchild
    through a child that exits at once. It keeps stdout and stderr, never calls setsid or setpgid, writes its record
    under a temporary name and renames it, and sleeps. The session goes on once that record exists."""
    ready_r, ready_w = os.pipe()
    pid = os.fork()
    if pid == 0:
        os.close(ready_r)
        if spec.get("fork") == "double" and os.fork() != 0:
            os._exit(0)
        me = os.getpid()
        path = os.path.join(spec["record_dir"], "descendant-%d.json" % me)
        with open(path + ".tmp", "w") as stream:
            json.dump({"pid": me, "pgid": os.getpgrp(), "home": os.environ.get("HOME"),
                       "term_ignored": signal.getsignal(signal.SIGTERM) == signal.SIG_IGN}, stream, sort_keys=True)
        os.rename(path + ".tmp", path)
        os.write(ready_w, b"1")
        os.close(ready_w)
        time.sleep(float(spec.get("seconds", 0)))
        os._exit(0)
    os.close(ready_w)
    if spec.get("fork") == "double":
        os.waitpid(pid, 0)
    os.read(ready_r, 1)
    os.close(ready_r)


def main():
    plan = json.loads(sys.stdin.buffer.read().decode("utf-8"))
    if plan.get("ignore_term"):
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
    out = sys.stdout.buffer
    written = [0]

    def put(text):
        data = text.encode("utf-8") + b"\n"
        out.write(data)
        written[0] += len(data)

    if plan.get("model"):
        put(json.dumps({"type": "model", "model": plan["model"], "effort": plan.get("effort")}))
        out.flush()
    if isinstance(plan.get("descendant"), dict):
        sys.stderr.flush()
        descendant(plan["descendant"])
    if plan.get("sleep"):
        time.sleep(float(plan["sleep"]))
    for rel, text in plan.get("write_files", []):
        path = os.path.join(os.environ.get(rel.split("/", 1)[0], "/nonexistent"), rel.split("/", 1)[1])
        with open(path, "w") as stream:
            stream.write(text)
        os.chmod(path, 0o600)
    if plan.get("stderr"):
        sys.stderr.write(plan["stderr"])
        sys.stderr.flush()
    for event in plan.get("events", []):
        if "command" in event:
            put(json.dumps({"type": "command", "command": event["command"]}))
        else:
            put(json.dumps({"type": "tool", "tool": event.get("tool"), "input": event.get("input", {})}))
    put(json.dumps({"type": "usage", "input_tokens": int(plan.get("input_tokens", 0)),
                    "output_tokens": int(plan.get("output_tokens", 0))}))
    target = int(plan.get("stream_bytes") or 0)
    while written[0] < target:
        size = min(PAD_LINE, max(target - written[0], len('{"type": "pad", "text": ""}') + 2))
        put(json.dumps({"type": "pad", "text": "x" * (size - len('{"type": "pad", "text": ""}') - 1)}))
    for text in plan.get("stream_lines", []):
        put(text)
    if plan.get("transport_zero"):
        put(json.dumps({"type": "error", "error": "transport"}))
        out.flush()
        return 1
    if plan.get("final") is not None:
        put(json.dumps({"type": "final", "text": plan["final"]}))
    out.flush()
    return 3 if plan.get("crash") else 0


if __name__ == "__main__":
    sys.exit(main())

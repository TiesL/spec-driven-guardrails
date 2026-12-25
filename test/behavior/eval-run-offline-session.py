"""The offline Adapter's session process (seam.md section 3, A107 D1 Module 3).

A real child process in the runner's process group, so deadlines, stops and
process-group checks act on it as on a runtime. It reads its plan from stdin
(never from a file), and replays it: optional sleep, files the runtime would
write (a Claude credentials file, a refreshed Codex login), stderr text, and an
event stream on stdout in the offline stream format:

    {"type": "model", "model": M, "effort": E}
    {"type": "tool", "tool": T, "input": {...}} | {"type": "command", "command": C}
    {"type": "usage", "input_tokens": n, "cache_write_tokens": n, "cache_read_tokens": n, "output_tokens": n}
    {"type": "pad", "text": "x..."}           (stream_bytes, #1096)
    <each stream_lines text, as given>         (#1096)
    {"type": "error", "error": "transport"}
    {"type": "final", "text": TEXT}

It executes no event: events are records only. For #1096 (A107 addendum 5
amendment 11 B5) it can also ignore SIGTERM and start a descendant that keeps
its stdout and stderr open (seam.md section 3 `descendant`, `ignore_term`).
For #1123 (A125 D4) a `double` descendant stays in its session's process tree until
its record exists, a descendant that ended before its record existed makes the
session write one stderr line and exit 4, and `descendant.hold_file` holds the
descendant before its rename (seam.md section 3 `descendant.hold_file`).
For #1105 (A116 D2) the descendant record can carry a `tag`, a session can wait,
bounded, for another session's tagged record before it goes on, and a session
can start late (seam.md section 3 `descendant.tag`, `await_descendant`,
`start_delay_seconds`). A session that waited leaves a wait record with the wait's
outcome (A116 D2 key 4).
"""

import json
import os
import select
import signal
import sys
import time

PAD_LINE = 65536
AWAIT_POLL = 0.05


def descendant(spec):
    """Start the descendant (seam.md section 3 `descendant`): the session's own child, or with `double` a grandchild
    through a child C that stays until the grandchild's record is final or the grandchild is gone, so until then the
    grandchild is a descendant of its session in the process table (A125 D4 item 1). The descendant keeps stdout and
    stderr, never calls setsid or setpgid, writes its record under a temporary name, optionally waits for
    `hold_file` to exist (at most 30 s, polling every 10 ms; a fault injection, A125 D4 item 3), renames the record,
    writes a readiness byte and sleeps. The session goes on once that record exists. If its read of the readiness
    byte reaches end of file, the descendant ended before its record existed: the session writes one stderr line,
    `descendant: ended before its record existed (fork <single|double>)`, and exits with status 4 and no final
    event (A125 D4 item 2). Nothing waits or retries."""
    ready_r, ready_w = os.pipe()
    double = spec.get("fork") == "double"
    pid = os.fork()
    if pid == 0:
        if double:
            if os.fork() != 0:
                # C keeps the read end and closes its copy of the write end (else end of file would never come
                # if G died). It waits without consuming until the read end is readable (the byte, or end of
                # file) and then exits. The session reads its byte only after waitpid of C.
                os.close(ready_w)
                select.select([ready_r], [], [])
                os._exit(0)
            # G closes the read end it inherited and keeps the write end.
            os.close(ready_r)
        else:
            os.close(ready_r)
        me = os.getpid()
        path = os.path.join(spec["record_dir"], "descendant-%d.json" % me)
        record = {"pid": me, "pgid": os.getpgrp(), "home": os.environ.get("HOME"),
                  "term_ignored": signal.getsignal(signal.SIGTERM) == signal.SIG_IGN}
        if "tag" in spec:
            record["tag"] = spec["tag"]
        with open(path + ".tmp", "w") as stream:
            json.dump(record, stream, sort_keys=True)
        hold = spec.get("hold_file")
        if hold:
            until = time.monotonic() + 30
            while not os.path.exists(hold) and time.monotonic() < until:
                time.sleep(0.01)
        os.rename(path + ".tmp", path)
        os.write(ready_w, b"1")
        os.close(ready_w)
        time.sleep(float(spec.get("seconds", 0)))
        os._exit(0)
    os.close(ready_w)
    if double:
        os.waitpid(pid, 0)
    got = os.read(ready_r, 1)
    os.close(ready_r)
    if not got:
        sys.stderr.write("descendant: ended before its record existed (fork %s)\n" % ("double" if double else "single"))
        sys.stderr.flush()
        sys.exit(4)


def tagged_record(folder, tag):
    """Whether `folder` holds a final descendant record (`descendant-<pid>.json`, never a temporary name) whose
    `tag` is `tag`."""
    try:
        names = os.listdir(folder)
    except OSError:
        return False
    for name in names:
        if not (name.startswith("descendant-") and name.endswith(".json")):
            continue
        try:
            with open(os.path.join(folder, name)) as stream:
                record = json.load(stream)
        except (OSError, ValueError):
            continue
        if isinstance(record, dict) and record.get("tag") == tag:
            return True
    return False


def await_descendant(spec):
    """seam.md section 3 `await_descendant` (A116 D2): poll the record directory, every 50 ms at most, for a
    descendant record tagged `tag`. A match requires a poll begun and completed strictly before the monotonic
    deadline, `seconds` after the start; expiry takes precedence over a matching candidate. The session goes on
    either way, after writing its wait record `await-<pid>.json` there (temporary name, then renamed). The outcome
    is terminal before record publication, even if publication finishes after the deadline."""
    start = time.monotonic()
    end = start + float(spec.get("seconds", 0))
    matched = False
    while True:
        if time.monotonic() >= end:
            break
        candidate = tagged_record(spec["record_dir"], spec.get("tag"))
        now = time.monotonic()
        if now >= end:
            break
        if candidate:
            matched = True
            break
        time.sleep(min(AWAIT_POLL, end - now))
    me = os.getpid()
    path = os.path.join(spec["record_dir"], "await-%d.json" % me)
    record = {"pid": me, "home": os.environ.get("HOME"), "tag": spec.get("tag"), "matched": matched,
              "waited_ms": int((time.monotonic() - start) * 1000)}
    with open(path + ".tmp", "w") as stream:
        json.dump(record, stream, sort_keys=True)
    os.rename(path + ".tmp", path)


def main():
    plan = json.loads(sys.stdin.buffer.read().decode("utf-8"))
    if plan.get("start_delay_seconds"):
        time.sleep(float(plan["start_delay_seconds"]))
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
    if isinstance(plan.get("await_descendant"), dict):
        await_descendant(plan["await_descendant"])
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
    usage = plan.get("usage") or {}
    put(json.dumps(dict({key: int(usage.get(key, 0)) for key in ("input_tokens", "cache_write_tokens",
                                                                 "cache_read_tokens", "output_tokens")},
                        type="usage")))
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

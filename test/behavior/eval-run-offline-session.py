"""The offline Adapter's session process (seam.md section 3, A107 D1 Module 3).

A real child process in the runner's process group, so deadlines, stops and
process-group checks act on it as on a runtime. It reads its plan from stdin
(never from a file), and replays it: optional sleep, files the runtime would
write (a Claude credentials file, a refreshed Codex login), stderr text, and an
event stream on stdout in the offline stream format:

    {"type": "model", "model": M, "effort": E}
    {"type": "tool", "tool": T, "input": {...}} | {"type": "command", "command": C}
    {"type": "usage", "input_tokens": n, "output_tokens": n}
    {"type": "error", "error": "transport"}
    {"type": "final", "text": TEXT}

It executes no event: events are records only.
"""

import json
import os
import sys
import time


def main():
    plan = json.loads(sys.stdin.buffer.read().decode("utf-8"))
    out = sys.stdout
    if plan.get("model"):
        out.write(json.dumps({"type": "model", "model": plan["model"], "effort": plan.get("effort")}) + "\n")
        out.flush()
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
            out.write(json.dumps({"type": "command", "command": event["command"]}) + "\n")
        else:
            out.write(json.dumps({"type": "tool", "tool": event.get("tool"), "input": event.get("input", {})}) + "\n")
    out.write(json.dumps({"type": "usage", "input_tokens": int(plan.get("input_tokens", 0)),
                          "output_tokens": int(plan.get("output_tokens", 0))}) + "\n")
    if plan.get("transport_zero"):
        out.write(json.dumps({"type": "error", "error": "transport"}) + "\n")
        out.flush()
        return 1
    if plan.get("final") is not None:
        out.write(json.dumps({"type": "final", "text": plan["final"]}) + "\n")
    out.flush()
    return 3 if plan.get("crash") else 0


if __name__ == "__main__":
    sys.exit(main())

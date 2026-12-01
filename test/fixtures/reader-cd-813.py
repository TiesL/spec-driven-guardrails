#!/usr/bin/env python3
"""Reads hooks/read-command.py's stream for S820-S823 (#813, A79).

Usage:
    reader-cd-813.py <reader> segments <cwd|-> <command>
    reader-cd-813.py <reader> stream <cwd|-> <command>
    reader-cd-813.py <reader> json <cwd|-> <command>

`-` as cwd leaves the "cwd" key out of the hook input. HOME and CDPATH reach
the reader from this process's environment unchanged; the reader runs in this
process's working directory.

segments: one line per non-empty segment, "<state>\t<tokens joined by a space>",
where <state> is "c:<path>" or "u:<reason>": the last c/u record seen before
the segment's first token. Before any printing, the stream's structure is
checked against the A79 grammar; a violation prints "STRUCTURE: <why>" and
exits 3:
  - the first record is a c record;
  - a later c or u record follows an e record (never inside a segment) and is
    not followed directly by another c or u record;
  - a u reason is one word from A79's fixed set (never command text).
stream: the raw stream, base64 on one line (the S823 byte-identity seam).
json: after the same structure check, one JSON line: a list of
[<state>, [<token>, ...]] per non-empty segment (tokens may hold a newline;
S830-S831, #813 round 1).
Reader exit status other than 0 prints "READER-EXIT <n>" and exits 4.
"""

import base64
import json
import subprocess
import sys

REASONS = {
    "expansion", "oldpwd", "home", "cdpath", "arguments", "subshell",
    "compound", "pipeline", "conditional", "operator", "unrecognized",
}


def run_reader(reader, cwd, command):
    data = {"hook_event_name": "PreToolUse", "tool_name": "Bash",
            "tool_input": {"command": command}}
    if cwd != "-":
        data["cwd"] = cwd
    proc = subprocess.run([sys.executable, reader], input=json.dumps(data).encode(),
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    return proc.returncode, proc.stdout


def main():
    reader, mode, cwd, command = sys.argv[1:5]
    status, raw = run_reader(reader, cwd, command)
    if status != 0:
        print(f"READER-EXIT {status}")
        return 4
    if mode == "stream":
        print(base64.b64encode(raw).decode())
        return 0

    records = raw.split(b"\0")
    if records and records[-1] == b"":
        records.pop()
    records = [r.decode("utf-8", "surrogateescape") for r in records]
    if not records or records[0][:1] != "c":
        print("STRUCTURE: the first record is not a c record")
        return 3
    for i, rec in enumerate(records[1:], start=1):
        kind = rec[:1]
        if kind not in ("c", "u", "t", "e"):
            print(f"STRUCTURE: unknown record type {kind!r}")
            return 3
        if kind in ("c", "u"):
            if records[i - 1] != "e":
                print(f"STRUCTURE: {kind} record at {i} does not follow an e record")
                return 3
            if i + 1 < len(records) and records[i + 1][:1] in ("c", "u"):
                print(f"STRUCTURE: two directory records in a row at {i}")
                return 3
        if kind == "u" and rec[1:] not in REASONS:
            print(f"STRUCTURE: u reason {rec[1:]!r} is not in the fixed set")
            return 3

    state = "c:" + records[0][1:]
    tokens = []
    seg_state = None
    out = []
    segments = []
    for rec in records[1:]:
        kind, value = rec[:1], rec[1:]
        if kind in ("c", "u"):
            state = f"{kind}:{value}"
        elif kind == "t":
            if not tokens:
                seg_state = state
            tokens.append(value)
        elif kind == "e":
            if tokens:
                out.append(f"{seg_state}\t{' '.join(tokens)}")
                segments.append([seg_state, tokens])
            tokens = []
    if tokens:
        out.append(f"{seg_state}\t{' '.join(tokens)}")
        segments.append([seg_state, tokens])
    if mode == "json":
        print(json.dumps(segments))
        return 0
    for line in out:
        print(line)
    return 0


if __name__ == "__main__":
    sys.exit(main())

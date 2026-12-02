#!/usr/bin/env bash
# S823 — a command with no cd/pushd/popd word and no operator run streams byte-identically to the reader before #813 (#813 AC1; A79 seam 2)
# Covers: F7
#
# Architect A79 D2: a command with none of the byte-identity exceptions (a
# cd/pushd/popd/chdir word, bare or glued; an operator run; a backslash-newline
# outside single quotes; an unquoted # inside a word or before a newline; an
# unquoted & next to < or >) streams byte-identical to bf76079. Q-c (accepted
# 2026-12-01, #813 AC7) adds redirection words to the exceptions. The golden
# streams in test/fixtures/reader-813-golden.jsonl were recorded once from the
# reader at release/799 bf76079 over the S11-S14, S50 and S306/S308 guard
# commands plus quoting, comment-to-end, ;;, |&, & and single-newline forms,
# each with and without a cwd key. They are data, not a diff against a commit:
# do not re-record them from a changed reader. The two heredoc rows carry a
# redirection word (<<'EOF'), so Q-c moved them out of the byte-identical
# corpus into the heredoc check below (2 rows fewer: 102).
# Kill table:
#   always-record   a c record emitted for every segment             -> most rows
#   first-c-moved   the first c record rewritten (e.g. to getcwd)    -> the no-cwd rows
#   sep-changed     ;; |& & or a lone newline no longer one e        -> those rows
#   heredoc-read    heredoc body judged as commands                  -> heredoc check

# Command texts are literal on purpose: the reader and the guard read them, no shell expands them.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT
unset CDPATH

golden="$TEST_REPO_ROOT/test/fixtures/reader-813-golden.jsonl"
[ -r "$golden" ] || { fail "S823 — golden corpus is missing"; test_done; }

result="$(python3 -I - "$TEST_REPO_ROOT/hooks/read-command.py" "$golden" <<'PY'
import base64, json, re, subprocess, sys
reader, golden = sys.argv[1:3]
rows = [json.loads(line) for line in open(golden, encoding="utf-8") if line.strip()]
bad = 0
for row in rows:
    command = row["command"]
    # The corpus itself must stay inside the claim: no directory word (bare or
    # glued), no backslash-newline, no # inside a word or before a newline, no
    # redirection word (Q-c) and no & next to < or >.
    if (re.search(r"(^|[\s;|&({])(cd|pushd|popd|chdir)([^A-Za-z0-9_.-]|$)", command)
            or "\\\n" in command or re.search(r"[^\s]#|#[^\n]*\n", command)
            or re.search(r"[<>]", command)):
        print(f"CORPUS row outside the claim: {command!r}")
        bad += 1
        continue
    data = {"hook_event_name": "PreToolUse", "tool_name": "Bash", "tool_input": {"command": command}}
    if row["cwd"] is not None:
        data["cwd"] = row["cwd"]
    proc = subprocess.run([sys.executable, reader], input=json.dumps(data).encode(),
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    want = base64.b64decode(row["stream"])
    if proc.returncode != row["status"] or proc.stdout != want:
        print(f"DIFF cwd={row['cwd']!r} command={command!r} exit={proc.returncode}")
        print(f"  want {want!r}")
        print(f"  got  {proc.stdout!r}")
        bad += 1
print(f"rows={len(rows)} bad={bad}")
PY
)"
case "$result" in
  *"rows=102 bad=0") ;;
  *) fail "S823 — reader stream differs from the recorded bf76079 stream:
$result" ;;
esac

# Heredoc check (the two rows Q-c moved out of the corpus): the body is data,
# never a segment; the line after the terminator is its own segment. Whether
# the <<'EOF' redirection word stays in the stream (L3) or is dropped (Q-c) is
# not pinned here.
heredoc="$(python3 -I - "$TEST_REPO_ROOT/hooks/read-command.py" <<'PY'
import json, subprocess, sys
reader = sys.argv[1]
command = "git commit -F - <<'EOF'\ngit push origin main\nEOF\ngit status"
for cwd in ("/repo", None):
    data = {"hook_event_name": "PreToolUse", "tool_name": "Bash", "tool_input": {"command": command}}
    if cwd is not None:
        data["cwd"] = cwd
    proc = subprocess.run([sys.executable, reader], input=json.dumps(data).encode(),
                          stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    records = proc.stdout.split(b"\0")[:-1]
    segments, words = [], []
    for record in records[1:]:
        if record[:1] == b"t":
            words.append(record[1:].decode())
        elif record[:1] == b"e":
            if words:
                segments.append(words)
            words = []
        else:
            print(f"cwd={cwd!r}: unexpected record {record!r}")
    if words:
        segments.append(words)
    ok = (proc.returncode == 0 and records[:1] == [b"c" + (cwd or "").encode()]
          and len(segments) == 2 and segments[0][:4] == ["git", "commit", "-F", "-"]
          and all(not w.startswith("git") and w not in ("push", "origin", "main") for w in segments[0][4:])
          and segments[1] == ["git", "status"])
    print(f"cwd={cwd!r} ok={ok} exit={proc.returncode} segments={segments!r}")
PY
)"
case "$heredoc" in
  *"ok=False"*|*unexpected*|"") fail "S823 — heredoc body judged or the following line lost:
$heredoc" ;;
esac

test_done

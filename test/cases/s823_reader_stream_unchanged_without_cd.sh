#!/usr/bin/env bash
# S823 — a command with no cd/pushd/popd word and no operator run streams byte-identically to the reader before #813 (#813 AC1; A79 seam 2)
# Covers: F7
#
# Architect A79: "A command with no cd/pushd/popd word and no operator run
# therefore produces a byte-identical stream". The golden streams in
# test/fixtures/reader-813-golden.jsonl were recorded once from the reader at
# release/799 bf76079 (hooks/read-command.py unchanged up to the #813 Test
# head) over the S11-S14, S50 and S306/S308 guard commands plus quoting,
# heredoc, comment, ;;, |&, & and single-newline forms, each with and without
# a cwd key. They are data, not a diff against a commit: do not re-record them
# from a changed reader.
# Kill table:
#   always-record   a c record emitted for every segment             -> most rows
#   first-c-moved   the first c record rewritten (e.g. to getcwd)    -> the no-cwd rows
#   sep-changed     ;; |& & or a lone newline no longer one e        -> those rows
#   heredoc-read    heredoc body judged as commands                  -> the heredoc row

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
    # The corpus itself must stay inside the claim: no cd, pushd or popd word.
    if re.search(r"(^|[\s;|&({])(cd|pushd|popd)(\s|$)", command):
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
  *"rows=104 bad=0") ;;
  *) fail "S823 — reader stream differs from the recorded bf76079 stream:
$result" ;;
esac

test_done

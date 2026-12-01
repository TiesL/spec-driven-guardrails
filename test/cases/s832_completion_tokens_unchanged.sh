#!/usr/bin/env bash
# S832 — the completion reading (completion=True) of every corpus command is token-for-token what it was at the #813 round-1 head (#813 AC5, AC6, AC7; A79 Lexing, byte identity)
# Covers: F7
#
# Architect A79 "Lexing, guard mode only": L1-L3 (and Q-c) change
# lexical_tokens with completion=False only; "completion=True
# (hooks/stop-after-completion) keeps its output byte-identical", and
# Violated-when names a changed completion=True output. Seam: the module
# interface the completion hook itself uses (importlib, then
# lexical_tokens(without_heredocs(command), completion=True)).
# test/fixtures/reader-813-completion-golden.jsonl was recorded once from
# hooks/read-command.py at 52af40c (the round-1 PR head): the S823 corpus
# commands plus continuation, comment, fd-duplication, &>, redirection,
# chdir and glued-cd forms. Data, not a diff against a commit: do not
# re-record it from a changed reader.
# Kill table:
#   shared-lexer     a guard-mode lexing change applied to completion too -> the continuation, # and & rows
#   redirect-change  completion redirect tokens changed by Q-c            -> the redirection rows
#   kind-change      a token's kind (word/operator/redirect) changed      -> every row

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

golden="$TEST_REPO_ROOT/test/fixtures/reader-813-completion-golden.jsonl"
[ -r "$golden" ] || { fail "S832 — completion golden corpus is missing"; test_done; }

result="$(python3 -I - "$TEST_REPO_ROOT/hooks/read-command.py" "$golden" <<'PY'
import importlib.util, json, sys
path, golden = sys.argv[1:3]
spec = importlib.util.spec_from_file_location("read_command", path)
reader = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reader)
rows = [json.loads(line) for line in open(golden, encoding="utf-8") if line.strip()]
bad = 0
for row in rows:
    command = row["command"]
    try:
        got = {"tokens": [[t.kind, t.value] for t in
                          reader.lexical_tokens(reader.without_heredocs(command), completion=True)]}
    except ValueError as error:
        got = {"error": str(error)}
    want = {k: row[k] for k in ("tokens", "error") if k in row}
    if got != want:
        print(f"DIFF command={command!r}")
        print(f"  want {want!r}")
        print(f"  got  {got!r}")
        bad += 1
print(f"rows={len(rows)} bad={bad}")
PY
)"
case "$result" in
  *"rows=83 bad=0") ;;
  *) fail "S832 — completion reading differs from the recorded 52af40c tokens:
$result" ;;
esac

test_done

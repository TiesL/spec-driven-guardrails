#!/usr/bin/env bash
# S850 — the guard-mode heredoc pass reads a command in one forward scan: 5000 lines of a << lookalike followed by a push line are read in under 1 s, and the push line is still a segment (#813 AC5; A79 R3)
# Covers: F7
#
# Architect A79 "Round 3", reader seam: the pass's lexer state carries over
# from line to line, so it never re-lexes the kept text per << match. Review
# round 3 of PR #830 (Reviewer finding 3, lens-Adapter 1 finding 4,
# heredoc-pass-quadratic-rescan / guard-heredoc-pass-quadratic) measured the
# 5ba9d95 reader at about 70 s for this input; the base reads it in about
# 0.1 s. A slow reader is a hook timeout, not a refusal.
# Kill table:
#   rescan       the kept text re-lexed for every << match (quadratic)     -> .1 time
#   cut-push     the push line after the lookalikes cut from the stream    -> .1 segment

# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT
unset CDPATH

# The reader runs once, with a 10 s cap so a quadratic reader fails fast
# instead of stalling the suite. Bound: 1 s wall time, reader start included.
result="$(python3 -I - "$TEST_REPO_ROOT/hooks/read-command.py" <<'PY'
import json, subprocess, sys, time
reader = sys.argv[1]
command = "echo '<<EOF'\n" * 5000 + "git push origin main"
data = json.dumps({"hook_event_name": "PreToolUse", "tool_name": "Bash",
                   "cwd": "/s", "tool_input": {"command": command}}).encode()
start = time.monotonic()
try:
    proc = subprocess.run([sys.executable, reader], input=data,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=10)
except subprocess.TimeoutExpired:
    print("TIME over 10 s (killed)")
    sys.exit(0)
elapsed = time.monotonic() - start
print(f"TIME {elapsed:.2f}")
print(f"EXIT {proc.returncode}")
print("PUSH " + ("yes" if b"tgit\0tpush\0torigin\0tmain" in proc.stdout else "no"))
PY
)"

time_line="$(sed -n 's/^TIME //p' <<<"$result")"
case "$time_line" in
  over*) fail "S850.1 — 5000 lookalike lines not read within 10 s ($time_line)" ;;
  '') fail "S850.1 — no timing result: $result" ;;
  *)
    python3 -c 'import sys; sys.exit(0 if float(sys.argv[1]) < 1.0 else 1)' "$time_line" \
      || fail "S850.1 — 5000 lookalike lines took ${time_line} s, bound is 1 s"
    grep -qx 'EXIT 0' <<<"$result" \
      || fail "S850.1 — reader did not exit 0: $result"
    grep -qx 'PUSH yes' <<<"$result" \
      || fail "S850.1 — the push line after the lookalikes is not a segment in the stream"
    ;;
esac

test_done

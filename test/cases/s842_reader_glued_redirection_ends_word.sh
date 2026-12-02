#!/usr/bin/env bash
# S842 — in the guard stream an unquoted <, > or &> glued to the end of a word ends that word, and a CR after a bare operator is the target, so the next word stays (#813 AC7; D813-1; A79 L3, L4 as amended R2-a)
# Covers: F7
#
# Architect A79 L3/L4 as amended for PR #830 round 2 (R2-a, option A accepted
# as D813-1), seam 1: the pure reader stream, read through
# test/fixtures/reader-cd-813.py json mode. Unlike S830 this table pins the
# dropped form: a redirection and its target never reach the stream.
# Round-2 findings amp-redirect-glued-to-word-hides-refspec and
# l4-cr-after-bare-operator-drops-argument.
# Kill table:
#   amp-glued        main&>x kept as one word main&>x (round-1 head)        -> .1 &> rows
#   gt-glued         main>x, main>&2, HEAD:main>x kept whole (base, head)    -> .1 > rows
#   digit-greedy     a2>x read as the word a plus fd 2                       -> .2 a2 row
#   chain-lost       >a>b leaves a stray word                                -> .2 chain row
#   cr-eats-word     > CR main drops main as the target (round-1 head)       -> .3
#   over-drop        a quoted or escaped > word, or x<(y), dropped or split  -> .4 controls

# Command texts are literal on purpose: the reader reads them, no shell expands them.
# shellcheck disable=SC2016
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/cd-813-helpers.sh disable=SC1091
. "$TEST_REPO_ROOT/test/fixtures/cd-813-helpers.sh"

sandbox_create
trap sandbox_destroy EXIT
unset CDPATH

result="$(python3 -I - "$CD813_PARSE" "$CD813_READER" <<'PY'
import json, subprocess, sys
parse, reader = sys.argv[1:3]
S = "c:/s"
# (label, command, [[state, tokens], ...]); tokens exactly as streamed
rows = [
    # .1 a redirection glued to the end of a word ends the word
    (".1 main&>",      "git push origin main&>/dev/null",
     [[S, ["git", "push", "origin", "main"]]]),
    (".1 main&>>",     "git push origin main&>>log",
     [[S, ["git", "push", "origin", "main"]]]),
    (".1 work:main&>", "git push origin work:main&>/dev/null",
     [[S, ["git", "push", "origin", "work:main"]]]),
    (".1 \"main\"&>",  'git push origin "main"&>/dev/null',
     [[S, ["git", "push", "origin", "main"]]]),
    (".1 HEAD&>",      "git push origin HEAD&>/dev/null",
     [[S, ["git", "push", "origin", "HEAD"]]]),
    (".1 main>",       "git push origin main>/dev/null",
     [[S, ["git", "push", "origin", "main"]]]),
    (".1 main>&2",     "git push origin main>&2",
     [[S, ["git", "push", "origin", "main"]]]),
    (".1 HEAD:main>x", "git push origin HEAD:main>x",
     [[S, ["git", "push", "origin", "HEAD:main"]]]),
    (".1 push&>",      "git push&>/dev/null",
     [[S, ["git", "push"]]]),
    (".1 commit&>>",   "git commit&>>/tmp/x",
     [[S, ["git", "commit"]]]),
    (".1 --hard&>",    "git reset --hard&>/dev/null",
     [[S, ["git", "reset", "--hard"]]]),
    (".1 x<<<y",       "git status x<<<y; git push",
     [[S, ["git", "status", "x"]], [S, ["git", "push"]]]),
    (".1 x&>f; next",  "echo x&>f; git push origin main",
     [[S, ["echo", "x"]], [S, ["git", "push", "origin", "main"]]]),
    # .2 digits inside a word belong to the word; a chain drops every part
    (".2 a2>x",        "echo a2>x",
     [[S, ["echo", "a2"]]]),
    (".2 >a>b",        "echo y >a>b",
     [[S, ["echo", "y"]]]),
    (".2 2>&1>x",      "echo y 2>&1>x",
     [[S, ["echo", "y"]]]),
    # .3 a CR directly after a bare operator is the target; the next word stays
    (".3 > CR main",   "git push origin >\r main",
     [[S, ["git", "push", "origin", "main"]]]),
    (".3 2> CR main",  "git push origin 2>\r main",
     [[S, ["git", "push", "origin", "main"]]]),
    # .4 controls: quoted and escaped words, process substitution, background
    (".4 \">x\"",      'echo ">x"',
     [[S, ["echo", ">x"]]]),
    (".4 \\>x",        "echo \\>x",
     [[S, ["echo", ">x"]]]),
    (".4 x<(y)",       "echo x<(y)",
     [[S, ["echo", "x<(y)"]]]),
    (".4 background",  "git status & git push",
     [[S, ["git", "status"]], [S, ["git", "push"]]]),
    (".4 unglued",     "git push origin main &>/dev/null",
     [[S, ["git", "push", "origin", "main"]]]),
]
bad = 0
for label, command, want in rows:
    proc = subprocess.run([sys.executable, "-I", parse, reader, "json", "/s", command],
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    text = proc.stdout.decode()
    if proc.returncode != 0:
        print(f"FAIL S842{label} — reader stream unusable (exit {proc.returncode}): {text.strip()}")
        bad += 1
        continue
    got = json.loads(text)
    if got != want:
        print(f"FAIL S842{label} — {command!r}: segments {got!r}, expected {want!r}")
        bad += 1
print(f"rows={len(rows)} bad={bad}")
PY
)"
case "$result" in
  *"bad=0") ;;
  *) fail "S842 — a redirection glued to a word ends it:
$result" ;;
esac

test_done

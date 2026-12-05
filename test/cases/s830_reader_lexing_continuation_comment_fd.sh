#!/usr/bin/env bash
# S830 — in the guard stream a backslash-newline joins lines, a # starts a comment only at a word start, and an fd duplication or &> is a redirection, not a background & (#813 AC5, AC6; A79 L1-L3)
# Covers: F7
#
# Architect A79 "Lexing, guard mode only" (L1, L2, L3), seam: the reader
# stream (pure; JSON in, records out), read through
# test/fixtures/reader-cd-813.py json mode, which keeps a token with a newline
# intact. Q-c (accepted, #813 AC7) may drop a redirection word from the stream
# or keep it as one token (L3); this table therefore compares segments with
# redirection-shaped words removed, and never pins whether they are present.
# Kill table:
#   bsnl-escape      backslash-newline read as an escaped newline (today)   -> .1
#   bsnl-in-dq       backslash-newline kept inside double quotes             -> .1 dq row
#   bsnl-in-sq       backslash-newline removed inside single quotes          -> .1 sq row
#   bsnl-naive       an escaped backslash before a newline joins the lines   -> .1 escaped row
#   hash-in-word     # inside a word starts a comment (today)                -> .2 x# row
#   comment-eats-nl  the newline after a comment is skipped (today)          -> .2 newline rows
#   fd-dup-split     2>&1, >&2, N<&M, >&- split at & into a segment end      -> .3
#   amp-gt-split     &> and &>> split at & into a segment end                -> .3
#   bg-lost          a real background & no longer ends a segment            -> .3 background rows
#   fd-dup-pipeline  a cd before 2>&1 marked u:pipeline (today)              -> .3 cd rows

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
import json, re, subprocess, sys
parse, reader = sys.argv[1:3]
REDIRECTION = re.compile(r"^(\d*(>>?|<|>&|<&)|&>>?)")
S = "c:/s"
# (label, command, [[state, tokens], ...]); tokens without redirection words
rows = [
    # .1 L1: backslash-newline outside single quotes is removed
    (".1 && \\nl",   "git status && \\\ngit push origin main",
     [[S, ["git", "status"]], [S, ["git", "push", "origin", "main"]]]),
    (".1 word \\nl", "git \\\npush origin main",
     [[S, ["git", "push", "origin", "main"]]]),
    (".1 ; \\nl",    "git status;\\\ngit commit -m x",
     [[S, ["git", "status"]], [S, ["git", "commit", "-m", "x"]]]),
    (".1 cd \\nl",   "cd /r && \\\ngit commit -m x",
     [[S, ["cd", "/r"]], ["c:/r", ["git", "commit", "-m", "x"]]]),
    (".1 dq",        'git commit -m "a\\\nb"',
     [[S, ["git", "commit", "-m", "ab"]]]),
    (".1 sq",        "git commit -m 'a\\\nb'",
     [[S, ["git", "commit", "-m", "a\\\nb"]]]),
    (".1 escaped",   "echo a\\\\\ngit push origin main",
     [[S, ["echo", "a\\"]], [S, ["git", "push", "origin", "main"]]]),
    # .2 L2: # starts a comment only at a word start; the newline after a
    # comment is a separator
    (".2 x#",        "git status x#; git push origin main",
     [[S, ["git", "status", "x#"]], [S, ["git", "push", "origin", "main"]]]),
    (".2 # nl",      "git status # c\ngit push origin main",
     [[S, ["git", "status"]], [S, ["git", "push", "origin", "main"]]]),
    (".2 a#b",       "echo a#b && git push",
     [[S, ["echo", "a#b"]], [S, ["git", "push"]]]),
    (".2 # end",     "git commit -m x #c",
     [[S, ["git", "commit", "-m", "x"]]]),
    (".2 # nl cd",   "git status #c\ncd /r && git push",
     [[S, ["git", "status"]], [S, ["cd", "/r"]], ["c:/r", ["git", "push"]]]),
    (".2 quoted #",  'git commit -m "x#y" && git push',
     [[S, ["git", "commit", "-m", "x#y"]], [S, ["git", "push"]]]),
    # .3 L3: fd duplications and &>/&>> belong to the word; a real & is still
    # background
    (".3 2>&1",      "git commit -m x 2>&1 && git push",
     [[S, ["git", "commit", "-m", "x"]], [S, ["git", "push"]]]),
    (".3 >&2",       "git status >&2; git push",
     [[S, ["git", "status"]], [S, ["git", "push"]]]),
    (".3 &>",        "git status &>/dev/null; git push",
     [[S, ["git", "status"]], [S, ["git", "push"]]]),
    (".3 &>>",       "git status &>>log; git push",
     [[S, ["git", "status"]], [S, ["git", "push"]]]),
    (".3 1<&0",      "git status 1<&0; git push",
     [[S, ["git", "status"]], [S, ["git", "push"]]]),
    (".3 >&-",       "git status >&-; git push",
     [[S, ["git", "status"]], [S, ["git", "push"]]]),
    (".3 background", "git status & git push",
     [[S, ["git", "status"]], [S, ["git", "push"]]]),
    (".3 cd 2>&1",   "cd /r && git status 2>&1; git push",
     [[S, ["cd", "/r"]], ["c:/r", ["git", "status"]], ["c:/r", ["git", "push"]]]),
    (".3 cd &>",     "cd /r && git status &>/dev/null && git push",
     [[S, ["cd", "/r"]], ["c:/r", ["git", "status"]], ["c:/r", ["git", "push"]]]),
    (".3 cd bg",     "cd /r & git push",
     [[S, ["cd", "/r"]], ["u:pipeline", ["git", "push"]]]),
]
bad = 0
for label, command, want in rows:
    proc = subprocess.run([sys.executable, "-I", parse, reader, "json", "/s", command],
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    text = proc.stdout.decode()
    if proc.returncode != 0:
        print(f"FAIL S830{label} — reader stream unusable (exit {proc.returncode}): {text.strip()}")
        bad += 1
        continue
    got = [[state, [w for w in words if not REDIRECTION.match(w)]]
           for state, words in json.loads(text)]
    got = [g for g in got if g[1]]
    if got != want:
        print(f"FAIL S830{label} — {command!r}: segments {got!r}, expected {want!r}")
        bad += 1
print(f"rows={len(rows)} bad={bad}")
PY
)"
case "$result" in
  *"bad=0") ;;
  *) fail "S830 — guard-mode lexing:
$result" ;;
esac

test_done

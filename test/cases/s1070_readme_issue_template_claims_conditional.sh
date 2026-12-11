#!/usr/bin/env bash
# S1070 — every README place that names the issue templates names them only as the fresh adoption leaves them: the artifact exists, or the place says under which two conditions they are scaffolded (#996 AC1)
# Covers: F9, F14
#
# Seam: README.md as text, against the project that a real `adopt.sh` run leaves behind.
# The case runs adopt.sh once in a fresh project (no .github/ISSUE_TEMPLATE, no answer to
# process-issue-tracking) and looks whether .github/ISSUE_TEMPLATE exists afterwards. The
# README places are not a recorded list: every paragraph or table row that mentions the
# issue templates (the words "issue template(s)" across a line wrap, or ISSUE_TEMPLATE) is
# a place, so a third place is found too. A place passes when the artifact exists, or when
# it holds both condition names: `.github/ISSUE_TEMPLATE` and `process-issue-tracking`.
# Only the two names are pinned, never a sentence: the wording is the Developer's. The names
# are the project's own paths and answer ids, so they stay English and never move with the
# prose. `templates/ISSUE_TEMPLATE/` (the source path) is not the condition name.
# Controls: the pre-fix text of both places (typed from base 57297aa) is red and names both
# places; text that names both conditions is green; a place with one name only, a place whose
# names stand in another paragraph, a third unconditional place and a line-wrapped mention
# are each red; with the artifact present the pre-fix text is green (the "or" of AC1).
# A control whose mutation applies to nothing fails the case.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

py="$SANDBOX/s1070.py"
cat > "$py" <<'PY'
import re, sys

TOKENS = ['.github/ISSUE_TEMPLATE', 'process-issue-tracking']
MENTION = re.compile(r'issue[\s-]+templates?|ISSUE_TEMPLATE', re.I)


def units(text):
    """Paragraphs and table rows outside fenced code, each whitespace-collapsed."""
    para, fence = [], False

    def flush():
        if para:
            yield ' '.join(para)
            del para[:]

    for line in text.splitlines() + ['']:
        if line.lstrip().startswith('```'):
            yield from flush()
            fence = not fence
        elif fence:
            continue
        elif line.startswith('|'):
            yield from flush()
            yield re.sub(r'\s+', ' ', line.strip())
        elif line.strip():
            para.append(line.strip())
        else:
            yield from flush()


def check(text, artifact_exists):
    found = [u for u in units(text) if MENTION.search(u)]
    out = []
    if artifact_exists:
        return out
    for u in found:
        missing = [t for t in TOKENS if t not in u]
        if missing:
            m = MENTION.search(u)
            out.append('unconditional: lacks %s: ...%s...' % (' and '.join(missing), u[max(0, m.start() - 30):m.end() + 40]))
    return out


problems = check(open(sys.argv[1]).read(), sys.argv[2] == 'yes')
print('\n'.join(problems))
sys.exit(1 if problems else 0)
PY

# claim FILE exists(yes|no): the problems, one per line (empty = none).
claim() { python3 -I "$py" "$1" "$2" 2>&1; }

# --- The live check: a fresh adoption, then the real README. ---
project="$(fresh_project fresh-adoption)"
adopt "$project"
if [ -d "$project/.github/ISSUE_TEMPLATE" ]; then
  exists=yes
else
  exists=no
fi
live="$(claim "$TEST_REPO_ROOT/README.md" "$exists")"
[ -z "$live" ] || fail "S1070 — README, fresh adoption (.github/ISSUE_TEMPLATE exists: $exists): $(printf '%s' "$live" | tr '\n' ';')"

# --- Controls, on typed text. ---
# shellcheck disable=SC2016  # the backticks are literal text
sentence='This symlinks `CLAUDE.md`, `.claude/settings.json` and the skills into the project, installs
the native git hooks, and scaffolds `PRD.md`/`TEST-SCENARIOS.md`/issue templates if they don'"'"'t
already exist. The symlinks are created locally and never committed.'
# shellcheck disable=SC2016
row='| `templates/ISSUE_TEMPLATE/` | GitHub issue templates — the exception: refreshed on every `adopt.sh` run (GitHub renders them server-side, so they can'"'"'t be symlinked). |'
# shellcheck disable=SC2016
fixed_sentence='This symlinks `CLAUDE.md` and the skills into the project, and scaffolds `PRD.md`/`TEST-SCENARIOS.md` if they don'"'"'t already exist. It copies the issue templates only when `.github/ISSUE_TEMPLATE/` already exists or `process-issue-tracking` is answered yes.'
# shellcheck disable=SC2016
fixed_row='| `templates/ISSUE_TEMPLATE/` | GitHub issue templates — the exception: refreshed on every `adopt.sh` run once `.github/ISSUE_TEMPLATE/` exists, created on the first run after `process-issue-tracking` is answered yes. |'

# control NAME EXISTS EXPECT TEXT: EXPECT is a count of problems.
control() {
  local name="$1" exists="$2" expect="$3" text="$4" f got n
  f="$SANDBOX/ctl-$name.md"
  printf '%s\n' "$text" > "$f"
  got="$(claim "$f" "$exists")"
  n=0
  [ -z "$got" ] || n="$(printf '%s\n' "$got" | wc -l | tr -d ' ')"
  [ "$n" = "$expect" ] || fail "S1070 — control $name: expected $expect problem(s), got $n: $(printf '%s' "$got" | tr '\n' ';')"
  CONTROL_OUT="$got"
}

printf '%s\n\n%s\n' "$sentence" "$row" > "$SANDBOX/prefix.txt"
prefix="$(cat "$SANDBOX/prefix.txt")"
fixed="$(printf '%s\n\n%s\n' "$fixed_sentence" "$fixed_row")"

# The pre-fix text is red, in both places, naming each.
control prefix no 2 "$prefix"
case "$CONTROL_OUT" in
  *'issue templates if they'*) ;; *) fail "S1070 — control prefix: the scaffold sentence is not named: $CONTROL_OUT" ;;
esac
case "$CONTROL_OUT" in
  *'| `templates/ISSUE_TEMPLATE/`'*) ;; *) fail "S1070 — control prefix: the file-table row is not named: $CONTROL_OUT" ;;
esac
# With the artifact present, the same text is green: AC1's "the artifact exists" branch.
control prefix-artifact-exists yes 0 "$prefix"
# Names both conditions in both places: green.
control fixed no 0 "$fixed"
# Only one name: red, and the missing one is named.
one="${fixed_sentence//\`process-issue-tracking\`/the answer}"
[ "$one" != "$fixed_sentence" ] || fail "S1070 — control only-path: the mutation applied to nothing"
control only-path no 1 "$(printf '%s\n\n%s\n' "$one" "$fixed_row")"
case "$CONTROL_OUT" in *'lacks process-issue-tracking:'*) ;; *) fail "S1070 — control only-path: the missing name is not reported: $CONTROL_OUT" ;; esac
two="${fixed_row//\`.github\/ISSUE_TEMPLATE\/\` exists/the directory exists}"
[ "$two" != "$fixed_row" ] || fail "S1070 — control only-answer: the mutation applied to nothing"
control only-answer no 1 "$(printf '%s\n\n%s\n' "$fixed_sentence" "$two")"
case "$CONTROL_OUT" in *'lacks .github/ISSUE_TEMPLATE:'*) ;; *) fail "S1070 — control only-answer: the missing name is not reported: $CONTROL_OUT" ;; esac
# The names in another paragraph do not rescue a place: here the sentence holds none.
control names-elsewhere no 1 "$(printf '%s\n\n%s\n\n%s\n' "$sentence" "Set \`process-issue-tracking\` to yes; \`.github/ISSUE_TEMPLATE\` appears then." "$fixed_row")"
# A third place that is unconditional is found without being listed.
control third-place no 1 "$(printf '%s\n\n%s\n\n%s\n' "$fixed_sentence" "$fixed_row" "Every run also copies the issue templates into the project.")"
# A mention wrapped across two lines is still a mention.
control wrapped no 1 "$(printf '%s\n\n%s\n' "$fixed_sentence" "It always copies the issue
templates into the project.")"
# The source path alone is not a condition name.
control source-path-only no 1 "$(printf '%s\n' '| `templates/ISSUE_TEMPLATE/` | refreshed on every run, with `process-issue-tracking` unanswered. |')"
# A fenced block is not a README claim.
control fenced no 0 "$(printf '%s\n\n%s\n' "$fixed_sentence" '```
copy the issue templates
```')"

test_done

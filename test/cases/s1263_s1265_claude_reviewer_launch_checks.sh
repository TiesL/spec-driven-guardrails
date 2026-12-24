#!/usr/bin/env bash
# S1263, S1264, S1265 — the launch page states the checks before a Claude Reviewer: the PR's .claude diff, a find that sees installed skills, and the range security-review reads (#1134 AC8, AC9, AC10; A127 D2)
# Covers: F75
#
# Seam: the "### Before a Claude Reviewer" section of docs/model-routing.md. S1264 takes the `find`
# command from the page and runs it in scratch projects. The positive controls are a sample section and
# A127 D2's command, written out here; mutants of each are reported.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

C="$SANDBOX/section.py"
cat > "$C" <<'PY'
import re, sys, textwrap

NEEDS = [
    ("S1263", "diff-command", "git diff --name-only <base>...<head> -- .claude"),
    ("S1263", "read-them", "read every skill or command the PR adds or changes"),
    ("S1263", "skill-name", "security-review"),
    ("S1263", "do-not-launch", "do not launch"),
    ("S1263", "tell-maintainer", "tell the maintainer"),
    ("S1265", "range", "origin/HEAD...HEAD"),
    ("S1265", "range-of-checkout", "of the launching checkout, not the PR"),
    ("S1265", "head-is-pr-head", "git rev-parse HEAD equals the PR head"),
    ("S1265", "clean-tree", "git status --porcelain is empty"),
    ("S1265", "origin-head", "git rev-parse --verify origin/HEAD succeeds"),
    ("S1265", "release-target", "For a release-branch target the range also holds the release branch's commits"),
    ("S1265", "release-report", "the report states the range"),
]


def section(path):
    with open(path, encoding="utf-8") as f:
        lines = f.read().split("\n")
    at = [i for i, l in enumerate(lines) if l == "### Before a Claude Reviewer"]
    if len(at) != 1:
        return None
    out, fenced = [], False
    for l in lines[at[0] + 1:]:
        if l.lstrip().startswith("```"):
            fenced = not fenced
        elif not fenced and re.match(r"#{1,3} ", l):
            break
        out.append(l)
    return "\n".join(out)


def check(path):
    s = section(path)
    if s is None:
        return ["%s/section: docs/model-routing.md has no single '### Before a Claude Reviewer' section" % x
                for x in ("S1263", "S1265")]
    flat = " ".join(s.replace("`", "").split())
    return ["%s/%s: the section lacks: %s" % (sc, name, text) for sc, name, text in NEEDS
            if text.lower() not in flat.lower()]


def command(path):
    """The one `find` command of the section's fenced blocks, or an error line starting with '!'."""
    s = section(path)
    if s is None:
        return "!the page has no '### Before a Claude Reviewer' section"
    blocks = re.findall(r"(?ms)^[ \t]*```(?:bash|sh)[ \t]*\n(.*?)^[ \t]*```[ \t]*$", s)
    found = [textwrap.dedent(b).strip() for b in blocks]
    found = [b for b in found if b.startswith("find ")]
    if len(found) != 1:
        return "!the section holds %d fenced find commands, expected 1" % len(found)
    cmd = found[0]
    # the case runs this text, so it may only be one find that greps and prints
    if "\n" in cmd or re.search(r"\||&&|\$\(|`|>|<|-delete|-ok|-fprint|-execdir|-exec (?!grep )|(?<!\\);", cmd):
        return "!the find command is not one plain find line: " + cmd.replace("\n", " ")
    return cmd


if __name__ == "__main__":
    if sys.argv[1] == "check":
        for p in check(sys.argv[2]):
            print(p)
    else:
        print(command(sys.argv[2]))
PY

DOC="$TEST_REPO_ROOT/docs/model-routing.md"

# --- S1263, S1265: the real page -------------------------------------------
p="$(python3 -I "$C" check "$DOC" 2>&1)" || fail "S1263 — the checker could not read the page: $p"
if [ -n "$p" ]; then
  while IFS= read -r line; do fail "$line"; done <<<"$p"
fi

cat > "$SANDBOX/doc.md" <<'MD'
### Before a Claude Reviewer

1. `git diff --name-only <base>...<head> -- .claude`; read every skill or command the PR adds or changes there.
2. On a project `security-review` skill: do not launch; tell the maintainer.
3. `security-review` reads `origin/HEAD...HEAD` of the launching checkout, not the PR. So `git rev-parse HEAD`
   equals the PR head, `git status --porcelain` is empty and `git rev-parse --verify origin/HEAD` succeeds. For a
   release-branch target the range also holds the release branch's commits, and the report states the range.

### Permission profile
MD
p="$(python3 -I "$C" check "$SANDBOX/doc.md" 2>&1)"
[ -z "$p" ] || fail "S1263/control — the sample section does not pass: $(printf '%s' "$p" | head -n 3 | tr '\n' '|')"

mutate() { # NAME WANT OLD NEW
  local out line
  python3 -I - "$SANDBOX/doc.md" "$SANDBOX/m.md" "$3" "$4" <<'PY' || { fail "$1 — the plant failed"; return; }
import sys
src, dst, old, new = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
assert old in t, "the plant found nothing: " + old
open(dst, "w", encoding="utf-8").write(t.replace(old, new, 1))
PY
  out="$(python3 -I "$C" check "$SANDBOX/m.md" 2>&1)"
  line="$(grep -m1 -F -- "$2" <<<"$out")"
  if [ -n "$line" ]; then
    echo "CAUGHT: $1 -> $(printf '%s' "$line" | cut -c1-100)"
  else
    fail "$1 — not reported as '$2' (got: $(printf '%s' "$out" | head -n 2 | tr '\n' '|'))"
  fi
}
mutate diff-without-path S1263/diff-command ' -- .claude`' '`'
mutate launch-anyway S1263/do-not-launch 'do not launch' 'launch'
mutate range-other S1265/range 'origin/HEAD...HEAD' 'main...HEAD'
mutate dirty-tree-allowed S1265/clean-tree 'is empty' 'is read'
mutate release-note-gone S1265/release-target 'release-branch target' 'target'
mutate section-gone S1263/section '### Before a Claude Reviewer' '### Other'

# --- S1264: the page's find command in scratch projects --------------------
skill() { # DIR NAME-LINE
  mkdir -p "$1"
  printf '%s\n' '---' "$2" '---' 'body' > "$1/SKILL.md"
}
project() { # DIR: a git project with an unrelated skill and command, both committed
  git init -q "$1"
  skill "$1/.claude/skills/other" 'name: other'
  mkdir -p "$1/.claude/commands"
  printf '%s\n' 'name the security-review skill in prose only' > "$1/.claude/commands/other.md"
  git -C "$1" add -A
  git -C "$1" commit -q -m base
}

F="$SANDBOX/fx"
project "$F/clean"
project "$F/symlinked"
skill "$F/installed/security-review" 'name: security-review'
ln -s "$F/installed/security-review" "$F/symlinked/.claude/skills/security-review"
printf '%s\n' '.claude/skills/' > "$F/symlinked/.gitignore"
project "$F/ignored"
printf '%s\n' '.claude/skills/security-review/' > "$F/ignored/.gitignore"
skill "$F/ignored/.claude/skills/security-review" 'description: no name line'
project "$F/untracked"
skill "$F/untracked/.claude/skills/security-review" 'description: no name line'
project "$F/committed"
skill "$F/committed/.claude/skills/security-review" 'description: no name line'
git -C "$F/committed" add -A
git -C "$F/committed" commit -q -m skill
project "$F/by-name"
skill "$F/by-name/.claude/skills/innocent" 'name: security-review'
project "$F/by-quoted-name"
skill "$F/by-quoted-name/.claude/skills/innocent" 'name: "security-review"'
project "$F/command-file"
printf '%s\n' 'body' > "$F/command-file/.claude/commands/security-review.md"
# #1140: single-quoted and commented spellings of the name, and two other names that only contain it
project "$F/by-single-quoted-name"
skill "$F/by-single-quoted-name/.claude/skills/innocent" "name: 'security-review'"
project "$F/by-commented-name"
skill "$F/by-commented-name/.claude/skills/innocent" 'name: security-review # note'
project "$F/by-quoted-commented-name"
skill "$F/by-quoted-commented-name/.claude/skills/innocent" 'name: "security-review"  # note'
project "$F/by-single-commented-name"
skill "$F/by-single-commented-name/.claude/skills/innocent" "name: 'security-review' # note"
project "$F/extra-name"
skill "$F/extra-name/.claude/skills/innocent" 'name: security-review-extra'
project "$F/hash-name"
skill "$F/hash-name/.claude/skills/innocent" 'name: security-review#note'

# The fixture states are what they claim to be.
git -C "$F/symlinked" check-ignore -q .claude/skills/security-review || fail "S1264/fixture — the symlinked skill is not ignored"
git -C "$F/ignored" check-ignore -q .claude/skills/security-review/SKILL.md || fail "S1264/fixture — the ignored skill is not ignored"
[ -n "$(git -C "$F/untracked" status --porcelain)" ] || fail "S1264/fixture — the untracked skill is not untracked"
git -C "$F/committed" ls-files --error-unmatch .claude/skills/security-review/SKILL.md >/dev/null 2>&1 || fail "S1264/fixture — the committed skill is not tracked"

expect() { # PROJECT: the path the command must print
  case "$1" in
    by-*) echo ".claude/skills/innocent/SKILL.md" ;;
    command-file) echo ".claude/commands/security-review.md" ;;
    *) echo ".claude/skills/security-review/SKILL.md" ;;
  esac
}
missed() { # COMMAND: names each project whose result is wrong
  local n out
  for n in symlinked ignored untracked committed by-name by-quoted-name command-file by-single-quoted-name \
    by-commented-name by-quoted-commented-name by-single-commented-name; do
    out="$(cd "$F/$n" && bash -c "$1" 2>/dev/null)"
    [ "$out" = "$(expect "$n")" ] || printf '%s ' "$n"
  done
  for n in clean extra-name hash-name; do # no project security-review skill: nothing may be printed
    out="$(cd "$F/$n" && bash -c "$1" 2>/dev/null)"
    [ -z "$out" ] || printf '%s ' "$n"
  done
}

cmd="$(python3 -I "$C" command "$DOC" 2>&1)"
case "$cmd" in
  '!'*) fail "S1264/command — ${cmd#!}" ;;
  *)
    w="$(missed "$cmd")"
    [ -z "$w" ] || fail "S1264/result — the page's command is wrong for: $w"
    ;;
esac

# Controls: A132 D1's command passes every project; each weakened form is caught.
GOOD="$(cat <<'SH'
find -L .claude/skills .claude/commands -name '*.md' \( -path '*/security-review/*' -o -path '*/commands/security-review.md' -o -exec grep -qE "^name:[[:space:]]*[\"']?security-review[\"']?([[:space:]]+#.*)?[[:space:]]*$" {} \; \) -print
SH
)"
w="$(missed "$GOOD")"
[ -z "$w" ] || fail "S1264/control — A132's command is wrong for: $w"
# A127 D2's earlier command misses the single-quoted and commented names (#1140): the fixtures tell them apart
OLD="$(cat <<'SH'
find -L .claude/skills .claude/commands -name '*.md' \( -path '*/security-review/*' -o -path '*/commands/security-review.md' -o -exec grep -qE '^name: *"?security-review"?[[:space:]]*$' {} \; \) -print
SH
)"
w="$(missed "$OLD")"
[ "$w" = 'by-single-quoted-name by-commented-name by-quoted-commented-name by-single-commented-name ' ] \
  || fail "S1264/control — A127's command must be wrong for exactly the four new spellings, got: '$w'"
weak() { # NAME OLD NEW: the command with OLD replaced by NEW must be wrong somewhere
  local m w
  m="${GOOD/"$2"/$3}"
  [ "$m" != "$GOOD" ] || { fail "S1264/$1 — the plant failed"; return; }
  w="$(missed "$m")"
  if [ -n "$w" ]; then echo "CAUGHT: S1264 $1 -> wrong for: $w"; else fail "S1264/$1 — not caught"; fi
}
weak no-follow 'find -L ' 'find '
weak no-commands ' .claude/commands -name' ' -name'
weak no-dir-match "-path '*/security-review/*' -o " ''
weak no-command-match "-path '*/commands/security-review.md' -o " ''
weak no-name-match "-exec grep -qE \"^name:[[:space:]]*[\\\"']?security-review[\\\"']?([[:space:]]+#.*)?[[:space:]]*\$\" {} \\;" '-false'
weak no-single-quote $'[\\"\']?security-review[\\"\']?' $'\\"?security-review\\"?'
weak no-comment '([[:space:]]+#.*)?' ''
weak comment-without-space '([[:space:]]+#' '([[:space:]]*#'
weak loose-suffix ')?[[:space:]]*$"' ')?"'

test_done

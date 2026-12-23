#!/usr/bin/env bash
# S1216 — The adopter notice says what a Developer or QA role child may now run, how it is bounded, QA's shasum, the Codex limit and D180's three wording edits (#1076; AC11; A119 E8 and E15, OR42)
# Covers: F94, F95
#
# Seam: the text of CHANGELOG.md, read by an inline checker. OR42 (the A20 rule, A119 E8 and E15):
# exactly one bullet, in any section (so the check survives the move from `## Unreleased` into a
# release section), starts with `#1076` (never `#1069`: S1117 counts the bullets that start with it);
# whitespace-flattened and without backticks it names #1072, the allowed forms `git fetch origin`,
# `git merge origin/main` and `git merge origin/release/*`, the one deny row `git merge * *`, `shasum`
# for the QA only, that the profile prevents accidents and is not a security boundary, the Codex limit
# (a Codex child cannot do a live base merge: no network, its `origin` is the invoking clone), and the
# three D180 edits (OR11, the "Write/action scope (A4)" clauses, the A12 sentence naming
# `git merge --abort`). Whether a version or meaning-version bump is needed is the maintainer's (OR43)
# and is not pinned. Controls: a sample bullet passes; each fact removed from it, the entry renamed,
# a second `#1076` entry and the entry written as prose are each reported. Under list B (T1 or T2 on
# the shipping head) QA re-pins the fetch and merge facts: the release form and the deny row leave.
# Red on QA's head: CHANGELOG.md has no #1076 entry.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

# s1216 <file>: one line per problem; empty when the notice is sound.
s1216() {
  python3 -I - "$1" <<'PY'
import re, sys
try:
    text = open(sys.argv[1], encoding="utf-8").read()
except OSError as e:
    print("unreadable: %s" % e.strerror); sys.exit(0)
FACTS = [
    ("closes-1072", ["#1072"]),
    ("fetch", ["git fetch origin"]),
    ("merge-main", ["git merge origin/main"]),
    ("merge-release", ["git merge origin/release/*"]),
    ("deny-row", ["git merge * *", "deny"]),
    ("shasum-qa-only", ["shasum", "QA", "only"]),
    ("accidents", ["not a security boundary", "accident"]),
    ("codex-limit", ["Codex", "no network OR cannot", "invoking clone"]),
    ("d180-or11", ["OR11"]),
    ("d180-a4", ["Write/action scope OR A4", "integration branch"]),
    ("d180-a12", ["A12", "git merge --abort"]),
]
def has(term, s):
    return any(t.lower() in s.lower() for t in term.split(" OR "))
def flat(s):
    return re.sub(r"\s+", " ", s.replace("`", "")).strip()
bullets, cur = [], None
for line in text.split("\n"):
    if line.startswith("- "):
        cur = [line[2:]]; bullets.append(cur)
    elif line.startswith("#") or (line and not line.startswith(" ")):
        cur = None
    elif cur is not None and line.strip():
        cur.append(line)
entries = [flat(" ".join(b)) for b in bullets if flat(" ".join(b)).startswith("#1076")]
if len(entries) != 1:
    print("entry: %d bullets start with #1076, expected 1" % len(entries)); sys.exit(0)
body = entries[0]
for label, terms in FACTS:
    missing = [t for t in terms if not has(t, body)]
    if missing:
        print("%s: the #1076 bullet lacks %s" % (label, ", ".join(missing)))
PY
}

p="$(s1216 "$TEST_REPO_ROOT/CHANGELOG.md")"
[ -z "$p" ] || fail "S1216/changelog — $(printf '%s' "$p" | tr '\n' ';')"

# --- controls on a scratch changelog ----------------------------------------------------------------
good="$SANDBOX/CHANGELOG.md"
cat >"$good" <<'EOF'
# Changelog

## Unreleased

- #1076: A Developer or QA role child now does its own base merge, and a QA role child computes its own provenance hashes (closes #1072). The profile of Claude role children gains `git fetch origin`, `git merge origin/main` and `git merge origin/release/*` for the Developer and QA, bounded by one deny row, `git merge * *`, which removes a second ref or an option after the release branch; `shasum` is allowed for the QA only. Every other fetch or merge form stays refused. The profile prevents accidents and is not a security boundary. A Codex child cannot do a live base merge: it has no network and its `origin` is the invoking clone, so the Codex rows are unchanged. Three contract wordings follow: OR11 now says a dispatched role never merges a PR, the Developer and QA "Write/action scope (A4)" name the integration branch merged into the shared WIP branch, and the A12 paragraph says a conflicted base merge stays in progress for the owning role and a role has no `git merge --abort`.
- #9999: Another entry.

## v0.13.0 — x (2026-12-11)

- #531: Old.
EOF
p="$(s1216 "$good")"
[ -z "$p" ] || fail "S1216/control-sample-passes — the sample entry is reported: $(printf '%s' "$p" | tr '\n' ';')"
plant() { # <label> <expected problem prefix> <python statement on t>
  python3 -I - "$good" "$SANDBOX/bad.md" "$3" <<'PY'
import sys
t = open(sys.argv[1]).read()
exec(sys.argv[3])
open(sys.argv[2], "w").write(t)
PY
  cmp -s "$good" "$SANDBOX/bad.md" && { fail "S1216/control-$1-made — the plant changed nothing"; return 0; }
  grep -q "^$2" <<<"$(s1216 "$SANDBOX/bad.md")" || fail "S1216/control-$1 — the plant is not reported as '$2': $(s1216 "$SANDBOX/bad.md" | tr '\n' ';')"
}
plant no-1072 closes-1072 't = t.replace(" (closes #1072)", "")'
plant no-fetch fetch 't = t.replace("`git fetch origin`, ", "")'
plant no-merge-main merge-main 't = t.replace("`git merge origin/main` and ", "")'
plant no-merge-release merge-release 't = t.replace("`git merge origin/release/*` for", "for")'
plant no-deny-row deny-row 't = t.replace("bounded by one deny row, `git merge * *`, which removes", "which removes")'
plant shasum-for-everyone shasum-qa-only 't = t.replace("for the QA only", "for every role")'
plant no-accidents accidents 't = t.replace("The profile prevents accidents and is not a security boundary. ", "")'
plant no-codex codex-limit 't = t.replace("A Codex child cannot do a live base merge: it has no network and its `origin` is the invoking clone, so the Codex rows are unchanged. ", "")'
plant codex-without-clone codex-limit 't = t.replace("and its `origin` is the invoking clone, so", "so")'
plant no-or11 d180-or11 't = t.replace("OR11 now says a dispatched role never merges a PR, ", "")'
plant no-a4 d180-a4 't = t.replace("the Developer and QA \"Write/action scope (A4)\" name the integration branch merged into the shared WIP branch, ", "")'
plant no-a12 d180-a12 't = t.replace("and the A12 paragraph says a conflicted base merge stays in progress for the owning role and a role has no `git merge --abort`.", "and nothing else.")'
plant a12-without-abort d180-a12 't = t.replace("and a role has no `git merge --abort`", "and a role waits")'
plant entry-renamed entry 't = t.replace("- #1076:", "- #1077:")'
plant entry-under-1069 entry 't = t.replace("- #1076:", "- #1069:")'
plant second-entry entry 't = t.replace("- #9999: Another entry.", "- #1076: A second note.")'
plant entry-in-prose entry 't = t.replace("- #1076:", "Note #1076:")'

test_done

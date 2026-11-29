#!/usr/bin/env bash
# S741 — the rule text: role-contracts subsection "Temporary role resources", one Shared sentence, the WORKFLOW step 6 pointer with its generated copies, the release-branch-workflow pointer; no new per-role branch or force flag in the added text (#726 AC1, AC2, AC3, AC4, AC5, AC7; D7; A68, A68 Addendum 1 #779)
# Covers: F78
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
R="$TEST_REPO_ROOT"
BASE=062466cfae945bc7fecd0ac56509d4e66f495f8c

norm() { tr '\n' ' ' | sed 's/[[:space:]][[:space:]]*/ /g'; }

# --- 1. role-contracts subsection ----------------------------------------------------------
SKILL="$R/skills/role-contracts/SKILL.md"
section() { # file -> body of "### Temporary role resources", up to the next heading of level 1-3
  awk '/^### Temporary role resources[[:space:]]*$/{f=1;next} f && /^#{1,3} /{exit} f' "$1"
}
# One fixed string per obligation (A68, "Ownership record", "The AC2 checks", "Removal", "Interaction").
OBLIGATIONS='resource: kind=
path=
session=
item=#
scope=
base=
head=
created=
resource-kept:
resource-removed:
resource-disposition:
decision=
role-resources.sh
--session
--scan
unrecorded
git worktree remove
rm -r
git stash drop
--force
discard
no-record
dirty
local-commits
open-pr
unverifiable
modification-time
owner-unverified
WIP ref'
missing_in() { # file -> obligations absent from its section (whitespace-normalized)
  local body t out=""
  body="$(section "$1" | norm)"
  while IFS= read -r t; do
    case "$body" in *"$t"*) ;; *) out="$out [$t]" ;; esac
  done <<EOF2
$OBLIGATIONS
EOF2
  echo "$out"
}
if [ -z "$(section "$SKILL")" ]; then
  fail "S741 — skills/role-contracts/SKILL.md has no '### Temporary role resources' subsection"
else
  m="$(missing_in "$SKILL")"
  [ -z "$m" ] || fail "S741 — subsection lacks obligations:$m"
  # deletion controls: each removed obligation must be reported missing
  while IFS= read -r t; do
    cp "$SKILL" "$SANDBOX/skill-del.md"
    python3 -I - "$SANDBOX/skill-del.md" "$t" <<'PY'
import re, sys
p, t = sys.argv[1], sys.argv[2]
text = open(p).read()
i = text.index('### Temporary role resources')
j = re.search(r'^#{1,3} ', text[i + 3:], re.M)
end = i + 3 + j.start() if j else len(text)
body = text[i:end]
open(p, 'w').write(text[:i] + re.sub(r'\s+', ' ', body).replace(t, '') + text[end:])
PY
    case "$(missing_in "$SANDBOX/skill-del.md")" in *"[$t]"*) ;; *) fail "S741 deletion control — removing [$t] was not detected" ;; esac
  done <<EOF3
$OBLIGATIONS
EOF3
  # placement: inside "Running the pipeline", before "## Product"
  awk '/^## Running the pipeline/{r=1} /^### Temporary role resources/{if(r)ok=1} /^## Product/{exit} END{exit !ok}' "$SKILL" \
    || fail "S741 — the subsection is not inside '## Running the pipeline' (before '## Product')"
  # only the orchestrator removes (D1) and the log line is the orchestrator's (AC1)
  body="$(section "$SKILL" | norm)"
  case "$body" in *rchestrator*) ;; *) fail "S741 — subsection does not name the orchestrator as the remover" ;; esac
  case "$body" in *"closed"*"merg"*) ;; *) fail "S741 — subsection does not cover work closed without merge (AC3)" ;; esac
fi

# --- 1b. the line author (A68 Addendum 1, #779, widened by D2 #782): pinned by meaning, not by one wording ---
# A sentence of the subsection says records, follow-up lines and dispatch lines are read only from Pipeline
# log comments by the authenticated gh account (gh api user); that sentence or the next says any other
# comment counts for nothing. The scope (records, follow-up, dispatch) sits in the sentence or the one before it
# (the D2 text has a colon after "dispatch"); a clause that names only records is the narrow #779 text and fails.
author_clause() { # file -> exit 0 when the subsection carries the clause
  section "$1" | norm | python3 -I -c '
import re, sys
text = sys.stdin.read()
sents = re.split(r"(?<=[.!?:;])\s+", text)
def ok(i):
    s = sents[i].lower()
    scope = " ".join(sents[max(0, i - 1):i + 1]).lower()
    if not (re.search(r"\brecords?\b", scope) and "follow-up" in scope and "dispatch" in scope):
        return False
    if not ("only" in s and "pipeline log" in s and "authenticated" in s and re.search(r"\bgh\b", s)):
        return False
    tail = " ".join(sents[i:i + 2]).lower()
    return bool(re.search(r"other (comment|account|author|login)", tail)
                and re.search(r"nothing|ignored|no record|not a record|does not count|do not count|never count|not count", tail))
sys.exit(0 if any(ok(i) for i in range(len(sents))) else 1)'
}
if [ -n "$(section "$SKILL")" ]; then
  author_clause "$SKILL" || fail "S741 — the subsection does not say records, follow-up lines and dispatch lines are read only from Pipeline log comments by the authenticated gh account (any other comment counts for nothing)"
  # deletion controls: dropping the account, the exclusion or any of the three line kinds is detected
  for w in authenticated 'only' follow-up dispatch; do
    python3 -I - "$SKILL" "$SANDBOX/skill-author.md" "$w" <<'PY2'
import re, sys
src, dst, w = sys.argv[1:4]
t = open(src).read()
i = t.index('### Temporary role resources')
j = re.search(r'^#{1,3} ', t[i + 3:], re.M)
end = i + 3 + j.start() if j else len(t)
open(dst, 'w').write(t[:i] + re.sub(r'\s+', ' ', t[i:end]).replace(w, 'zz') + t[end:])
PY2
    author_clause "$SANDBOX/skill-author.md" && fail "S741 deletion control — removing [$w] from the subsection was not detected by the author clause"
  done
  # planted clauses on a stripped section: the widened D2 text passes, the narrow #779 text fails
  { echo '### Temporary role resources'; echo 'Records, follow-up lines and dispatch: lines are read only from Pipeline log comments by the authenticated gh account (`gh api user`); any other comment counts for nothing.'; } > "$SANDBOX/skill-plant.md"
  author_clause "$SANDBOX/skill-plant.md" || fail "S741 control — a planted widened author clause was not accepted"
  { echo '### Temporary role resources'; echo 'Records are read only from Pipeline log comments by the authenticated gh account (`gh api user`); any other comment counts for nothing.'; } > "$SANDBOX/skill-narrow.md"
  author_clause "$SANDBOX/skill-narrow.md" && fail "S741 control — the narrow records-only clause was accepted"
fi

# --- 2. the Shared sentence after "No worktree-per-role." -------------------------------------
SENT='A role that creates a clone, worktree, scratch directory or stash names it in its stage report (path or stash SHA, base ref, head SHA); it never removes one — removal is the orchestrator'"'"'s (see Running the pipeline, Temporary role resources).'
shared="$(awk '/^## Shared, across all five roles/{f=1} f' "$SKILL" | norm)"
case "$shared" in
  *"No worktree-per-role. $SENT"*) ;;
  *) fail "S741 — the Shared section lacks the sentence directly after 'No worktree-per-role.'" ;;
esac
# deletion control: dropping one word of the sentence breaks the match
mut="${shared/names it in its stage report/names it}"
case "$mut" in *"No worktree-per-role. $SENT"*) fail "S741 deletion control — a reworded Shared sentence still matched" ;; esac
# exactly once, and the old sentence stays
[ "$(printf '%s' "$shared" | grep -o 'it never removes one' | wc -l | tr -d ' ')" = 1 ] || fail "S741 — the Shared sentence must occur exactly once"
case "$shared" in *"No worktree-per-role."*) ;; *) fail "S741 — 'No worktree-per-role.' was removed (AC4)" ;; esac

# --- 3. WORKFLOW step 6 pointer and its generated copies -------------------------------------------
P1='Before deleting the WIP ref, run the temporary-resource check of the `role-contracts` skill (Temporary role resources).'
step6() { grep -E '^6\. After confirmed PR merge and durable reporting' "$1" | norm; }
for f in policy/WORKFLOW.md WORKFLOW.md AGENTS.md adapters/codex/AGENTS.md; do
  s="$(step6 "$R/$f")"
  [ -n "$s" ] || { fail "S741 — $f has no step 6 line"; continue; }
  case "$s" in *"$P1"*) ;; *) fail "S741 — $f step 6 lacks the temporary-resource pointer" ;; esac
  case "$s" in *"squash-merge ancestry alone is not a safe deletion test"*) ;; *) fail "S741 — $f step 6 lost the #706 AC6 wording (AC7)" ;; esac
  case "$s" in *"git push origin --delete wip/<issue>-<slug>"*) ;; *) fail "S741 — $f step 6 lost the WIP deletion command (AC7)" ;; esac
done
# the generated copies carry the same step 6 as the source
src6="$(step6 "$R/policy/WORKFLOW.md")"
for f in WORKFLOW.md AGENTS.md adapters/codex/AGENTS.md; do
  [ "$(step6 "$R/$f")" = "$src6" ] || fail "S741 — $f step 6 differs from policy/WORKFLOW.md (adapters not regenerated)"
done
# deletion control
cp "$R/policy/WORKFLOW.md" "$SANDBOX/wf.md"; sed -i.bak 's/Before deleting the WIP ref, run the temporary-resource check//' "$SANDBOX/wf.md"
case "$(step6 "$SANDBOX/wf.md")" in *"$P1"*) fail "S741 deletion control — pointer removal not detected" ;; esac

# --- 4. release-branch-workflow pointer ----------------------------------------------------------------
P2='After the merge, release-scope temporary resources become due (role-contracts, Temporary role resources).'
RBW="$R/skills/release-branch-workflow/SKILL.md"
sec2="$(awk '/^## Merging the release branch into `main`/{f=1;next} f && /^## /{exit} f' "$RBW" | norm)"
case "$sec2" in *"$P2"*) ;; *) fail "S741 — release-branch-workflow 'Merging the release branch into main' lacks the release-scope pointer" ;; esac
cp "$RBW" "$SANDBOX/rbw.md"; sed -i.bak 's/release-scope temporary resources become due//' "$SANDBOX/rbw.md"
case "$(awk '/^## Merging the release branch into `main`/{f=1;next} f && /^## /{exit} f' "$SANDBOX/rbw.md" | norm)" in *"$P2"*) fail "S741 deletion control — release pointer removal not detected" ;; esac

# --- 5. AC4/AC7: the added text creates no per-role branch/worktree and no force or destructive command ----
added_lines() { # base files... -> added lines
  git -C "$R" diff -U0 "$BASE" -- "$@" 2>/dev/null | grep '^+' | grep -v '^+++'
}
forbidden='worktree add|checkout -b|switch -c|branch -D|push --force|push -f|reset --hard|clean -f|rm -rf|rm -f '
if git -C "$R" cat-file -e "$BASE^{commit}" 2>/dev/null; then
  bad="$(added_lines skills/role-contracts/SKILL.md policy/WORKFLOW.md skills/release-branch-workflow/SKILL.md | grep -E "$forbidden")"
  [ -z "$bad" ] || fail "S741 — added contract text names a forbidden command: $(printf '%s' "$bad" | head -n 2)"
  printf '%s\n' '+Run `git worktree add ../x` per role and `rm -rf` it.' | grep -E "$forbidden" >/dev/null || fail "S741 control — the forbidden-command pattern misses a planted line"
else
  echo "    note: S741 section 5 skipped, $BASE not in this clone (shallow)" >&2
fi

test_done

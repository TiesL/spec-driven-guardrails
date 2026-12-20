#!/usr/bin/env bash
# S741 — the rule text: role-contracts subsection "Temporary role resources", one Shared sentence, the WORKFLOW step 6 pointer with its generated copies, the release-branch-workflow pointer; no per-role branch or force flag in the current text (#726 AC1, AC2, AC3, AC4, AC5, AC7; #809; D7; A68, A68 Addendum 1 #779; A68 Addendum 2 #787 AC8)
# Covers: F78
#
# A108 addendum 9 (#1065; the disposition table has S736-S742 update the destructive command pins): the subsection no longer tells the orchestrator
# to run `git worktree remove`, `rm -r` or `git stash drop`, so those strings and `--force` leave the obligations. In their place the subsection
# must carry the Trash move (`/usr/bin/trash -s -v "$source"`), the two sentences that cleanup never deletes a registered resource and never empties
# Trash, and the fields of the receipt (`moved=`, `trash=`, `identity=`). S1110 pins the three accepted paragraphs and the absence of the old commands.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
R="$TEST_REPO_ROOT"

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
/usr/bin/trash -s -v "$source"
Cleanup never deletes a registered resource
Cleanup never empties Trash
moved=
trash=
identity=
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

# --- 1c. A68 Addendum 2 (#787 AC8, D1): the "returned" rule, the validation sentence, the F78 sentence; pinned by meaning ----
# (a) check 6: a dispatch line proves a return only when it carries the reported size (tokens= and tools=),
#     which exists only after the agent returned; the old "shows the recorded agent= returned" is gone.
# (b) one sentence after the line-author sentence: every field is one key=value word; an invalid record is rejected
#     and listed as result=incomplete, never removable; the path, item and agent rules; an invalid follow-up line counts for nothing.
returned_clause() { # file -> exit 0 when check 6 carries rule (a)
  section "$1" | norm | python3 -I -c '
import re, sys
text = sys.stdin.read()
sents = re.split(r"(?<=[.!?])\s+", text)
def ok(s):
    s = s.lower()
    return ("dispatch line" in s and "recorded `agent=`" in s and "`tokens=`" in s and "`tools=`" in s
            and re.search(r"carries the reported size", s) and re.search(r"only after the agent returned", s)
            and "owner-unverified" in s and "shows the recorded" not in s)
sys.exit(0 if any(ok(s) for s in sents) else 1)'
}
VALIDATION_PARTS='Every field is one `key=value` word with no space
rejects a record that does not validate
`result=incomplete`, never as removable
`path=` is absolute, without `.` or `..` segments
`A-Za-z0-9._/+@-`
and not the home directory or an ancestor of it
(a path under it may be)
a clone or scratch directory lies under the temporary directory or a `--scan` directory
and is not, does not contain and does not lie inside the checkout or any of its worktrees
a worktree is a linked worktree of this checkout
not the main one and not the current one
a stash is a 40-hex SHA
`item=` is `#` and digits
`agent=` is in `A-Za-z0-9._-`
A follow-up line that does not validate counts for nothing.'
validation_clause() { # file -> exit 0 when every part sits in the one paragraph that follows the line-author sentence
  section "$1" | python3 -I -c '
import re, sys
raw = sys.stdin.read()
parts = [p for p in sys.argv[1].split("\n") if p]
norm = lambda s: re.sub(r"\s+", " ", s)
paras = [norm(p) for p in re.split(r"\n\s*\n", raw)]
for p in paras:
    if "any other comment counts for nothing." in p:
        tail = p.split("any other comment counts for nothing.", 1)[1]
        sys.exit(0 if all(x in tail for x in parts) else 1)
sys.exit(1)' "$VALIDATION_PARTS"
}
# A reference section with the accepted sentences; the deletion controls run on it, so they work on any head.
{ echo '### Temporary role resources'
  echo 'Records, follow-up lines and dispatch: lines are read only from Pipeline log comments by the authenticated gh account (`gh api user`); any other comment counts for nothing.'
  printf '%s\n\n' "$(printf '%s' "$VALIDATION_PARTS" | tr '\n' ' ')"
  echo '6. `active`: a `session=` that is not the current session while no dispatch line for the recorded `agent=` carries the reported size (`tokens=` and `tools=`), which exists only after the agent returned (`owner-unverified`).'; } > "$SANDBOX/skill-ref.md"
mutate() { # from to -> $SANDBOX/skill-mut.md: the reference with the first occurrence replaced (fails when absent)
  python3 -I - "$SANDBOX/skill-ref.md" "$SANDBOX/skill-mut.md" "$1" "$2" <<'PY3'
import sys
src, dst, a, b = sys.argv[1:5]
t = open(src).read()
assert a in t, 'mutation source absent: ' + a
open(dst, 'w').write(t.replace(a, b, 1))
PY3
}
validation_clause "$SANDBOX/skill-ref.md" || fail "S741 control — the reference validation sentence was not accepted"
returned_clause "$SANDBOX/skill-ref.md" || fail "S741 control — the reference check 6 sentence was not accepted"
for w in 'carries the reported size' '`tokens=`' '`tools=`' 'only after the agent returned' 'owner-unverified'; do
  mutate "$w" 'zz'
  returned_clause "$SANDBOX/skill-mut.md" && fail "S741 deletion control — removing [$w] from check 6 was not detected"
done
mutate 'carries the reported size (`tokens=` and `tools=`), which exists only after the agent returned' 'shows the recorded `agent=` returned'
returned_clause "$SANDBOX/skill-mut.md" && fail "S741 control — the old 'shows the recorded agent= returned' wording was accepted"
while IFS= read -r w; do
  mutate "$w" 'zz'
  validation_clause "$SANDBOX/skill-mut.md" && fail "S741 deletion control — removing [$w] from the validation sentence was not detected"
done <<EOF4
$VALIDATION_PARTS
EOF4
{ echo '### Temporary role resources'; echo 'any other comment counts for nothing.'; echo 'Every field is one `key=value` word with no space.'; } > "$SANDBOX/skill-plant3.md"
validation_clause "$SANDBOX/skill-plant3.md" && fail "S741 control — a validation sentence without its rules was accepted"
# D5 (#787 amendment 1): a paragraph that carries the old D1 clauses instead of the D5 text is refused
{ echo '### Temporary role resources'; echo 'any other comment counts for nothing.'
  printf '%s\n' 'Every field is one `key=value` word with no space. The reporter rejects a record that does not validate and lists it with the reason as `result=incomplete`, never as removable: `path=` is absolute, without `.` or `..` segments, in the characters `A-Za-z0-9._/+@-`, and not the checkout, the home directory or an ancestor of either; a clone or scratch directory lies under the temporary directory or a `--scan` directory, a worktree is a worktree of this checkout, a stash is a 40-hex SHA; `item=` is `#` and digits; `agent=` is in `A-Za-z0-9._-`. A follow-up line that does not validate counts for nothing.'; } > "$SANDBOX/skill-plant4.md"
validation_clause "$SANDBOX/skill-plant4.md" && fail "S741 control — the old D1 validation sentence was accepted (D5 amendment 1)"
if [ -n "$(section "$SKILL")" ]; then
  returned_clause "$SKILL" || fail "S741 — check 6 does not say a dispatch line proves a return only with the reported size (tokens= and tools=), which exists only after the agent returned (A68 Addendum 2)"
  validation_clause "$SKILL" || fail "S741 — the subsection lacks the validation sentence after the line-author sentence (every field one key=value word; invalid record rejected as result=incomplete, never removable; path, item and agent rules; an invalid follow-up line counts for nothing)"
fi

# --- 1c2. D5 (#787 amendment 1): the replacement text, exactly; the old D1 clauses refuse -------------------------------
# The two checks above pin the parts; this one pins the whole D5 sentence, once, in the freeze allowance and in the file.
D5='and not the home directory or an ancestor of it (a path under it may be); a clone or scratch directory lies under the temporary directory or a `--scan` directory and is not, does not contain and does not lie inside the checkout or any of its worktrees; a worktree is a linked worktree of this checkout, not the main one and not the current one; a stash is a 40-hex SHA;'
D1OLD='and not the checkout, the home directory or an ancestor of either; a clone or scratch directory lies under the temporary directory or a `--scan` directory, a worktree is a worktree of this checkout, a stash is a 40-hex SHA;'
count_in() { python3 -I -c '
import re, sys
text = re.sub(r"\s+", " ", sys.stdin.read())
print(text.count(sys.argv[1]))' "$1"; }
SUBS="$R/test/fixtures/backlog-787-substitutions.json"
subnew="$(python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
print(d["changes"]["skills/role-contracts/SKILL.md"][1][1])' "$SUBS" | norm)"
[ "$(printf '%s' "$subnew" | count_in "$D5")" = 1 ] || fail "S741 — the second pair of backlog-787-substitutions.json lacks the D5 sentence exactly once"
[ "$(printf '%s' "$subnew" | count_in "$D1OLD")" = 0 ] || fail "S741 — the second pair of backlog-787-substitutions.json still carries the old D1 clauses"
[ "$(printf '%s' "$subnew" | count_in 'checkout or any of its worktrees')" = 1 ] || fail "S741 — the second pair carries the worktree clause more than once"
if [ -n "$(section "$SKILL")" ]; then
  [ "$(section "$SKILL" | count_in "$D5")" = 1 ] || fail "S741 — skills/role-contracts/SKILL.md lacks the D5 sentence exactly once (A68 Addendum 2 amendment 1)"
  [ "$(section "$SKILL" | count_in "$D1OLD")" = 0 ] || fail "S741 — skills/role-contracts/SKILL.md still carries the old D1 clauses"
fi
# deletion and looseness controls on the allowance text: each mutated copy must miss the D5 sentence
for w in 'and not the home directory or an ancestor of it' '(a path under it may be)' 'and is not, does not contain and does not lie inside the checkout or any of its worktrees' \
  'a linked worktree of this checkout' ', not the main one and not the current one'; do
  [ "$(printf '%s' "${subnew/"$w"/zz}" | count_in "$D5")" = 0 ] || fail "S741 deletion control — removing [$w] from the allowance text was not detected"
done
looser="${subnew/'a linked worktree of this checkout, not the main one'/'a worktree of this checkout, not the main one'}"
[ "$(printf '%s' "$looser" | count_in "$D5")" = 0 ] || fail "S741 control — a looser worktree clause was accepted"
oldplant="${subnew/"$D5"/"$D1OLD"}"
[ "$(printf '%s' "$oldplant" | count_in "$D5")" = 0 ] || fail "S741 control — the old D1 clauses were accepted as the D5 sentence"
[ "$(printf '%s' "$oldplant" | count_in "$D1OLD")" = 1 ] || fail "S741 control — the old-clause plant did not plant"

# --- 1d. PRD F78: records that do not validate are kept and listed, never reported as removable (#787 D1) ----------
F78SENT='A record whose path or work item does not validate is treated the same way: kept and listed with the reason, never reported as removable.'
f78() { awk '/^### F78 /{f=1;next} f && /^### /{exit} f' "$1" | norm; }
case "$(f78 "$R/PRD.md")" in *"$F78SENT"*) ;; *) fail "S741 — PRD F78 lacks the sentence: $F78SENT" ;; esac
case "$(f78 "$R/PRD.md")" in *"kept and listed with the reason. $F78SENT"*) ;; *) fail "S741 — the PRD F78 sentence does not directly follow the Removal sentence ending 'kept and listed with the reason.'" ;; esac
[ "$(f78 "$R/PRD.md" | grep -o 'never reported as removable' | wc -l | tr -d ' ')" = 1 ] || fail "S741 — the PRD F78 sentence must occur exactly once"
case "$(f78 "$R/PRD.md" | sed 's/never reported as removable//')" in *"$F78SENT"*) fail "S741 deletion control — a PRD F78 sentence without 'never reported as removable' still matched" ;; esac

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

# --- 5. AC4/AC7 (#809): the current contract text creates no per-role branch/worktree and no force or destructive command ----
# Scans the texts sections 1-4 extract, always; no dependency on any commit, no skip path.
forbidden='worktree add|checkout -b|switch -c|branch -D|push --force|push -f|reset --hard|clean -f|rm -rf|rm -f '
s5_hits() { printf '%s\n' "$1" | grep -E "$forbidden" | head -n 2; } # text -> its forbidden lines
s5_scan() { # label, text -> fails when the text names a forbidden command (runs in this shell, so fail counts)
  local bad
  bad="$(s5_hits "$2")"
  [ -z "$bad" ] || fail "S741 — $1 names a forbidden command: $bad"
}
s5_scan "the Temporary role resources subsection" "$(section "$SKILL")"
s5_scan "the Shared section" "$shared"
for f in policy/WORKFLOW.md WORKFLOW.md AGENTS.md adapters/codex/AGENTS.md; do
  s5_scan "$f step 6" "$(step6 "$R/$f")"
done
s5_scan "release-branch-workflow 'Merging the release branch into main'" "$sec2"
# the scan must see something: an empty extraction would pass vacuously
[ -n "$(section "$SKILL")" ] && [ -n "$shared" ] && [ -n "$src6" ] && [ -n "$sec2" ] || fail "S741 — section 5 extracted an empty text"
# controls: a planted line is matched, and a sandbox copy of the subsection with a planted line makes the same scan fail
PLANT='Run `git worktree add ../x` per role and `rm -rf` it.'
[ -n "$(s5_hits "$PLANT")" ] || fail "S741 control — the forbidden-command pattern misses a planted line"
planted="$( { section "$SKILL"; echo "$PLANT"; } > "$SANDBOX/skill-s5.txt"; s5_scan "the planted subsection" "$(cat "$SANDBOX/skill-s5.txt")" 2>&1)"
case "$planted" in *"names a forbidden command"*) ;; *) fail "S741 control — a planted forbidden line in a sandbox copy of the subsection was not reported by the section 5 scan" ;; esac

test_done

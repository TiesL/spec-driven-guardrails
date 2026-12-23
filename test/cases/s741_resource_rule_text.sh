#!/usr/bin/env bash
# S741 — the rule text: role-contracts subsection "Temporary role resources", one Shared sentence, the WORKFLOW step 6 pointer with its generated copies, the release-branch-workflow pointer; no per-role branch or force flag in the current text (#726 AC1, AC2, AC3, AC4, AC5, AC7; #809; D7; A68, A68 Addendum 1 #779; A68 Addendum 2 #787 AC8; A108 addendum 10, Decision 149)
# Covers: F78
#
# A108 addendum 10 (#1065, Decision 149; the disposition table has S736-S742 reconcile their assertions): the subsection is the accepted text
# of Decision 149, which has no checks list, no `resource-disposition:` line and no owner clause. The obligations are the strings that the accepted
# text words: the record fields, the receipt fields (`moved=`, `trash=`, `identity=`, `head-source=`), the reporter and its `--sessions` input, the
# authenticated account and one writer per comment, the validation sentence, the Trash move (`/usr/bin/trash -s -v "$source"`) and the two
# sentences that cleanup uses no permanent deletion and never empties Trash. The old pins of the author clause (#779), the returned clause and the
# validation sentence (#787) and the D5 sentence are retired with the sentences they pinned: Decision 149 words them differently, and S1110 pins
# the accepted clauses by meaning (the authenticated account, one writer, the validation sentence) with controls. The chain allowance of the
# subsection is S1111's and S849's.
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
# One fixed string per obligation (Decision 149: the record, the reader, the report, the move, the receipts).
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
role-resources.sh
--session
--sessions
--scan
unrecorded
Pipeline log comments by the authenticated GitHub account
Each comment has one writer
Validate the record, exact path, physical identity and containment
/usr/bin/trash -s -v "$source"
Cleanup uses no permanent deletion
Cleanup never empties Trash
moved=
trash=
identity=
head-source='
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
  # a dispatched role never removes (D1, Decision 149) and work closed without a merge is covered (AC3, Decision 143)
  body="$(section "$SKILL" | norm)"
  case "$body" in *"A dispatched role cannot remove resources"*) ;; *) fail "S741 — subsection does not say that a dispatched role cannot remove resources" ;; esac
  case "$body" in *"merged or closed"*) ;; *) fail "S741 — subsection does not cover work closed without merge (AC3: the owning PR is merged or closed)" ;; esac
fi

# --- 1b. the obligations hold on the accepted text itself (the oracle of S1111), so they are satisfiable on any head ----------
ACC="$R/test/fixtures/temporary-role-resources-149.txt"
if [ -f "$ACC" ]; then
  m="$(missing_in "$ACC")"
  [ -z "$m" ] || fail "S741 control — the accepted text of Decision 149 lacks obligations:$m"
  accbody="$(section "$ACC" | norm)"
  case "$accbody" in *"A dispatched role cannot remove resources"*) ;; *) fail "S741 control — the accepted text lacks 'A dispatched role cannot remove resources'" ;; esac
  case "$accbody" in *"merged or closed"*) ;; *) fail "S741 control — the accepted text lacks 'merged or closed'" ;; esac
else
  fail "S741 control — test/fixtures/temporary-role-resources-149.txt is missing"
fi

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

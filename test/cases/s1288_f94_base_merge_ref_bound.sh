#!/usr/bin/env bash
# S1288 — PRD.md F94 item 3 states what a base merge may change: remote-tracking refs, new tags and the checked-out WIP head, no other local branch, no existing tag, under an unchanged remote configuration (#1137 AC3, `prd-f94-refs-heads-bound`; D208)
# Covers: F94
#
# The sentences are the maintainer's decided text (Human decision 1 on #1023, "D208: confirmed";
# other words need a new card). Seam: PRD.md's F94 item 3, read as text with line breaks collapsed.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

s1288_problems() { # <PRD file>
  python3 -I - "$1" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
f94 = re.search(r"^### F94 .*?(?=^##+ |\Z)", text, re.M | re.S)
item = re.search(r"^3\. \*\*The bounds\.\*\*.*?(?=^4\. |\Z)", f94.group(0), re.M | re.S) if f94 else None
if not item:
    print("F94 item 3 not found"); sys.exit(0)
flat = " ".join(item.group(0).split())
decided = ("A base merge changes only `refs/remotes/origin/*`, adds new tags and moves the checked-out WIP head "
           "(`refs/heads/wip/<issue>-<slug>`); no other `refs/heads/*` ref changes and no existing tag moves. "
           "`git fetch origin` may add tags that point into the fetched history. This bound assumes the clone's "
           "remote configuration is unchanged.")
if decided not in flat:
    print("item 3 does not state the decided bound")
if "No `refs/heads/*` ref changes" in flat:
    print("item 3 still says that no refs/heads/* ref changes")
PY
}

p="$(s1288_problems "$TEST_REPO_ROOT/PRD.md")"
[ -z "$p" ] || fail "S1288 — $p"

# controls: the sentence as it stood before D208, and each part of the decided bound removed
good='### F94 — x

3. **The bounds.** A base merge changes only
   `refs/remotes/origin/*`, adds new tags and moves the checked-out WIP head
   (`refs/heads/wip/<issue>-<slug>`); no other `refs/heads/*` ref changes and
   no existing tag moves. `git fetch origin` may add tags that point into the
   fetched history. This bound assumes the clone'"'"'s remote configuration is
   unchanged.
4. **Next.**'
printf '%s\n' "$good" >"$SANDBOX/good.md"
p="$(s1288_problems "$SANDBOX/good.md")"
[ -z "$p" ] || fail "S1288 control — the decided text is rejected: $p"
printf '%s\n' '### F94 — x' '' '3. **The bounds.** No `refs/heads/*` ref changes and no' '   existing tag moves; `git fetch origin` may add tags.' '4. **Next.**' >"$SANDBOX/old.md"
[ -n "$(s1288_problems "$SANDBOX/old.md")" ] || fail "S1288 control — the old sentence passes"
for cut in '`refs/remotes/origin/*`' 'adds new tags' 'checked-out WIP head' 'no other' 'no existing tag moves' 'remote configuration'; do
  changed="${good/"$cut"/changed}"
  [ "$changed" != "$good" ] || fail "S1288 control — the plant '$cut' changed nothing"
  printf '%s\n' "$changed" >"$SANDBOX/cut.md"
  [ -n "$(s1288_problems "$SANDBOX/cut.md")" ] || fail "S1288 control — item 3 without '$cut' passes"
done

test_done

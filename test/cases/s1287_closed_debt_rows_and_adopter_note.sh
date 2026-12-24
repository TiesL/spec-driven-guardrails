#!/usr/bin/env bash
# S1287 — The five closed Technical debt rows stay gone, no live file points at one, and the CHANGELOG names each and tells adopters that a saved --effort is now a usage error (#1023 AC6, AC7, AC8; D208)
# Covers: F39, F40
#
# The five row deletions, the two repairs of the check_ci_guard row and the CHANGELOG bullet are the
# maintainer's decided texts (Human decision 1 on #1023, "D208: confirmed"; other words need a new card).
# Seam: PRD.md's Technical debt register, the CHANGELOG bullet that starts "- #1023:", and every
# tracked file that is not a history record (PRD.md's prose, ARCHITECTURE.md, TEST-SCENARIOS.md,
# CHANGELOG.md, CHANGES-ARCHIEF.md, prep/, test/), read as text with comment markers removed and
# line breaks collapsed. Limit: any "debt row" mention in a live file is reported, so a later pointer
# to a surviving row needs an allowance here.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT
R="$TEST_REPO_ROOT"

# s1287_rows <PRD file>: one line per closed row still in the register, or per dangling row reference.
s1287_rows() {
  python3 -I - "$1" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r"^## Technical debt$(.*?)(?=^## |\Z)", text, re.M | re.S)
rows = [l for l in (m.group(1).splitlines() if m else []) if l.startswith("|")]
if len(rows) < 3:
    print("no Technical debt register to read")
for first in ["| Traceability mechanism (F13, W17-W20) designed without practical proof",
              "| Short model aliases (`opus`) and full ids (`claude-opus-5`)",
              "| `model-record-emit.sh` still accepts `--effort` and ignores it",
              "| Superseded model-only Review floor (A33a)",
              "| Writing prose with an apostrophe"]:
    if any(r.startswith(first) for r in rows):
        print("closed row still present: " + first[2:])
for r in rows:
    if re.search(r"row below|\(row (below|above)\)", r, re.I):
        print("register still points at a neighbouring row: " + r[:80])
PY
}

# s1287_pointers <root> <file list>: one line per live file that mentions a debt row.
s1287_pointers() {
  python3 -I - "$1" "$2" <<'PY'
import os, re, sys
root = sys.argv[1]
for name in open(sys.argv[2], encoding="utf-8").read().split("\n"):
    path = os.path.join(root, name)
    if not name or not os.path.isfile(path):
        continue
    if name in ("PRD.md", "ARCHITECTURE.md", "TEST-SCENARIOS.md", "CHANGELOG.md", "CHANGES-ARCHIEF.md") or name.startswith(("prep/", "test/")):
        continue
    text = open(path, encoding="utf-8", errors="replace").read()
    flat = re.sub(r"\s+", " ", re.sub(r"(?m)^[ \t]*(#+|//|>)[ \t]?", "", text))
    for hit in re.finditer(r"\bdebt[ -]rows?\b", flat, re.I):
        print("%s: ...%s..." % (name, flat[max(0, hit.start() - 60):hit.end() + 10]))
PY
}

# s1287_changelog <CHANGELOG file>: problems with the decided bullet.
s1287_changelog() {
  python3 -I - "$1" <<'PY'
import re, sys
decided = """- #1023: `model-record-emit.sh` no longer accepts `--effort`. **Adopters:** a
saved prompt that still passes it now gets a usage error (exit 2, no marker
line), so the role cannot post its marker until the flag is dropped. Remove
`--effort` from saved prompts; add `--launch-effort <label>` only where the
dispatch itself set that effort. Five Technical debt rows are closed in
`PRD.md`: the `--effort` compatibility flag (removed here); the unproven
traceability mechanism (its trigger, a first real work item through the
chain, has fired); short model aliases (`policy/model-ids.tsv` met the
trigger; an unmapped historic id stays a gap); the model-only Review floor
(superseded by F87/F88); and apostrophes in single-quoted `python3 -c`
blocks (`check-no-quote-break.sh`, #228)."""
norm = lambda s: " ".join(s.split())
lines = open(sys.argv[1], encoding="utf-8").read().split("\n")
section, found = None, []
for i, line in enumerate(lines):
    if line.startswith("## "):
        section = line[3:]
    elif line.startswith("- #1023:"):
        block = [line]
        for nxt in lines[i + 1:]:
            if not nxt.startswith("  "):
                break
            block.append(nxt)
        found.append((section, norm("\n".join(block))))
if len(found) != 1:
    print("expected one bullet that starts '- #1023:', found %d" % len(found))
    sys.exit(0)
section, bullet = found[0]
# "Unreleased", or the release it moves into after v0.13.0
v = re.match(r"v(\d+)\.(\d+)\.", section or "")
if not (section == "Unreleased" or (v and (int(v.group(1)), int(v.group(2))) > (0, 13))):
    print("the #1023 bullet is not under Unreleased or a release after v0.13.0: %r" % section)
if bullet != norm(decided):
    print("the #1023 bullet does not have the decided words")
PY
}

# ===== the real tree ==========================================================
p="$(s1287_rows "$R/PRD.md")"
[ -z "$p" ] || fail "S1287/AC6 rows — $p"
git -C "$R" ls-files >"$SANDBOX/files" || fail "S1287 — git ls-files failed"
grep -qx 'check-no-quote-break.sh' "$SANDBOX/files" || fail "S1287 — the file list does not hold check-no-quote-break.sh"
p="$(s1287_pointers "$R" "$SANDBOX/files")"
[ -z "$p" ] || fail "S1287/AC6 pointers — a live file still points at a removed row: $p"
p="$(s1287_changelog "$R/CHANGELOG.md")"
[ -z "$p" ] || fail "S1287/AC7,AC8 CHANGELOG — $p"

# ===== controls: each check bites =============================================
table='## Technical debt

| What | Why | Trigger |
|---|---|---|
| A surviving row | why | when |'
printf '%s\n' "$table" >"$SANDBOX/clean.md"
p="$(s1287_rows "$SANDBOX/clean.md")"
[ -z "$p" ] || fail "S1287 control — a clean register is rejected: $p"
i=0
for row in '| Traceability mechanism (F13, W17-W20) designed without practical proof | w | t |' \
  '| Short model aliases (`opus`) and full ids (`claude-opus-5`) x | w | t |' \
  '| `model-record-emit.sh` still accepts `--effort` and ignores it, x | w | t |' \
  '| Superseded model-only Review floor (A33a): x | w | t |' \
  '| Writing prose with an apostrophe (x) | w | t |' \
  '| Another row | see the row below | t |'; do
  i=$((i + 1))
  printf '%s\n%s\n' "$table" "$row" >"$SANDBOX/row-$i.md"
  [ -n "$(s1287_rows "$SANDBOX/row-$i.md")" ] || fail "S1287 control — planted row $i is not reported"
done
printf '# prose\n' >"$SANDBOX/noreg.md"
[ -n "$(s1287_rows "$SANDBOX/noreg.md")" ] || fail "S1287 control — a PRD without a register passes"

mkdir -p "$SANDBOX/tree/test"
printf '# found by hand. See the matching PRD.md Technical debt\n# row.\n' >"$SANDBOX/tree/wrapped.sh"
printf '# (PRD debt row).\n' >"$SANDBOX/tree/test/history.sh"
printf 'wrapped.sh\ntest/history.sh\n' >"$SANDBOX/list"
p="$(s1287_pointers "$SANDBOX/tree" "$SANDBOX/list")"
case "$p" in
  *wrapped.sh:*) : ;;
  *) fail "S1287 control — a pointer wrapped over two comment lines is not reported" ;;
esac
case "$p" in
  *history.sh*) fail "S1287 control — a history record is reported" ;;
esac

# the CHANGELOG controls start from the decided bullet itself, so they are green before it is written
bullet='- #1023: `model-record-emit.sh` no longer accepts `--effort`. **Adopters:** a
  saved prompt that still passes it now gets a usage error (exit 2, no marker
  line), so the role cannot post its marker until the flag is dropped. Remove
  `--effort` from saved prompts; add `--launch-effort <label>` only where the
  dispatch itself set that effort. Five Technical debt rows are closed in
  `PRD.md`: the `--effort` compatibility flag (removed here); the unproven
  traceability mechanism (its trigger, a first real work item through the
  chain, has fired); short model aliases (`policy/model-ids.tsv` met the
  trigger; an unmapped historic id stays a gap); the model-only Review floor
  (superseded by F87/F88); and apostrophes in single-quoted `python3 -c`
  blocks (`check-no-quote-break.sh`, #228).'
log() { printf '## %s\n\n%s\n- #1: other\n' "$2" "$3" >"$SANDBOX/$1.md"; }
for ok in 'Unreleased' 'v0.14.0 — later' 'v1.0.0 — later'; do
  log ok "$ok" "$bullet"
  p="$(s1287_changelog "$SANDBOX/ok.md")"
  [ -z "$p" ] || fail "S1287 control — the decided bullet under '$ok' is rejected: $p"
done
log old 'v0.13.0 — released' "$bullet"
[ -n "$(s1287_changelog "$SANDBOX/old.md")" ] || fail "S1287 control — a bullet in an already released section passes"
log none Unreleased '- #2: something else'
[ -n "$(s1287_changelog "$SANDBOX/none.md")" ] || fail "S1287 control — a missing bullet passes"
for cut in 'now gets a usage error' 'Remove' '(removed here)' 'the unproven' 'short model aliases' 'the model-only Review floor' 'apostrophes'; do
  changed="${bullet/"$cut"/changed}"
  [ "$changed" != "$bullet" ] || fail "S1287 control — the plant '$cut' changed nothing"
  log cut Unreleased "$changed"
  [ -n "$(s1287_changelog "$SANDBOX/cut.md")" ] || fail "S1287 control — a bullet without '$cut' passes"
done

test_done

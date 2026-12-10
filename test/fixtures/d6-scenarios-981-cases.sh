# shellcheck shell=bash
# Shared by test/cases/s1048 and s1049 (#981): source after test/lib.sh.
# Seam: the behavior scenario file and the rules table, through test/fixtures/d6-scenarios-981.py.

D981S="$TEST_REPO_ROOT/test/fixtures/d6-scenarios-981.py"
D981S_SCEN="$TEST_REPO_ROOT/test/behavior/orchestrator-scenarios.md"
D981S_TSV="$TEST_REPO_ROOT/skills/role-contracts/orchestrator-rules.tsv"
d981s() { python3 -I "$D981S" "$@"; }

# d981s_real N ID: the problems of OB<N> in the real files, one failure per problem.
d981s_real() {
  local p line
  p="$(d981s check "$1" "$D981S_SCEN" "$D981S_TSV" 2>&1)"
  [ -z "$p" ] && return
  while IFS= read -r line; do fail "$2 — $line"; done <<<"$p"
}

# d981s_tsv: $SANDBOX/rules.tsv, the real table with the covered_by edges the Developer's pair
# adds (OB105 and OB106 on OR46, OB105 on OR48); a table that has them already is unchanged.
d981s_tsv() {
  python3 -I - "$D981S_TSV" "$SANDBOX/rules.tsv" <<'PY'
import sys
src, dst = sys.argv[1:3]
want = {"OR46": ["OB105", "OB106"], "OR48": ["OB105"]}
rows = []
for line in open(src, encoding="utf-8").read().split("\n"):
    cols = line.split("\t")
    if cols[0] in want and len(cols) >= 5:
        have = cols[4].split(",")
        cols[4] = ",".join(have + [x for x in want[cols[0]] if x not in have])
    rows.append("\t".join(cols))
open(dst, "w", encoding="utf-8").write("\n".join(rows))
PY
}

# d981s_positive N ID: with those edges the real scenario file passes (the check is satisfiable).
d981s_positive() {
  local p
  p="$(d981s check "$1" "$D981S_SCEN" "$SANDBOX/rules.tsv" 2>&1)"
  [ -z "$p" ] || fail "$2/control — the scenario does not pass with the covered_by edges: $(printf '%s' "$p" | tr '\n' ';')"
}

# d981s_mut N ID EXPECT LABEL PYEXPR: PYEXPR edits the text t of a copy of the scenario file;
# the check must report EXPECT. The control names the plant it caught.
d981s_mut() {
  local out
  python3 -I - "$D981S_SCEN" "$SANDBOX/s.md" "$5" <<'PY' || { fail "$2 — the plant failed: $4"; return; }
import sys
src, dst, expr = sys.argv[1:4]
t = open(src, encoding="utf-8").read()
before = t


def block(ob, fn):
    """Apply fn to the text of one scenario block (heading to the next heading)."""
    global t
    i = t.index("### " + ob + " ")
    j = min(x for x in (t.find("\n### ", i + 1), t.find("\n## ", i + 1)) if x >= 0) + 1
    t = t[:i] + fn(t[i:j]) + t[j:]


def once(s, old, new):
    assert s.count(old) == 1, "the plant key occurs %d times: %s" % (s.count(old), old)
    return s.replace(old, new, 1)


def line(s, prefix, text):
    """Replace the whole line that starts with prefix."""
    i = s.index(prefix)
    return s[:i] + text + s[s.index("\n", i):]


def drop(s, prefix):
    """Remove the whole line that starts with prefix, with its newline."""
    i = s.index(prefix)
    return s[:i] + s[s.index("\n", i) + 1:]


exec(expr)
assert t != before, "the plant changed nothing"
open(dst, "w", encoding="utf-8").write(t)
PY
  out="$(d981s check "$1" "$SANDBOX/s.md" "$SANDBOX/rules.tsv" 2>&1)"
  if grep -qF -- "$3" <<<"$out"; then
    echo "CAUGHT: $2 [OB$1] $4 -> $(grep -F -- "$3" <<<"$out" | head -n 1 | cut -c1-120)"
  else
    fail "$2/neg — $4 was not reported as '$3': $(printf '%s' "$out" | head -n 2 | tr '\n' '|')"
  fi
}

# d981s_tsv_mut N ID EXPECT LABEL ROW: the table without OB<N> on ROW's covered_by.
d981s_tsv_mut() {
  local out
  python3 -I - "$SANDBOX/rules.tsv" "$SANDBOX/rules-mut.tsv" "OB$1" "$5" <<'PY' || { fail "$2 — the plant failed: $4"; return; }
import sys
src, dst, ob, row = sys.argv[1:5]
rows = []
for line in open(src, encoding="utf-8").read().split("\n"):
    cols = line.split("\t")
    if cols[0] == row:
        cols[4] = ",".join(x for x in cols[4].split(",") if x != ob)
    rows.append("\t".join(cols))
open(dst, "w", encoding="utf-8").write("\n".join(rows))
PY
  out="$(d981s check "$1" "$D981S_SCEN" "$SANDBOX/rules-mut.tsv" 2>&1)"
  if grep -qF -- "$3" <<<"$out"; then
    echo "CAUGHT: $2 [OB$1] $4 -> $(grep -F -- "$3" <<<"$out" | head -n 1 | cut -c1-120)"
  else
    fail "$2/neg — $4 was not reported as '$3': $(printf '%s' "$out" | head -n 2 | tr '\n' '|')"
  fi
}

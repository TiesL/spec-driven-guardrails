#!/usr/bin/env bash
# S1109 — the leak witness: every other scenario of #1065 runs with an empty case-local TMPDIR and leaves it empty, whether it passes or fails; a planted leaky case is caught (#1065 AC8, AC9; A108 addendum 1 D6)
# Covers: F90
#
# Each scenario of this item (S1100-S1114 except this one and the retired S1111 and S1112, S1113 included since review round 2, S1130, S1132 and S1134 of S1130-S1135 since Decision 143 retired S1131, S1133 and S1135 with their Git-view oracles) runs as its own process, from the repository root, with TMPDIR
# set to a fresh empty directory. A mktemp shim first on PATH makes a call without a template honor TMPDIR on every
# platform (BSD mktemp -d writes to the system directory instead), so the sandbox that test/lib.sh makes and every
# temporary file of a tool lands inside that directory; the sandbox must be gone, and nothing else may be left, when the
# process ends. The witness does not care how the scenario ended: a red scenario must clean up too. Controls: a planted
# case that leaks through mktemp, one that leaks through Python's tempfile, and one that cleans up, so an empty directory
# afterwards proves something. Not asserted: a leak outside TMPDIR (an absolute path, the repository tree), and what a
# scenario prints.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
R="$TEST_REPO_ROOT"
W="$SANDBOX/w"
mkdir -p "$W" "$SANDBOX/shim" "$SANDBOX/ctl"
REAL_MKTEMP="$(command -v mktemp)"; export REAL_MKTEMP
cat >"$SANDBOX/shim/mktemp" <<'SH'
#!/bin/sh
# a call without a template (no argument, or only -d) is made inside TMPDIR; every other call is the real mktemp
real="${REAL_MKTEMP:?}"
case "$#:${1-}" in
  0: | 1:-d) exec "$real" ${1:+"$1"} "${TMPDIR:?}/tmp.XXXXXXXX" ;;
  *) exec "$real" "$@" ;;
esac
SH
chmod +x "$SANDBOX/shim/mktemp"

cat >"$SANDBOX/ctl/leaky-mktemp.sh" <<'SH'
#!/usr/bin/env bash
mktemp -d >/dev/null
SH
cat >"$SANDBOX/ctl/leaky-python.sh" <<'SH'
#!/usr/bin/env bash
python3 -I -c 'import tempfile; tempfile.mkdtemp(prefix="leak-")'
SH
cat >"$SANDBOX/ctl/clean.sh" <<'SH'
#!/usr/bin/env bash
d="$(mktemp -d)"
trap 'rm -rf "$d"' EXIT
echo x >"$d/f"
python3 -I -c 'import tempfile; d = tempfile.TemporaryDirectory(); d.cleanup()'
SH

# start <name> <file>: the scenario in the background, TMPDIR fresh and empty; <name>.rc holds its exit status when it ends
start() {
  local name="$1" file="$2" t="$W/$1.tmp"
  rm -rf "$t" "$W/$name.rc" "$W/$name.log"
  mkdir -p "$t"
  ( cd "$R" && PATH="$SANDBOX/shim:$PATH" TMPDIR="$t" bash "$file" >"$W/$name.log" 2>&1; echo "$?" >"$W/$name.rc" ) &
}
# run_all <name=file>...: at most four at a time
run_all() {
  local spec running=0
  for spec in "$@"; do
    start "${spec%%=*}" "${spec#*=}"
    running=$((running + 1))
    if [ "$running" -ge 4 ]; then wait; running=0; fi
  done
  wait
}
left_in() { ls -A "$W/$1.tmp" 2>/dev/null | head -n 4 | tr '\n' ' '; }

# --- controls: the witness sees a leak and a clean exit -------------------------------------------------------------------
run_all "ctl-mktemp=$SANDBOX/ctl/leaky-mktemp.sh" "ctl-python=$SANDBOX/ctl/leaky-python.sh" "ctl-clean=$SANDBOX/ctl/clean.sh"
for n in ctl-mktemp ctl-python ctl-clean; do
  [ -f "$W/$n.rc" ] || fail "S1109 control — the planted case $n did not finish"
done
[ -n "$(left_in ctl-mktemp)" ] || fail "S1109 control — a case that leaks through mktemp -d was not caught (the shim or the witness is blind)"
[ -n "$(left_in ctl-python)" ] || fail "S1109 control — a case that leaks through tempfile was not caught"
[ -z "$(left_in ctl-clean)" ] || fail "S1109 control — a case that cleans up left '$(left_in ctl-clean)'"

# --- the scenarios of this item ----------------------------------------------------------------------------------------------
specs=()
for f in "$R"/test/cases/s110[0-8]_*.sh "$R"/test/cases/s111[0-4]_*.sh "$R"/test/cases/s113[0-5]_*.sh; do
  [ -f "$f" ] || continue
  n="$(basename "$f" .sh)"; n="${n%%_*}"
  specs+=("$n=$f")
done
[ "${#specs[@]}" -ge 14 ] || fail "S1109 — only ${#specs[@]} scenarios of this item were found (S1100-S1108, S1113, S1114, S1130, S1132 and S1134 expected: fourteen; S1110, S1111, S1112, S1131, S1133 and S1135 are retired)"
run_all ${specs[@]+"${specs[@]}"}
for spec in ${specs[@]+"${specs[@]}"}; do
  n="${spec%%=*}"
  [ -f "$W/$n.rc" ] || { fail "S1109/$n — the scenario did not finish"; continue; }
  left="$(left_in "$n")"
  [ -z "$left" ] || fail "S1109/$n — the scenario (exit $(cat "$W/$n.rc")) left '$left' in its TMPDIR"
done

test_done

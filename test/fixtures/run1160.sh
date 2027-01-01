#!/usr/bin/env bash
# test/fixtures/run1160.sh — harness for S1334, S1336, S1338 and S1339 (#1160, A143): the real test/run.sh and
# test/lib.sh copied into the sandbox, probe cases that note every path they make, and a recording mktemp, so that
# a case removes what the harness under test left behind. Source after test/lib.sh and sandbox_create.
#
# Bash 3.2-compatible.

# r1160_setup <name> [base]: a copy of the harness ($R1160_H), its records ($R1160_REC), a PATH directory with the
# recording mktemp ($R1160_BIN) and the directory the copied runner gets as TMPDIR ($R1160_BASE, resolved, so its
# paths compare as printed). A base that is given is shared with an earlier setup.
r1160_setup() {
  local dir="$SANDBOX/$1" base="${2:-}"
  R1160_H="$dir/h"
  R1160_REC="$dir/rec"
  R1160_BIN="$dir/bin"
  mkdir -p "$R1160_H/test/cases" "$R1160_H/lib" "$R1160_REC" "$R1160_BIN"
  if [ -z "$base" ]; then
    mkdir -p "$dir/base"
    base="$(cd "$dir/base" && pwd -P)"
  fi
  R1160_BASE="$base"
  # Every shell file beside the runner, and the libraries, so a file they come to source is there too.
  cp "$TEST_REPO_ROOT"/test/*.sh "$R1160_H/test/"
  cp "$TEST_REPO_ROOT"/lib/*.sh "$R1160_H/lib/"
  cat > "$R1160_BIN/mktemp" <<'SH'
#!/bin/sh
# Records every path made (#1160 cases), then answers as the real mktemp.
real=/usr/bin/mktemp
[ -x "$real" ] || real=/bin/mktemp
out="$("$real" "$@")" || exit $?
[ -z "${R1160_REC:-}" ] || printf '%s\n' "$out" >> "$R1160_REC/mktemp"
printf '%s\n' "$out"
SH
  chmod +x "$R1160_BIN/mktemp"
  cat > "$R1160_H/probe.sh" <<'SH'
# Sourced by the probe cases of the #1160 scenarios.
# probe_note <label> <path>: a path the runner gave the case, or the case made in it.
probe_note() { printf '%s\n' "$2" >> "$R1160_REC/$1.paths"; }
# probe_make <label>: what a case makes. It notes its HOME sentinel and temp directory as the runner gave them, a
# file and a directory it makes in that temp directory, and its sandbox (in <label>.sandbox). A temp directory that
# is the one the test handed to the runner is not the run's own, so it is not noted; what is made in it is.
probe_make() {
  local label="$1" made
  probe_note "$label" "$HOME"
  [ "$TMPDIR" = "${R1160_GIVEN:-}" ] || probe_note "$label" "$TMPDIR"
  : > "$TMPDIR/$label.file"
  probe_note "$label" "$TMPDIR/$label.file"
  made="$(python3 -I -c 'import tempfile; print(tempfile.mkdtemp())')"
  probe_note "$label" "$made"
  sandbox_create
  printf '%s\n' "$SANDBOX" >> "$R1160_REC/$label.sandbox"
  echo "$label" > "$SANDBOX/marker"
}
# probe_check_earlier <label>: before its own work, a case names every path an earlier case noted that is still
# there.
probe_check_earlier() {
  local label="$1" list path
  for list in "$R1160_REC"/*.paths "$R1160_REC"/*.sandbox; do
    [ -e "$list" ] || continue
    while IFS= read -r path; do
      [ ! -e "$path" ] || printf '%s started while %s was still there\n' "$label" "$path" >> "$R1160_REC/left-at-next-start"
    done < "$list"
  done
  : > "$R1160_REC/$label.ran"
}
SH
}

# r1160_case <name> [body]: a probe case of the copied harness; the body is the second argument or stdin.
r1160_case() {
  local file="$R1160_H/test/cases/$1.sh"
  {
    cat <<'HEAD'
#!/usr/bin/env bash
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$R1160_H/probe.sh"
HEAD
    if [ "$#" -gt 1 ]; then printf '%s\n' "$2"; else cat; fi
  } > "$file"
}

# r1160_run <label> [VAR=value...]: the copied runner, one worker, TMPDIR the base, the recording mktemp first on
# PATH and none of the outer run's switches. The leak report is off, because probe cases leave files on purpose
# (#1165 AC5; this is its only user). Output in $R1160_REC/<label>.out and .err, status in .rc.
r1160_run() {
  local label="$1"
  shift
  env -u TEST_KEEP_SANDBOX -u MRR_KEEP -u TEST_SHARD -u TEST_TMP_BASE \
    TMPDIR="$R1160_BASE" PATH="$R1160_BIN:$PATH" R1160_H="$R1160_H" R1160_REC="$R1160_REC" R1160_GIVEN="$R1160_BASE" \
    TEST_JOBS=1 TEST_LEAK_REPORT=off "$@" /bin/bash "$R1160_H/test/run.sh" \
    > "$R1160_REC/$label.out" 2> "$R1160_REC/$label.err"
  echo "$?" > "$R1160_REC/$label.rc"
}

# r1160_by_hand <case> [VAR=value...]: one probe case started as a person starts it, without the runner.
r1160_by_hand() {
  local name="$1"
  shift
  env -u TEST_KEEP_SANDBOX -u MRR_KEEP \
    TMPDIR="$R1160_BASE" PATH="$R1160_BIN:$PATH" R1160_H="$R1160_H" R1160_REC="$R1160_REC" R1160_GIVEN="$R1160_BASE" \
    "$@" /bin/bash "$R1160_H/test/cases/$name.sh" > "$R1160_REC/$name.out" 2> "$R1160_REC/$name.err"
  echo "$?" > "$R1160_REC/$name.rc"
}

# r1160_left: every noted path and sandbox that is still there.
r1160_left() {
  local list path
  for list in "$R1160_REC"/*.paths "$R1160_REC"/*.sandbox; do
    [ -e "$list" ] || continue
    while IFS= read -r path; do
      [ ! -e "$path" ] || printf '%s\n' "$path"
    done < "$list"
  done
}

# r1160_run_dir <path>: the sdg-test.* directory of the base that holds <path>; status 1 when none does.
r1160_run_dir() {
  local dir
  for dir in "$R1160_BASE"/sdg-test.*; do
    case "$1" in "$dir"/*) printf '%s\n' "$dir"; return 0 ;; esac
  done
  return 1
}

# r1160_tree <root> <outside>: in <root>, directories of mode 0 holding a link to a directory and a link to a file
# outside it and a hard link to an outside file; and a link to the outside directory beside them.
r1160_tree() {
  local root="$1" outside="$2"
  mkdir -p "$root/locked/inner"
  echo deep > "$root/locked/inner/deep"
  ln -s "$outside/dir" "$root/locked/dirlink"
  ln -s "$outside/file" "$root/locked/filelink"
  ln "$outside/hard" "$root/locked/hard"
  ln -s "$outside/dir" "$root/toplink"
  chmod 000 "$root/locked/inner" "$root/locked"
}

# r1160_outside <dir>: the targets those links point to. Each mode lacks a u bit, so any mode change shows.
r1160_outside() {
  mkdir -p "$1/dir"
  echo inside > "$1/dir/inside"
  echo file > "$1/file"
  echo hard > "$1/hard"
  chmod 400 "$1/dir/inside" "$1/file" "$1/hard"
  chmod 500 "$1/dir"
}

# r1160_snapshot <path...>: one line for each path and everything below it: mode, kind, content and time of last
# change. Links are listed, never followed.
r1160_snapshot() {
  python3 -I - "$@" <<'PY'
import hashlib, os, stat, sys

def walk(path):
    if not os.path.lexists(path):
        print("%s missing" % path)
        return
    info = os.lstat(path)
    if stat.S_ISLNK(info.st_mode):
        what = "link " + os.readlink(path)
    elif stat.S_ISDIR(info.st_mode):
        what = "dir"
    else:
        with open(path, "rb") as stream:
            what = "file " + hashlib.sha256(stream.read()).hexdigest()
    print("%s %04o %s %d" % (path, stat.S_IMODE(info.st_mode), what, int(info.st_mtime)))
    if what == "dir":
        for name in sorted(os.listdir(path)):
            walk(os.path.join(path, name))

for given in sys.argv[1:]:
    walk(given)
PY
}

# r1160_cleanup: removes what this case's own processes made and left outside its sandbox (the paths its probes
# noted as sandboxes and those its mktemp recorded), and gives the sandbox its modes back so it can be removed.
r1160_cleanup() {
  local rec path
  for rec in "$SANDBOX"/*/rec; do
    [ -d "$rec" ] || continue
    cat "$rec/mktemp" "$rec"/*.sandbox 2>/dev/null | while IFS= read -r path; do
      case "$path" in
        "$SANDBOX"/*) continue ;;
        /*/tmp.*|/*/sdg-test.*) ;;
        *) continue ;;
      esac
      [ -e "$path" ] || continue
      chmod -R u+rwx "$path" 2>/dev/null
      /bin/rm -rf "$path"
    done
  done
  chmod -R u+rwx "$SANDBOX" 2>/dev/null
}

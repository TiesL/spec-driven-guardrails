#!/usr/bin/env bash
# S1340 — With TMPDIR inside a git repository, the harness works outside it and leaves the repository unchanged.
# Covers: F1, F117
#
# Issue #1160 AC5, AC8, AC9 (A143 amendment 5). Seam: the real test/run.sh and test/lib.sh copied into the sandbox
# with probe cases (test/fixtures/run1160.sh). Every TMPDIR and repository they get is built here: this case's own
# TMPDIR is not relied on.
#
# Arms: worktree gitdir bare link outside refused nounset (all without an argument).
#
# Falsifiers: a run directory, case TMPDIR or sandbox with a repository at or above it (the four repository arms);
# a file made in the repository, also one removed again (they compare modes and change times); a link into a
# repository judged by its own path (link); a TMPDIR outside every repository replaced or resolved (outside); going
# on inside the repository when the chosen directory refuses (refused); the source-time trap turning a failed case
# green (nounset).

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../fixtures/run1160.sh
. "$TEST_REPO_ROOT/test/fixtures/run1160.sh"

# This case's own rule for "inside a repository", not the harness's: at or above the resolved path lies a .git
# entry, or a git directory. The path itself may be gone.
s1340_repo_above() {
  local dir="$1"
  while :; do
    if [ -e "$dir/.git" ] || [ -L "$dir/.git" ]; then return 0; fi
    if [ -f "$dir/HEAD" ] && [ -d "$dir/objects" ] && [ -d "$dir/refs" ]; then return 0; fi
    if [ "$dir" = / ] || [ "$dir" = . ]; then return 1; fi
    dir="$(dirname "$dir")"
  done
}

# s1340_inside <path>: the rule for the nearest directory that is there at or above <path>, resolved.
s1340_inside() {
  local path="$1"
  while [ ! -d "$path" ]; do path="$(dirname "$path")"; done
  s1340_repo_above "$(cd "$path" && pwd -P)"
}

# A role session's TMPDIR lies in a .git directory, so the fixtures here need another one then. A TMPDIR outside
# every repository stays, so in a run this case's files stay in the run directory.
for s1340_dir in "${TMPDIR:-}" "$(getconf DARWIN_USER_TEMP_DIR 2>/dev/null)" /tmp; do
  [ -d "$s1340_dir" ] || continue
  s1340_inside "$s1340_dir" || break
done
if [ ! -d "$s1340_dir" ] || s1340_inside "$s1340_dir"; then
  echo "    FAIL: S1340 — fixture: no temporary directory outside every repository" >&2
  exit 1
fi
export TMPDIR="${s1340_dir%/}"
unset GIT_CEILING_DIRECTORIES

sandbox_create
trap 'r1160_cleanup; sandbox_destroy' EXIT
s1340_inside "$SANDBOX" && fail "S1340 — fixture: this case's own sandbox is inside a repository: $SANDBOX"

# s1340_repo <name> <worktree|gitdir|bare|link>: a repository with one commit. Sets S1340_REPO (resolved),
# S1340_GITDIR, S1340_GIVEN (the TMPDIR the harness gets) and S1340_LINK (the link, in the link arm).
s1340_repo() {
  local dir tree commit
  mkdir -p "$SANDBOX/$1-fx"
  dir="$(cd "$SANDBOX/$1-fx" && pwd -P)"
  S1340_REPO="$dir/repo"
  S1340_LINK=""
  if [ "$2" = bare ]; then
    S1340_GITDIR="$S1340_REPO"
    git init -q --bare -b main "$S1340_REPO"
    tree="$(git --git-dir="$S1340_GITDIR" mktree </dev/null)"
    commit="$(git --git-dir="$S1340_GITDIR" commit-tree "$tree" -m base)"
    git --git-dir="$S1340_GITDIR" update-ref refs/heads/main "$commit"
  else
    S1340_GITDIR="$S1340_REPO/.git"
    git init -q -b main "$S1340_REPO"
    echo tracked > "$S1340_REPO/tracked"
    git -C "$S1340_REPO" add tracked
    git -C "$S1340_REPO" -c commit.gpgsign=false commit -q -m base
  fi
  case "$2" in
    gitdir) S1340_GIVEN="$S1340_GITDIR/session/tmp"; mkdir -p "$S1340_GIVEN" ;;
    link)
      mkdir -p "$S1340_GITDIR/linked/tmp"
      S1340_LINK="$dir/link"
      ln -s "$S1340_GITDIR/linked/tmp" "$S1340_LINK"
      S1340_GIVEN="$S1340_LINK"
      ;;
    *) S1340_GIVEN="$S1340_REPO/scratch/tmp"; mkdir -p "$S1340_GIVEN" ;;
  esac
  s1340_inside "$S1340_GIVEN" && git -C "$S1340_GIVEN" rev-parse --git-dir >/dev/null 2>&1 \
    || fail "S1340 — fixture: $S1340_GIVEN is not inside a repository"
}

# The git state of the fixture repository: refs, HEAD, its own settings, objects and, with a work tree, status.
s1340_state() {
  git --git-dir="$S1340_GITDIR" for-each-ref
  git --git-dir="$S1340_GITDIR" rev-parse HEAD
  git --git-dir="$S1340_GITDIR" config --local --list
  git --git-dir="$S1340_GITDIR" count-objects -v
  [ "$S1340_GITDIR" = "$S1340_REPO" ] \
    || git --no-optional-locks -C "$S1340_REPO" status --porcelain --untracked-files=all
}

# Records the repository before a start. Every time in it is set back, so anything made in a directory there shows,
# also when it is removed again.
s1340_before() {
  s1340_state > "$R1160_REC/state.before" 2>&1
  find "$S1340_REPO" -exec touch -t 202001010000 {} +
  r1160_snapshot "$S1340_REPO" ${S1340_LINK:+"$S1340_LINK"} > "$R1160_REC/files.before"
}

s1340_unchanged() {
  r1160_snapshot "$S1340_REPO" ${S1340_LINK:+"$S1340_LINK"} > "$R1160_REC/files.after"
  s1340_state > "$R1160_REC/state.after" 2>&1
  diff "$R1160_REC/files.before" "$R1160_REC/files.after" > "$R1160_REC/files.diff" \
    || fail "$1 — the repository's files, modes or times changed: $(grep '^[<>]' "$R1160_REC/files.diff" | head -3)"
  diff "$R1160_REC/state.before" "$R1160_REC/state.after" > "$R1160_REC/state.diff" \
    || fail "$1 — the repository's git state changed: $(head -5 "$R1160_REC/state.diff")"
}

# The probe case of the copied harness. It makes its sandbox first: by hand, what it wrote into TMPDIR before that
# would be its own file in the repository.
s1340_probe() {
  r1160_case a_probe <<'BODY'
: > "$R1160_REC/a_probe.started"
sandbox_create
printf '%s\n' "$SANDBOX" > "$R1160_REC/a_probe.sandbox"
(cd "$SANDBOX" && pwd -P) > "$R1160_REC/a_probe.sandbox-real"
(cd "$TMPDIR" && pwd -P) > "$R1160_REC/a_probe.tmp-real"
mkdir "$SANDBOX/plain"
(cd "$SANDBOX/plain" && git rev-parse --git-dir) > "$R1160_REC/a_probe.git" 2>/dev/null
echo "$?" > "$R1160_REC/a_probe.gitrc"
: > "$R1160_REC/a_probe.ran"
exit 0
BODY
}

# s1340_setup <name> <given TMPDIR>: a copy of the harness that gets that TMPDIR.
s1340_setup() {
  r1160_setup "$1" "$2"
  : > "$R1160_REC/mktemp"
}

# s1340_start <run|hand> [case]: the runner, or one case as a person starts it. Sets S1340_RC and S1340_LOG.
s1340_start() {
  if [ "$1" = run ]; then
    S1340_LOG=run
    r1160_run run
  else
    S1340_LOG="$2"
    r1160_by_hand "$2"
  fi
  S1340_RC="$(cat "$R1160_REC/$S1340_LOG.rc" 2>/dev/null)"
}

s1340_said() { tail -4 "$R1160_REC/$S1340_LOG.err"; }

# s1340_outside_repos <label> <what> <resolved path>
s1340_outside_repos() {
  if [ -z "$3" ]; then
    fail "$1 — no $2 was recorded"
  elif s1340_repo_above "$3"; then
    fail "$1 — the $2 has a repository at or above it: $3"
  fi
}

# s1340_made <label> <least>: every path the harness made with mktemp had no repository at or above it and is gone.
s1340_made() {
  local path count=0 inside="" left=""
  while IFS= read -r path; do
    count=$((count + 1))
    if s1340_inside "$(dirname "$path")"; then inside="$inside $path"; fi
    [ ! -e "$path" ] || left="$left $path"
  done < "$R1160_REC/mktemp"
  [ "$count" -ge "$2" ] || fail "$1 — fixture: mktemp recorded $count paths, not at least $2"
  [ -z "$inside" ] || fail "$1 — made with a repository at or above it:$inside"
  [ -z "$left" ] || fail "$1 — still there afterwards:$left"
}

# s1340_repo_arm <worktree|gitdir|bare|link>
s1340_repo_arm() {
  local mode label least
  for mode in run hand; do
    label="S1340 ($1, $mode)"
    s1340_repo "$1-$mode" "$1"
    s1340_setup "$1-$mode" "$S1340_GIVEN"
    s1340_probe
    s1340_before
    s1340_start "$mode" a_probe
    s1340_unchanged "$label"
    [ "$S1340_RC" = 0 ] || fail "$label — exited $S1340_RC, not 0: $(s1340_said)"
    least=1
    if [ "$mode" = run ]; then
      least=3
      assert_contains "$label — the verdict" "Tests: 1 passed." "$(cat "$R1160_REC/run.out")"
    fi
    [ -e "$R1160_REC/a_probe.ran" ] || { fail "$label — the probe case did not reach its end"; continue; }
    s1340_outside_repos "$label" sandbox "$(cat "$R1160_REC/a_probe.sandbox-real")"
    s1340_outside_repos "$label" "case's TMPDIR" "$(cat "$R1160_REC/a_probe.tmp-real")"
    [ "$(cat "$R1160_REC/a_probe.gitrc")" != 0 ] \
      || fail "$label — git finds a repository from a plain directory of the sandbox: $(cat "$R1160_REC/a_probe.git")"
    s1340_made "$label" "$least"
    [ "$mode" = run ] || continue
    s1340_names_directory "$label" "$(dirname "$(grep '/sdg-test\.[^/]*$' "$R1160_REC/mktemp" | head -1)")"
  done
}

# s1340_names_directory <label> <directory>: the runner says on stderr which directory it uses when it moved TMPDIR.
# The directory counts as a word of its own, resolved or not; a line about another run's directory does not.
s1340_names_directory() {
  local word real named=""
  real="$(cd "$2" 2>/dev/null && pwd -P)"
  grep -v 'sdg-test' "$R1160_REC/run.err" | tr -s ' \t"\047(),:;=`' '\n' > "$R1160_REC/words"
  while IFS= read -r word; do
    word="${word%.}"
    word="${word%/}"
    if [ "$word" = "$2" ] || [ "$word" = "$real" ]; then named=1; fi
  done < "$R1160_REC/words"
  [ -n "$named" ] || fail "$1 — the run does not name on stderr the directory it used instead of TMPDIR: $2"
}

# A TMPDIR outside every repository, plain and reached through a link: used as given.
arm_outside() {
  local dir kind given mode label made
  mkdir -p "$SANDBOX/outside-fx/real"
  dir="$(cd "$SANDBOX/outside-fx" && pwd -P)"
  ln -s "$dir/real" "$dir/link"
  for kind in real link; do
    given="$dir/$kind"
    s1340_inside "$given" && fail "S1340 (outside) — fixture: $given is inside a repository"
    for mode in run hand; do
      label="S1340 (outside, $kind, $mode)"
      s1340_setup "outside-$kind-$mode" "$given"
      s1340_probe
      s1340_start "$mode" a_probe
      [ "$S1340_RC" = 0 ] || fail "$label — exited $S1340_RC, not 0: $(s1340_said)"
      [ -e "$R1160_REC/a_probe.ran" ] || { fail "$label — the probe case did not reach its end"; continue; }
      if [ "$mode" = run ]; then
        made="$(grep '/sdg-test\.[^/]*$' "$R1160_REC/mktemp" | head -1)"
      else
        made="$(cat "$R1160_REC/a_probe.sandbox")"
      fi
      [ -n "$made" ] && [ "$(dirname "$made")" = "$given" ] \
        || fail "$label — not made in the TMPDIR as given ($given): ${made:-nothing recorded}"
      s1340_made "$label" 1
      [ -z "$(ls -A "$dir/real")" ] || fail "$label — left in the given TMPDIR: $(ls -A "$dir/real" | head -3)"
    done
  done
}

# A mktemp that refuses every directory outside the fixture repository, the one the harness chooses included, and
# answers inside it: a harness that goes on inside the repository is served there.
s1340_refusing_mktemp() {
  cat > "$R1160_BIN/mktemp" <<'SH'
#!/bin/sh
real=/usr/bin/mktemp
[ -x "$real" ] || real=/bin/mktemp
template=
for arg in "$@"; do
  case "$arg" in -*) ;; *) template="$arg" ;; esac
done
dir=
[ -z "$template" ] || dir="$(cd "$(dirname "$template")" 2>/dev/null && pwd -P)"
case "$dir/" in
  "$S1340_REPO"/*)
    out="$("$real" "$@")" || exit $?
    printf '%s\n' "$out" >> "$R1160_REC/mktemp"
    printf '%s\n' "$out"
    exit 0
    ;;
esac
printf '%s\n' "$template" >> "$R1160_REC/refused"
echo "mktemp: refused by the S1340 fixture" >&2
exit 1
SH
}

arm_refused() {
  local mode label template message
  for mode in run hand; do
    label="S1340 (refused, $mode)"
    s1340_repo "refused-$mode" gitdir
    s1340_setup "refused-$mode" "$S1340_GIVEN"
    s1340_refusing_mktemp
    export S1340_REPO
    s1340_probe
    s1340_before
    s1340_start "$mode" a_probe
    s1340_unchanged "$label"
    [ "$S1340_RC" != 0 ] || fail "$label — exited 0 although mktemp refuses every directory outside the repository"
    if [ "$mode" = run ]; then
      message="no run directory could be made"
      [ ! -e "$R1160_REC/a_probe.started" ] || fail "$label — a case started"
    else
      message="no sandbox could be made"
      [ ! -e "$R1160_REC/a_probe.ran" ] || fail "$label — the case went on past sandbox_create"
    fi
    assert_contains "$label — stderr" "$message" "$(cat "$R1160_REC/$S1340_LOG.err")"
    [ ! -s "$R1160_REC/mktemp" ] || fail "$label — made inside the repository: $(head -3 "$R1160_REC/mktemp")"
    if [ -s "$R1160_REC/refused" ]; then
      while IFS= read -r template; do
        [ -n "$template" ] && ! s1340_inside "$(dirname "$template")" \
          || fail "$label — the refused call was not for a directory outside every repository: ${template:-no template}"
      done < "$R1160_REC/refused"
    else
      fail "$label — mktemp was never asked for a directory outside the repository"
    fi
  done
}

# lib.sh's trap at source time must not turn a case that reads an unset variable green, with a sandbox or without.
arm_nounset() {
  local name mode label given
  mkdir -p "$SANDBOX/nounset-fx/tmp"
  given="$(cd "$SANDBOX/nounset-fx/tmp" && pwd -P)"
  for mode in hand run; do
    s1340_setup "nounset-$mode" "$given"
    r1160_case n_bare <<'BODY'
: > "$R1160_REC/n_bare.started"
: "$s1340_never_set"
: > "$R1160_REC/n_bare.ran"
exit 0
BODY
    r1160_case n_box <<'BODY'
sandbox_create
printf '%s\n' "$SANDBOX" > "$R1160_REC/n_box.sandbox"
: > "$R1160_REC/n_box.started"
: "$s1340_never_set"
: > "$R1160_REC/n_box.ran"
exit 0
BODY
    [ "$mode" = hand ] || s1340_start run
    for name in n_bare n_box; do
      label="S1340 (nounset, $mode, $name)"
      [ "$mode" = run ] || s1340_start hand "$name"
      [ "$S1340_RC" != 0 ] || fail "$label — exited 0 after reading an unset variable"
      [ -e "$R1160_REC/$name.started" ] || fail "$label — fixture: the case did not reach the read"
      [ ! -e "$R1160_REC/$name.ran" ] || fail "$label — the case went on after the read"
      if [ "$mode" = run ]; then
        assert_contains "$label — the verdict" "FAIL  $name" "$(cat "$R1160_REC/run.out")"
        assert_contains "$label — the reason" "s1340_never_set: unbound variable" "$(cat "$R1160_REC/run.out")"
      else
        assert_contains "$label — the reason" "s1340_never_set: unbound variable" "$(cat "$R1160_REC/$name.err")"
      fi
    done
  done
}

[ "$#" -gt 0 ] || set -- worktree gitdir bare link outside refused nounset
for arm in "$@"; do
  case "$arm" in
    worktree|gitdir|bare|link) s1340_repo_arm "$arm" ;;
    *) "arm_$arm" ;;
  esac
done

test_done

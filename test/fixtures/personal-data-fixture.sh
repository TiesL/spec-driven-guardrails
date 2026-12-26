#!/usr/bin/env bash
# test/fixtures/personal-data-fixture.sh — shared helpers for S1344-S1350
# (#748, A144). Source after test/lib.sh.
#
# Every sample is joined at run time (AC10, D219): no committed line holds a
# whole home path, an encoded path or an address outside the allowed forms.
# shellcheck disable=SC2034

PD_DIR="$TEST_REPO_ROOT/.github/personal-data"
PD_PYTHON="$(command -v python3)"
# The suite runs on GitHub, where this is set; each case sets it on purpose.
unset GITHUB_ACTIONS

pd_u="Us""ers"
pd_h="ho""me"
pd_at="@"
pd_name="zzqa""person"
pd_domain="mailbox-qa"".dev"
pd_local="jane"".sample"
PD_MAC="/$pd_u/$pd_name/Documents/project"
PD_LINUX="/$pd_h/$pd_name/project"
PD_ENCODED="/private/tmp/agent-1/-$pd_u-$pd_name-Documents-project"
PD_MAIL="$pd_local$pd_at$pd_domain"

# Ends the case with one clear red line while the script does not exist yet.
pd_require_script() {
  if [ ! -f "$PD_DIR/report.py" ] || [ ! -f "$PD_DIR/allow.tsv" ]; then
    fail "$1 — .github/personal-data/report.py or allow.tsv does not exist"
    test_done
  fi
}

# A scratch repository with one commit. Sets PD_REPO and PD_SHA.
pd_new_repo() {
  PD_REPO="$SANDBOX/$1"
  mkdir -p "$PD_REPO"
  git -C "$PD_REPO" init -q -b main
  printf '%s\n' "seed" > "$PD_REPO/seed.txt"
  pd_commit
}

pd_commit() {
  git -C "$PD_REPO" add -A -f
  git -C "$PD_REPO" commit -q --allow-empty -m "step"
  PD_SHA="$(git -C "$PD_REPO" rev-parse HEAD)"
}

# pd_write <path in the repository> <line>...
pd_write() {
  local path="$PD_REPO/$1"
  shift
  mkdir -p "$(dirname "$path")"
  printf '%s\n' "$@" > "$path"
}

# Runs the script (PD_SCRIPT, default the repository's own) in PD_REPO with
# the given arguments. Sets PD_OUT, PD_ERR and PD_STATUS.
pd_run() {
  PD_OUT="$(cd "$PD_REPO" && "$PD_PYTHON" -I "${PD_SCRIPT:-$PD_DIR/report.py}" "$@" 2> "$SANDBOX/pd.err")"
  PD_STATUS=$?
  PD_ERR="$(cat "$SANDBOX/pd.err")"
}

pd_findings() {
  grep '^personal-data: finding ' <<< "$PD_OUT" | LC_ALL=C sort
}

# pd_done <home-path> <home-path-encoded> <email> <binary-files-not-read>
pd_done() {
  printf 'personal-data: done home-path=%s home-path-encoded=%s email=%s binary-files-not-read=%s' "$1" "$2" "$3" "$4"
}

# pd_finding <file> <line> <kind>
pd_finding() {
  printf 'personal-data: finding file=%s line=%s kind=%s' "$1" "$2" "$3"
}

# pd_expect <label> <done line> [finding line...] — a complete run: exit 0,
# nothing on stderr, exactly these findings, the done line last.
pd_expect() {
  local label="$1" done_line="$2" expected actual
  shift 2
  [ "$PD_STATUS" -eq 0 ] || fail "$label — exit $PD_STATUS, expected 0; output: $PD_OUT $PD_ERR"
  [ -z "$PD_ERR" ] || fail "$label — stderr is not empty: $PD_ERR"
  expected=""
  [ "$#" -gt 0 ] && expected="$(printf '%s\n' "$@" | LC_ALL=C sort)"
  actual="$(pd_findings)"
  [ "$actual" = "$expected" ] || fail "$label — findings differ; expected [$expected] got [$actual]"
  [ "$(tail -n 1 <<< "$PD_OUT")" = "$done_line" ] \
    || fail "$label — last line is not '$done_line', got: $(tail -n 1 <<< "$PD_OUT")"
  if grep -qv '^personal-data: ' <<< "$PD_OUT"; then
    fail "$label — a stdout line is not a fixed personal-data form: $PD_OUT"
  fi
}

# No output, on either stream, holds any part of a planted sample.
pd_expect_no_data() {
  local label="$1" part
  for part in "$pd_name" "$pd_local" "$pd_domain"; do
    case "$PD_OUT$PD_ERR" in
      *"$part"*) fail "$label — the output repeats planted data ($part)" ;;
    esac
  done
}

# A scratch copy of the script and its list. Sets PD_COPY.
pd_copy_module() {
  PD_COPY="$SANDBOX/$1"
  mkdir -p "$PD_COPY"
  cp "$PD_DIR/report.py" "$PD_DIR/allow.tsv" "$PD_COPY/"
}

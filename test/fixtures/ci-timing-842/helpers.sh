#!/usr/bin/env bash
# Shared by the #842 cases and by record-goldens.sh: runs docs/measure-ci-timing.sh against the stub `gh` and the
# fixtures in this directory, and reads its output. Source it, do not execute it.
#
# CI842_HELPER names the helper to run (default: the helper of this tree). Bash 3.2-compatible.

CI842_FIX="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CI842_REPO="example/repo"

# ci842_setup <scratch dir>: puts the stub first on a private PATH directory and makes the output directory.
ci842_setup() {
  CI842_HELPER="${CI842_HELPER:-$CI842_FIX/../../../docs/measure-ci-timing.sh}"
  CI842_BIN="$1/ci842-bin"
  CI842_OUT="$1/ci842-out"
  mkdir -p "$CI842_BIN" "$CI842_OUT"
  cp "$CI842_FIX/gh-stub.sh" "$CI842_BIN/gh"
  chmod +x "$CI842_BIN/gh"
}

# ci842_run <name> <run list file | -> <helper arguments...>
# Leaves $CI842_OUT/<name>.{out,err,rc,calls} and <name>.rec, the record a golden holds: stdout, stderr and status in
# one file, so one `cmp` compares all three.
ci842_run() {
  local name="$1" runlist="$2" rc
  shift 2
  : > "$CI842_OUT/$name.calls"
  REPO="$CI842_REPO" PATH="$CI842_BIN:$PATH" STUB_FIX="$CI842_FIX" STUB_CALLS="$CI842_OUT/$name.calls" \
    STUB_RUNLIST="$runlist" /bin/bash "$CI842_HELPER" "$@" > "$CI842_OUT/$name.out" 2> "$CI842_OUT/$name.err"
  rc=$?
  echo "$rc" > "$CI842_OUT/$name.rc"
  {
    printf -- '--- stdout\n'
    cat "$CI842_OUT/$name.out"
    printf -- '--- stderr\n'
    cat "$CI842_OUT/$name.err"
    printf -- '--- status %s\n' "$rc"
  } > "$CI842_OUT/$name.rec"
}

# The invocations that have a golden. Each golden is the helper's own output at the base commit (A154 decision 5),
# recorded by record-goldens.sh and never edited by hand.
ci842_golden_names() {
  printf '%s\n' runs-one-job runs-macos runs-ci usage-bad-mode \
    log-shard0 log-shard1 log-shard2 log-ci-whole \
    log-one-job log-one-job-marker log-one-job-fail log-one-job-negative log-one-job-attempt
}

# ci842_invoke_golden <name>: runs the invocation the golden <name> was recorded from.
ci842_invoke_golden() {
  case "$1" in
    runs-one-job) ci842_run "$1" runs-one.json runs CI 20 ;;
    runs-macos) ci842_run "$1" runs-macos.json runs "CI macOS" 20 ;;
    runs-ci) ci842_run "$1" runs-ci.json runs CI 20 ;;
    usage-bad-mode) ci842_run "$1" - bogus ;;
    log-shard0) ci842_run "$1" - log 7510000000 "" 3 ;;
    log-shard1) ci842_run "$1" - log 7510000001 "" 3 ;;
    log-shard2) ci842_run "$1" - log 7510000002 "" 3 ;;
    log-ci-whole) ci842_run "$1" - log 7600000001 ;;
    log-one-job) ci842_run "$1" - log 7610000001 "" 3 ;;
    log-one-job-marker) ci842_run "$1" - log 7620000001 ;;
    log-one-job-fail) ci842_run "$1" - log 7630000001 ;;
    log-one-job-negative) ci842_run "$1" - log 7640000001 "" 3 ;;
    log-one-job-attempt) ci842_run "$1" - log 7610000001 2 3 ;;
    *) echo "ci842_invoke_golden: no golden named $1" >&2; return 1 ;;
  esac
}

# ci842_rec_stdout <record>: the stdout part of a record.
ci842_rec_stdout() {
  awk '/^--- stderr$/ { f = 0 } f { print } /^--- stdout$/ { f = 1 }' "$1"
}

# ci842_trim: stdin without its trailing blank lines.
ci842_trim() {
  awk '{ a[NR] = $0 } END { n = NR; while (n > 0 && a[n] == "") n--; for (i = 1; i <= n; i++) print a[i] }'
}

# ci842_block <stdout file> <job name>: the lines under the header `job: <job name>`, up to the next `job: ` header.
ci842_block() {
  awk -v want="job: $2" '/^job: / { f = ($0 == want); next } f { print }' "$1" | ci842_trim
}

# ci842_headers <stdout file>: every `job: ` header line, in order.
ci842_headers() {
  grep '^job: ' "$1"
}

# ci842_row <stdout file> <label>: the four figures of the table row with that label, `none` when there is no such
# row and `dup` when there are several. A label may hold spaces and may be longer than the 44-character column.
ci842_row() {
  awk -v want="$2" '
    NF >= 5 && $NF ~ /^-?[0-9]+$/ && $(NF-1) ~ /^-?[0-9]+$/ && $(NF-2) ~ /^-?[0-9]+$/ && $(NF-3) ~ /^-?[0-9]+$/ {
      lab = $1
      for (i = 2; i <= NF - 4; i++) lab = lab " " $i
      if (lab == want) { n++; fig = $(NF-3) " " $(NF-2) " " $(NF-1) " " $NF }
    }
    END { if (n == 0) print "none"; else if (n > 1) print "dup"; else print fig }' "$1"
}

# ci842_prefixed <file> <prefix>: the lines of the file that start with the prefix.
ci842_prefixed() {
  awk -v p="$2" 'index($0, p) == 1' "$1"
}

# ci842_pos <stdout file> <label>: the place of the table row with that label among the rows (1 is first), 0 if absent.
ci842_pos() {
  ci842_labels "$1" | awk -v want="$2" '$0 == want { print NR; found = 1; exit } END { if (!found) print 0 }'
}

# The assertions below need `fail` from test/lib.sh.

# ci842_expect_row <stdout file> <label> "<min> <median> <max> <spread>"
ci842_expect_row() {
  local got
  got="$(ci842_row "$1" "$2")"
  [ "$got" = "$3" ] || fail "row '$2': expected '$3', got '$got'"
}

# ci842_expect_line <file> <exact line> <what>: the file holds that line, whole.
ci842_expect_line() {
  grep -Fxq -- "$2" "$1" || fail "$3: the line is missing: $2"
}

# ci842_expect_same <what> <expected file> <actual file>: byte-identical.
ci842_expect_same() {
  if ! cmp -s "$2" "$3"; then
    fail "$1: output differs from the expected one (< expected, > actual)"
    diff "$2" "$3" | head -20 >&2
  fi
}

# ci842_expect_status <what> <expected> <name of the run>
ci842_expect_status() {
  local got
  got="$(cat "$CI842_OUT/$3.rc")"
  [ "$got" = "$2" ] || fail "$1: expected exit status $2, got $got"
}

# ci842_expect_calls <what> <name of the run> <expected call line>...: the stub was called exactly so, in this order.
ci842_expect_calls() {
  local what="$1" name="$2"
  shift 2
  printf '%s\n' "$@" > "$CI842_OUT/$name.calls.expected"
  ci842_expect_same "$what: the gh calls" "$CI842_OUT/$name.calls.expected" "$CI842_OUT/$name.calls"
}

# ci842_labels <stdout file>: the label of every table row, in the order printed.
ci842_labels() {
  awk '
    NF >= 5 && $NF ~ /^-?[0-9]+$/ && $(NF-1) ~ /^-?[0-9]+$/ && $(NF-2) ~ /^-?[0-9]+$/ && $(NF-3) ~ /^-?[0-9]+$/ {
      lab = $1
      for (i = 2; i <= NF - 4; i++) lab = lab " " $i
      if (lab != "seconds") print lab
    }' "$1"
}

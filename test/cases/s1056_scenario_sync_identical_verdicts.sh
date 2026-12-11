#!/usr/bin/env bash
# S1056 — check-scenario-file-sync.sh keeps its 57297aa verdict on identical trees (#834; A100 D2).
# Covers: F32
# Reference: the script at SYNC_BASE, read with git show (a shallow clone needs
# fetch-depth: 0, as S895). Check ancestry when origin/main exists and always
# check the pinned blob. Candidate: this checkout's script. Both run on the
# same tree from the same working directory. A verdict is the exit status plus
# the exact stdout and stderr bytes, with no normalization. Each arm also shows
# its evidence on the reference side, so an arm that reaches nothing cannot
# pass as "identical".
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT

SYNC_BASE=57297aab8edf78f4fa166647f810a66e52aa25fe
SYNC_BLOB=f671751ad04bac2eced8d0f5c9b8d81e0e813db9
if git -C "$TEST_REPO_ROOT" show-ref --verify --quiet refs/remotes/origin/main &&
   ! git -C "$TEST_REPO_ROOT" merge-base --is-ancestor "$SYNC_BASE" refs/remotes/origin/main; then
  fail "reference commit $SYNC_BASE is not an ancestor of origin/main"
  test_done
fi
ref="$SANDBOX/ref/check-scenario-file-sync.sh"
cand="$TEST_REPO_ROOT/check-scenario-file-sync.sh"
mkdir -p "$SANDBOX/ref" "$SANDBOX/cwd" "$SANDBOX/invoke" "$SANDBOX/trees" "$SANDBOX/v"
blob="$(git -C "$TEST_REPO_ROOT" rev-parse "$SYNC_BASE:check-scenario-file-sync.sh" 2>/dev/null)"
if [ "$blob" != "$SYNC_BLOB" ] || ! git -C "$TEST_REPO_ROOT" show "$SYNC_BASE:check-scenario-file-sync.sh" > "$ref" 2>/dev/null; then
  fail "reference $SYNC_BASE:check-scenario-file-sync.sh is not readable as blob $SYNC_BLOB (a shallow clone needs fetch-depth: 0)"
  test_done
fi
chmod 755 "$ref"
[ -x "$cand" ] || { fail "candidate $cand is missing or not executable"; test_done; }
# A header token is word-split unquoted, so a glob in it expands against the
# caller's working directory. This file gives the glob arm a match.
: > "$SANDBOX/cwd/S77"

# tree <name>: a fresh tree with an empty TEST-SCENARIOS.md and test/cases; sets $t.
tree() { t="$SANDBOX/trees/$1"; mkdir -p "$t/test/cases"; : > "$t/TEST-SCENARIOS.md"; }
# heads <id>...: one "### <id> — ..." heading each, in order.
heads() { local id; for id in "$@"; do printf '### %s — scenario\n**Covers:** F1\n\n' "$id" >> "$t/TEST-SCENARIOS.md"; done; }
# claim <file> <line 2>: a case file whose header line is given verbatim.
claim() { printf '#!/usr/bin/env bash\n%s\n' "$2" > "$t/test/cases/$1"; }

verdict() {
  local script="$1" arg="$2" result="$3"
  shift 3
  # Bash may include the script path in a diagnostic. Give both scripts the
  # same path, and start with no inherited Bash options unless the arm sets them.
  cp "$script" "$SANDBOX/invoke/check-scenario-file-sync.sh" || {
    fail "could not copy $script into the invocation directory"
    test_done
  }
  ( cd "$SANDBOX/cwd" && exec env -u BASH_ENV -u GREP_OPTIONS BASHOPTS= SHELLOPTS= \
      "$@" ../invoke/check-scenario-file-sync.sh "$arg" > "$result.out" 2> "$result.err" )
  printf '%s\n' "$?" > "$result.rc"
}

# compare <arm> <tree> [<name>=<value> ...] <bash>: compare exit and both streams.
compare() {
  local arm="$1" arg="$2" r="$SANDBOX/v/$1" part
  shift 2
  verdict "$ref" "$arg" "$r.ref" "$@"
  verdict "$cand" "$arg" "$r.cand" "$@"
  for part in rc out err; do
    cmp -s "$r.ref.$part" "$r.cand.$part" \
      || fail "$arm: candidate $part differs from the reference: $(diff "$r.ref.$part" "$r.cand.$part" | head -6)"
  done
}
# same <arm> <dir argument> [evidence...]: equal verdicts, and the reference's
# stdout plus stderr holds each evidence fragment. No evidence: the reference
# must exit 0 with empty stdout and stderr.
same() {
  local arm="$1" arg="$2" r="$SANDBOX/v/$1" want
  shift 2
  compare "$arm" "$arg" "$BASH"
  if [ "$#" -eq 0 ]; then
    [ "$(cat "$r.ref.rc")" = 0 ] && [ ! -s "$r.ref.out" ] && [ ! -s "$r.ref.err" ] \
      || fail "$arm: reference is not a silent exit 0"
  fi
  for want in "$@"; do
    cat "$r.ref.out" "$r.ref.err" | grep -F -- "$want" >/dev/null \
      || fail "$arm: reference output lacks '$want'"
  done
}

# expect <arm> <tree> <exit> <stdout> [<name>=<value> ...] <bash>.
expect() {
  local arm="$1" arg="$2" status="$3" stdout="$4" r="$SANDBOX/v/$1.ref"
  shift 4
  compare "$arm" "$arg" "$@"
  [ "$(cat "$r.rc")" = "$status" ] || fail "$arm: reference should exit $status, got $(cat "$r.rc")"
  printf '%s' "$stdout" | cmp -s - "$r.out" || fail "$arm: reference stdout differs from the expected bytes"
}

stderr_is() {
  local arm="$1" line
  shift
  for line in "$@"; do printf '%s\n' "$line"; done |
    cmp -s - "$SANDBOX/v/$arm.ref.err" || fail "$arm: reference stderr differs from the expected lines"
}

stderr_has() {
  grep -Fq -- "$2" "$SANDBOX/v/$1.ref.err" || fail "$1: reference stderr lacks '$2'"
}

# Clean: ranges, lists and mixed prefixes all correspond.
tree clean; heads S1 S2 T3 R4
claim s1_a.sh '# S1 — one'
claim s2_b.sh '# S2, T3 — two'
claim r4_c.sh '# R4 — four'
same clean "$t" 'correspond 1:1.'

# Every problem kind at once, more than one of each, files in mixed order.
tree kinds; heads S1 S2 S2 S5 S6 S6 S9 F1
claim s1_a.sh '# S1, S3 — S3 has no heading'
claim s10_b.sh '# S1, S4 — S1 claimed twice, S4 has no heading'
claim s2_c.sh '# S2 — fine'
claim t1_d.sh '# S5, S5 — one file claims S5 twice'
same kinds "$t" 'claims S3, but TEST-SCENARIOS.md has no ### S3 heading' \
  'claims S4, but' '(### S9) has no test/cases file whose header claims S9' \
  '(### F1) has no' 'S1 is claimed by more than one file' 'S5 is claimed by more than one file' \
  '### S2 appears more than once' '### S6 appears more than once'

# Ranges: hyphen, second prefix omitted, spaces, descending, mixed prefixes.
tree ranges; heads S1 S2 S3 S4 S5 S6 S8 S11 S12 T7 R9
claim s1_a.sh '# S1-S3 — hyphen range'
claim s4_b.sh '# S4-6 — no second prefix'
claim s7_c.sh '# T7, R9 , S8 — list with spaces'
claim s11_d.sh '# S11 - S12 — spaced range'
claim s20_e.sh '# S30-S20 — descending range claims nothing'
claim s40_f.sh '# S40-T41 — mixed-prefix range'
same ranges "$t" 'claims S40, but' 'claims S41, but'

# Both unparseable-range messages, and an empty range end.
tree unparseable; heads S1
claim s1_a.sh '# S1, S2a-S3, S4-S5b, S6- — bad ranges'
same unparseable "$t" 'unparseable range start in "S2a-S3"' \
  'unparseable range end in "S4-S5b"' 'unparseable range end in "S6-"'

# Tokens are EREs: metacharacters match other IDs, an invalid ERE fails grep.
tree ere; heads S1 S2 S103 S7
claim s1_a.sh '# S1.3 — dot'
claim s2_b.sh '# S[12] — bracket class'
claim s3_c.sh '# S1.3, S7 — dot claimed again'
claim s4_d.sh '# S1(, S[ — invalid EREs'
same ere "$t" 'S1.3 is claimed by more than one file' 'claims S1(' 'claims S['

# A glob token expands against the working directory (S77 exists there).
tree glob; heads S77
claim s7_a.sh '# S7? — glob'
same glob "$t" 'correspond 1:1.'

# Header forms: no space after '#', no separator, empty, CRLF, ignored names.
tree headers; heads S1 S2 S3
claim s1_a.sh '#S1 — no space after the hash'
claim s2_b.sh '# S2 has no separator'
claim s3_c.sh ''
printf '#!/usr/bin/env bash\r\n# S3 — crlf\r\n' > "$t/test/cases/s30_d.sh"
printf '#!/usr/bin/env bash\n' > "$t/test/cases/s4_e.sh"
claim x1_f.sh '# S99 — ignored: prefix outside [rst]'
claim s_g.sh '# S98 — ignored: no digit'
printf '#!/usr/bin/env bash\n# S97 — not .sh\n' > "$t/test/cases/s9_h.txt"
same headers "$t" 'claims #S1, but' 'claims S2hasnoseparator, but' \
  '(### S1) has no' '(### S2) has no'

# Heading forms the heading pattern does and does not match.
tree headings
printf '%s\n' '### S5' '###  S6 — two spaces' '#### S7 — four hashes' '### SS9 — two letters' \
  '### S8a — suffix' '### F1 — any capital' '## S10 — level two' > "$t/TEST-SCENARIOS.md"
claim s5_a.sh '# S5, S8 — claims'
same headings "$t" '(### F1) has no'

# Not applicable: no TEST-SCENARIOS.md, or no test/cases; and a missing directory.
mkdir -p "$SANDBOX/trees/noscen/test/cases"
claim_dir="$SANDBOX/trees/noscen"; printf '#!/usr/bin/env bash\n# S1 — x\n' > "$claim_dir/test/cases/s1_a.sh"
same noscen "$claim_dir"
mkdir -p "$SANDBOX/trees/nocases"; printf '### S1 — x\n' > "$SANDBOX/trees/nocases/TEST-SCENARIOS.md"
same nocases "$SANDBOX/trees/nocases"
same missing "$SANDBOX/trees/absent" 'directory does not exist'

prefix='check-scenario-file-sync:'
success="$prefix every test/cases file and TEST-SCENARIOS.md heading correspond 1:1."$'\n'

bash32='' bash44='' bash_options=''
while IFS= read -r shell; do
  [ -x "$shell" ] || continue
  # shellcheck disable=SC2016 # The Bash being probed expands BASH_VERSINFO.
  read -r major minor < <("$shell" -c 'printf "%s %s\n" "${BASH_VERSINFO[0]}" "${BASH_VERSINFO[1]}"') || continue
  if [ -z "$bash32" ] && (( major == 3 && minor == 2 )); then bash32="$shell"; fi
  if [ -z "$bash44" ] && (( major > 4 || (major == 4 && minor >= 4) )); then bash44="$shell"; fi
  if [ -z "$bash_options" ] && (( major > 4 || (major == 4 && minor >= 1) )); then bash_options="$shell"; fi
done < <(printf '%s\n' "$BASH" /bin/bash; type -aP bash bash3 bash3.2 bash4 bash4.4 bash5)

if [ -n "$bash_options" ]; then
  tree nocasematch; heads S1
  claim s1_a.sh '# s1 — different case'
  expect nocasematch "$t" 1 '' LC_ALL=C BASHOPTS=nocasematch:extglob "$bash_options"
  stderr_is nocasematch \
    "$prefix s1_a.sh claims s1, but TEST-SCENARIOS.md has no ### s1 heading" \
    "$prefix TEST-SCENARIOS.md line 1 (### S1) has no test/cases file whose header claims S1"

  tree extglob; heads S77
  claim s7_a.sh '# @(S77) — extended glob'
  expect extglob "$t" 0 "$success" LC_ALL=C BASHOPTS=extglob "$bash_options"
  stderr_is extglob
else
  printf '%s\n' 'SKIP nocasematch and extglob: Bash 4.1 or later with BASHOPTS is not installed'
fi

tree id-prefix; heads S10
claim s1_a.sh '# S1 — different ID'
expect id-prefix "$t" 1 '' LC_ALL=C "$BASH"
stderr_is id-prefix \
  "$prefix s1_a.sh claims S1, but TEST-SCENARIOS.md has no ### S1 heading" \
  "$prefix TEST-SCENARIOS.md line 1 (### S10) has no test/cases file whose header claims S10"

tree noglob; heads S77
claim s7_a.sh '# S77 — ordinary filename'
# With pathname expansion disabled the checker visits only the literal pattern.
claim '[rst][0-9]*.sh' '# S7? — unexpanded token'
expect noglob "$t" 1 '' LC_ALL=C SHELLOPTS=noglob "$BASH"
stderr_is noglob \
  "$prefix [rst][0-9]*.sh claims S7?, but TEST-SCENARIOS.md has no ### S7? heading" \
  "$prefix TEST-SCENARIOS.md line 1 (### S77) has no test/cases file whose header claims S77"

tree locale
claim s8_a.sh '# S8? — locale-sensitive glob'
: > "$SANDBOX/cwd/S8é"
expect locale-C "$t" 1 '' LC_ALL=C "$BASH"
stderr_is locale-C "$prefix s8_a.sh claims S8?, but TEST-SCENARIOS.md has no ### S8? heading"
utf8="$(LC_ALL=C locale -a | awk 'tolower($0) ~ /(^|\.)utf-?8(@.*)?$/ && !seen++')"
if [ -n "$utf8" ]; then
  expect locale-UTF-8 "$t" 1 '' LC_ALL="$utf8" "$BASH"
  stderr_is locale-UTF-8 "$prefix s8_a.sh claims S8é, but TEST-SCENARIOS.md has no ### S8é heading"
else
  printf '%s\n' 'SKIP locale-UTF-8: no installed UTF-8 locale in locale -a'
fi

tree bare-id; heads S1 S9 S2
claim $'s1_a\nS9\nS2 tail.sh' '# S1 — filename contributes two more rows'
expect bare-id "$t" 1 '' LC_ALL=C "$BASH"
stderr_is bare-id \
  "$prefix TEST-SCENARIOS.md line 4 (### S9) has no test/cases file whose header claims S9"

tree matching-directory
mkdir "$t/test/cases/s1_directory.sh" "$SANDBOX/dir-bin"
# Some sed implementations read a directory silently. Record the call on both
# platforms and delegate to real sed, keeping any native diagnostic as well.
real_sed="$(type -P sed)"
cat > "$SANDBOX/dir-bin/sed" <<'EOF'
#!/bin/sh
if [ -d "${3:-}" ]; then printf '%s\n' 'sed witness: visited a matching directory' >&2; fi
exec "$S1056_REAL_SED" "$@"
EOF
chmod +x "$SANDBOX/dir-bin/sed"
expect matching-directory "$t" 0 "$success" LC_ALL=C PATH="$SANDBOX/dir-bin:$PATH" S1056_REAL_SED="$real_sed" "$BASH"
stderr_has matching-directory 'sed witness: visited a matching directory'

tree unterminated-header; heads S1
printf '#!/usr/bin/env bash\n# S1 — no final newline' > "$t/test/cases/s1_a.sh"
expect unterminated-header "$t" 0 "$success" LC_ALL=C "$BASH"
stderr_is unterminated-header

tree nul-header; heads S1
printf '#!/usr/bin/env bash\n# S\0001 — NUL inside the ID\n' > "$t/test/cases/s1_a.sh"
if [ -n "$bash32" ]; then
  expect nul-Bash-3.2 "$t" 0 "$success" LC_ALL=C "$bash32"
  stderr_is nul-Bash-3.2
else
  printf '%s\n' 'SKIP nul-Bash-3.2: Bash 3.2 is not installed'
fi
if [ -n "$bash44" ]; then
  expect nul-Bash-4.4+ "$t" 0 "$success" LC_ALL=C "$bash44"
  stderr_has nul-Bash-4.4+ 'warning: command substitution: ignored null byte in input'
else
  printf '%s\n' 'SKIP nul-Bash-4.4+: Bash 4.4 or later is not installed'
fi
test_done

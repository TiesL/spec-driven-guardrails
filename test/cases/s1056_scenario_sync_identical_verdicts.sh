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
mkdir -p "$SANDBOX/ref" "$SANDBOX/cwd" "$SANDBOX/trees" "$SANDBOX/v"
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
  ( cd "$SANDBOX/cwd" && exec "$1" "$2" > "$3.out" 2> "$3.err" )
  echo "$?" > "$3.rc"
}
# same <arm> <dir argument> [evidence...]: equal verdicts, and the reference's
# stdout plus stderr holds each evidence fragment. No evidence: the reference
# must exit 0 with empty stdout and stderr.
same() {
  local arm="$1" arg="$2" r="$SANDBOX/v/$1" part want
  shift 2
  verdict "$ref" "$arg" "$r.ref"
  verdict "$cand" "$arg" "$r.cand"
  for part in rc out err; do
    cmp -s "$r.ref.$part" "$r.cand.$part" \
      || fail "$arm: candidate $part differs from the reference: $(diff "$r.ref.$part" "$r.cand.$part" | head -6)"
  done
  if [ "$#" -eq 0 ]; then
    [ "$(cat "$r.ref.rc")" = 0 ] && [ ! -s "$r.ref.out" ] && [ ! -s "$r.ref.err" ] \
      || fail "$arm: reference is not a silent exit 0"
  fi
  for want in "$@"; do
    cat "$r.ref.out" "$r.ref.err" | grep -F -- "$want" >/dev/null \
      || fail "$arm: reference output lacks '$want'"
  done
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
test_done

#!/usr/bin/env bash
# S241 — no comment in the shared lib carries a stray `;;`.
# Covers: F39, F40
#
# Issue #424, review round 1 of PR #447 (finding pr447-lib-comment-typo-and-
# effort-word). Seam: the text of lib/*.sh.
#   - Retired by #735 (A95, A97 addendum 4, D11-c): the arm "no file under lib/
#     contains the word effort". A95 puts `effort-unrecorded` (lib/model-scores.sh)
#     and `--launch-effort` (marker_emit) in lib/ on purpose. The rule it guarded,
#     that the legacy `effort` attribute affects no verdict, stays with S982,
#     S977 and S236.
#   - a pure comment line (first non-blank character `#`) contains no `;;`: a
#     doubled semicolon in prose is a typo; `;;` ends a case arm only in
#     code, never inside a comment. (Comment lines only: a case arm's own `;;`
#     followed by a trailing comment is code and is not looked at.)

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

root="$TEST_REPO_ROOT"
[ -d "$root/lib" ] || { fail "S241 — lib/ is missing"; test_done; }
found=0
for f in "$root"/lib/*.sh; do
  [ -f "$f" ] || continue
  found=$((found + 1))
  rel="lib/${f##*/}"
  typo="$(LC_ALL=C grep -n -E '^[[:space:]]*#.*;;' "$f" | cut -c1-140 | head -3)"
  [ -z "$typo" ] || fail "S241 — $rel has a comment line with a doubled semicolon: $typo"
done
[ "$found" -ge 3 ] || fail "S241 — found only $found files under lib/: the scan would be vacuous"

test_done

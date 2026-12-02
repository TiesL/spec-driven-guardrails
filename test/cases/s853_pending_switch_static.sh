#!/usr/bin/env bash
# S853 — only check-commit enables pending mode; traceability twins match. Covers: F13, F32
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
root="$TEST_REPO_ROOT"
python3 - "$root" <<'PY'
from pathlib import Path
import sys
root=Path(sys.argv[1])
name='TRACEABILITY_ALLOW_PENDING'
commit=(root/'check-commit').read_text()
assert commit.count(name+'=1') == 1, 'S853: check-commit must enable pending once'
for path in ('check', '.github/workflows/ci.yml', 'hooks/git-guardrails'):
    assert name+'=' not in (root/path).read_text(), 'S853: unexpected assignment in '+path
assert (root/'check-traceability.sh').read_bytes() == (root/'templates/check-traceability.sh').read_bytes(), 'S853: traceability twins differ'
PY
[ "$?" -eq 0 ] || fail 'S853 — switch ownership or twin equality failed'
test_done

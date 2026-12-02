#!/usr/bin/env bash
# S853 — only check-commit passes --allow-pending; no environment variable carries it; twins match. Covers: F13, F32
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
root="$TEST_REPO_ROOT"
python3 - "$root" <<'PY'
from pathlib import Path
import sys
root=Path(sys.argv[1])
arg='--allow-pending'; name='TRACEABILITY_ALLOW_PENDING'
commit=(root/'check-commit').read_text()
assert commit.count(arg) == 1, 'S853/(f): check-commit must contain --allow-pending exactly once'
# check mentions the argument only in its parse, its forward and its Usage comment.
lines=[l for l in (root/'check').read_text().splitlines() if arg in l]
usage=[l for l in lines if l.lstrip().startswith('#')]
code=[l for l in lines if not l.lstrip().startswith('#')]
assert len(usage) >= 1, 'S853/(f): check Usage comment does not mention --allow-pending'
assert len(code) == 2, 'S853/(f): check must mention --allow-pending in code exactly twice (parse, forward), found %d' % len(code)
for path in ('check', 'check-commit', 'check-traceability.sh', 'templates/check-traceability.sh', '.github/workflows/ci.yml'):
    assert name not in (root/path).read_text(), 'S853/(f): '+name+' in '+path
assert arg not in (root/'.github/workflows/ci.yml').read_text(), 'S853/(f): ci.yml contains --allow-pending'
for f in sorted((root/'hooks').rglob('*')):
    if f.is_file():
        t=f.read_text(errors='replace')
        assert name not in t, 'S853/(f): '+name+' in '+str(f)
        assert arg not in t, 'S853/(f): '+arg+' in '+str(f)
assert (root/'check-traceability.sh').read_bytes() == (root/'templates/check-traceability.sh').read_bytes(), 'S853/(f): traceability twins differ'
PY
[ "$?" -eq 0 ] || fail 'S853 — switch ownership, environment-variable absence or twin equality failed'
test_done

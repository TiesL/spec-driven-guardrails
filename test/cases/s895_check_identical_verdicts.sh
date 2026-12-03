#!/usr/bin/env bash
# S895 — check and check-commit give the pre-#854 verdict on identical trees: clean, pending marker in four environments, many faults at once with the shellcheck step on, a file-skip lint mutant, --allow-pending alone.
# Covers: F13, F27, F32, F38, F40
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
. "$TEST_REPO_ROOT/test/fixtures/check-differential-854.sh"
sandbox_create; trap sandbox_destroy EXIT
diff_setup || test_done

diff_run 'S895 clean' strict 0 'check: ok.'

add_marker() {
  python3 - "$1/PRD.md" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1]); s = p.read_text(); heading = '### F13 — Traceability, redesigned around reality\n'
assert s.count(heading) == 1
p.write_text(s.replace(heading, heading + '**Covered by:** pending (#695)\n', 1))
PY
}
diff_edit add_marker
diff_run 'S895 pending strict' strict 1 '#695' 'F13'
diff_run 'S895 pending inherited' inherited 1 '#695' 'F13'
diff_run 'S895 pending check-commit' commit 0 'traceability: warning' '#695' 'F13'
diff_run 'S895 pending check-commit CI=true' commit_ci 1 '#695' 'F13'
diff_run 'S895 --allow-pending alone' alone 1 'directory does not exist'

# Every independent failure at once, so each launched validator must be
# collected even though earlier steps already failed; the shellcheck step runs
# too, through the stub, with one slow and one fast failing trigger.
add_faults() {
  local t="$1"
  printf '%s\n' '{' >> "$t/settings/session-hooks.json"
  printf '%s\n' '#!/bin/bash' 'if then fi' > "$t/scratch-895-syntax.sh"
  printf '%s\n' '' '### S9895 — fixture heading without a case file' '**Covers:** F9895' >> "$t/TEST-SCENARIOS.md"
  printf '%s\n' '#!/usr/bin/env bash' '# S9896 — fixture case file without a heading' > "$t/test/cases/s9896_fixture.sh"
  printf '%s\n' '#!/bin/bash' 'p="model-record:[[:blank:]]*stage=(Review)"' > "$t/scratch-895-pattern.sh"
  printf '%s\n' '#!/bin/bash' "grep -E 'model-record' input" > "$t/scratch-895-matcher.sh"
  printf '%s\n' '#!/bin/bash' 'live_text() { :; }' > "$t/scratch-895-helper.sh"
  printf '%s\n' '#!/bin/bash' 'rr_rounds() { :; }' > "$t/scratch-895"
  printf '%s\n' 'Pass `--effort` to the emitter.' > "$t/skills/role-contracts/895-instruction.md"
  printf '%s\n' '# Fixture' '' 'Dit wordt niet gecontroleerd.' > "$t/scratch-895-dutch.md"
  printf '%s\n' '#!/bin/bash' 'x=1' > "$t/scratch-895-sigpipe.sh"
  printf '%s%s\n' 'printf x |' ' grep -q x' >> "$t/scratch-895-sigpipe.sh"
  printf '%s\n' '#!/bin/bash' "python3 -c '" "pass  # it's early" "'" "'" > "$t/scratch-895-quote.sh"
  printf '%s\n' '#!/bin/bash' 'true' > "$t/scratch-895-sc-slow.sh"
  printf '%s\n' '#!/bin/bash' 'true' > "$t/scratch-895-sc-fast.sh"
  # File-skip lint mutant: this trigger is never inspected, in both trees.
  printf '%s\n' '#!/bin/bash' 'md_strip_fences() { :; }' > "$t/scratch-895-skipped.sh"
  python3 - "$t/lib/one-definition-lint.py" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1]); s = p.read_text(); anchor = "        relative = path.relative_to(root)\n"
assert s.count(anchor) == 1
p.write_text(s.replace(anchor, anchor + "        if path.name == 'scratch-895-skipped.sh':\n            continue\n", 1))
PY
}
diff_edit add_faults
diff_stub_shellcheck
diff_run 'S895 faults shellcheck' shellcheck 1 \
  'invalid JSON in settings/session-hooks.json' \
  'syntax error in scratch-895-syntax.sh' \
  'check-traceability.sh reported a problem' \
  'check-scenario-file-sync.sh reported a problem' \
  'S9896' \
  'one-definition: pattern: scratch-895-pattern.sh:' \
  'one-definition: matcher: scratch-895-matcher.sh:' \
  'one-definition: helper: scratch-895-helper.sh:' \
  'one-definition: helper: scratch-895:' \
  'one-definition: effort: skills/role-contracts/895-instruction.md:' \
  'Dutch text found outside layer C' \
  './scratch-895-dutch.md still carries Dutch text' \
  'check-no-sigpipe-race.sh reported a problem' \
  '<tree>/scratch-895-sigpipe.sh:3:' \
  'check-no-quote-break.sh reported a problem' \
  '<tree>/scratch-895-quote.sh:3:' \
  'check: shellcheck' \
  'warning: shellcheck on scratch-895-sc-slow.sh:' \
  'stub-sc: <tree>/scratch-895-sc-slow.sh: slow trigger' \
  'warning: shellcheck on scratch-895-sc-fast.sh:' \
  'stub-sc: <tree>/scratch-895-sc-fast.sh: fast trigger'
grep -qF 'scratch-895-skipped.sh' "$SANDBOX/run-base.err" && fail 'S895 faults shellcheck — fixture: the file-skip mutant still inspected scratch-895-skipped.sh'
test_done

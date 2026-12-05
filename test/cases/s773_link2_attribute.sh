#!/usr/bin/env bash
# S773 — `lib/link2.py attribute` names a read-back `planned`, `original`, `own` or `foreign` by the truncation-prefix rule
# Covers: F13
#
# #780, AC3, AC4, A71 addendum 2 "Attribution". Seam: the lib/link2.py
# command line (one adapter, no Seam); bodies are fixed bytes here. The
# fake gh on PATH only logs, to show the verb makes no gh call.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

lib="$TEST_REPO_ROOT/lib/link2.py"
[ -r "$lib" ] || { fail "S773 — lib/link2.py is missing"; test_done; }

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
link2_state

d="$SANDBOX/bodies"
mkdir -p "$d"
printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13, S1, S2b\n' > "$d/P"
printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13\n' > "$d/O"
cp "$d/P" "$d/1"
cp "$d/O" "$d/2"
printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13, S1' > "$d/3"
printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13,' > "$d/4"
printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13' > "$d/5"
: > "$d/6"
printf '## Description\nSee S9.\n\n## Related\n**Covers:** F13, S1, S2b\n\n' > "$d/7"
printf '## Description\nSee S8.\n\n## Related\n**Covers:** F13, S1, S2b\n' > "$d/8"
printf '## Totally different\nNothing in common.\n' > "$d/9"

for row in 1:planned 2:original 3:own 4:own 5:foreign 6:foreign 7:foreign 8:foreign 9:foreign; do
  n="${row%%:*}"
  want="${row#*:}"
  PATH="$fakebin:$PATH" python3 -I "$lib" attribute --planned "$d/P" --original "$d/O" --body "$d/$n" \
    > "$SANDBOX/out" 2> "$SANDBOX/err"
  status=$?
  [ "$status" -eq 0 ] || fail "S773/$n — exit $status, expected 0: $(cat "$SANDBOX/err")"
  printf '%s\n' "$want" > "$SANDBOX/want"
  cmp -s "$SANDBOX/out" "$SANDBOX/want" \
    || fail "S773/$n — stdout is '$(cat "$SANDBOX/out")', expected exactly '$want' and a newline"
done
[ ! -s "$FAKE_LINK2/calls.log" ] || fail "S773 — the verb called gh: $(cat "$FAKE_LINK2/calls.log")"

test_done

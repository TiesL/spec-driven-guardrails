#!/usr/bin/env bash
# S856 — observe the candidate native hook through real numbered-WIP commits.
# Covers: F13, F32, F38
set -uo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
repo="$SANDBOX/repo"
mkdir -p "$repo/hooks" "$repo/lib" "$repo/settings" "$repo/templates" "$repo/test"
cp "$TEST_REPO_ROOT/check" "$TEST_REPO_ROOT/check-commit" "$TEST_REPO_ROOT/check-traceability.sh" "$repo/"
cp "$TEST_REPO_ROOT/hooks/pre-commit" "$TEST_REPO_ROOT/hooks/rules.sh" "$repo/hooks/"
cp "$TEST_REPO_ROOT/lib/git-env.sh" "$repo/lib/"
cp "$TEST_REPO_ROOT/settings/session-hooks.json" "$repo/settings/"
cp "$TEST_REPO_ROOT/templates/check-traceability.sh" "$repo/templates/"
printf '### F13 — Traceability, redesigned around reality\n' > "$repo/PRD.md"
printf '### S856 — covers F13\n**Covers:** F13\n' > "$repo/TEST-SCENARIOS.md"
printf '#!/usr/bin/env bash\nexit 0\n' > "$repo/test/run.sh"
chmod +x "$repo/test/run.sh"
git -C "$repo" init -q -b main || fail 'S856/init'
git -C "$repo" add -A
git -C "$repo" -c core.hooksPath=/dev/null commit -q -m baseline || fail 'S856/base commit'
git -C "$repo" switch -q -c wip/695-native-pending-warning || fail 'S856/WIP branch'
ln -s "$repo/hooks/pre-commit" "$repo/.git/hooks/pre-commit" || fail 'S856/hook install'
python3 - "$repo/PRD.md" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); s=p.read_text(); heading='### F13 — Traceability, redesigned around reality\n'; assert s.count(heading)==1
p.write_text(s.replace(heading,heading+'**Covered by:** pending (#695)\n',1))
PY
out="$(env -u CI "$repo/check" --no-tests 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail 'S856/strict D6 accepted pending'
assert_contains 'S856/strict F13' 'F13' "$out"
assert_contains 'S856/strict issue' '#695' "$out"
out="$(CI=true "$repo/check" 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail 'S856/CI accepted pending'
assert_contains 'S856/CI F13' 'F13' "$out"
assert_contains 'S856/CI issue' '#695' "$out"
git -C "$repo" add PRD.md
out="$(env -u CI git -C "$repo" commit -m pending 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S856/pending real commit refused: $out"
assert_contains 'S856/pending warning' 'traceability: warning' "$out"
assert_contains 'S856/pending F13' 'F13' "$out"
assert_contains 'S856/pending issue' '#695' "$out"
hook_output="${out%%\[wip/695-*}"
while IFS= read -r line; do
  [[ -z "$line" || "$line" =~ ^[[:space:]]*traceability:\ warning ]] || fail "S856/pending leaked successful output: $line"
done <<< "$hook_output"
python3 - "$repo/PRD.md" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); p.write_text(p.read_text().replace('**Covered by:** pending (#695)\n','',1))
PY
git -C "$repo" add PRD.md
out="$(env -u CI git -C "$repo" commit -m clean 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S856/clean real commit refused: $out"
[[ "$out" != *'traceability:'* ]] || fail "S856/clean commit emitted traceability: $out"
# Failure and timeout use the same installed candidate hook with controlled
# check-commit children. They isolate output dispatch from static check setup.
cat > "$repo/check-commit" <<'SH'
#!/usr/bin/env bash
echo 'failure stdout sentinel'
echo 'failure stderr sentinel' >&2
exit 9
SH
chmod +x "$repo/check-commit"
printf 'failure\n' > "$repo/s856.txt"
git -C "$repo" add check-commit s856.txt
out="$(env -u CI git -C "$repo" commit -m failing 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail 'S856/failing check allowed commit'
assert_contains 'S856/failure header' 'Blocked by the git hook: check-commit failed.' "$out"
assert_contains 'S856/failure stdout' 'failure stdout sentinel' "$out"
assert_contains 'S856/failure stderr' 'failure stderr sentinel' "$out"
cat > "$repo/check-commit" <<'SH'
#!/usr/bin/env bash
echo 'traceability: warning captured fragment F13 #695' >&2
sleep 10
SH
out="$(COMMIT_CHECK_BUDGET=1 env -u CI git -C "$repo" commit -m timeout 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S856/timeout did not fail open: $out"
assert_contains 'S856/timeout warning' 'check-commit exceeded the 1 s budget' "$out"
[[ "$out" != *'captured fragment'* ]] || fail 'S856/timeout forwarded captured fragment'
test_done

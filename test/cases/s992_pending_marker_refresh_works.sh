#!/usr/bin/env bash
# S992 — the refresh steps the skill states turn a pre-#695 check-traceability.sh into one that accepts the marker (#902 AC2)
# Covers: F13
#
# Seam: the command line of an adopted scratch project (HOME redirected by the
# sandbox). The old copy is the v0.9.0 template (git show 7923a1e, no
# --allow-pending), written over the scaffold at mode 644. Only the commands
# the skill states are run, with <guardrails> set to this clone. Falsifiers:
# the skill states no runnable steps; after the steps the copy differs from the
# template (cmp), is not executable, or still rejects the marker. Mutation
# control: cp without the chmod leaves a 644 copy not executable.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

facts="$TEST_REPO_ROOT/test/fixtures/pending-902-facts.py"
ws="$TEST_REPO_ROOT/skills/write-spec/SKILL.md"
tpl="$TEST_REPO_ROOT/templates/check-traceability.sh"
old_sha=7923a1e

sandbox_create
trap sandbox_destroy EXIT

stale_project() {
  local p; p="$(fresh_project "$1")"
  adopt "$p"
  git -C "$TEST_REPO_ROOT" show "$old_sha:templates/check-traceability.sh" > "$p/check-traceability.sh" 2>/dev/null \
    || fail "S992 — the old template ($old_sha) cannot be read from this clone"
  grep -q -F -- '--allow-pending' "$p/check-traceability.sh" && fail "S992 — the old copy already knows --allow-pending"
  chmod 644 "$p/check-traceability.sh"
  printf '### F1 — pending\n**Covered by:** pending (#902)\n### F2 — other\n' > "$p/PRD.md"
  printf '### S1 — covers F2\n**Covers:** F2\n' > "$p/TEST-SCENARIOS.md"
  echo "$p"
}

# Before: the old copy has no --allow-pending. Its strict run rejects the marker
# (F1 has no scenario) and the flagged run does not accept it at commit time.
p="$(stale_project refresh)"
chmod +x "$p/check-traceability.sh"
out="$(cd "$p" && env -u CI ./check-traceability.sh . 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail "S992 — the old copy accepted the marker in a strict run: $out"
out="$(cd "$p" && env -u CI ./check-traceability.sh --allow-pending . 2>&1)"
case "$out" in *'accepted at commit time'*) fail "S992 — the old copy accepted the marker at commit time: $out" ;; esac

cmds="$(python3 -I "$facts" "$ws" commands 2>&1)" || { fail "S992 — write-spec states no refresh commands: $cmds"; test_done; }
diff_cmd="$(printf '%s\n' "$cmds" | sed -n 1p)"
cp_cmd="$(printf '%s\n' "$cmds" | sed -n 2p)"
diff_cmd="${diff_cmd//<guardrails>/$TEST_REPO_ROOT}"
cp_cmd="${cp_cmd//<guardrails>/$TEST_REPO_ROOT}"
chmod 644 "$p/check-traceability.sh"

(cd "$p" && bash -c "$diff_cmd") >/dev/null 2>&1; rc=$?
[ "$rc" -eq 1 ] || fail "S992 — the diff step exited $rc, expected 1 for a stale copy"
(cd "$p" && bash -c "$cp_cmd") || fail "S992 — the cp step failed"
cmp -s "$tpl" "$p/check-traceability.sh" || fail "S992 — after the steps the copy differs from the template"
[ -x "$p/check-traceability.sh" ] || fail "S992 — after the steps the copy is not executable"
out="$(cd "$p" && env -u CI ./check-traceability.sh --allow-pending . 2>&1)"; rc=$?
[ "$rc" -eq 0 ] || fail "S992 — the refreshed copy rejected the marker at commit time: $out"
assert_contains "S992 — the refreshed copy warns about the marker" '#902' "$out"
out="$(cd "$p" && CI=true ./check-traceability.sh --allow-pending . 2>&1)"; rc=$?
[ "$rc" -ne 0 ] || fail "S992 — a set CI accepted the marker: $out"

# Mutation control: without the chmod the 644 copy is not executable.
q="$(stale_project nochmod)"
(cd "$q" && bash -c "${cp_cmd%% && chmod*}") >/dev/null 2>&1
[ ! -x "$q/check-traceability.sh" ] || fail "S992 — the cp step alone left an executable copy: the chmod would be redundant"
test_done

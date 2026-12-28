#!/usr/bin/env bash
# S764 — A project that does not answer the row yes sees byte-identical gate, guard and session output; this repo answers yes without a `CHANGES.md` entry
# Covers: F13
#
# #767, AC9, A71. Seams: scenario-gate.sh, hooks/git-guardrails and
# session-context.sh as child processes, each against its copy at the merge
# base 16ad3aa (git archive into the sandbox), on the same inputs. A
# preservation assertion: green on the merge base by construction; its
# teeth are a planted mutant (the gate without its yes check), which must
# turn the comparison red. The repo-level part is red at the merge base
# (no row). #784 D3, moved by #1028: the orchestrator files equal the freeze base (the record's) plus the pairs
# of the links merged after it; the three arms above keep 16ad3aa.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/pipeline-371-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/pipeline-371-helpers.sh"
# shellcheck source=../fixtures/link2-helpers.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/link2-helpers.sh"

base_rev=16ad3aa0b7f5417c875c25a1ed583c25a4f781c8
command -v jq >/dev/null 2>&1 || { fail "S764 — jq is needed by the fake gh"; test_done; }

# --- repo-level part ---------------------------------------------------------
# shellcheck source=lib/changes.sh
. "$TEST_REPO_ROOT/lib/changes.sh"
answered_yes "$TEST_REPO_ROOT" traceability-link-2 \
  || fail "S764 — this repo's WORKFLOW-ADOPTION.md does not answer traceability-link-2 yes"
if grep -q 'traceability-link-2' "$TEST_REPO_ROOT/CHANGES.md"; then
  fail "S764 — CHANGES.md has an entry for traceability-link-2 (D4, Q1)"
fi

if ! git -C "$TEST_REPO_ROOT" cat-file -e "$base_rev^{commit}" 2>/dev/null; then
  fail "S764 — the merge base $base_rev is not in this clone (fetch-depth 0 needed)"
  test_done
fi
# #784 D3 (maintainer, reserved protection): the two orchestrator files are
# compared with the freeze's one base (the record, read through the loader as BASE)
# plus the shared pairs of the links merged after it (the WIP706 TABLE and
# controls S725 uses, never copied). #1028 (A141 D1, D220): this arm moved from
# the merge base to the record's base; the gate, guard and session arms below keep
# `base_rev`. Valid control passes; an omitted-pair mutant and a one-extra-byte
# mutant are each rejected.
python3 -I - "$TEST_REPO_ROOT" <<'PY' || fail "S764 — orchestrator files differ from the freeze base plus the pairs of the links after it"
from pathlib import Path
import runpy, subprocess, sys
root = Path(sys.argv[1])
a = runpy.run_path(str(root/'test/fixtures/wip-706-substitutions.py'))
base = a['BASE']
bad = 0
for path in ('skills/role-contracts/ORCHESTRATOR.md', 'skills/role-contracts/orchestrator-rules.tsv'):
    before = subprocess.check_output(['git', '-C', str(root), 'show', base+':'+path])
    expected = a['controls'](path, before)
    accepts = lambda data: data == expected
    assert accepts(expected), 'S764/D3 valid control failed: '+path
    pairs = a['TABLE'].get(path, [])
    for omit in range(len(pairs)):
        value = before
        for n, (old, new) in enumerate(pairs):
            if n != omit:
                assert value.count(old.encode()) == 1
                value = value.replace(old.encode(), new.encode(), 1)
        assert not accepts(value), 'S764/D3 omitted pair survived: '+path
        print('KILLED: S764/D3 '+path+' omitted pair '+str(omit+1))
    assert not accepts(expected+b'\n'), 'S764/D3 extra byte survived: '+path
    print('KILLED: S764/D3 '+path+' extra byte')
    if not accepts((root/path).read_bytes()):
        print('FAIL: S764 — '+path+' differs from the freeze base plus the pairs of the links after it')
        bad = 1
sys.exit(bad)
PY

sandbox_create
trap sandbox_destroy EXIT
fakebin="$(fake_gh_link2)"
base_tree="$SANDBOX/base-tree"
mkdir -p "$base_tree"
git -C "$TEST_REPO_ROOT" archive "$base_rev" | tar -xf - -C "$base_tree"

# The planted mutant: the branch gate with its yes check forced on.
mutant="$SANDBOX/mutant"
mkdir -p "$mutant/skills/pre-merge-review"
cp -R "$TEST_REPO_ROOT/lib" "$mutant/lib"
sed 's/^if link2_active; then$/if true; then/' "$TEST_REPO_ROOT/skills/pre-merge-review/scenario-gate.sh" \
  > "$mutant/skills/pre-merge-review/scenario-gate.sh"
chmod +x "$mutant/skills/pre-merge-review/scenario-gate.sh"
cmp -s "$mutant/skills/pre-merge-review/scenario-gate.sh" "$TEST_REPO_ROOT/skills/pre-merge-review/scenario-gate.sh" \
  && fail "S764 — the mutant could not be planted (the yes check line moved)"

setup_state() { # [full]
  link2_state
  link2_pr 12 main
  printf '### S1 — covered\n' > "$FAKE_LINK2/ts-main.md"
  printf '### S1 — covered\n\n### S2 — uncovered\n' > "$FAKE_LINK2/ts-$LINK2_HEAD_SHA.md"
  if [ "${1:-}" = full ]; then
    python3 -I -c '
import json, sys
json.dump([{"number": i, "body": "**Covers:** S1, S382-S395"} for i in range(1, 501)], open(sys.argv[1], "w"))' \
      "$FAKE_LINK2/issues.json"
  else
    link2_issues 1 '**Covers:** S1' 2 '**Covers:** F13, S382-S395, reserved S534-S548'
  fi
}

# run_gate <root> <project> [pr] -> one capture: stdout, stderr, exit, calls
run_gate() {
  local root="$1" project="$2" o e s
  shift 2
  : > "$FAKE_LINK2/calls.log"
  o="$(PATH="$fakebin:$PATH" "$root/skills/pre-merge-review/scenario-gate.sh" "$project" "$@" 2>"$SANDBOX/e")"
  s=$?
  e="$(cat "$SANDBOX/e")"
  printf 'OUT[%s]\nERR[%s]\nEXIT[%s]\nCALLS[%s]\n' "$o" "$e" "$s" "$(cat "$FAKE_LINK2/calls.log")"
}

run_guard() { # <root> <project>
  local input o s
  : > "$FAKE_LINK2/calls.log"
  input='{"tool_name":"Bash","cwd":"'"$2"'","tool_input":{"command":"gh pr merge 12"}}'
  o="$(printf '%s' "$input" | PATH="$fakebin:$PATH" "$1/hooks/git-guardrails" 2>&1)"
  s=$?
  printf 'OUT[%s]\nEXIT[%s]\nCALLS[%s]\n' "$o" "$s" "$(cat "$FAKE_LINK2/calls.log")"
}

run_session() { # <root> <project>
  SPEC_DRIVEN_GUARDRAILS_DIR="$1" "$1/session-context.sh" --runtime claude "$2" 2>&1 | sed "s#$1#ROOT#g"
  echo "EXIT[${PIPESTATUS[0]}]"
}

same() { # label a b
  [ "$2" = "$3" ] || fail "S764/$1 — branch and merge-base output differ:
--- branch
$2
--- merge base
$3"
}

mutant_caught=0
for answer in no pending absent nofile; do
  project="$(link2_project "p-$answer" "$answer")"
  printf '### S1 — covered\n\n### S2 — uncovered\n' > "$project/TEST-SCENARIOS.md"
  for mode in normal full; do
    setup_state "$mode"
    same "$answer/$mode/gate" "$(run_gate "$TEST_REPO_ROOT" "$project")" "$(run_gate "$base_tree" "$project")"
    same "$answer/$mode/gate-pr" "$(run_gate "$TEST_REPO_ROOT" "$project" 12)" "$(run_gate "$base_tree" "$project" 12)"
    [ "$(run_gate "$mutant" "$project" 12)" = "$(run_gate "$base_tree" "$project" 12)" ] || mutant_caught=$((mutant_caught + 1))
  done
  setup_state
  same "$answer/guard" "$(run_guard "$TEST_REPO_ROOT" "$project")" "$(run_guard "$base_tree" "$project")"
  same "$answer/session" "$(run_session "$TEST_REPO_ROOT" "$project")" "$(run_session "$base_tree" "$project")"
done
[ "$mutant_caught" -eq 8 ] || fail "S764 — the planted mutant (gate without its yes check) went unnoticed in $((8 - mutant_caught)) of 8 comparisons"

test_done

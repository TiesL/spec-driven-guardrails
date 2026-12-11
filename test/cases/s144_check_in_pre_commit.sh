#!/usr/bin/env bash
# S144 — hooks/pre-commit runs the project's declared check-commit within a budget, and never ./check (#263, #378, #979).
# Covers: F17
#
# #979 (A104; maintainer decision 32): with only ./check the hook no longer claims
# CI runs it unless a workflow under .github/workflows/ does. The accepted lines are
# pinned whole below (reserved text, accepted as written); the S725 and S593 pins hold
# the same bytes. The workflow states: none, one that runs ./check (also a .yaml with a
# bare ./check in a `run: |` block), and one that only mentions ./check.
#
# #378 (A21-A23): the hook runs an executable `check-commit` at the project
# root (blocking on a real failure within the budget, letting a timeout
# through with a warning), prints one CI-pointer line when only `./check`
# exists, and NEVER runs `./check`. Every fixture `./check` here exits 1 and
# writes a marker, so a hook that still calls it shows up as a marker (and
# usually a block), not as a lucky pass.

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"

sandbox_create
trap sandbox_destroy EXIT

# A project with the workflow adopted and one commit on main, then a feature
# branch. $1 name; $2 body of ./check-commit ("" = none, "noexec" = present
# but not executable via third arg); every project also gets a full ./check
# that exits 1 and leaves $SANDBOX/<name>-full-ran.
make_project() {
  local name="$1" commit_body="$2" with_check="${3:-yes}" project
  project="$(fresh_project "$name")"
  adopt "$project"
  # The first commit goes in before any check file exists, so a fixture's
  # own red check-commit cannot block the setup.
  git -C "$project" commit -q --allow-empty -m "first commit"
  git -C "$project" checkout -q -b feature/1-something
  if [ "$with_check" = "yes" ]; then
    cat > "$project/check" <<EOT
#!/usr/bin/env bash
touch "$SANDBOX/$name-full-ran"
echo "FULL CHECK RAN"
exit 1
EOT
    chmod +x "$project/check"
  fi
  if [ -n "$commit_body" ]; then
    printf '#!/usr/bin/env bash\n%s\n' "$commit_body" > "$project/check-commit"
    chmod +x "$project/check-commit"
  fi
  echo "$project"
}

# The accepted lines (maintainer decision 32), one place each.
CI_LINE='pre-commit: no check-commit declared; the full ./check runs in CI (see ci-commit-check in WORKFLOW-ADOPTION.md).'
NOCI_LINE='pre-commit: no check-commit declared, so nothing runs at commit time. This project has no CI workflow that runs ./check yet (none found under .github/workflows/). Run ./check yourself before you push (see ci-commit-check in WORKFLOW-ADOPTION.md).'

add_workflow() { # $1 project; $2 file name under .github/workflows; stdin = body
  mkdir -p "$1/.github/workflows"
  cat > "$1/.github/workflows/$2"
}

# $1 label; $2 output; $3 line that must appear whole and exactly once
assert_one_line() {
  local label="$1" out="$2" line="$3" n
  n="$(printf '%s\n' "$out" | grep -cxF -- "$line")"
  [ "$n" -eq 1 ] || fail "$label — expected exactly one line '$line', got $n: $out"
}
assert_absent() { # $1 label; $2 output; $3 phrase
  case "$2" in *"$3"*) fail "$1 — the output contains '$3': $2" ;; esac
}

commit_in() { # $1 project; remaining args: env assignments for the commit
  local project="$1"; shift
  (cd "$project" && env "$@" git commit -q --allow-empty -m "second commit" 2>&1)
}

# Case 1: a green check-commit lets the commit through; the full ./check is not run.
p="$(make_project c1 "touch \"$SANDBOX/c1-quick-ran\"; exit 0")"
out="$(commit_in "$p" X=1)"; st=$?
[ "$st" -eq 0 ] || fail "S144 case 1 — blocked despite a green check-commit: $out"
[ -e "$SANDBOX/c1-quick-ran" ] || fail "S144 case 1 — the declared check-commit was not run"
[ ! -e "$SANDBOX/c1-full-ran" ] || fail "S144 case 1 — the full ./check ran at commit time"

# Case 2: a red check-commit blocks, shows its own output; the full ./check is not run.
p="$(make_project c2 'echo "FAKE QUICK FAILURE"; exit 1')"
out="$(commit_in "$p" X=1)"; st=$?
[ "$st" -ne 0 ] || fail "S144 case 2 — not blocked despite a red check-commit"
assert_contains "S144 case 2 — check-commit's own output is shown" "FAKE QUICK FAILURE" "$out"
assert_contains "S144 case 2 — the block names check-commit" "check-commit" "$out"
[ ! -e "$SANDBOX/c2-full-ran" ] || fail "S144 case 2 — the full ./check ran at commit time"
[ "$(git -C "$p" rev-list --count HEAD)" = "1" ] || fail "S144 case 2 — a commit landed despite the block"

# Case 2b: a failure that takes a while but stays inside the budget still blocks
# (a timeout and a slow real failure must not be confused).
p="$(make_project c2b 'sleep 1; echo "SLOW QUICK FAILURE"; exit 1')"
out="$(commit_in "$p" COMMIT_CHECK_BUDGET=10)"; st=$?
[ "$st" -ne 0 ] || fail "S144 case 2b — a slow failure within the budget did not block"
assert_contains "S144 case 2b — output shown" "SLOW QUICK FAILURE" "$out"

# Case 3 (AC1, AC3): only ./check (red, writes a marker) and no workflow -> commit goes
# through, exactly one line saying nothing runs at commit time and that no CI workflow
# runs ./check, no CI claim, no CHANGES.md, ./check never invoked.
p="$(make_project c3 "")"
[ ! -e "$p/.github/workflows" ] || fail "S144 case 3 — fixture drift: the adopted project already has .github/workflows"
out="$(commit_in "$p" X=1)"; st=$?
[ "$st" -eq 0 ] || fail "S144 case 3 — blocked with only a ./check present: $out"
[ ! -e "$SANDBOX/c3-full-ran" ] || fail "S144 case 3 — the full ./check ran at commit time"
assert_one_line "S144 case 3" "$out" "$NOCI_LINE"
assert_absent "S144 case 3 — no CI claim" "$out" "runs in CI"
assert_absent "S144 case 3 — no guardrails-only file" "$out" "CHANGES.md"
assert_contains "S144 case 3 — says what runs at commit time" "nothing runs at commit time" "$out"
assert_contains "S144 case 3 — says no CI workflow runs ./check" "no CI workflow that runs ./check" "$out"
assert_contains "S144 case 3 — points at the project's own file" "ci-commit-check in WORKFLOW-ADOPTION.md" "$out"
case "$out" in *"FULL CHECK RAN"*) fail "S144 case 3 — ./check output leaked into the commit" ;; esac

# Case 3b: a check-commit that is present but not executable is not a declaration.
p="$(make_project c3b "exit 1")"
chmod -x "$p/check-commit"
out="$(commit_in "$p" X=1)"; st=$?
[ "$st" -eq 0 ] || fail "S144 case 3b — a non-executable check-commit blocked the commit: $out"
assert_one_line "S144 case 3b — treated as undeclared" "$out" "$NOCI_LINE"
assert_absent "S144 case 3b — no CI claim" "$out" "runs in CI"
[ ! -e "$SANDBOX/c3b-full-ran" ] || fail "S144 case 3b — the full ./check ran at commit time"

# Case 3c (AC2): the same project plus a workflow that runs ./check -> the claim stays,
# exactly once, pointing at the project's own file.
p="$(make_project c3c "")"
add_workflow "$p" ci.yml <<'EOT'
name: ci
on: [push]
jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: ./check
EOT
out="$(commit_in "$p" X=1)"; st=$?
[ "$st" -eq 0 ] || fail "S144 case 3c — blocked with a workflow and only a ./check: $out"
[ ! -e "$SANDBOX/c3c-full-ran" ] || fail "S144 case 3c — the full ./check ran at commit time"
assert_one_line "S144 case 3c" "$out" "$CI_LINE"
assert_absent "S144 case 3c — no no-workflow claim" "$out" "no CI workflow"
assert_absent "S144 case 3c — no guardrails-only file" "$out" "CHANGES.md"

# Case 3d (AC1): workflows that do not run ./check do not count. A lint job, a comment that
# mentions ./check, ./check with an argument and a script whose name starts with ./check.
p="$(make_project c3d "")"
add_workflow "$p" lint.yml <<'EOT'
name: lint
on: [push]
jobs:
  lint:
    runs-on: ubuntu-latest
    steps:
      - run: make lint
EOT
add_workflow "$p" notes.yml <<'EOT'
name: notes
on: [push]
jobs:
  notes:
    runs-on: ubuntu-latest
    steps:
      # Calls ./check
      - run: ./check --no-tests
      - run: ./check-pr-issue-link.sh
EOT
out="$(commit_in "$p" X=1)"; st=$?
[ "$st" -eq 0 ] || fail "S144 case 3d — blocked: $out"
assert_one_line "S144 case 3d — workflows that do not run ./check" "$out" "$NOCI_LINE"
assert_absent "S144 case 3d — no CI claim" "$out" "runs in CI"

# Case 3e (AC2): a .yaml workflow with a bare ./check line inside a `run: |` block counts.
p="$(make_project c3e "")"
add_workflow "$p" gate.yaml <<'EOT'
name: gate
on: [push]
jobs:
  gate:
    runs-on: ubuntu-latest
    steps:
      - run: |
          echo start
          ./check
EOT
out="$(commit_in "$p" X=1)"; st=$?
[ "$st" -eq 0 ] || fail "S144 case 3e — blocked: $out"
assert_one_line "S144 case 3e — a .yaml workflow with ./check in a run block" "$out" "$CI_LINE"

# Case 4: neither file -> the existing warning, and no CI pointer (it would be false).
p="$(make_project c4 "" no)"
out="$(commit_in "$p" X=1)"; st=$?
[ "$st" -eq 0 ] || fail "S144 case 4 — blocked with no check at all: $out"
assert_contains "S144 case 4 — existing warning" "no executable ./check" "$out"
case "$out" in *"runs in CI"*) fail "S144 case 4 — a CI pointer was printed for a project with no ./check" ;; esac

# Case 5: the escape hatch also covers this guard; check-commit is not even run.
p="$(make_project c5 "touch \"$SANDBOX/c5-quick-ran\"; exit 1")"
out="$(commit_in "$p" CLAUDE_WORKFLOW_GUARDRAILS_OFF=1)"; st=$?
[ "$st" -eq 0 ] || fail "S144 case 5 — the escape hatch did not let the commit through: $out"
assert_contains "S144 case 5 — warning names the disabled guard" "disabled via CLAUDE_WORKFLOW_GUARDRAILS_OFF" "$out"
[ ! -e "$SANDBOX/c5-quick-ran" ] || fail "S144 case 5 — check-commit ran although the guards were off"

# Case 6 (timeout): COMMIT_CHECK_BUDGET=2 and a check-commit that sleeps -> the
# commit goes through quickly with a budget warning, and the sleeping child
# (and its own child) is gone afterwards.
p="$(make_project c6 "echo \$\$ > \"$SANDBOX/c6-self\"; sleep 30 & echo \$! > \"$SANDBOX/c6-child\"; bash -c 'sleep 31 & echo \$! > \"$SANDBOX/c6-grandchild\"; wait' & wait")"
SECONDS=0
out="$(commit_in "$p" COMMIT_CHECK_BUDGET=2)"; st=$?
elapsed=$SECONDS
[ "$st" -eq 0 ] || fail "S144 case 6 — a timeout blocked the commit (must let it through): $out"
[ "$elapsed" -lt 15 ] || fail "S144 case 6 — the commit took ${elapsed}s with a 2 s budget"
assert_contains "S144 case 6 — a warning mentions the budget" "budget" "$out"
assert_contains "S144 case 6 — the warning points at CI" "CI" "$out"
# #979 (AC5): no workflow that runs ./check, so no claim that CI runs it.
assert_one_line "S144 case 6" "$out" "warning: check-commit exceeded the 2 s budget and was stopped; the commit is allowed. This project has no CI workflow that runs ./check yet (none found under .github/workflows/), so run ./check yourself before you push."
assert_absent "S144 case 6 — no CI claim" "$out" "runs in CI"
assert_absent "S144 case 6 — no guardrails-only file" "$out" "CHANGES.md"
[ ! -e "$SANDBOX/c6-full-ran" ] || fail "S144 case 6 — the full ./check ran at commit time"
[ "$(git -C "$p" rev-list --count HEAD)" = "2" ] || fail "S144 case 6 — no commit landed after the timeout"
sleep 1
for f in c6-self c6-child c6-grandchild; do
  pid="$(cat "$SANDBOX/$f" 2>/dev/null)"
  [ -n "$pid" ] || { fail "S144 case 6 — fixture did not record $f"; continue; }
  if kill -0 "$pid" 2>/dev/null; then
    fail "S144 case 6 — process $f ($pid) survived the timeout"
    kill -9 "$pid" 2>/dev/null
  fi
done

# Case 6b (AC5): the same timeout with a workflow that runs ./check keeps today's warning, byte for byte.
p="$(make_project c6b "sleep 30")"
add_workflow "$p" ci.yml <<'EOT'
jobs:
  check:
    steps:
      - run: ./check
EOT
out="$(commit_in "$p" COMMIT_CHECK_BUDGET=2)"; st=$?
[ "$st" -eq 0 ] || fail "S144 case 6b — a timeout blocked the commit (must let it through): $out"
assert_one_line "S144 case 6b" "$out" "warning: check-commit exceeded the 2 s budget and was stopped; the commit is allowed, the full ./check runs in CI."
assert_absent "S144 case 6b — no no-workflow claim" "$out" "no CI workflow"
[ ! -e "$SANDBOX/c6b-full-ran" ] || fail "S144 case 6b — the full ./check ran at commit time"

# Case 7: check-commit gets no arguments, runs at the project root, and sees none
# of git's repo-local variables.
p="$(make_project c7 "{ echo \"args=\$#\"; echo \"pwd=\$(pwd -P)\"; env; } > \"$SANDBOX/c7-seen\"")"
out="$(commit_in "$p" X=1)"; st=$?
[ "$st" -eq 0 ] || fail "S144 case 7 — blocked: $out"
seen="$SANDBOX/c7-seen"
[ -f "$seen" ] || fail "S144 case 7 — check-commit did not run"
grep -qx 'args=0' "$seen" || fail "S144 case 7 — check-commit received arguments"
grep -qx "pwd=$(cd "$p" && pwd -P)" "$seen" || fail "S144 case 7 — check-commit did not run at the project root"
for v in $(git rev-parse --local-env-vars); do
  if grep -q "^$v=" "$seen"; then fail "S144 case 7 — check-commit saw $v"; fi
done

test_done

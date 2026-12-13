#!/usr/bin/env bash
# S1112 — the reporter's lock check prunes the role run directories: a *.lock under <git dir>/sdg-runs or <git dir>/codex-role-tmp does not keep a clone, and every other lock under the git directory still does (#1065 AC10 companion; A108 addendum 1 D6)
# Covers: F89
#
# A role's scratch lives in <run>/tmp, under <git dir>/sdg-runs, and a Codex role's in <git dir>/codex-role-tmp. A lock file
# that a tool leaves there must not keep the registered pipeline clone `active:lock` for ever, or the cleanup after the merge
# (AC10) could never remove it. Git's own locks lie outside both directories and keep. The prune is by exact path: a sibling
# whose name only starts like one of them, and a directory of the same name deeper in the git directory, are not pruned.
# Rows are recorded clones of an item merged by the reporter's own session, so the lock is the only thing that can decide.
# Not asserted: the exact find expression.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1112 — role-resources.sh is missing or not executable at the repository root"

rr_issue 1801 open; rr_pr 181 closed yes feature/1801-x main

# row <name> <lock path under the git directory>...: a recorded clone with those empty lock files, in $p
row() {
  local name="$1" rel; shift
  p="$(rr_clone "$name")"
  for rel in "$@"; do mkdir -p "$(dirname "$p/.git/$rel")"; : > "$p/.git/$rel"; done
  rr_record 1801 clone "$p" item
}
expect_locked() { rr_one "$1" "$2" || return 0; case "$line" in keep\ *active:lock*) ;; *) fail "$2 — expected keep with active:lock, got: $line" ;; esac; }

# pruned: the lock sits under the role run directories
row runs-tmp sdg-runs/716/1-QA-abc/tmp/pytest.lock;                                           runs_tmp="$p"
row runs-deep sdg-runs/716/2-Developer-def/tmp/a/b/c/store.lock;                              runs_deep="$p"
row runs-top sdg-runs/top.lock;                                                               runs_top="$p"
row codex codex-role-tmp/cache.lock;                                                          codex="$p"
row codex-deep codex-role-tmp/a/b/c.lock;                                                     codex_deep="$p"
row both sdg-runs/716/1-QA-abc/tmp/one.lock codex-role-tmp/two.lock;                          both="$p"
# kept: git's own locks and anything else outside the two directories
row idx index.lock;                                                                           idx="$p"
row head HEAD.lock;                                                                           head="$p"
row ref refs/heads/wip.lock;                                                                  ref="$p"
row ref-deep refs/heads/feature/x/y.lock;                                                     ref_deep="$p"
row packed packed-refs.lock;                                                                  packed="$p"
row config config.lock;                                                                       config="$p"
row shallow shallow.lock;                                                                     shallow="$p"
row objects objects/info/commit-graph.lock;                                                   objects="$p"
# kept: the prune is exact, not by prefix and not at any depth
row look-runs sdg-runs-old/x.lock;                                                            look_runs="$p"
row look-codex codex-role-tmp-old/x.lock;                                                     look_codex="$p"
row look-file sdg-runs.lock;                                                                  look_file="$p"
row nested modules/sdg-runs/x.lock;                                                           nested="$p"
row nested-codex modules/codex-role-tmp/x.lock;                                               nested_codex="$p"
# kept: a pruned lock does not hide git's own
row mixed sdg-runs/716/1-QA-abc/tmp/a.lock index.lock codex-role-tmp/b.lock;                  mixed="$p"
# no lock at all
row none;                                                                                     none="$p"

rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1801
expect_rc 0 "S1112"
expect_result complete "S1112 the lock search could run"
for q in "$runs_tmp" "$runs_deep" "$runs_top" "$codex" "$codex_deep" "$both" "$none"; do
  expect_due "$q" "S1112 a lock under sdg-runs or codex-role-tmp does not keep the clone: $(basename "$q")"
done
for q in "$idx" "$head" "$ref" "$ref_deep" "$packed" "$config" "$shallow" "$objects" "$look_runs" "$look_codex" "$look_file" "$nested" "$nested_codex" "$mixed"; do
  expect_locked "$q" "S1112 a lock outside the two run directories keeps the clone: $(basename "$q")"
done

# the same search for a clone that is not recorded: the evidence line says active:lock only for a real lock
unrec_runs="$(rr_clone unrec-runs)"; mkdir -p "$unrec_runs/.git/sdg-runs/716/1-QA-abc/tmp"; : > "$unrec_runs/.git/sdg-runs/716/1-QA-abc/tmp/x.lock"
unrec_idx="$(rr_clone unrec-idx)"; : > "$unrec_idx/.git/index.lock"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1801
expect_result complete "S1112 the report with unrecorded clones"
for q in "$unrec_runs" "$unrec_idx"; do expect_unrecorded "$q" "S1112 an unrecorded clone is only reported: $(basename "$q")"; done
ev="$(rr_attached "$unrec_runs" evidence)"
[ "$(printf '%s\n' "$ev" | grep -c .)" = 1 ] || fail "S1112 — expected one evidence line after the unrecorded clone with a lock under sdg-runs, got: $ev"
case "$ev" in *" reasons=none"*) ;; *) fail "S1112 — a lock under sdg-runs must not show as a reason of an unrecorded clone: $ev" ;; esac
ev="$(rr_attached "$unrec_idx" evidence)"
case "$ev" in *"active:lock"*) ;; *) fail "S1112 — the index.lock of an unrecorded clone must show as active:lock: $ev" ;; esac

# a failing lock search still keeps and makes the run incomplete (the prune changes nothing about that)
RR_FIND_MODE=fail rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1801
expect_result incomplete "S1112 a failing search"
expect_keep "$runs_tmp" unverifiable "S1112 a failing search keeps a clone whose only lock is pruned"

# control: the fake find passes a pruning expression through to the real find
ctl="$W/prune-control"; mkdir -p "$ctl/a/deep" "$ctl/b"; : > "$ctl/a/deep/x.lock"; : > "$ctl/b/y.lock"
got="$("$W/bin/find" "$ctl" \( -path "$ctl/a" \) -prune -o -name '*.lock' -print)"
[ "$got" = "$ctl/b/y.lock" ] || fail "S1112 — control: the fake find does not pass -prune through to the real find (got: $got)"
all="$("$W/bin/find" "$ctl" -name '*.lock')"
[ "$(printf '%s\n' "$all" | grep -c .)" = 2 ] || fail "S1112 — control: without -prune the search must see both locks (got: $all)"

leak_dir_empty "$LEAK" "S1112"
test_done

#!/usr/bin/env bash
# S1112 — the reporter's lock check prunes the role run directories: a *.lock under <git dir>/sdg-runs or <git dir>/codex-role-tmp does not keep a clone, every other lock under the git directory still does, and so does a lock in a launcher-created role clone's own git directory (#1065 AC10 companion; A108 addendum 1 D6, addendum 2 N9)
# Covers: F89
#
# A role's scratch lives in <run>/tmp, under <git dir>/sdg-runs, and a Codex role's in <git dir>/codex-role-tmp. A lock file
# that a tool leaves there must not keep the registered pipeline clone `active:lock` for ever, or the cleanup after the merge
# (AC10) could never remove it. Git's own locks lie outside both directories and keep. The prune is by exact path: a sibling
# whose name only starts like one of them, and a directory of the same name deeper in the git directory, are not pruned.
# Rows are recorded clones of an item merged by the reporter's own session, so the lock is the only thing that can decide.
# A108 addendum 2 (N9): a role clone the Codex launcher made (<git dir>/sdg-runs/<issue>/<run>/clone) is part of the clone that
# holds it. A lock in that role clone's own .git keeps the clone, spelled role-clone:lock and never active:lock; the scratch next
# to it (<run>/tmp, <run>/inputs, the role's codex-role-tmp, a tool's repository in <run>/tmp, a lock-named file in the role's
# working tree) still does not. The last section is the one that reads the role clone.
# Review round 16 (A108 addendum 9 amendment 2, "Launcher storage"): a link at <run> or at clone is no longer "scratch beside the clone, due". It leaves the launcher's role clone in storage outside the
# holder, so the holder is kept trash:not-movable-intact (never due, and never active:lock for a lock that lies outside it). The two rows moved from the due list to that verdict (red now).
# A108 addendum 9 (the disposition table keeps S1112's lock prunes): the failing read of a role clone is now the fake git failing the calls that
# read that role clone (RR_GIT_MODE=pathfail), because the view that the retired mode failed no longer exists; every prune and keep stands.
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

# --- A108 addendum 2 (N9): a role clone the launcher made is part of the clone that holds it; the scratch beside it is not -----
rr_issue 1802 open; rr_pr 182 closed yes feature/1802-x main
rrow() { # name -> a recorded clone (item 1802, merged, own session) with one role clone made the launcher's way: $p the clone, $rcl the role clone, $rrun its run directory
  p="$(rr_clone "$1")"; rcl="$(rr_role_clone "$p" 716 Review)"; rrun="$(dirname "$rcl")"
  [ -d "$rcl/.git" ] || fail "S1112 — the fixture could not make a role clone for $1"
  rr_record 1802 clone "$p" item
}
role_locked=(); scratch_ok=(); external_ok=()
# kept: a lock in the role clone's own git directory, spelled role-clone:lock and not active:lock
for rel in index.lock HEAD.lock refs/heads/x.lock packed-refs.lock; do
  rrow "rl-${rel//[!A-Za-z0-9]/-}"; rr_role_lock "$rcl" "$rel"; role_locked+=("$p")
done
# due: the scratch of a role, next to its role clone
rrow rs-clean;                                                                                               clean_row="$p"; clean_rcl="$rcl"; scratch_ok+=("$p")
rrow rs-run-tmp;     mkdir -p "$rrun/tmp"; : > "$rrun/tmp/pytest.lock";                                       scratch_ok+=("$p")
rrow rs-codex-tmp;   mkdir -p "$rcl/.git/codex-role-tmp/a/b"; : > "$rcl/.git/codex-role-tmp/a/b/x.lock";     scratch_ok+=("$p")
rrow rs-inputs;      : > "$rrun/inputs/x.lock";                                                               scratch_ok+=("$p")
rrow rs-tool-repo;   mkdir -p "$rrun/tmp"; "$RR_REAL_GIT" init -q "$rrun/tmp/toolrepo"; : > "$rrun/tmp/toolrepo/.git/index.lock"; scratch_ok+=("$p")
# due: a lock-named file in the role's working tree is no git lock: tracked (published with the branch), or untracked and ignored
p="$(rr_clone rs-tracked)"; echo c > "$p/Cargo.lock"; "$RR_REAL_GIT" -C "$p" add Cargo.lock; rr_commit "$p" cargo; rr_push_ref "$p" wip/1802-tracked
rcl="$(rr_role_clone "$p" 716 Review)"; rr_record 1802 clone "$p" item; scratch_ok+=("$p")
p="$(rr_clone rs-ignored)"; echo '*.lock' > "$p/.gitignore"; "$RR_REAL_GIT" -C "$p" add .gitignore; rr_commit "$p" ignore; rr_push_ref "$p" wip/1802-ignored
rcl="$(rr_role_clone "$p" 716 Review)"; echo c > "$rcl/Cargo.lock"; rr_record 1802 clone "$p" item; scratch_ok+=("$p")
# kept as dirty, never as a lock: an untracked lock-named file that nothing ignores is unsaved work (N3 point 3: untracked files count)
rrow rs-untracked;   echo c > "$rcl/Cargo.lock";                                                              untracked_row="$p"
# kept trash:not-movable-intact, never due (Review round 16, A108 addendum 9 amendment 2 "Launcher storage"): a link at <run> or at clone leaves the launcher's role clone outside the holder. This
# was `due` until round 16 ("nothing behind it is inside the clone, and rm -r removes the link only"); amendment 2 retires that premise, since a Trash move of the holder then carries only the link and the role
# clone, with its lock and its unsaved work, stays behind in storage that the move does not cover. S1114 section 5 pins the four positions with the work and the Decision 135 witness; the two rows here keep the
# lock-check angle: the lock and the dirty file are outside the holder, so the lock search of the holder cannot see them, and the verdict must not be due.
out_run="$W/outside-run"; mkdir -p "$out_run"; "$RR_REAL_GIT" clone -q "$ORIGIN" "$out_run/clone" 2>/dev/null
: > "$out_run/clone/.git/index.lock"; echo dirty >> "$out_run/clone/f"
p="$(rr_clone rs-link-run)"; mkdir -p "$p/.git/sdg-runs/716"; ln -s "$out_run" "$p/.git/sdg-runs/716/1-Review-0000a1b2c3d4e5f7"
rr_record 1802 clone "$p" item; external_ok+=("$p")
out_clone="$W/outside-clone"; "$RR_REAL_GIT" clone -q "$ORIGIN" "$out_clone" 2>/dev/null; : > "$out_clone/.git/index.lock"; echo dirty >> "$out_clone/f"
p="$(rr_clone rs-link-clone)"; mkdir -p "$p/.git/sdg-runs/716/1-Review-0000a1b2c3d4e5f7"; ln -s "$out_clone" "$p/.git/sdg-runs/716/1-Review-0000a1b2c3d4e5f7/clone"
rr_record 1802 clone "$p" item; external_ok+=("$p")

rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1802
expect_rc 0 "S1112 role clones"
expect_result complete "S1112 role clones: every probe could run"
expect_no_unsupported "S1112 role clones"
for q in "${role_locked[@]}"; do
  expect_keep "$q" role-clone:lock "S1112 a lock in a launcher-created role clone's own git directory keeps the clone: $(basename "$q")"
  expect_keep_not "$q" active:lock "S1112 that lock is not the clone's own active:lock (sdg-runs stays pruned): $(basename "$q")"
done
for q in "${scratch_ok[@]}"; do
  expect_due "$q" "S1112 the scratch next to a role clone does not keep the clone: $(basename "$q")"
done
for q in "${external_ok[@]}"; do
  expect_keep "$q" trash:not-movable-intact "S1112 (Review round 16, red now: the link is skipped and the holder reads due) — a link at <run> or at clone leaves the launcher's role clone outside the holder, so the move would carry the link only: $(basename "$q")"
  expect_keep_not "$q" active:lock "S1112 a lock in storage outside the holder is no lock of the holder's own: $(basename "$q")"
done
expect_keep "$untracked_row" role-clone:dirty "S1112 an untracked lock-named file in a role clone's working tree is unsaved work: kept as dirty"
expect_keep_not "$untracked_row" role-clone:lock "S1112 an untracked Cargo.lock is no git lock"
expect_keep_not "$untracked_row" active:lock "S1112 an untracked Cargo.lock is not the clone's own lock either"

# a failing probe: the role clone cannot be read, so the clone is kept (and the run is incomplete); a clean role clone is not read as clean
RR_FIND_MODE=fail rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1802
expect_result incomplete "S1112 role clones, a failing lock search"
expect_keep "$clean_row" unverifiable:role-clone "S1112 a failing search is not read as a clean role clone"
# (A108 addendum 9: there is no view to fail any more; the fake git fails every call that reads this one role clone, as a role clone that git cannot read does)
RR_GIT_MODE=pathfail RR_FAIL_PATH="$clean_rcl" rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1802
expect_result incomplete "S1112 role clones, a failing read of the role clone"
expect_keep "$clean_row" unverifiable:role-clone "S1112 a role clone that cannot be read is not read as clean"
for q in "${role_locked[@]}" "${scratch_ok[@]}" "${external_ok[@]}" "$clean_row" "$untracked_row"; do [ -d "$q" ] || fail "S1112 — the reporter removed $q"; done
for q in "$out_run" "$out_clone"; do [ -d "$q/.git" ] || [ -d "$q/clone/.git" ] || fail "S1112 — the reporter removed the storage outside the holder: $q"; done

leak_dir_empty "$LEAK" "S1112"
test_done

#!/usr/bin/env bash
# S1133 — the status of a clone honours the ignore rules and the attributes of that clone's own git directory, `info/exclude` and `info/attributes`, as git reads them in place: a file that only `info/exclude` ignores gives no `dirty` reason for a recorded clone, an unrecorded clone and a role clone, a file that nothing ignores still does, a regular `info/attributes` file is honoured, and the account's global ignore file does not hide an untracked file that a negation in that `info/exclude` shows (the Neg pair: the owner's status exits 0 in both clones before either verdict is read) (#1065 AC1, AC10, AC12; A108 addendum 4 Q5, rule U; addendum 6 Y2a, Decision 100; addendum 8 amendment 5 J38-J45, Review round 12 finding `cleanup-omitted-info-exclude-negation-hides-untracked-work`; addendum 9: the arms of the view era are retired)
# Covers: F89, F90
#
# A108 addendum 9 retires the view, so the arms that asked what a view copied are gone: `info/exclude` or `info` as a link, the witness that the whole `info` directory is not copied
# (`extra-note`), the filter that `info/attributes` selects and the marker that no program ran, the linked worktree (S1130 keeps it: trash:not-movable-intact) and the synthetic
# configuration and program witnesses. What is left is what the account's own git does in the folder, with its premise asserted (exit 0 AND output) before every verdict.
#   Ex   (one run, an empty account): `info/exclude` holds `out/` and `ignored-note.txt`, and the clone holds those untracked files: due; its twin without the patterns: keep `dirty`; the patterns,
#        the files and one more untracked file: keep `dirty`; a holder whose role clone (made the launcher's way) has the patterns and the files in its own `info/exclude`: due; its twin without the
#        patterns: keep `role-clone:dirty`; an unrecorded clone with the patterns: evidence `reasons=none`, its twin: evidence `reasons=dirty`. All green controls now.
#   At   (one run): `info/attributes` holds `crlf.txt text` and the work-tree file `crlf.txt` has CRLF endings (the blob has LF; the index records the size of the CRLF file; the file is touched so
#        that git compares its content): the owner's status is clean, the clone is due; its twin without `info/attributes` is ` M crlf.txt`: keep `dirty`. Green controls now (Y2a honours the file).
#   Neg  (a second account whose global configuration names an ignore file that holds `/scratch.md`; A108 addendum 8 amendment 5 J38-J45): an untracked `scratch.md` in each; `info/exclude` holds `!/scratch.md`:
#        the owner's status prints `?? scratch.md` (the negation is read above the global file): keep `dirty`; `info/exclude` holds `out/` only, or the template alone: the global file hides it: due.
# Not asserted: the precedence of `info/exclude` against `.gitignore` files and the command line; the layouts that make a clone `unread:git-dir` (S1130); the advice.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_CONFIG_PARAMETERS GIT_CONFIG GIT_CONFIG_NOSYSTEM GIT_ATTR_NOSYSTEM GIT_ATTR_SOURCE
export GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1   # the host's system files never reach an arm
G="$RR_REAL_GIT"; A9_CASE=S1133
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1133 — role-resources.sh is missing or not executable at the repository root"
unset RR_GIT_MODE RR_INV_ACTION RR_FAIL_PATH RR_STATUS_RC

PATTERNS=$'out/\nignored-note.txt'
ex_files() { mkdir -p "$1/out/deep"; echo x > "$1/out/a"; echo x > "$1/out/deep/b"; echo x > "$1/ignored-note.txt"; }   # the untracked files that the patterns name
ex_patterns() { printf '%s\n' "$PATTERNS" >> "$1/.git/info/exclude"; }
ev_line() { printf '%s\n' "$out" | awk -v p="$1" '$1 == "evidence" && $2 == p'; }

# --- the published branch of the At arms: crlf.txt (LF endings in the blob) --------------------------------------------------------------------------------
SEED="$(rr_clone_in "$W/seedx" s)"
BASE_SHA="$(rr_head "$SEED")"
if "$G" -C "$SEED" checkout -q -B b-conv "$BASE_SHA" 2>/dev/null && printf 'a\nb\n' > "$SEED/crlf.txt" && "$G" -C "$SEED" add . >/dev/null 2>&1 \
    && "$G" -C "$SEED" commit -q -m "conversion data" && rr_push_ref "$SEED" wip/726-i-conv; then :
else fail "S1133 — the fixture could not publish the branch wip/726-i-conv"; fi
crlf_prep() { # clone -> its crlf.txt has CRLF endings in the work tree and in the size that the index records; the blob stays the LF blob; no setting of the clone names a conversion
  printf 'a\r\nb\r\n' > "$1/crlf.txt"
  "$G" -C "$1" -c core.autocrlf=true add crlf.txt >/dev/null 2>&1 || fail "S1133 — the fixture could not add the CRLF work-tree file"
  [ -z "$("$G" -C "$1" diff --cached --name-only)" ] || fail "S1133 — the fixture changed the index of $(basename "$1"): the CRLF file is not the blob that the branch holds"
  touch -t 200001010000 "$1/crlf.txt"
}

# --- Ex: the clone's own info/exclude ------------------------------------------------------------------------------------------------------------------
a9_begin ex
a9_mk ex-both; c_both="$p"; ex_patterns "$p"; ex_files "$p"
a9_mk ex-twin; c_twin="$p"; ex_files "$p"
a9_mk ex-extra; c_extra="$p"; ex_patterns "$p"; ex_files "$p"; echo x > "$p/other.md"
a9_mk ex-role; c_role="$p"; rcl="$(rr_role_clone "$c_role" "$A9_NI" Developer)"; ex_patterns "$rcl"; ex_files "$rcl"
a9_mk ex-role-twin; c_rtwin="$p"; rcl2="$(rr_role_clone "$c_rtwin" "$A9_NI" Developer)"; ex_files "$rcl2"
u_ign="$(rr_clone_in "$A9_SCN" u-ign)"; ex_patterns "$u_ign"; ex_files "$u_ign"        # unrecorded: evidence only
u_twin="$(rr_clone_in "$A9_SCN" u-twin)"; ex_files "$u_twin"
{ [ -d "$rcl/.git" ] && [ -d "$rcl2/.git" ]; } || fail "S1133 — the fixture could not make the role clones"
ok=1
a9_premise "Ex patterns and files" "$c_both" '' || ok=0
a9_premise "Ex twin without the patterns" "$c_twin" $'?? ignored-note.txt\n?? out/' || ok=0
a9_premise "Ex patterns, files and one more file" "$c_extra" '?? other.md' || ok=0
a9_premise "Ex role clone with the patterns" "$rcl" '' || ok=0
a9_premise "Ex role clone without the patterns" "$rcl2" $'?? ignored-note.txt\n?? out/' || ok=0
a9_premise "Ex unrecorded clone with the patterns" "$u_ign" '' || ok=0
a9_premise "Ex unrecorded twin" "$u_twin" $'?? ignored-note.txt\n?? out/' || ok=0
if [ "$ok" = 1 ]; then
  a9_run
  expect_rc 0 "S1133 Ex"; expect_result complete "S1133 Ex"
  a9_verdict "Ex control, green now: a file that only info/exclude ignores (the patterns out/ and a file name, files in out/ and out/deep/) does not make the clone dirty" "$c_both" due
  a9_verdict "Ex control, green now: the twin without the patterns is dirty" "$c_twin" dirty
  a9_verdict "Ex control, green now: one more untracked file that nothing ignores keeps the clone" "$c_extra" dirty
  a9_verdict "Ex control, green now: a role clone whose own info/exclude ignores its files gives its holder no reason" "$c_role" due
  a9_verdict "Ex control, green now: a role clone without the patterns keeps its holder" "$c_rtwin" role-clone:dirty
  case "$(ev_line "$u_ign")" in *" reasons=none"*) ;; *) fail "S1133 Ex control, green now: the evidence of the unrecorded clone with the patterns lists a reason: $(ev_line "$u_ign" | cut -c1-200)" ;; esac
  case "$(ev_line "$u_twin")" in *" reasons=dirty"*) ;; *) fail "S1133 Ex control, green now: the evidence of the unrecorded twin does not say dirty: $(ev_line "$u_twin" | cut -c1-200)" ;; esac
  a9_quiet "Ex"
fi

# --- At: the clone's own info/attributes ---------------------------------------------------------------------------------------------------------------
a9_begin at
a9_mk at-honoured wip/726-i-conv; c_at="$p"; crlf_prep "$p"; printf 'crlf.txt text\n' > "$p/.git/info/attributes"
a9_mk at-twin wip/726-i-conv; c_att="$p"; crlf_prep "$p"
ok=1
a9_premise "At a regular info/attributes file converts the endings" "$c_at" '' || ok=0
a9_premise "At the twin without info/attributes" "$c_att" ' M crlf.txt' || ok=0
if [ "$ok" = 1 ]; then
  a9_run
  expect_rc 0 "S1133 At"; expect_result complete "S1133 At"
  a9_verdict "At control, green now: a regular info/attributes file is honoured (Y2a): the CRLF file that a text rule makes clean for the owner reads clean" "$c_at" due
  a9_verdict "At control, green now: the twin without info/attributes is modified for its owner" "$c_att" dirty
  a9_quiet "At"
fi

# --- Neg: a negation in info/exclude shows what the account's global ignore file hides (A108 addendum 8 amendment 5) -----------------------------------
a9_begin neg
printf '/scratch.md\n' > "$W/neg-ignore"
printf '[core]\n\texcludesFile = %s\n' "$W/neg-ignore" > "$A9_HOME/.gitconfig"
a9_mk neg-negation; c_neg="$p"; echo x > "$p/scratch.md"; printf '!/scratch.md\n' >> "$p/.git/info/exclude"
a9_mk neg-plain; c_plain="$p"; echo x > "$p/scratch.md"; printf 'out/\n' >> "$p/.git/info/exclude"
a9_mk neg-template; c_tmpl="$p"; echo x > "$p/scratch.md"
ok=1
a9_premise "Neg info/exclude holds the negation: the owner's git shows the file" "$c_neg" '?? scratch.md' || ok=0
a9_premise "Neg info/exclude holds out/ only: the global file hides the file" "$c_plain" '' || ok=0
a9_premise "Neg the template info/exclude: the global file hides the file" "$c_tmpl" '' || ok=0
if [ "$ok" = 1 ]; then
  a9_run
  expect_rc 0 "S1133 Neg"; expect_result complete "S1133 Neg"
  a9_verdict "Neg control, green now: the negation in info/exclude shows scratch.md above the account's global file, so the clone is dirty" "$c_neg" dirty
  a9_verdict "Neg control, green now: without the negation the global file hides scratch.md" "$c_plain" due
  a9_verdict "Neg control, green now: the template info/exclude leaves the global file in force" "$c_tmpl" due
  a9_quiet "Neg"
fi

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1133 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1133"
leak_dir_empty "$LEAK" "S1133"
echo "S1133: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done

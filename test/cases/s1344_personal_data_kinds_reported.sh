#!/usr/bin/env bash
# S1344 — The check reports each kind with file, line and kind, never the
# matched text, and uses local git alone (#748 AC2, AC4, AC8; A144).
# Covers: F17

set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/personal-data-fixture.sh
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/personal-data-fixture.sh"

sandbox_create
trap sandbox_destroy EXIT
pd_require_script S1344

# --- Each of the four samples alone, on line 3 of its own change ------------
pd_new_repo alone
# alone <label> <sample line> <kind> <done counts...>
alone() {
  local label="$1" sample="$2" kind="$3" base
  base="$PD_SHA"
  pd_write "notes/$label.txt" "first" "second" "see $sample here" "last"
  pd_commit
  pd_run "$base" "$PD_SHA"
  pd_expect "S1344 $label" "$(pd_done "$4" "$5" "$6" 0)" "$(pd_finding "notes/$label.txt" 3 "$kind")"
  pd_expect_no_data "S1344 $label"
}
alone mac "$PD_MAC" home-path 1 0 0
alone linux "$PD_LINUX" home-path 1 0 0
alone encoded "$PD_ENCODED" home-path-encoded 0 1 0
alone mail "$PD_MAIL" email 0 0 1

# --- The same data in other surroundings --------------------------------------
base="$PD_SHA"
pd_write "surroundings.txt" \
  "$PD_MAC" \
  "HOME=$PD_LINUX" \
  "url: file://$PD_MAC" \
  "\"-$pd_h-$pd_name-work\"" \
  "Author: Jane <$PD_MAIL>"
pd_commit
pd_run "$base" "$PD_SHA"
pd_expect "S1344 surroundings" "$(pd_done 3 1 1 0)" \
  "$(pd_finding surroundings.txt 1 home-path)" \
  "$(pd_finding surroundings.txt 2 home-path)" \
  "$(pd_finding surroundings.txt 3 home-path)" \
  "$(pd_finding surroundings.txt 4 home-path-encoded)" \
  "$(pd_finding surroundings.txt 5 email)"
pd_expect_no_data "S1344 surroundings"

# --- A file name can hold the data too: then none of it is shown ------------
# A144 addendum 1. Each layout is its own change, with its own content, so that
# the blob id in the finding belongs to that file alone.
pd_new_repo names
pd_second="zzqa""surname"
# masked <label> <path> <sample line> <kind> <done counts...>
masked() {
  local label="$1" path="$2" sample="$3" kind="$4" base blob
  base="$PD_SHA"
  pd_write "$path" "case: $label" "see $sample here"
  pd_commit
  blob="$(git -C "$PD_REPO" rev-parse "$PD_SHA:$path")"
  pd_run "$base" "$PD_SHA"
  pd_expect "S1344 $label" "$(pd_done "$5" "$6" "$7" 0)" "$(pd_finding "<masked:$blob>" 2 "$kind")"
  pd_expect_no_data "S1344 $label"
}
masked "macOS tree nested" "backup/$pd_u/$pd_name/notes.txt" "$PD_MAC" home-path 1 0 0
masked "macOS tree at the root" "$pd_u/$pd_name/notes.txt" "$PD_MAC" home-path 1 0 0
masked "Linux tree at the root" "$pd_h/$pd_name/notes.txt" "$PD_LINUX" home-path 1 0 0
masked "Linux tree nested" "backup/$pd_h/$pd_name/notes.txt" "$PD_LINUX" home-path 1 0 0
masked "encoded at the start of a name" "a/-$pd_u-$pd_name-x/note.txt" "$PD_MAIL" email 0 0 1
masked "encoded after a letter" "logs/agent-$pd_u-$pd_name-x/out.txt" "$PD_ENCODED" home-path-encoded 0 1 0
masked "address as a file name" "b/$PD_MAIL.txt" "$PD_LINUX" home-path 1 0 0
masked "address as a directory" "mail/$PD_MAIL/notes.txt" "$PD_MAIL" email 0 0 1
masked "address in a quoted name" "quo\"ted/$PD_MAIL.txt" "$PD_MAIL" email 0 0 1

# The folder name goes on after a space: the second word is not shown either.
masked "name with a space" "backup/$pd_u/$pd_name $pd_second/notes.txt" "$PD_MAC" home-path 1 0 0
case "$PD_OUT$PD_ERR" in
  *"$pd_second"*) fail "S1344 name with a space — a part of the folder name is shown" ;;
esac

# An allowed home name does not keep its path: the list is not consulted.
masked "tree of an allowed name" "backup/$pd_u/runner/notes.txt" "$PD_MAC" home-path 1 0 0
case "$PD_OUT$PD_ERR" in
  *runner*) fail "S1344 tree of an allowed name — the path is shown" ;;
esac

# Only the real name shows this one: git quotes the accented first letter as
# digits behind a backslash.
masked "name git escapes" "backup/$pd_u/"$'\xc3\xa9'"$pd_name/notes.txt" "$PD_MAC" home-path 1 0 0
# Only the quoted name shows this one: the escaped tab puts a letter before @.
masked "match made by the quoting" "docs/tab"$'\t'"$pd_at$pd_domain.txt" "$PD_MAIL" email 0 0 1

# A144 addendum 2: an old-style runner command in a name hides the whole path
# too. The marker is joined at run time, and the command word is made up, so
# that no runner would act on a line that shows it.
pd_cmd='##'"[zzqa]"
masked "runner marker in a file name" "notes/x${pd_cmd}y.txt" "$PD_MAIL" email 0 0 1
masked "runner marker in a directory" "d${pd_cmd}/notes.txt" "$PD_MAIL" email 0 0 1
masked "runner marker in a quoted name" "quo\"ted/${pd_cmd}.txt" "$PD_MAIL" email 0 0 1

# Not too much: these paths hold nothing suspect and are shown as they are.
# shown <path>
shown() {
  local path="$1" base
  base="$PD_SHA"
  pd_write "$path" "case: $path" "$PD_MAIL"
  pd_commit
  pd_run "$base" "$PD_SHA"
  pd_expect "S1344 shown $path" "$(pd_done 0 0 1 0)" "$(pd_finding "$path" 2 email)"
}
shown "docs/guide/plain.txt"
shown "my folder/notes.txt"
shown "site/$pd_h/.cache/notes.txt"
shown "$pd_h/.config/notes.txt"
# Only the three characters together hide a path.
shown "c##/[draft]#[1].txt"

# Without the diff's index line there is no id: the run says it did not run,
# and shows neither the path nor a mask. The stand-in git drops those lines
# only and keeps git's exit status.
base="$PD_SHA"
pd_write "backup/$pd_u/$pd_name/no-index.txt" "$PD_MAIL"
pd_commit
mkdir "$SANDBOX/noindex"
printf '%s\n' '#!/usr/bin/env bash' 'set -o pipefail' \
  "\"$(command -v git)\" \"\$@\" | LC_ALL=C sed '/^index /d'" > "$SANDBOX/noindex/git"
chmod +x "$SANDBOX/noindex/git"
saved_path="$PATH"
PATH="$SANDBOX/noindex:$PATH"
pd_run "$base" "$PD_SHA"
PATH="$saved_path"
[ "$PD_STATUS" -eq 2 ] || fail "S1344 no index line — exit $PD_STATUS, expected 2; output: $PD_OUT $PD_ERR"
case "$PD_OUT" in
  *$'\n'*) fail "S1344 no index line — more than the one line: $PD_OUT" ;;
  "personal-data: did not run: "*) ;;
  *) fail "S1344 no index line — not a did-not-run line: $PD_OUT" ;;
esac
pd_expect_no_data "S1344 no index line"

# --- A space in a name stays as it is; a line break never breaks the output ---
base="$PD_SHA"
pd_write "my notes.txt" "$PD_MAIL"
pd_commit
pd_run "$base" "$PD_SHA"
pd_expect "S1344 space in a name" "$(pd_done 0 0 1 0)" "$(pd_finding 'my notes.txt' 1 email)"

base="$PD_SHA"
pd_write $'odd\nname.txt' "$PD_MAIL"
pd_commit
pd_run "$base" "$PD_SHA"
[ "$(pd_findings | grep -c .)" = "1" ] || fail "S1344 line break in a name — expected one finding line, got: $PD_OUT"
case "$(pd_findings)" in
  *odd*name.txt*" line=1 kind=email") ;;
  *) fail "S1344 line break in a name — the finding does not name file and line on one line: $PD_OUT" ;;
esac
if grep -qv '^personal-data: ' <<< "$PD_OUT"; then
  fail "S1344 line break in a name — the name broke a line: $PD_OUT"
fi

# --- AC8: only local git is started, and no socket is opened ------------------
# A wrapper records Python's own audit events while it runs the script; PATH
# holds git and nothing else.
cat > "$SANDBOX/audit.py" <<'AUDIT'
import os, runpy, sys
log = open(sys.argv[1], "a")
sys.argv = sys.argv[2:]
def hook(event, args):
    if event.startswith("socket.") or event in ("os.system", "urllib.Request"):
        log.write("BAD %s\n" % event)
    elif event == "subprocess.Popen":
        argv = [os.fsdecode(a) for a in args[1]] if isinstance(args[1], (list, tuple)) else [os.fsdecode(args[1])]
        remote = {"fetch", "pull", "push", "clone", "ls-remote", "remote"}
        good = os.path.basename(argv[0]) == "git" and not remote.intersection(argv[1:])
        log.write("%s %s\n" % ("GIT" if good else "BAD", " ".join(argv[:4])))
    log.flush()
sys.addaudithook(hook)
runpy.run_path(sys.argv[0], run_name="__main__")
AUDIT
mkdir "$SANDBOX/gitonly"
ln -s "$(command -v git)" "$SANDBOX/gitonly/git"
base="$PD_SHA"
pd_write "audit.txt" "$PD_MAIL"
pd_commit
: > "$SANDBOX/audit.log"
PD_OUT="$(cd "$PD_REPO" && PATH="$SANDBOX/gitonly" "$PD_PYTHON" -I "$SANDBOX/audit.py" "$SANDBOX/audit.log" \
  "$PD_DIR/report.py" "$base" "$PD_SHA" 2> "$SANDBOX/pd.err")"
PD_STATUS=$?
PD_ERR="$(cat "$SANDBOX/pd.err")"
pd_expect "S1344 audit run" "$(pd_done 0 0 1 0)" "$(pd_finding audit.txt 1 email)"
grep -q '^GIT ' "$SANDBOX/audit.log" || fail "S1344 — the audit recorded no git call, so it proves nothing"
if grep -q '^BAD ' "$SANDBOX/audit.log"; then
  fail "S1344 — the script did more than run local git: $(grep '^BAD ' "$SANDBOX/audit.log" | head -3)"
fi

test_done

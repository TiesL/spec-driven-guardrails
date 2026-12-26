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

# --- A file name can hold the data too: that part is masked ------------------
base="$PD_SHA"
pd_write "a/-$pd_u-$pd_name-x/note.txt" "$PD_MAIL"
pd_write "b/$PD_MAIL.txt" "$PD_LINUX"
pd_commit
pd_run "$base" "$PD_SHA"
pd_expect "S1344 masked names" "$(pd_done 1 0 1 0)" \
  "$(pd_finding 'a/<masked>/note.txt' 1 email)" \
  "$(pd_finding 'b/<masked>' 1 home-path)"
pd_expect_no_data "S1344 masked names"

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

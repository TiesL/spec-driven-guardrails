#!/usr/bin/env bash
# covers-apply.sh — #767 (A71, F13): writes QA's **Covers:** line into the
# work item's issue body, mechanically or not at all. An OR46 (a) step for the
# orchestrator, run from the project's checkout like pipeline-override.sh,
# after QA's Test report and before the Developer is dispatched.
#
# Bash 3.2-compatible: no declare -A, no mapfile, no ${var,,}. No `eval`.
# JSON is handled in `python3 -I`; the Covers rules live in lib/link2.py.

set -uo pipefail

usage_text() {
  cat <<'EOF'
usage: covers-apply.sh <issue> <qa-report-comment-id|comment-url>

Copies the one column-0 **Covers:** line of QA's Test report comment into
issue <issue>'s body, unchanged, and reads the body back. Run it from the
project's checkout. Only in a project whose WORKFLOW-ADOPTION.md answers
traceability-link-2 yes.
  replaced  the issue's one **Covers:** line is replaced by QA's line
  added     the body had none: QA's line goes after the last non-blank line
            of the one column-0 "## Related" section
  unchanged the issue's line already equals QA's line; nothing is written
Refused (exit 1, nothing written, the route names who fixes it):
  route=QA       the comment is not on <issue>; its first line is not a
                 model-record marker with stage=Test; it holds zero or several
                 column-0 **Covers:** lines; QA's line holds a non-token piece
  route=Product  the body holds several column-0 **Covers:** lines; QA's
                 tokens are not a superset of the issue's line; the issue's
                 line holds a non-token piece; no line and not exactly one
                 column-0 "## Related" heading
Exit codes:
  0  replaced, added or unchanged, and the body read back equal
  1  refused (as above, or the project does not answer traceability-link-2 yes)
  2  usage
  3  gh or the network failed before any write
  4  the read-back was our own write landed partially (a truncated planned
     body); the body was read again, still that, so the original was written
     back and read back equal (restored; route=Product)
  5  the body could not be read back twice, or restoring failed: the body may
     be partially edited; the original body is saved in the file this prints
     (and a differing body read after the restore in a second file)
  6  the issue body changed between the two reads before the write; nothing
     written; rerun
  7  a concurrent edit after the write: the body is neither the planned body,
     the original nor our own partial write; no further write; the issue
     keeps that body, a copy is saved in the file this prints; route=Product
A restore is only written over a body read immediately before it and
attributed to our own partial write. GitHub has no conditional PATCH, so an
edit landing between that read and the restore is overwritten; the issue's
edit history keeps it (A71 addendum 2, #780).
EOF
}

if [ "$#" -ne 2 ]; then
  usage_text >&2
  exit 2
fi
issue="$1"
comment_ref="$2"
case "$issue" in
  ''|*[!0-9]*|0) usage_text >&2; exit 2 ;;
esac
case "$comment_ref" in
  *'#issuecomment-'*) comment_id="${comment_ref##*#issuecomment-}" ;;
  *) comment_id="$comment_ref" ;;
esac
case "$comment_id" in
  ''|*[!0-9]*) usage_text >&2; exit 2 ;;
esac

own_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
link2_lib="$own_dir/lib/link2.py"
project_root="$(git rev-parse --show-toplevel 2>/dev/null)" || project_root="$(pwd)"

refuse() { # <reason> <route>
  echo "covers-apply: refused: $1; route=$2" >&2
  exit 1
}

if [ ! -r "$own_dir/lib/changes.sh" ] || [ ! -r "$own_dir/lib/model-record.sh" ] || [ ! -r "$link2_lib" ]; then
  echo "covers-apply: lib/changes.sh, lib/model-record.sh or lib/link2.py is missing next to this script" >&2
  exit 3
fi
# shellcheck source=lib/changes.sh
. "$own_dir/lib/changes.sh"
if ! answered_yes "$project_root" traceability-link-2; then
  echo "covers-apply: refused: this project's WORKFLOW-ADOPTION.md does not answer traceability-link-2 yes; nothing to apply" >&2
  exit 1
fi
# shellcheck source=lib/model-record.sh
. "$own_dir/lib/model-record.sh"

if ! command -v gh >/dev/null 2>&1 || ! command -v python3 >/dev/null 2>&1; then
  echo "covers-apply: gh or python3 not found; nothing written" >&2
  exit 3
fi

tmp="$(mktemp -d)" || { echo "covers-apply: no temporary directory; nothing written" >&2; exit 3; }
saved=""
trap 'rm -rf "$tmp"' EXIT

# json_field <json-file> <field> <out-file>: the string field, raw bytes.
json_field() {
  python3 -I -c '
import json, sys
value = json.load(open(sys.argv[1], encoding="utf-8")).get(sys.argv[2]) or ""
open(sys.argv[3], "wb").write(value.encode("utf-8", "surrogatepass"))' "$1" "$2" "$3"
}

# read_body <out-file>: the issue body over REST, byte-exact. Exit 0 or 1.
read_body() {
  gh api "repos/{owner}/{repo}/issues/$issue" >"$tmp/issue.json" 2>"$tmp/err" || return 1
  json_field "$tmp/issue.json" body "$1" 2>>"$tmp/err"
}

# write_body <body-file>: PATCH the body, sent as JSON. Exit 0 or 1.
write_body() {
  python3 -I -c '
import json, sys
body = open(sys.argv[1], "rb").read().decode("utf-8", "surrogatepass")
json.dump({"body": body}, open(sys.argv[2], "w", encoding="utf-8"))' "$1" "$tmp/patch.json" || return 1
  gh api -X PATCH "repos/{owner}/{repo}/issues/$issue" --input "$tmp/patch.json" >/dev/null 2>>"$tmp/err"
}

gh_failed() { # <what>
  echo "covers-apply: $1 failed (gh or network); nothing written" >&2
  cat "$tmp/err" >&2 2>/dev/null
  exit 3
}

# --- QA's comment ------------------------------------------------------------
gh api "repos/{owner}/{repo}/issues/comments/$comment_id" >"$tmp/comment.json" 2>"$tmp/err" \
  || gh_failed "reading comment $comment_id"
json_field "$tmp/comment.json" body "$tmp/comment.md" 2>>"$tmp/err" || gh_failed "reading comment $comment_id"
json_field "$tmp/comment.json" issue_url "$tmp/issue_url" 2>>"$tmp/err" || gh_failed "reading comment $comment_id"
comment_issue="$(cat "$tmp/issue_url")"
comment_issue="${comment_issue##*/issues/}"
if [ "$comment_issue" != "$issue" ]; then
  refuse "comment $comment_id is not on issue #$issue (it is on #${comment_issue:-?})" QA
fi
first_line="$(head -n 1 "$tmp/comment.md" | tr -d '\r')"
if ! scan="$(rec_scan model-record "$first_line")"; then
  gh_failed "reading the comment's model-record marker"
fi
row_class="$(printf '%s' "$scan" | head -n 1 | cut -f 2)"
row_stage="$(printf '%s' "$scan" | head -n 1 | cut -f 3)"
if [ -z "$scan" ] || [ "$row_class" != ok ]; then
  refuse "comment $comment_id's first line is not a well-formed model-record marker" QA
fi
if [ "$row_stage" != Test ]; then
  refuse "comment $comment_id's model-record marker says stage=$row_stage, not stage=Test" QA
fi

# --- the issue body and the plan ---------------------------------------------
read_body "$tmp/original" || gh_failed "reading issue #$issue"
plan="$(python3 -I "$link2_lib" plan --body "$tmp/original" --comment "$tmp/comment.md" \
  --issue "$issue" --out "$tmp/planned")"
plan_status=$?
case "$plan_status" in
  0) ;;
  1)
    route="${plan#refuse }"
    reason="${route#* }"
    route="${route%% *}"
    refuse "$reason" "$route" ;;
  *) echo "covers-apply: lib/link2.py could not plan; nothing written" >&2; exit 3 ;;
esac
qa_line="$(python3 -I -c '
import sys
for line in open(sys.argv[1], "rb").read().decode("utf-8", "surrogateescape").split("\n"):
    line = line.rstrip("\r")
    if line.startswith("**Covers:**"):
        sys.stdout.write(line)
        break' "$tmp/comment.md")"
verb="${plan#write }"
if [ "$verb" = unchanged ]; then
  echo "covers-apply: #$issue **Covers:** unchanged; read back equal"
  echo "$qa_line"
  exit 0
fi

# --- write, narrowed against a concurrent edit, then read back ---------------
read_body "$tmp/again" || gh_failed "re-reading issue #$issue"
if ! cmp -s "$tmp/original" "$tmp/again"; then
  echo "covers-apply: refused: issue body changed since it was read; nothing written; rerun" >&2
  exit 6
fi

saved="$(mktemp "${TMPDIR:-/tmp}/covers-apply-$issue-original.XXXXXX")" || gh_failed "saving the original body"
cp "$tmp/original" "$saved" || gh_failed "saving the original body"

# --- after the write: attribute what is on the issue (A71 addendum 2) --------
# attribute <body-file>: planned | original | own | foreign, or "unknown".
attribute() {
  python3 -I "$link2_lib" attribute --planned "$tmp/planned" --original "$tmp/original" \
    --body "$1" 2>>"$tmp/err" || echo unknown
}

# keep_copy <body-file>: saves it to a kept file and prints that file's path.
keep_copy() {
  local f
  f="$(mktemp "${TMPDIR:-/tmp}/covers-apply-$issue-foreign.XXXXXX")" || return 1
  cp "$1" "$f" || return 1
  printf '%s' "$f"
}

partial_edit() { # [<detail>]: exit 5, the original saved and named.
  echo "covers-apply: ${1:+$1: }issue #$issue's body may be partially edited. The original body is saved in: $saved" >&2
  exit 5
}

foreign_body() { # <body-file>: a concurrent edit; no further write; exit 7.
  local copy
  if copy="$(keep_copy "$1")"; then
    rm -f "$saved"
  else
    copy="(no copy could be saved; the original body is saved in: $saved)"
  fi
  echo "covers-apply: concurrent edit detected after the write: the issue body is neither the planned body nor the original; no further write; the issue still holds that body and QA's **Covers:** line may or may not be in it; a copy is saved in: $copy; route=Product" >&2
  exit 7
}

restore() { # the body read immediately before this was attributed own.
  local post=""
  if write_body "$tmp/original" && read_body "$tmp/restored"; then
    if cmp -s "$tmp/original" "$tmp/restored"; then
      rm -f "$saved"
      echo "covers-apply: our write landed partially; the body was read again, the original was written back and read back equal (restored); route=Product" >&2
      exit 4
    fi
    post="$(keep_copy "$tmp/restored")" || post="(it could not be saved)"
  fi
  echo "covers-apply: our write landed partially and restoring the original failed: issue #$issue's body may be partially edited. The original body is saved in: $saved" >&2
  if [ -n "$post" ]; then
    echo "covers-apply: the body read after the restore differs from the original; it is saved in: $post" >&2
  fi
  exit 5
}

# settle <class> <body-file>: the step for a body just read, when that read
# is the last one before any restore.
settle() {
  case "$1" in
    planned)
      rm -f "$saved"
      echo "covers-apply: #$issue **Covers:** $verb; read back equal"
      echo "$qa_line"
      exit 0 ;;
    original)
      # The write did not land: nothing changed.
      rm -f "$saved"
      gh_failed "writing issue #$issue" ;;
    foreign) foreign_body "$2" ;;
    own) restore ;;
    *) partial_edit "lib/link2.py could not attribute the body read after the write; no further write" ;;
  esac
}

write_body "$tmp/planned"
if read_body "$tmp/readback"; then
  class="$(attribute "$tmp/readback")"
  if [ "$class" != own ]; then
    settle "$class" "$tmp/readback"
  fi
  # Our own partial write: read again right before restoring (step 3).
  read_body "$tmp/current" || partial_edit "the body could not be read again before restoring; no further write"
  class="$(attribute "$tmp/current")"
  if [ "$class" = own ] && ! cmp -s "$tmp/readback" "$tmp/current"; then
    class=foreign # changed between two reads: not our single write
  fi
  settle "$class" "$tmp/current"
fi
# The read-back failed: read once more; that read is the last before any
# restore (step 4).
read_body "$tmp/current" || partial_edit "the body could not be read back after the write; no further write"
settle "$(attribute "$tmp/current")" "$tmp/current"

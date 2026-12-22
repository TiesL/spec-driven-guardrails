#!/usr/bin/env bash
# On-request, advisory report on temporary role resources (clone, worktree, scratch directory, stash): A68 / #726, #787, A108 / #1065.
# Read-only: gh GETs, git reads in the reporting checkout only, and the caller's session-list file. No fetch, no ref update, no removal, no log
# write. Moving a `due` folder to the Trash is the cleanup session's, not this report's (skills/role-contracts, Temporary role resources).
#
# A108 addendum 10 (Decision 143, the simple bar). A valid recorded folder is due when two facts hold, and only those:
#   1. its owning PR is merged or closed on GitHub. The PR is the one whose head names the item and lies in this repository: feature/<n>-* or fix/<n>-* (scope=item),
#      release/<n>-* (scope=release); the base does not matter, a fork's PR with such a branch name is none of the item's. An open PR keeps the folder not-due, no PR no-pr, more than one ambiguous-pr, an
#      unreadable PR list unverifiable:pulls. An issue's state, a deleted WIP ref and a disposition line decide nothing.
#   2. no session works in the folder or below it, by the caller's session list (--sessions <file>): one absolute directory per line, from a
#      successful current read; an empty file is a list of no session. A session at or under the folder, under any spelling of it (device and
#      inode), reads active:session: a working directory that is a link to a place below the folder works in it. An omitted, unreadable or
#      malformed list, or a working directory that cannot be resolved (a link that leads nowhere), reads unverifiable:sessions.
# Nothing else is asked of a folder. No Git runs in a candidate (its commits, edits, stashes and refs travel with it into the Trash), no
# process is scanned, no lock searched, no owner, disposition or head read. The two facts and the moveability of the storage below decide.
#   N  A linked worktree, a standalone stash SHA and a clone whose Git data lies outside the folder (a gitfile or a link at .git, a link at one
#      of the seven positions inside .git, launcher storage behind a link) are kept with trash:not-movable-intact: a move cannot carry that data.
#      N1 (A108 addendum 10, amendment 1: unknown is not intact) Each lookup of that layout answers link, not a link (a present entry that is none, or an
#      absence that entry_state confirms) or unknown (every other outcome: a path that cannot be asked about, a directory that cannot be searched, one that
#      cannot be listed, a gitfile that cannot be read). A link and unknown give one verdict, kept trash:not-movable-intact, and nothing else (no unverifiable:
#      reason, no note, no incomplete). A false test or an empty glob is no answer: only not a link at every position lets a folder read as intact.
#      No Git directory is inventoried and nothing behind a link is read.
# Rules that stay, each stated once (A108 addenda 1 to 9, as Decision 143 keeps them):
#   I  Two paths are one directory when their device and inode are the same (-ef), never by spelling. One verdict per directory, the
#      strictest: no due line names a directory that a keep line of the same run names, the same spelling included, and two keeps of one
#      path text give one keep line, the later registration's.
#   R  A run reads one repository: the API (gh api repos/{owner}/{repo}) and the checkout's origin must name it. A run that cannot show it
#      reads nothing from gh (the state of gh being unavailable). The reads of the checkout run with every repository-local Git variable cleared.
#   G  A Pipeline log comment is one whose body matches the heading rule of pipeline-log-fields.sh. A registry line that sits in no recognised
#      comment of an issue that has no recognised log is an unread registry: the run is incomplete.
#   H  No due line names a directory (rule I) or a stash that an unread registry line names: a line that starts with `resource: ` in a
#      comment of the login that is no recognised log, in an issue on the command line, with exactly one non-empty path= word, and that no
#      accepted record accounts for (same path text, same item). The resource reads keep ... unverifiable:registry and the run is
#      incomplete. The pass runs over the due lines before rule O, so a held path says why.
#   M  A receipt (resource-removed: path=<p> head=<40-hex|unknown|none> [head-source=<registry|unknown|none>] moved=<UTC> trash=<dest>
#      identity=<dev>:<ino> [source=<s>]) or an old `path= head=` history line explains a MISSING path for the record of its own item and
#      exact path only. A folder that stands in its place again is judged again. Missing means a CONFIRMED absence (entry_state: no such file
#      or directory, or an ancestor that is no directory), for the path and for the physical source=: a lookup that fails (a link loop, a
#      parent that cannot be searched) is unknown, the receipt explains nothing and the record is kept unverifiable.
# Fail closed: a helper that validity, containment or a check outcome depends on returns a status; its failure rejects the record or keeps
# the resource, with a note or an `unverifiable:` reason, and the run ends result=incomplete.
# Containment: a clone or scratch path may not equal, contain or lie inside the checkout or any worktree; a worktree record must name a
# linked worktree that is neither the main one nor the current one. One trailing CR per log line is read away.
# Invariant E (every compared path is exact): the worktree list is read NUL-delimited with no text splitter, a path with a control
# character is not exact, every reader's status is read. This holds for paths from tool output, arguments, the session list and the
# environment: norm refuses a control character first, --scan values stay in an array (never joined or split), and the git dir is
# captured with a sentinel and checked.
# Rule F (A68 addendum 2, amendment 4): output lines are held in an array and printed at the end.
# Rule O: a run that ends result=incomplete prints no `due` line; each becomes keep ... reason=unverifiable:run.
set -uo pipefail
export LC_ALL=C
unset CDPATH

usage() { echo 'usage: role-resources.sh --session <current session id> [--sessions <file>] [--scan <dir>]... <issue>...'; }

# --session names the calling session. It is part of the interface and decides no verdict: the creator of a record is irrelevant.
session='' ; sessions_file='' ; sessions_given=0 ; scans=() ; issues=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --session) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; session="$2"; shift 2 ;;
    --sessions) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; sessions_file="$2"; sessions_given=1; shift 2 ;;
    --scan) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; scans+=("$2"); shift 2 ;;
    --help|-h) usage; exit 0 ;;
    -*) usage >&2; exit 2 ;;
    *[!0-9]*|'') usage >&2; exit 2 ;;
    *) issues="$issues $1"; shift ;;
  esac
done
[ -n "$session" ] && [ -n "$issues" ] || { usage >&2; exit 2; }

# The reporter's private scratch (lists, captures). It goes away on every exit. It lies in the temporary directory that TMPDIR names whenever
# that directory exists: a bare `mktemp -d` is not the same on every platform, and the report promises nothing is left there. A TMPDIR that
# does not exist falls back as before.
box="$(mktemp -d "${TMPDIR:-/tmp}/role-resources.XXXXXX" 2>/dev/null)" || box="$(mktemp -d)" || exit 1
trap 'rm -rf "$box"' EXIT

# Git runs only in the reporting checkout (rule R), and no repository-local variable of the caller's environment may redirect it to another
# repository. The fixed floor is lib/git-env.sh's: it is cleared first, before any git call, and git's own list (a newer git may name more) after.
# shellcheck source=lib/git-env.sh
if ! . "$(dirname "${BASH_SOURCE[0]}")/lib/git-env.sh" 2>/dev/null || [ -z "${GIT_LOCAL_ENV_FLOOR:-}" ]; then
  echo 'role-resources.sh: git environment library unavailable (lib/git-env.sh); restore the guardrails clone before retrying' >&2
  exit 1
fi
for n in $GIT_LOCAL_ENV_FLOOR; do unset "$n"; done
git_local_env_clear

# a $(...) capture strips trailing newlines, so a path is captured with a sentinel (invariant E)
top="$(git rev-parse --show-toplevel 2>/dev/null && printf x)" || { echo 'role-resources.sh: not inside a git checkout' >&2; exit 1; }
top="${top%x}"; top="${top%?}"
incomplete=0; out=()
note() { echo "role-resources.sh: $*" >&2; incomplete=1; }

norm() { # path -> canonical form; non-zero, no output, when an existing directory cannot be canonicalised
  local o
  ! has_ctl "$1" || return 1
  if [ -d "$1" ]; then
    o="$(cd -P "$1" 2>/dev/null && pwd && printf x)" || return 1  # sentinel keeps trailing newlines
    o="${o%x}"; o="${o%?}"
    ! has_ctl "$o" || return 1
    printf '%s' "$o"
  else printf '%s' "$1"; fi
}
kv() { # line key -> value of key=value
  printf ' %s\n' "$1" | sed -n "s/.* $2=\([^ ]*\).*/\1/p" | head -n 1
}
has_ctl() { case "$1" in *[[:cntrl:]]*) return 0 ;; esac; return 1; }  # control character: not an exact path
has_line() { grep -qxF -- "$2" "$1"; }
entry_state() { # absolute path -> prints present, absent or unknown: the state of the directory entry itself (A108 addendum 9 amendment 2, "Receipt lookup")
  # `[ -e ]` and `[ -L ]` are both false when the lookup itself FAILS (a link loop, a parent that cannot be searched, a name that is too long), so two failed tests are no proof of
  # absence (rule M). Absence is confirmed by the error the system gives for the path: no such file or directory (ENOENT), or an ancestor that is no directory (ENOTDIR). Any other
  # answer, and a path that cannot be asked about exactly (not absolute, a control character), is unknown. `cd -P` in a substitution only asks: it opens nothing and changes nothing here.
  local e
  case "$1" in /*) ;; *) echo unknown; return 0 ;; esac
  ! has_ctl "$1" || { echo unknown; return 0; }
  if [ -e "$1" ] || [ -L "$1" ]; then echo present; return 0; fi
  if e="$( { cd -P -- "$1"; } 2>&1 )"; then echo present; return 0; fi   # it appeared after the two tests: there is an entry
  case "$e" in
    *': No such file or directory'|*': Not a directory') echo absent ;;
    *) echo unknown ;;
  esac
}

! has_ctl "$top" || { echo 'role-resources.sh: checkout path cannot be canonicalised' >&2; exit 1; }
top_n="$(norm "$top")" || { echo 'role-resources.sh: checkout path cannot be canonicalised' >&2; exit 1; }
! has_ctl "$top_n" || { echo 'role-resources.sh: checkout path cannot be canonicalised' >&2; exit 1; }
have_gh=1; command -v gh >/dev/null 2>&1 || have_gh=0
# The repository of this checkout (rule R). A PR number names a pull request only inside one repository: the registry and the PR list must
# be this repository's.
origin="$(git -C "$top" remote get-url origin 2>/dev/null)"
repo_key() { # url -> host/owner/name in lower case for https://h/o/r, git://h/o/r, ssh://git@h/o/r and git@h:o/r (no trailing / or .git); else the url itself
  local u="${1%/}" k
  u="${u%.git}"; u="${u%/}"
  case "$u" in
    https://*/*/*|git://*/*/*) k="${u#*://}" ;;
    ssh://git@*/*/*) k="${u#ssh://git@}" ;;
    git@*:*/*) k="${u#git@}"; k="${k/://}" ;;
    *) printf '%s' "$1"; return 0 ;;
  esac
  printf '%s' "$k" | tr 'A-Z' 'a-z'
}
origin_key=''; [ -z "$origin" ] || origin_key="$(repo_key "$origin")"
printable() { printf '%s' "$1" | tr -c ' -~' '?'; }

# --- 1. records and receipts: only from "Pipeline log" comments ---------------------------------
: > "$box/res"; : > "$box/acc"; : > "$box/unreadH"   # acc: the records this run accepted (item and path text); unreadH: unread registry lines (rule H: issue, item, path)
log_failed=0
if [ "$have_gh" = 1 ]; then
  # Rule R, before any other gh read: the repository that the {owner}/{repo} calls resolve to is this checkout's origin.
  # A mismatch, an unreadable answer or a checkout with no origin is the state of gh being unavailable (a note, nothing read).
  api_url="$(gh api 'repos/{owner}/{repo}' --jq .clone_url 2>/dev/null)" || api_url=''
  if [ -z "$origin" ]; then
    note 'this checkout has no origin to compare with the hosting service; the hosting service is not read'; have_gh=0
  elif [ -z "$api_url" ] || has_ctl "$api_url"; then
    note 'the repository of the {owner}/{repo} calls is unreadable; the hosting service is not read'; have_gh=0
  elif [ "$(repo_key "$api_url")" != "$origin_key" ]; then
    note "the {owner}/{repo} calls name $(printable "$(repo_key "$api_url")") but this checkout's origin is $(printable "$origin_key"); the hosting service is not read"; have_gh=0
  fi
fi
if [ "$have_gh" = 0 ]; then
  note 'gh is unavailable; Pipeline logs unread'; log_failed=1
else
  login="$(gh api user --jq .login 2>/dev/null)" || login=''
  case "$login" in
    ''|*[!A-Za-z0-9-]*) note 'authenticated gh login unreadable or invalid; Pipeline logs unread'; log_failed=1; login='' ;;
  esac
fi
if [ "$have_gh" = 1 ] && [ -n "$login" ]; then
  # Rule G: a Pipeline log comment is one whose body matches the heading rule of pipeline-log-fields.sh (white space, # marks, "Pipeline log")
  heading_re='^\\s*#*\\s*Pipeline log'; registry_re='(^|\\n)(resource|resource-removed): '
  for n in $issues; do
    if ! gh api "repos/{owner}/{repo}/issues/$n/comments" --paginate \
        --jq ".[] | select(.user.login == \"$login\") | (.body // \"\") | select(test(\"$heading_re\"))" > "$box/log.$n" 2>/dev/null; then
      note "Pipeline log of #$n unreadable"; log_failed=1; continue
    fi
    # The comments of the login that are no recognised log and hold a registry line (rule H reads their resource: lines). With no recognised
    # log, such a line is an unread registry, not an empty one: the run is incomplete.
    if ! gh api "repos/{owner}/{repo}/issues/$n/comments" --paginate \
        --jq ".[] | select(.user.login == \"$login\") | (.body // \"\") | select(test(\"$heading_re\") | not) | select(test(\"$registry_re\"))" > "$box/unread.$n" 2>/dev/null; then
      note "Pipeline log of #$n unreadable"; log_failed=1; continue
    fi
    if [ ! -s "$box/log.$n" ] && [ -s "$box/unread.$n" ]; then note "registry lines of #$n are in no Pipeline log comment"; log_failed=1; continue; fi
    # Rule H: the unread record lines of this issue, one trailing CR per line read away; the path is the one path= word, the item the item= word
    # when it is # and digits, else this issue. A line with no readable path (not exactly one non-empty path= word without a control character) holds nothing.
    if ! awk -F'[ ]' -v iss="$n" '
        { sub(/\r$/, "") }
        index($0, "resource: ") != 1 { next }
        { np = 0; ni = 0; p = ""; it = ""
          for (i = 1; i <= NF; i++) {
            if (index($i, "path=") == 1) { np++; p = substr($i, 6) }
            if (index($i, "item=") == 1) { ni++; if (substr($i, 6) ~ /^#[0-9]+$/) it = substr($i, 6) }
          }
          if (np != 1 || p == "" || p ~ /[[:cntrl:]]/) next
          if (ni != 1 || it == "") it = "#" iss
          printf "%s\t%s\t%s\n", iss, it, p }' "$box/unread.$n" >> "$box/unreadH" 2>/dev/null; then
      note "Pipeline log of #$n unreadable"; log_failed=1; continue
    fi
    # one trailing CR per line (a log edited in the browser); a second CR or one inside a line stays an offence
    if awk '{ sub(/\r$/, ""); print }' "$box/log.$n" > "$box/log.$n.lf" 2>/dev/null; then
      mv "$box/log.$n.lf" "$box/log.$n"
    else
      note "Pipeline log of #$n unreadable"; log_failed=1; continue
    fi
    # grep status 1 is "no match"; 2 or more is an unreadable log. The receipts of an item are kept apart (rule M): a receipt explains a
    # missing path for the record of its own item only.
    for g in res removed; do
      case "$g" in res) k='resource: ' ;; *) k='resource-removed: ' ;; esac
      dst="$box/$g"; [ "$g" != removed ] || dst="$box/removed.$n"
      grep "^$k" "$box/log.$n" >> "$dst"
      if [ "$?" -ge 2 ]; then note "Pipeline log of #$n unreadable"; log_failed=1; break; fi
    done
  done
fi

# --- 2. PR state: the first due fact ------------------------------------------------------------
pulls_ok=0
if [ "$have_gh" = 1 ]; then
  # A PR owns an item only when its HEAD lies in the verified repository too: the list holds the PRs whose base is there, a fork's PR with the
  # item's branch name among them, and a head repository that is missing (a deleted fork) or another one names no PR of this repository.
  if gh api "repos/{owner}/{repo}/pulls?state=all&per_page=100" --paginate \
      --jq '.[] | select(.head.repo.full_name != null and .head.repo.full_name == .base.repo.full_name) | [.number, .state, (.merged_at != null), .head.ref, .base.ref] | @tsv' > "$box/prs" 2>/dev/null; then
    pulls_ok=1
  else
    note 'pull request list unreadable'
  fi
fi
pr_of() { # scope item -> "<number of head refs> <state>": the head refs of the PRs that name the item (feature|fix/<n>-*, release/<n>-* for scope=release) and the state of their PRs
  # One head ref is one owning PR, however often it was opened: open when any PR of it is open, closed when every one is closed. More than one head ref is an association that is not one PR.
  local re
  if [ "$1" = release ]; then re="^release/$2-"; else re="^(feature|fix)/$2-"; fi
  awk -F'\t' -v re="$re" '
    $4 ~ re { if (!($4 in h)) { h[$4] = 1; n++ }
              if ($2 == "open") o = 1; else if ($2 != "closed") u = 1 }
    END { print n + 0, (o ? "open" : (u ? "other" : "closed")) }' "$box/prs"
}

# --- 3. the session list: the second due fact ---------------------------------------------------
# One absolute directory per line, from a successful current read; an empty file is a list of no session. The bytes are proved before any
# shell conversion can drop one (a NUL), and a list that is omitted, unreadable or malformed is no list: session use is then unknown.
session_phys() { # absolute path -> its physical path, every link followed; the tail that does not exist (a confirmed absence) is kept as written; non-zero when a link leads nowhere or a lookup fails
  local d="$1" t="" b r
  while [ "${#d}" -gt 1 ] && [ "${d%/}" != "$d" ]; do d="${d%/}"; done
  while [ ! -d "$d" ]; do
    [ "$(entry_state "$d")" = absent ] || return 1
    b="${d##*/}"; case "$b" in ''|.|..) return 1 ;; esac
    t="/$b$t"; d="${d%/*}"; [ -n "$d" ] || d=/
  done
  r="$(norm "$d" && printf x)" || return 1
  r="${r%x}"; [ "$r" != / ] || r=''
  printf '%s' "$r$t"; [ -n "$r$t" ] || printf /
}
sess_ok=0; sess_why=''; : > "$box/sessions"
if [ "$sessions_given" = 0 ]; then sess_why='no --sessions file was given'
elif [ ! -f "$sessions_file" ] || ! cat "$sessions_file" > "$box/sessions.raw" 2>/dev/null; then sess_why='the file cannot be read'
elif ! tr -d '\000' < "$box/sessions.raw" | cmp -s - "$box/sessions.raw"; then sess_why='a line holds a NUL byte'
else
  grep -q '[[:cntrl:]]' "$box/sessions.raw"
  case $? in
    1) sess_ok=1 ;;
    0) sess_why='a line holds a control character' ;;
    *) sess_why='the file cannot be checked' ;;
  esac
  if [ "$sess_ok" = 1 ]; then
    while IFS= read -r l || [ -n "$l" ]; do
      case "$l" in
        # a session enters a folder through any spelling of its working directory, a link to a descendant included: both the line and the physical path
        # of that directory (every link followed) are kept, and session_in reads each. A directory that cannot be resolved leaves session use unknown.
        /*) if r="$(session_phys "$l" && printf x)"; then r="${r%x}"; printf '%s\n%s\n' "$l" "$r" >> "$box/sessions"
            else sess_ok=0; sess_why='a working directory cannot be resolved'; break; fi ;;
        *) sess_ok=0; sess_why='a line is no absolute path'; break ;;
      esac
    done < "$box/sessions.raw"
  fi
fi
[ "$sess_ok" = 1 ] || { : > "$box/sessions"; echo "role-resources.sh: session list unavailable ($sess_why); session use is unknown (unverifiable:sessions)" >&2; }
under() { # path root [strict] -> 0 when path is root or lies under it, by device and inode (rule I); strict: not root itself
  local d="$1"
  if [ "${3:-}" = strict ]; then [ "$d" != / ] || return 1; d="${d%/*}"; fi
  while :; do
    [ -n "$d" ] || d=/
    [ "$d" -ef "$2" ] && return 0
    [ "$d" != / ] || return 1
    d="${d%/*}"
  done
}
session_in() { # path canonical-path -> 0 when a session of the list works at or under the folder: by spelling, then by device and inode of the working directory's own parents and of its physical path (aliases, links to a descendant, letter case)
  local p="$1" q="$2" c
  while IFS= read -r c; do
    case "$c" in "$p"|"$p"/*|"$q"|"$q"/*) return 0 ;; esac
    ! under "$c" "$p" || return 0
  done < "$box/sessions"
  return 1
}
words_bad() { # body allowed-keys -> prints the first offence, nothing when the body is valid
  # printable ASCII; single-space separated key=value words; known keys, each once, none empty
  printf '%s\n' "$1" | awk -v allowed=" $2 " '
    { if ($0 ~ /[^ -~]/) { print "characters"; exit }
      if ($0 == "" || $0 ~ /^ / || $0 ~ / $/ || $0 ~ /  /) { print "spacing"; exit }
      n = split($0, w, / /)
      for (i = 1; i <= n; i++) {
        e = index(w[i], "=")
        if (e < 2) { print "word " w[i]; exit }
        k = substr(w[i], 1, e - 1)
        if (index(allowed, " " k " ") == 0) { print "key " k; exit }
        if (e == length(w[i])) { print k; exit }
        if (k in seen) { print "repeated " k; exit }
        seen[k] = 1
      } }'
}

# --- 3b. worktree list, read once: protected set P, main worktree, linked worktrees ----------
# P holds every canonical worktree entry plus the canonical checkout top. The main worktree
# is the first entry (not necessarily the checkout top). wts_n: linked worktrees, neither main nor top.
wt_ok=0; : > "$box/wts"; : > "$box/wts_n"; : > "$box/P"; main_n=''
if git -C "$top" worktree list --porcelain -z > "$box/wl" 2>/dev/null; then
  wt_ok=1
  while IFS= read -r -d '' f; do
    case "$f" in 'worktree '*) w="${f#worktree }" ;; *) continue ;; esac
    if has_ctl "$w"; then wt_ok=0; continue; fi
    if n="$(norm "$w")" && [ -n "$n" ] && ! has_ctl "$n"; then
      printf '%s\n' "$w" >> "$box/wts"
      [ -n "$main_n" ] || main_n="$n"
      printf '%s\n' "$n" >> "$box/P"
      { [ "$n" = "$main_n" ] || [ "$n" = "$top_n" ]; } || printf '%s\n' "$n" >> "$box/wts_n"
    else wt_ok=0; fi
  done < "$box/wl"
  [ -n "$main_n" ] || wt_ok=0
  printf '%s\n' "$top_n" >> "$box/P"
fi
[ "$wt_ok" = 1 ] || note 'git worktree list (needs git 2.36 for -z) failed or unusable; clone, scratch and worktree records rejected'

# --- 3c. record validation ---------------------------------------------------------------------
canon_dir() { local c; c="$(norm "$1")" || return 1; ! has_ctl "$c" || return 1; while [ "${#c}" -gt 1 ] && [ "${c%/}" != "$c" ]; do c="${c%/}"; done; printf '%s' "$c"; }
home_n=''; home_ok=0
case "${HOME:-}" in /*) [ -d "$HOME" ] && home_n="$(canon_dir "$HOME")" && [ -n "$home_n" ] && home_ok=1 ;; esac
[ "$home_ok" = 1 ] || note 'home directory (HOME) unset, relative or not canonicalisable; clone, scratch and worktree records rejected'
: > "$box/roots"
if r="$(canon_dir "${TMPDIR:-/tmp}")"; then printf '%s\n' "$r" >> "$box/roots"
else note 'temporary directory cannot be canonicalised; dropped as a root'; fi
for s in ${scans[@]+"${scans[@]}"}; do
  [ -n "$s" ] && [ -d "$s" ] || continue
  if r="$(canon_dir "$s")"; then printf '%s\n' "$r" >> "$box/roots"
  else note "--scan directory cannot be canonicalised; dropped as a root: $(printf '%s' "$s" | tr -c ' -~' '?')"; fi
done
dec() { local s="${1//\\/\\\\}"; printf '%b' "${s//%/\\x}"; }   # a percent-encoded log field -> its bytes
receipt_for() { # item path -> 0 when a resource-removed: line in a comment of that item names exactly this path and is a receipt or history (rule M)
  # Today's receipt carries every field of its grammar (head: a full commit, unknown or none; head-source: registry, unknown or none, absent in the older form; moved: UTC RFC 3339;
  # trash: an encoded ABSOLUTE destination, never a relative or a bare name; identity: device:inode; an optional source that must be gone too). An old line (old: `path= head=` and
  # anything after, no moved=, trash= or identity=) is history. Either one only EXPLAINS A PATH THAT IS NOT THERE, for the record of its own item and exact path: the caller
  # asks whether the path is gone (check_resource, path_ok) and a folder that stands there again is judged again, whichever line names it. Neither
  # ever makes anything due. A line that fails its grammar explains nothing, so a record whose path is gone stays unresolved (unverifiable:). "Gone" is a CONFIRMED
  # absence (entry_state), for the path (the callers) and for the named physical source (here): a lookup that fails explains nothing either.
  local f="$box/removed.$1" l w s h t
  local trash_re='^/([A-Za-z0-9._+@/-]|%[0-9A-Fa-f]{2})+$'   # an encoded absolute destination: the registry's path alphabet and percent escapes
  [ -s "$f" ] || return 1
  while IFS= read -r l; do
    case "$l" in "resource-removed: path=$2 head="*) ;; *) continue ;; esac
    case "$l" in
      *' moved='*|*' trash='*|*' identity='*)
        w="$(words_bad "${l#resource-removed: }" 'path head head-source moved trash identity source')" || continue
        [ -z "$w" ] || continue
        h="$(kv "$l" head)"
        [ "$h" = none ] || [ "$h" = unknown ] || [[ "$h" =~ ^[0-9a-f]{40}$ ]] || continue
        h="$(kv "$l" head-source)"
        case "$h" in ''|registry|unknown|none) ;; *) continue ;; esac
        [[ "$(kv "$l" moved)" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]] || continue
        t="$(kv "$l" trash)"
        [[ "$t" =~ $trash_re ]] || continue
        [[ "$(kv "$l" identity)" =~ ^[0-9]+:[0-9]+$ ]] || continue
        s="$(kv "$l" source)"
        if [ -n "$s" ]; then
          # the physical source must be gone too, and only a confirmed absence says so (entry_state): a failed lookup, a relative or a control-character path (a decoded
          # trailing line feed is kept by the sentinel) is no evidence, so the line explains nothing
          case "$s" in *%00*) continue ;; esac
          s="$(dec "$s" && printf x)"; s="${s%x}"
          [ "$(entry_state "$s")" = absent ] || continue
        fi
        return 0 ;;
      *) return 0 ;;
    esac
  done < "$f"
  return 1
}
rec_item=''
canon_path=''
path_ok() { # kind path -> 0 when the path may name a resource of that kind; sets canon_path
  local kind="$1" p="$2" c r q
  canon_path="$p"
  if [ "$kind" = stash ]; then
    case "$p" in *[!0-9a-f]*) return 1 ;; esac
    [ "${#p}" = 40 ]; return
  fi
  case "$p" in /*) ;; *) return 1 ;; esac
  case "$p" in *[!A-Za-z0-9._/+@-]*|*/|*//*|*/./*|*/.|*/../*|*/..) return 1 ;; esac
  c="$(norm "$p")" || return 1
  canon_path="$c"
  ! has_ctl "$c" || return 1
  [ "$c" != / ] || return 1
  [ "$home_ok" = 1 ] && [ "$wt_ok" = 1 ] || return 1
  ! under "$home_n" "$c" || return 1   # rule I: equal, contains and inside are judged by device and inode, never by spelling
  if [ "$kind" = worktree ]; then
    # A worktree that git no longer lists was removed. Only a receipt of its own item for it keeps the record valid, and
    # check_resource then hides it. Without that line the record stays invalid and the run incomplete (fail-closed; A108 M5).
    grep -qxF -- "$c" "$box/wts_n" || { [ "$(entry_state "$p")" = absent ] && receipt_for "$rec_item" "$p"; } || return 1
    while IFS= read -r q; do
      [ "$q" != "$c" ] || continue
      ! under "$q" "$c" && ! under "$c" "$q" || return 1
    done < "$box/P"
    return 0
  fi
  while IFS= read -r q; do
    [ "$kind" = clone ] && [ "$c" -ef "$top" ] && [ "$q" -ef "$top" ] && continue   # the checkout this run is in: a self record (A108 D1)
    ! under "$c" "$q" && ! under "$q" "$c" || return 1
  done < "$box/P"
  while IFS= read -r r; do
    [ -n "$r" ] && [ "$r" != / ] && under "$c" "$r" strict && return 0
  done < "$box/roots"
  return 1
}
bad_field=''
validate_record() { # line -> 0 when valid; else sets bad_field
  local line="$1" f v
  bad_field="$(words_bad "${line#resource: }" 'kind path session agent item scope base head created')" || { bad_field=checker; return 1; }
  [ -z "$bad_field" ] || return 1
  for f in kind path session item scope; do
    [ -n "$(kv "$line" "$f")" ] || { bad_field="missing $f"; return 1; }
  done
  case "$(kv "$line" kind)" in clone|worktree|scratch|stash) ;; *) bad_field=kind; return 1 ;; esac
  case "$(kv "$line" scope)" in item|release) ;; *) bad_field=scope; return 1 ;; esac
  v="$(kv "$line" agent)"
  case "$v" in *[!A-Za-z0-9._-]*) bad_field=agent; return 1 ;; esac
  v="$(kv "$line" item)"
  case "$v" in "#"[1-9]*) ;; *) bad_field=item; return 1 ;; esac
  case "${v#\#}" in *[!0-9]*) bad_field=item; return 1 ;; esac
  rec_item="${v#\#}"
  path_ok "$(kv "$line" kind)" "$(kv "$line" path)" || { bad_field=path; return 1; }
  return 0
}

# --- 4. per recorded resource ---------------------------------------------------------------
: > "$box/seen"; : > "$box/verd"   # verd: one line per due or keep verdict, "<verdict> <path as recorded>", tab separated
held_by_keep() { # path as recorded -> 0 when a keep verdict of this run names the same directory (device and inode) or the same stash (rule I)
  # Compared in shell, not in awk: an awk -v value has its backslash escapes processed, and invariant E wants the path exact.
  local v c
  while IFS=$'\t' read -r v c; do
    [ "$v" = keep ] || continue
    [ "$c" = "$1" ] || [ "$c" -ef "$1" ] && return 0
  done < "$box/verd"
  return 1
}
# The layout lookups of rule N, each answering by rule N1 (unknown is not intact): link_or_unknown for an entry, unlistable for a directory that is read, the status of head for a gitfile.
link_or_unknown() { # absolute path -> 0 when a link stands there or the lookup cannot answer; 1 only when the entry is a confirmed non-link (rule N1: unknown is not intact)
  # The one lookup of every position of the layout below. `[ -L ]` is false for a link whose parent cannot be searched (lstat fails) just as for a file, and `[ -e ]` is false for both a missing
  # entry and an unsearchable parent, so a false test is no answer. A link is seen by lstat. A non-link is present (stat answers, so lstat did too) or an absence entry_state confirms (no such
  # file or directory, or an ancestor that is no directory). Everything else is unknown, and so is an entry that appears between the tests. Nothing behind a link is read.
  [ -L "$1" ] && return 0
  [ -e "$1" ] && return 1
  [ "$(entry_state "$1")" = absent ] && return 1
  return 0
}
unlistable() { # directory -> 0 when it cannot be listed, by the exit status of its own listing: an empty glob over a directory that cannot be read is the same as one over an empty directory (rule N1)
  ls -A -- "$1" >/dev/null 2>&1 && return 1
  return 0
}
# The reporter's only globs. A bash that inherits `noglob` (SHELLOPTS=noglob in the environment of a caller) leaves a glob as its own pattern, which names an entry that is not there, so nothing would be
# visited (Review round 19, rule N1). Each expansion therefore runs with globbing on, and the option is put back as it was at once: the programs started by the reporter keep the environment they were given.
list_entries() { # directory -> ENTRIES: what a glob names in it (every entry, a dot entry, a ..entry); an unmatched pattern stays as written, and is asked about like any path
  local d="$1" nf=0; case $- in *f*) nf=1 ;; esac
  set +f
  ENTRIES=("$d"/* "$d"/.[!.]* "$d"/..?*)
  [ "$nf" = 0 ] || set -f
}
list_subdirs() { # directory -> ENTRIES: its subdirectories, each with a trailing slash; an unmatched pattern stays as written
  local d="$1" nf=0; case $- in *f*) nf=1 ;; esac
  set +f
  ENTRIES=("$d"/*/)
  [ "$nf" = 0 ] || set -f
}
# Where the Git data of a clone lies, from the filesystem alone (rule N): what an intact move of the folder would leave behind.
launcher_linked() { # git-dir -> 0 when a link stands at one of the four positions of the launcher's storage (<git dir>/sdg-runs, an <issue>, a <run>, a clone), or one cannot be told (A108 addendum 9 amendment 2, "Launcher storage"; rule N1)
  # The launcher makes <git dir>/sdg-runs/<issue>/<run>/clone with `mkdir -p`, which follows a link at each position, so a role clone can lie in storage OUTSIDE the holder, and a move of the
  # holder would carry the link only. Nothing behind a link is read. A directory is listed only after its own listing has succeeded; a glob that matched nothing names no entry, so the
  # pattern itself is asked about like any path (an absence entry_state confirms) and is skipped.
  local r="$1/sdg-runs" i u
  link_or_unknown "$r" && return 0
  [ -d "$r" ] || return 1
  unlistable "$r" && return 0
  list_entries "$r"
  for i in "${ENTRIES[@]}"; do
    link_or_unknown "$i" && return 0
    [ -d "$i" ] || continue
    unlistable "$i" && return 0
    list_entries "$i"
    for u in "${ENTRIES[@]}"; do
      link_or_unknown "$u" && return 0
      [ -d "$u" ] || continue
      link_or_unknown "$u/clone" && return 0
    done
  done
  return 1
}
outside_layout() { # folder -> 0 when the folder's Git data lies (in part) outside it, or cannot be told: a gitfile or a link at .git, a link inside .git, or launcher storage behind a link (rule N, N1)
  local g="$1/.git" f l
  link_or_unknown "$g" && return 0
  if [ -f "$g" ]; then
    l="$(head -n 1 -- "$g" 2>/dev/null)" || return 0   # the status of head separates a read from a failure to read (the status of `read` cannot: a last line without a newline is also non-zero)
    case "$l" in 'gitdir: '*) return 0 ;; esac
    return 1
  fi
  [ -d "$g" ] || return 1
  for f in objects refs HEAD config index packed-refs logs; do link_or_unknown "$g/$f" && return 0; done
  launcher_linked "$g" && return 0
  return 1
}
check_resource() { # one resource: line
  local line="$1" kind path item scope reasons="" pr
  kind="$(kv "$line" kind)"; path="$(kv "$line" path)"
  item="$(kv "$line" item)"; item="${item#\#}"; scope="$(kv "$line" scope)"
  if ! validate_record "$line"; then
    note "resource record rejected (invalid $bad_field): $(printf '%s' "$line" | tr -c ' -~' '?')"
    return 0
  fi
  printf '%s\n' "$canon_path" >> "$box/seen"
  printf '#%s\t%s\n' "$item" "$path" >> "$box/acc"   # an accepted record (rule H): its item and its path as the record spells it
  # rule M: a receipt (or an old history line) of this item for this exact path explains a path that is not there, and nothing else. A folder that
  # stands there again is judged again, whichever kind of line names it: the record is checked, and a keep of another item for it still stands.
  if receipt_for "$item" "$path"; then
    case "$kind" in
      stash) if git -C "$top" stash list --format=%H > "$box/stashes" 2>/dev/null && ! has_line "$box/stashes" "$path"; then return 0; fi ;;
      *) if [ "$(entry_state "$path")" = absent ]; then return 0; fi ;;   # a lookup that fails is no absence: the record is judged below and ends unverifiable
    esac
  fi
  # the clone this run is in: kept, said so, before any due event (A108 D1); the orchestrator cannot remove it
  if [ "$kind" = clone ] && [ "$canon_path" -ef "$top" ]; then   # the same directory by device and inode, in whatever letter case it is spelled (rule I)
    out+=("keep $path item=#$item reason=self"); printf 'keep\t%s\n' "$path" >> "$box/verd"; return 0
  fi
  add() { reasons="${reasons:+$reasons,}$1"; case "$1" in unverifiable*) incomplete=1 ;; esac; }

  # the first due fact: the owning PR is merged or closed
  if [ "$pulls_ok" = 0 ]; then
    add unverifiable:pulls
  elif pr="$(pr_of "$scope" "$item")"; then
    case "${pr%% *}" in
      0) add no-pr ;;
      1) case "${pr#* }" in closed) ;; open) add not-due ;; *) add unverifiable:pulls ;; esac ;;
      *) add ambiguous-pr ;;
    esac
  else add unverifiable:pulls; fi

  case "$kind" in
    stash)
      # a standalone stash SHA has no intact folder to move (rule N): kept whatever else holds
      if ! git -C "$top" stash list --format=%H > "$box/stashes" 2>/dev/null; then add unverifiable:stash
      elif ! has_line "$box/stashes" "$path"; then add unverifiable:missing; fi
      add trash:not-movable-intact ;;
    *)
      if [ ! -d "$path" ]; then add unverifiable:missing
      else
        # the second due fact: no session works in the folder or below it
        if [ "$sess_ok" = 0 ]; then add unverifiable:sessions; elif session_in "$path" "$canon_path"; then add active:session; fi
        # rule N: a linked worktree's index, HEAD and administrative data lie in the shared repository, outside its folder; a clone whose Git data lies outside likewise
        if [ "$kind" = worktree ] || { [ "$kind" = clone ] && outside_layout "$canon_path"; }; then add trash:not-movable-intact; fi
      fi ;;
  esac
  if [ -z "$reasons" ]; then out+=("due $path item=#$item"); printf 'due\t%s\n' "$path" >> "$box/verd"
  else out+=("keep $path item=#$item reason=$reasons"); printf 'keep\t%s\n' "$path" >> "$box/verd"; fi
}
while IFS= read -r l; do check_resource "$l"; done < "$box/res"

# --- 5. unrecorded: worktrees of this checkout, clones and other directories under --scan ------
# Each is reported with one evidence line (A108 D5): its kind, its group and the session fact. Evidence is advice, never a removal reason: it never
# ends the run incomplete, and no Git fact of the folder is part of it.
group_of() { # path -> its base name without the last - or . separated token; the whole name when no token is left
  local b="${1##*/}" g
  g="${b%[-.]*}"
  if [ -n "$g" ]; then printf '%s' "$g"; else printf '%s' "$b"; fi
}
seen_dir() { # path -> 0 when a recorded or an already listed path is the same directory (device and inode, rule I)
  local s
  while IFS= read -r s; do
    [ "$1" = "$s" ] || [ "$1" -ef "$s" ] && return 0
  done < "$box/seen"
  return 1
}
cfg_get() { # config-file key -> the value of one key, read as data in this checkout: that file only, no include, no repository, no program
  local v
  v="$(git -C "$top" config --file "$1" --no-includes --get "$2" 2>/dev/null && printf x)" || return 1   # sentinel: invariant E
  v="${v%x}"; v="${v%?}"
  ! has_ctl "$v" || return 1
  printf '%s' "$v"
}
scan_kind() { # dir -> clone (a plain clone of this checkout's repository), other (another project's clone) or directory (no plain clone)
  # Position and file type decide, no git runs in or at the directory and no repository is discovered from it: a `.git` at the scan root
  # or above it is never read for its children.
  local g="$1/.git" u
  [ -d "$g" ] && [ ! -L "$g" ] || { echo directory; return 0; }
  if [ -f "$g/config" ] && [ ! -L "$g/config" ] && [ -f "$g/HEAD" ] && [ ! -L "$g/HEAD" ]; then
    u="$(cfg_get "$g/config" remote.origin.url)" || u=''
    if [ -n "$u" ] && [ -n "$origin_key" ] && [ "$(repo_key "$u")" = "$origin_key" ]; then echo clone; else echo other; fi
  else echo directory; fi
}
report_unrecorded() { # path kind(worktree|clone|directory)
  has_ctl "$1" && { note "unrecorded path with a control character: $(printf '%s' "$1" | tr -c ' -~' '?')"; return 0; }
  local n reasons=none
  n="$(norm "$1")" || n="$1"
  [ "$n" = "$top_n" ] || [ "$n" -ef "$top" ] && return 0
  seen_dir "$n" && return 0
  printf '%s\n' "$n" >> "$box/seen"
  out+=("unrecorded $1")
  if [ "$sess_ok" = 0 ]; then reasons=unverifiable:sessions; elif session_in "$1" "$n"; then reasons=active:session; fi
  out+=("evidence $1 kind=$2 group=$(group_of "$1") reasons=$reasons")
}
if [ "$log_failed" = 0 ]; then
  if [ "$wt_ok" = 1 ]; then
    while IFS= read -r w; do report_unrecorded "$w" worktree; done < "$box/wts"
  fi
  for s in ${scans[@]+"${scans[@]}"}; do
    [ -n "$s" ] && [ -d "$s" ] || continue
    list_subdirs "$s"
    for sub in "${ENTRIES[@]}"; do
      sub="${sub%/}"; [ -d "$sub" ] || continue
      k="$(scan_kind "$sub")"
      if has_ctl "$sub"; then   # not an exact path: dropped; only a clone of this repository ends the run incomplete, as before
        if [ "$k" = clone ]; then report_unrecorded "$sub" clone
        else echo "role-resources.sh: unrecorded directory with a control character: $(printf '%s' "$sub" | tr -c ' -~' '?')" >&2; fi
      else
        case "$k" in
          clone) report_unrecorded "$sub" clone ;;
          other) ;;   # another project's checkout stays unlisted
          *) report_unrecorded "$sub" directory ;;
        esac
      fi
    done
  done
fi

# Rule H, a pass of its own over the due lines and before rule O below, so that the incomplete run that a hold ends is in place when the first
# due line is judged and a held path says why (unverifiable:registry, not unverifiable:run). An unread registry line (a resource: line of the login
# in a comment that is no recognised log, with a readable path) that no accepted record accounts for (same item, same path text) holds the due
# resource whose path is the same directory (device and inode, an absolute path only) or the same stash SHA. Containment is not compared.
registry_names() { # due-path line-path -> 0 when both name one directory by device and inode, or one stash by its SHA
  case "$1" in
    /*) [ "$1" = "$2" ] || { case "$2" in /*) [ "$1" -ef "$2" ] ;; *) false ;; esac; } ;;
    *) [ "$1" = "$2" ] ;;
  esac
}
if [ -s "$box/unreadH" ]; then
  i=0
  while [ "$i" -lt "${#out[@]}" ]; do
    l="${out[$i]}"
    case "$l" in
      'due '*)
        sp="${l#due }"; sp="${sp%% item=#*}"
        if ! held_by_keep "$sp"; then   # a due line that rule I suppresses is no due line: one verdict per directory
          while IFS=$'\t' read -r ui uit up; do
            registry_names "$sp" "$up" || continue
            ! grep -qxF -- "$uit"$'\t'"$up" "$box/acc" || continue   # accounted for: a quotation of an accepted record changes nothing
            out[i]="keep ${l#due } reason=unverifiable:registry"; printf 'keep\t%s\n' "$sp" >> "$box/verd"
            note "a registry line of #$ui names $(printable "$up"), which no accepted record of $(printable "$uit") accounts for: it is in no Pipeline log comment, so $(printable "$sp") is kept; move the record into a Pipeline log comment"
            break
          done < "$box/unreadH"
        fi ;;
      'keep '*reason=*trash:not-movable-intact*)   # a path that only its layout keeps (a standalone stash, a linked worktree) is held by an unread line too
        case "$l" in *unverifiable:registry*) ;; *)
          sp="${l#keep }"; sp="${sp%% item=#*}"
          while IFS=$'\t' read -r ui uit up; do
            registry_names "$sp" "$up" || continue
            ! grep -qxF -- "$uit"$'\t'"$up" "$box/acc" || continue
            out[i]="$l,unverifiable:registry"
            note "a registry line of #$ui names $(printable "$up"), which no accepted record of $(printable "$uit") accounts for: it is in no Pipeline log comment, so $(printable "$sp") is kept; move the record into a Pipeline log comment"
            break
          done < "$box/unreadH" ;;
        esac ;;
    esac
    i=$((i + 1))
  done
fi

later_keep() { # index path -> 0 when a later line of the report is a keep of that exact path text
  local j="$1" n="${#out[@]}"
  while [ $((++j)) -lt "$n" ]; do
    case "${out[$j]}" in "keep $2 item=#"*) return 0 ;; esac
  done
  return 1
}
i=0
while [ "$i" -lt "${#out[@]}" ]; do
  l="${out[$i]}"; i=$((i + 1))
  case "$l" in
    'due '*)
      if [ "$incomplete" = 1 ]; then echo "keep ${l#due } reason=unverifiable:run"; continue; fi
      # Rule I, one verdict per resource, the strictest: when any record of this run keeps a directory, no due line is printed for it,
      # whatever the spelling (a link, another letter case) and the same spelling included. A reader that matches the printed paths
      # then never sees a due line next to a keep line of the same directory. A stash is the same stash by its SHA.
      sp="${l#due }"; sp="${sp%% item=#*}"
      held_by_keep "$sp" || echo "$l" ;;
    'keep '*)
      # Two registrations of one path text that both keep it give one keep line, the later registration's (the follow-on item's): the folder is held either way.
      sp="${l#keep }"; sp="${sp%% item=#*}"
      later_keep "$((i - 1))" "$sp" || echo "$l" ;;
    *) echo "$l" ;;
  esac
done
if [ "$incomplete" = 1 ]; then echo 'result=incomplete'; else echo 'result=complete'; fi
exit 0

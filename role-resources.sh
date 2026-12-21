#!/usr/bin/env bash
# On-request, advisory report on temporary role resources (clone, worktree,
# scratch directory, stash): A68 / #726, #787. Read-only: gh GETs, git reads, lsof.
# No fetch, no ref update, no index refresh, no removal, no log write. Moving a `due` folder to the Trash is the cleanup session's, not
# this report's (skills/role-contracts, Temporary role resources).
# A108 / #1065: check 6's owner clause does not apply to a resource whose item's PR is merged into main
# (scope=release: whose release PR is) or whose path a valid resource-disposition covers (its decision a URL of the
# form https://<dotted host>[:<port>]/<path>, never a placeholder); no other check is lifted.
# A clone record of the checkout the reporter runs in is kept with reason=self, not rejected. Check 3 also counts the
# tip of a merged PR's refs/pull/<n>/head. The lock check skips <git dir>/sdg-runs and codex-role-tmp, except that a clone
# the launcher made at <git dir>/sdg-runs/<issue>/<run>/clone is read as part of the clone that holds it (A108 addendum 2):
# role-clone:dirty, role-clone:local-commits, role-clone:stash, role-clone:lock, role-clone:unread, or unverifiable:role-clone.
# Extra output, never `due`: an `evidence` line after each unrecorded path, an `at-stake` and a `suggest` line after each
# closed-unmerged keep. One helper (git_evidence) serves recorded resources, unrecorded paths and the at-stake line.
# A108 addendum 9 (Decision 131), the design of this report. Git judges a folder IN that folder, under its own settings and the account's:
#   E  Every Git read of a candidate (a clone, a role clone, a linked worktree) is run with the candidate's physical folder as the working
#      directory (gx), never through a --git-dir, a --work-tree, a GIT_DIR, a copy of its configuration or a view. The call of the verdict is
#      `git status --porcelain=v1 -z` with no override: the clone's own configuration, the account's global and system files and the command
#      line decide what is ignored, converted or sparse, as they do for the owner. Only exit 0 with an empty, captured standard output
#      passes; any other end is unverifiable:git (with unverifiable:status naming the read). A folder is read only when its layout is what git clone makes (layout_ok) and git
#      finds its work tree and git directory exactly there (root_ok): no discovery from a parent, no fabricated clean result. GIT_OPTIONAL_LOCKS
#      is 0 and GIT_NO_LAZY_FETCH is 1 for every call; a git that cannot suppress lazy fetches holds a repository that could fetch (the question
#      is asked without GIT_CONFIG, which redirects `git config` alone). Nothing fetches, writes a ref or refreshes an index. Git helpers that a
#      configuration names run with the cleanup account's own access: Decision 135, option A (managed clones and operator-trusted inventory roots
#      only: path_ok and the scan roots are that scope). The folder is verified once, as a physical path; every call then enters that path and proves
#      it is that path (a scan alias is resolved once, a link that replaced a folder ends the call before git runs; A108 addendum 9 amendment 2).
#   P  Preservation is per entry: the actual history of HEAD (a detached HEAD included), of every counted ref and of EVERY stash entry
#      (stash list --format=%H, and refs/stash when it stands) must be reachable from a tip that the remote advertises (rule R), proved by
#      Git in the folder. A disposition, a tracking ref or an equivalent squash tree is no proof. Ancestry commands read no replacement
#      object, and a repository with a graft file is held.
#   N  A linked worktree, a standalone stash SHA and another layout whose Git data lies outside the folder are kept with
#      trash:not-movable-intact, beside every Git and lifecycle reason that also applies: a move of the folder cannot carry that data. A link at
#      <git dir>/sdg-runs, at an <issue>, at a <run> or at a clone leaves launcher Git data outside the folder: nothing behind it is read, the holder is kept.
#   M  A receipt (resource-removed: path=<p> head=<sha|none> moved=<UTC> trash=<dest> identity=<dev>:<ino> [source=<s>]) or an old
#      `path= head=` history line explains a MISSING path for the record of its own item and exact path only. A folder that stands in
#      its place again is judged again. Missing means a CONFIRMED absence (entry_state: no such file or directory, or an ancestor that is no
#      directory), for the path and for the physical source=: a lookup that fails (a link loop, a parent that cannot be searched) is unknown, the
#      receipt explains nothing and the record is kept unverifiable.
# Rules that stay, each stated once (A108 addenda 3 to 5, 8 and 9):
#   C  Check 3 counts HEAD and every ref of a clone except refs/stash, refs/remotes/origin/* and a tag that origin has with the same
#      object; a role clone is counted the same way and its roots are proved by the holder (the holder's verified advertisement, Git in
#      the holder; no store is combined, no object copied, no alternate added). A linked worktree counts HEAD and refs/heads/* (P3).
#   I  Two paths are one directory when their device and inode are the same (-ef), never by spelling. One verdict per directory,
#      the strictest: no due line names a directory that a keep line of the same run names, the same spelling included.
#   R  A run reads one repository: the API (gh api repos/{owner}/{repo}), the checkout's origin and each clone's effective fetch origin must
#      name it. ls-remote runs once, in this checkout, and a candidate's remote starts no transport. A run that cannot show it reads
#      nothing from gh (the state of gh being unavailable).
#   G  A Pipeline log comment is one whose body matches the heading rule of pipeline-log-fields.sh. A registry line that sits in no
#      recognised comment of an issue that has no recognised log is an unread registry: the run is incomplete.
#   L  A resource reads due only when every direct entry of the git directory that its move carries (a clone's .git, a role clone's
#      .git, a linked worktree's private directory) is on the list for its kind (gd_listed). modules and worktrees (a worktree's refs)
#      count when empty. Any other entry is kept: modules with an entry unread:submodule, worktrees with an entry unread:worktree,
#      anything else unread:git-dir (role-clone:unread on the holder), a directory that cannot be listed unverifiable:git. An unfinished
#      operation (rebase-merge, MERGE_HEAD, ...) is on no list. A populated submodule (an index entry of mode 160000 whose path holds a
#      .git entry, read from the real index) is unread:submodule. A launcher role clone's git directory also lists the three role handoff
#      artifacts (implementation-<N>-evidence.json, issue-<N>-body.md, pr-<N>-body-attempt.patch, N digits, regular files, no link).
#      These are plain keeps: the run stays complete, the names go to standard error.
#   H  No due line names a directory (rule I) or a stash that an unread registry line names: a line that starts with `resource: ` in a
#      comment of the login that is no recognised log, in an issue on the command line, with exactly one non-empty path= word, and that no
#      accepted record accounts for (same path text, same item). The resource reads keep ... unverifiable:registry and the run is
#      incomplete. The pass runs over the due lines before rule O, so a held path says why.
#   J  (J47, J48, J55) Git's read context is established before any repository is read: a present repository, index, object, ref or graph
#      selector, GIT_NO_LAZY_FETCH or GIT_TEST_* closes the whole run, even when empty or naming the default. The fixed floor is
#      lib/git-env.sh's; after its checks, git's --local-env-vars inventory is read once. It is captured as bytes in the reporter's private
#      scratch and every byte must be a letter, a digit, an underscore or a line feed (a NUL, CR or high byte is a byte that no name holds)
#      before the read-back; a failed or empty inventory, a blank or invalid record, a failed capture or read, an unavailable floor or a
#      present unplaced name closes: result=incomplete alone, exit 0, one unverifiable:git diagnostic naming each blocker once without
#      values or raw input, no registry read or repository git call, the scratch removed. The attribute selectors (GIT_ATTR_*) and the
#      spelling of config paths are git's own to answer in the folder.
# Fail closed: a helper that validity, containment or a check outcome depends on
# returns a status; its failure rejects the record or keeps the resource, with a
# note or an `unverifiable:` reason, and the run ends result=incomplete.
# Containment: a clone or scratch path may not equal, contain or lie inside the
# checkout or any worktree; a worktree record must name a linked worktree that is
# neither the main one nor the current one. One trailing CR per log line is read away.
# Invariant E (every compared path is exact): the worktree list is read NUL-delimited with
# no text splitter, a path with a control character is not exact, every reader's status is read.
# This holds for paths from tool output, arguments and the environment: norm refuses a
# control character first, --scan values stay in an array (never joined or split), and the
# git dir is captured with a sentinel and checked.
# Rule F (A68 addendum 2, amendment 4): output lines are held in an array and printed at the end.
# Rule O: a run that ends result=incomplete prints no `due` line; each becomes keep ... reason=unverifiable:run.
set -uo pipefail
export LC_ALL=C
unset CDPATH
export GIT_OPTIONAL_LOCKS=0   # no git call of this report may refresh or lock an index (git status does, unless told not to)

usage() { echo 'usage: role-resources.sh --session <current session id> [--scan <dir>]... <issue>...'; }

session='' ; scans=() ; issues=''
while [ "$#" -gt 0 ]; do
  case "$1" in
    --session) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; session="$2"; shift 2 ;;
    --scan) [ "$#" -ge 2 ] || { usage >&2; exit 2; }; scans+=("$2"); shift 2 ;;
    --help|-h) usage; exit 0 ;;
    -*) usage >&2; exit 2 ;;
    *[!0-9]*|'') usage >&2; exit 2 ;;
    *) issues="$issues $1"; shift ;;
  esac
done
[ -n "$session" ] && [ -n "$issues" ] || { usage >&2; exit 2; }

# The reporter's private scratch (lists, captures). It exists before the first git call, so that git's inventory of its repository-local names
# is captured in it (rule J), and it goes away on every exit, the early close of the preflight included (AC8). The scratch lies in the temporary
# directory that TMPDIR names whenever that directory exists: a bare `mktemp -d` is not the same on every platform, and the report promises
# nothing is left there. A TMPDIR that does not exist falls back as before.
box="$(mktemp -d "${TMPDIR:-/tmp}/role-resources.XXXXXX" 2>/dev/null)" || box="$(mktemp -d)" || exit 1
trap 'rm -rf "$box"' EXIT

git_read_context() { # rule J (J47/J48/J55): prove the inherited selection before the first repository read
  local GIT_LOCAL_ENV_FLOOR='' names n phase inventory blocked='' raw="$box/inventory"
  # Load the trusted sibling's floor, never the isolation helper's filtered/fallback inventory: a failed list must close here.
  # shellcheck source=lib/git-env.sh
  if ! . "$(dirname "${BASH_SOURCE[0]}")/lib/git-env.sh" 2>/dev/null || [ -z "$GIT_LOCAL_ENV_FLOOR" ]; then
    echo 'role-resources.sh: git environment floor unavailable (unverifiable:git); restore the trusted library before retrying' >&2
    return 1
  fi
  # The floor is shared with the environment clearer. J48 adds selectors that git need not list; presence, never their value, decides.
  names="$GIT_LOCAL_ENV_FLOOR GIT_NAMESPACE GIT_REFERENCE_BACKEND GIT_REF_PARANOIA GIT_COMMIT_GRAPH_PARANOIA
GIT_NO_LAZY_FETCH GIT_QUARANTINE_PATH ${!GIT_TEST_@}"
  for phase in fixed inventory; do
    if [ "$phase" = inventory ]; then
      # J55: git's own list is captured as bytes, never through a command substitution (it drops a NUL byte, so that two halves of a record
      # would join into one valid-looking name). The status of the capture is read, and the bytes are proved before they are read back:
      # nothing may remain after the letters, digits, underscores and line feeds are taken away (a failed filter leaves a byte too).
      if ! git rev-parse --local-env-vars > "$raw" 2>/dev/null; then
        echo 'role-resources.sh: git environment inventory failed (unverifiable:git); retry once git can list its repository-local names' >&2
        return 1
      fi
      if ! tr -d 'A-Za-z0-9_\n' < "$raw" > "$raw.rest" 2>/dev/null || [ -s "$raw.rest" ]; then
        echo 'role-resources.sh: git environment inventory is unusable (unverifiable:git); retry with a valid repository-local name list' >&2
        return 1
      fi
      # The sentinel preserves trailing blank records, and && preserves the read's failure.
      if ! inventory="$(cat "$raw" && printf x)"; then
        echo 'role-resources.sh: git environment inventory could not be read (unverifiable:git); retry once the temporary directory is usable' >&2
        return 1
      fi
      inventory="${inventory%x}"; names=''
      while IFS= read -r n || [ -n "$n" ]; do
        case "$n" in
          ''|[0-9]*|*[!A-Za-z0-9_]*)
            echo 'role-resources.sh: git environment inventory is unusable (unverifiable:git); retry with a valid repository-local name list' >&2
            return 1 ;;
        esac
        names="${names:+$names }$n"
      done < <(printf '%s' "$inventory")
      if [ -z "$names" ]; then
        echo 'role-resources.sh: git environment inventory is empty (unverifiable:git); retry with a valid repository-local name list' >&2
        return 1
      fi
    fi
    # shellcheck disable=SC2086  # names contains only variable names; the fixed floor uses whitespace separators
    for n in $names; do
      case "$n" in ''|[0-9]*|*[!A-Za-z0-9_]*)
        echo 'role-resources.sh: git environment floor is unusable (unverifiable:git); restore the trusted library before retrying' >&2
        return 1 ;;
      esac
      [ -n "${!n+x}" ] || continue
      case "$n" in
        GIT_CONFIG|GIT_CONFIG_COUNT|GIT_CONFIG_PARAMETERS|GIT_CONFIG_GLOBAL|GIT_CONFIG_SYSTEM|GIT_CONFIG_NOSYSTEM|HOME|XDG_CONFIG_HOME|\
        GIT_NO_REPLACE_OBJECTS|GIT_PREFIX|GIT_CEILING_DIRECTORIES|GIT_DISCOVERY_ACROSS_FILESYSTEM|GIT_ATTR_SOURCE|\
        GIT_LITERAL_PATHSPECS|GIT_GLOB_PATHSPECS|GIT_NOGLOB_PATHSPECS|GIT_ICASE_PATHSPECS|\
        GIT_INDEX_VERSION|GIT_DEFAULT_HASH|GIT_DEFAULT_REF_FORMAT|GIT_TEMPLATE_DIR|GIT_REFLOG_ACTION|GIT_OPTIONAL_LOCKS) continue ;;
        GIT_CONFIG_KEY_*|GIT_CONFIG_VALUE_*)
          case "${n#GIT_CONFIG_*_}" in ''|*[!0-9]*) ;; *) continue ;; esac ;;
      esac
      case " $blocked " in *" $n "*) ;; *) blocked="${blocked:+$blocked }$n" ;; esac
    done
    if [ -n "$blocked" ]; then
      echo "role-resources.sh: unsupported git read context: $blocked (unverifiable:git); preserve any selected work before retrying without these selectors" >&2
      return 1
    fi
  done
}
git_read_context || { echo 'result=incomplete'; exit 0; }
export GIT_NO_LAZY_FETCH=1   # the preflight proved it unset: every evidence call after this one suppresses lazy fetches (rule E)

# a $(...) capture strips trailing newlines, so a path is captured with a sentinel (invariant E)
top="$(git rev-parse --show-toplevel 2>/dev/null && printf x)" || { echo 'role-resources.sh: not inside a git checkout' >&2; exit 1; }
top="${top%x}"; top="${top%?}"
incomplete=0; out=(); nl=$'\n'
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

! has_ctl "$top" || { echo 'role-resources.sh: checkout path cannot be canonicalised' >&2; exit 1; }
top_n="$(norm "$top")" || { echo 'role-resources.sh: checkout path cannot be canonicalised' >&2; exit 1; }
! has_ctl "$top_n" || { echo 'role-resources.sh: checkout path cannot be canonicalised' >&2; exit 1; }
have_gh=1; command -v gh >/dev/null 2>&1 || have_gh=0
# The repository of this checkout (rule R). A PR number names a pull request only inside one repository: the registry, the issue
# states, the PR list and the tips of check 3 must all be this repository's, so a clone is judged against this checkout's tips
# only when its own effective origin names it too.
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

# --- 1. records, dispositions, dispatch lines: only from "Pipeline log" comments ---------
: > "$box/res"; : > "$box/disp"; : > "$box/dispatch"
: > "$box/acc"; : > "$box/unreadH"   # acc: the records this run accepted (item and path text); unreadH: unread registry lines (rule H: issue, item, path)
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
  heading_re='^\\s*#*\\s*Pipeline log'; registry_re='(^|\\n)(resource|resource-disposition|resource-removed): '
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
    for g in res disp removed dispatch; do
      case "$g" in
        res) k='resource: ' ;; disp) k='resource-disposition: ' ;;
        removed) k='resource-removed: ' ;; *) k='dispatch: ' ;;
      esac
      dst="$box/$g"; [ "$g" != removed ] || dst="$box/removed.$n"
      grep "^$k" "$box/log.$n" >> "$dst"
      if [ "$?" -ge 2 ]; then note "Pipeline log of #$n unreadable"; log_failed=1; break; fi
    done
  done
fi

# --- 2. PR and issue state ---------------------------------------------------------------
pulls_ok=0
if [ "$have_gh" = 1 ]; then
  if gh api "repos/{owner}/{repo}/pulls?state=all&per_page=100" --paginate \
      --jq '.[] | [.number, .state, (.merged_at != null), .head.ref, .base.ref] | @tsv' > "$box/prs" 2>/dev/null; then
    pulls_ok=1
  else
    note 'pull request list unreadable'
  fi
fi
issue_state() { # n -> open|closed|unknown
  local n="$1" s
  if [ -f "$box/state.$n" ]; then cat "$box/state.$n"; return; fi
  s=unknown
  if [ "$have_gh" = 1 ]; then
    s="$(gh api "repos/{owner}/{repo}/issues/$n" --jq .state 2>/dev/null)" || s=unknown
    case "$s" in open|closed) ;; *) s=unknown ;; esac
  fi
  printf '%s' "$s" > "$box/state.$n"; printf '%s' "$s"
}
# prs fields: number state merged head base (tab separated)
pr_merged_item() { # n -> 0 when a feature|fix/<n>-* PR merged
  awk -F'\t' -v n="$1" '$3=="true" && ($4 ~ ("^(feature|fix)/" n "-")) {f=1} END{exit !f}' "$box/prs"
}
pr_merged_release() { # n -> 0 when a release/<n>-* PR into main merged
  awk -F'\t' -v n="$1" '$3=="true" && $5=="main" && ($4 ~ ("^release/" n "-")) {f=1} END{exit !f}' "$box/prs"
}
pr_merged_item_main() { # n -> 0 when a feature|fix/<n>-* PR into main merged (a PR into a release branch lifts nothing)
  awk -F'\t' -v n="$1" '$3=="true" && $5=="main" && ($4 ~ ("^(feature|fix)/" n "-")) {f=1} END{exit !f}' "$box/prs"
}
pr_merged_number() { # n -> 0 when PR number n is merged, whatever its base
  awk -F'\t' -v n="$1" '$1==n && $3=="true" {f=1} END{exit !f}' "$box/prs"
}
open_pr_for() { # item branches... -> 0 when an open PR matches the item pattern or a branch, 1 when none, 2 when unknown
  local item="$1" b; shift
  awk -F'\t' -v n="$item" '$2=="open" && ($4 ~ ("^(feature|fix)/" n "-")) {f=1} END{exit !f}' "$box/prs"
  case $? in 0) return 0 ;; 1) ;; *) return 2 ;; esac
  for b in "$@"; do
    awk -F'\t' -v b="$b" '$2=="open" && $4==b {f=1} END{exit !f}' "$box/prs"
    case $? in 0) return 0 ;; 1) ;; *) return 2 ;; esac
  done
  return 1
}

# --- 3. evidence sources ------------------------------------------------------------------
lsof_ok=0
if command -v lsof >/dev/null 2>&1; then
  # a listing counts only on exit 0 with output; any other result is unreadable, which counts as in use
  if lsof -a -d cwd -Fn > "$box/lsof.raw" 2>/dev/null && [ -s "$box/lsof.raw" ]; then
    sed -n 's/^n//p' "$box/lsof.raw" > "$box/cwds.raw" && sort -u "$box/cwds.raw" > "$box/cwds" && lsof_ok=1
  fi
fi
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
cwd_under() { # path canonical-path -> 0 when a process cwd is at or under it: by spelling, then by device and inode (letter case, links)
  local p="$1" q="$2" c
  while IFS= read -r c; do
    case "$c" in "$p"|"$p"/*|"$q"|"$q"/*) return 0 ;; esac
    case "$c" in /*) ! under "$c" "$p" || return 0 ;; esac
  done < "$box/cwds"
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
decision_ok() { # value -> 0 when it follows the grammar of a decision (P7): https://, a dotted host, an optional :port, / and a path
  # A positive grammar, never a list of placeholders: a host of dot-separated labels (A-Za-z0-9-, not empty, no hyphen at either
  # end) with at least one dot, no user part, no < or >. The value is matched as it is (a bash pattern, no awk -v).
  local label='[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?' re
  re="^https://(${label}\\.)+${label}(:[0-9]+)?/[!-~]+\$"
  case "$1" in *[\<\>]*) return 1 ;; esac
  [[ "$1" =~ $re ]]
}
has_disposition() { # path -> 0 when a valid resource-disposition covers it
  local l d c w
  while IFS= read -r l; do
    w="$(words_bad "${l#resource-disposition: }" 'path disposition decision')" || continue
    [ -z "$w" ] || continue
    c="$(kv "$l" decision)"
    decision_ok "$c" || continue   # a placeholder (<URL>), TBD, an http value or an unfinished https value is none
    [ "$(kv "$l" path)" = "$1" ] || continue
    d="$(kv "$l" disposition)"
    case "$c$d" in *[\<\>]*) continue ;; esac            # an unfinished line still holds a <placeholder>
    case "$d" in
      archive:?*|patch:?*) return 0 ;;
      discard) return 0 ;;
    esac
  done < "$box/disp"
  return 1
}
agent_returned() { # agent -> 0 when a dispatch line has the word agent=<agent> and the reported size
  awk -v a="agent=$1" '
    { ag = 0; tk = 0; tl = 0
      for (i = 1; i <= NF; i++) {
        if ($i == a) ag = 1
        if ($i ~ /^tokens=[0-9]+[km]?$/) tk = 1
        if ($i ~ /^tools=[0-9]+$/) tl = 1
      }
      if (ag && tk && tl) f = 1 }
    END { exit !f }' "$box/dispatch"
}
owner_lifted() { # scope item path -> 0 when check 6's owner clause does not apply (A108 M3): merged into main, or a valid disposition
  { [ "$pulls_ok" = 1 ] && if [ "$1" = release ]; then pr_merged_release "$2"; else pr_merged_item_main "$2"; fi; } || has_disposition "$3"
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
receipt_for() { # item path -> 0 when a resource-removed: line in a comment of that item names exactly this path and is a receipt or history (rule M)
  # Today's receipt carries every field of its grammar (head: a full commit or none; moved: UTC RFC 3339; trash: an encoded ABSOLUTE destination, never
  # a relative or a bare name; identity: device:inode; an optional source that must be gone too). An old line (old: `path= head=` and anything after, no
  # moved=, trash= or identity=) is history. Either one only EXPLAINS A PATH THAT IS NOT THERE, for the record of its own item and exact path: the caller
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
        w="$(words_bad "${l#resource-removed: }" 'path head moved trash identity source')" || continue
        [ -z "$w" ] || continue
        h="$(kv "$l" head)"
        [ "$h" = none ] || [[ "$h" =~ ^[0-9a-f]{40}$ ]] || continue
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
gx() { # folder git-args... -> git run IN that physical folder (rule E): the folder is the working directory, so its own settings and the account's decide
  # The folder is a verified physical path (norm's output, the one that the trust checks and the layout checks judged). Every call enters it by that path and proves, before git runs, that
  # the entered directory is that path and no other: $PWD, after `cd -P`, is the physical path, so a link that took the place of the folder or of one of its ancestors, or a scan alias that was
  # rebound, leads to a different path and the call ends with status 125 (a status that git itself does not give) and no git (A108 addendum 9 amendment 2, "Directory identity and evidence";
  # Decision 135). The shell has no stat: a directory that is replaced by another real directory at the same physical path lies in the same place and so under the same root.
  local d="$1"; shift
  ( cd -P -- "$d" 2>/dev/null && [ "$PWD" = "$d" ] || exit 125; exec git "$@" < "$rg_in" )
}
git_dir_of() { # path -> its absolute git directory, exact; non-zero when git cannot read it or it has a control character
  local g; g="$(gx "$1" rev-parse --absolute-git-dir 2>/dev/null && printf x)" || return 1   # sentinel: invariant E
  g="${g%x}"; g="${g%?}"
  ! has_ctl "$g" || return 1
  printf '%s' "$g"
}
glob_escape() { printf '%s' "$1" | sed 's/[][\*?]/\\&/g'; }   # a path inside a find -path pattern is compared exactly (invariant E)
# The data-only classification of a scanned directory (scan_kind): its origin, read as data from its config file, in this checkout, with no include,
# no repository and no program. The evidence of a folder checks its effective fetch origin in the folder instead (origin_matches).
cfg_get() { # config-file key -> the value of one key, read as data: that file only
  local v
  v="$(git -C "$top" config --file "$1" --no-includes --get "$2" 2>/dev/null && printf x)" || return 1   # sentinel: invariant E
  v="${v%x}"; v="${v%?}"
  ! has_ctl "$v" || return 1
  printf '%s' "$v"
}
same_repo() { # clone work tree -> 0 when the clone's own origin (read as data) names the repository of this checkout (rule R)
  local u; u="$(cfg_get "$1/.git/config" remote.origin.url)" || return 1
  [ -n "$u" ] && [ -n "$origin_key" ] && [ "$(repo_key "$u")" = "$origin_key" ]
}
rg_in=/dev/null; rd_path=''
rg() { gx "$rd_path" "$@"; }                       # git in the repository under evidence (rd_path, a physical folder)
rga() { GIT_NO_REPLACE_OBJECTS=1 rg "$@"; }        # the same for an ancestry question: no replacement object is read (rule P)
origin_matches() { # folder -> 0 when the folder's effective fetch origin (insteadOf applied) names the repository of this checkout (rule R)
  local u; u="$(gx "$1" remote get-url origin 2>/dev/null && printf x)" || return 1
  u="${u%x}"; u="${u%$'\n'}"
  ! has_ctl "$u" || return 1
  [ -n "$u" ] && [ -n "$origin_key" ] && [ "$(repo_key "$u")" = "$origin_key" ]
}
layout_ok() { # folder -> 0 when its .git is what git clone makes: a real directory (no link) with a regular config and HEAD, real objects and refs, regular index and packed-refs or none, a real logs or none
  local g="$1/.git" f
  [ -d "$g" ] && [ ! -L "$g" ] && [ -f "$g/config" ] && [ ! -L "$g/config" ] || return 1
  for f in objects refs; do [ -d "$g/$f" ] && [ ! -L "$g/$f" ] || return 1; done
  [ -f "$g/HEAD" ] && [ ! -L "$g/HEAD" ] || return 1
  for f in index packed-refs; do   # each is absent, or a regular file and no link
    { [ ! -e "$g/$f" ] && [ ! -L "$g/$f" ]; } || { [ -f "$g/$f" ] && [ ! -L "$g/$f" ]; } || return 1
  done
  { [ ! -e "$g/logs" ] && [ ! -L "$g/logs" ]; } || { [ -d "$g/logs" ] && [ ! -L "$g/logs" ]; } || return 1
}
root_ok() { # folder git-dir-or-empty -> 0 when git, run in the folder, finds its work tree there and (when given) its git directory at that path, by identity
  local o t g
  o="$(gx "$1" rev-parse --show-toplevel --absolute-git-dir 2>/dev/null && printf x)" || return 1   # sentinel: invariant E
  o="${o%x}"; t="${o%%$'\n'*}"; g="${o#*$'\n'}"; g="${g%$'\n'}"
  { [ -n "$t" ] && [ -n "$g" ]; } || return 1
  ! has_ctl "$t" && ! has_ctl "$g" || return 1
  [ "$t" -ef "$1" ] || return 1
  [ -z "$2" ] || [ "$g" -ef "$2" ]
}
launcher_linked() { # git-dir -> 0 when a link stands at one of the four positions of the launcher's storage: <git dir>/sdg-runs, an <issue>, a <run>, a clone (A108 addendum 9 amendment 2, "Launcher storage")
  # The launcher makes <git dir>/sdg-runs/<issue>/<run>/clone with `mkdir -p`, which follows a link at each position, so a role clone can lie in storage OUTSIDE the holder. The walk of role_clones
  # never follows a link: skipping one is no evidence that there was no role clone behind it, and a move of the holder would carry the link only (rule N). Nothing behind a link is read here or there
  # (Decision 135); a directory that cannot be listed leaves the walk of role_clones to fail (unverifiable:role-clone).
  local r="$1/sdg-runs" i u
  [ -L "$r" ] && return 0
  [ -d "$r" ] || return 1
  for i in "$r"/* "$r"/.[!.]* "$r"/..?*; do
    [ -L "$i" ] && return 0
    [ -d "$i" ] || continue
    for u in "$i"/* "$i"/.[!.]* "$i"/..?*; do
      [ -L "$u" ] && return 0
      [ -d "$u" ] || continue
      [ -L "$u/clone" ] && return 0
    done
  done
  return 1
}
outside_layout() { # folder -> 0 when the folder's Git data lies (in part) outside it: a gitfile or a link at .git, a link inside .git, or launcher storage behind a link (rule N)
  local g="$1/.git" f l
  [ -L "$g" ] && return 0
  if [ -f "$g" ]; then IFS= read -r l < "$g"; case "$l" in 'gitdir: '*) return 0 ;; esac; return 1; fi
  [ -d "$g" ] || return 1
  for f in objects refs HEAD config index packed-refs logs; do [ -L "$g/$f" ] && return 0; done
  launcher_linked "$g" && return 0
  return 1
}
nolazy_state=new
nolazy_ok() { # -> 0 when the installed git honours GIT_NO_LAZY_FETCH (2.44 and later)
  local v maj min
  [ "$nolazy_state" = new ] || { [ "$nolazy_state" = yes ]; return; }
  nolazy_state=no
  v="$(git version 2>/dev/null)" || return 1
  v="${v#git version }"; maj="${v%%.*}"; v="${v#*.}"; min="${v%%.*}"
  case "$maj$min" in ''|*[!0-9]*) return 1 ;; esac
  if [ "$maj" -gt 2 ] || { [ "$maj" = 2 ] && [ "$min" -ge 44 ]; }; then nolazy_state=yes; fi
  [ "$nolazy_state" = yes ]
}
lazy_safe() { # folder -> 0 when a read in the folder cannot fetch lazily: the installed git suppresses lazy fetches (2.44 and later), or no promisor setting stands in the folder's configuration
  # One guard for the holder (git_evidence) and for each launcher child (role_clones): both are read in place. A failed question is no answer and holds.
  # GIT_CONFIG is let through by the preflight and redirects the ONE command `git config` to a file, while status, remote and every other command read the repository's own configuration
  # (A108 addendum 9 amendment 2, "Older Git"). The question is asked without it, so that it reads the configuration that the later reads use. gx ends 125 for a folder that is not the verified
  # one, never 1, so only git's own "no such setting" clears the guard.
  local r
  nolazy_ok && return 0
  ( unset GIT_CONFIG; gx "$1" config --get-regexp '^(extensions\.partialclone|remote\..*\.promisor)$' > /dev/null 2>&1 ); r=$?
  [ "$r" = 1 ]
}
grafts_at() { # folder -> 0 when the repository of the folder has a graft file, or that cannot be told: the proof of ancestry is held (rule P)
  local g
  g="$(gx "$1" rev-parse --git-common-dir 2>/dev/null && printf x)" || return 0
  g="${g%x}"; g="${g%$'\n'}"
  [ -n "$g" ] || return 0
  case "$g" in /*) ;; *) g="$1/$g" ;; esac
  [ -e "$g/info/grafts" ] || [ -L "$g/info/grafts" ]
}
un_sub=0; un_wt=0; un_gd=0
gd_listed() { # kind(clone|role|worktree) name -> 0 when the name is on the list of rule L for that kind (the names that hold no work and that a check or a rule reads)
  case "$2" in HEAD|index|logs|ORIG_HEAD|FETCH_HEAD|COMMIT_EDITMSG|REBASE_HEAD|AUTO_MERGE|*.lock) return 0 ;; esac   # a .lock is the lock check's own
  case "$1:$2" in
    worktree:gitdir|worktree:commondir|clone:sdg-runs) return 0 ;;   # sdg-runs only in a clone (the launcher's role clones inside it are read by role_clones; storage behind a link is rule N's, launcher_linked)
    worktree:*) return 1 ;;
  esac
  case "$2" in packed-refs|refs|objects|config|info|codex-role-tmp|description|hooks|branches|gc.log|fsmonitor--daemon|fsmonitor--daemon.ipc) return 0 ;; esac
  return 1
}
artifact_ok() { # git-dir name -> 0 when it is one of the three role handoff forms (a numeric issue or PR number) and a regular file, no link (rule L)
  [ -f "$1/$2" ] && [ ! -L "$1/$2" ] || return 1
  [[ $2 =~ ^implementation-[0-9]+-evidence\.json$ ]] || [[ $2 =~ ^issue-[0-9]+-body\.md$ ]] || [[ $2 =~ ^pr-[0-9]+-body-attempt\.patch$ ]]
}
dir_empty() { # path -> 0 when it is a real directory (no link) that holds no entry; any doubt is not empty (the entry is then kept)
  local x
  [ -d "$1" ] && [ ! -L "$1" ] && [ -r "$1" ] && [ -x "$1" ] || return 1
  for x in "$1"/* "$1"/.[!.]* "$1"/..?*; do { [ -e "$x" ] || [ -L "$x" ]; } && return 1; done
  return 0
}
gd_probe() { # git-dir kind(clone|role|worktree) -> rule L: sets un_sub, un_wt and un_gd to 1 for an entry that is on no list; non-zero when the directory cannot be listed
  # Names are read by shell glob, exactly (invariant E: no splitter). modules and worktrees (for a worktree, refs) are on the list when empty only.
  local g="$1" kind="$2" e name unl=''
  un_sub=0; un_wt=0; un_gd=0
  [ -d "$g" ] && [ -r "$g" ] && [ -x "$g" ] || return 1
  for e in "$g"/* "$g"/.[!.]* "$g"/..?*; do
    { [ -e "$e" ] || [ -L "$e" ]; } || continue
    name="${e##*/}"
    if gd_listed "$kind" "$name"; then continue; fi
    if [ "$kind" = role ] && artifact_ok "$g" "$name"; then continue; fi   # the role handoff artifacts travel with the holder (A108 addendum 9)
    case "$kind:$name" in
      clone:modules|role:modules) dir_empty "$e" || un_sub=1 ;;
      clone:worktrees|role:worktrees) dir_empty "$e" || un_wt=1 ;;
      worktree:refs) dir_empty "$e" || { un_gd=1; unl="$unl $(printable "$name")"; } ;;
      *) un_gd=1; unl="$unl $(printable "$name")" ;;
    esac
  done
  # advice for a person, not a result: the run stays complete (R16: a name is added to a list with a reason and a control arm)
  [ -z "$unl" ] || echo "role-resources.sh: the git directory $(printable "$g") holds entries on no list of rule L (unread:git-dir):$unl" >&2
  return 0
}
unread_probe() { # folder git-dir kind -> sets un_sub, un_wt and un_gd to 1 for what the move would carry unread; non-zero when a probe failed
  # Rule L's list of the git directory, and a populated submodule (an index entry of mode 160000 whose path holds a .git entry; its HEAD, index, refs
  # and configuration live in its own git directory): read from the real index, in the folder. With -s each entry is `<mode> <object> <stage><TAB><path>`.
  local ent path
  gd_probe "$2" "$3" || return 1
  gx "$1" ls-files -s -z > "$box/idx" 2>/dev/null || return 1
  while IFS= read -r -d '' ent; do
    case "$ent" in
      '160000 '*) path="${ent#*$'\t'}"
        if [ -e "$1/$path/.git" ] || [ -L "$1/$path/.git" ]; then un_sub=1; break; fi ;;
    esac
  done < "$box/idx"
  return 0
}
counted_refs() { # folder -> the object of every ref that holds work (rule C): all but refs/stash, refs/remotes/origin/* and a tag that origin has with the same object; $cr_heads=1 (a linked worktree, P3): refs/heads/* only
  local name sha
  gx "$1" for-each-ref --format='%(refname) %(objectname)' > "$box/refs" 2>/dev/null || return 1
  while IFS=' ' read -r name sha; do
    [ "${cr_heads:-0}" = 0 ] || case "$name" in refs/heads/*) ;; *) continue ;; esac   # removing a linked worktree loses no ref of the shared repository
    case "$name" in
      refs/stash|refs/remotes/origin/*) continue ;;
      refs/tags/*) ! grep -qxF -- "${name#refs/tags/}"$'\t'"$sha" "$box/rtags" || continue ;;
    esac
    printf '%s\n' "$sha"
  done < "$box/refs"
}
# The one ls-remote of a run (rule R), in this checkout: the tips that count (remote heads and the heads of merged PRs) and origin's tags.
tips_state=new   # new, ok or failed
tips_load() {
  local lines sha ref n
  tips_state=failed; : > "$box/tips"; : > "$box/rtags"
  [ -n "$origin" ] || return 0
  lines="$(git -C "$top" ls-remote origin 'refs/heads/*' 'refs/pull/*/head' 'refs/tags/*' 2>/dev/null)" || return 0
  while IFS=$'\t' read -r sha ref; do
    case "$ref" in
      refs/heads/*) printf '%s\t%s\n' "$sha" "${ref#refs/heads/}" >> "$box/tips" ;;
      refs/pull/*/head) n="${ref#refs/pull/}"; n="${n%/head}"
        if [ "$pulls_ok" = 1 ] && pr_merged_number "$n"; then printf '%s\tpr%s\n' "$sha" "$n" >> "$box/tips"; fi ;;
      refs/tags/*'^{}') ;;
      refs/tags/*) printf '%s\t%s\n' "${ref#refs/tags/}" "$sha" >> "$box/rtags" ;;
    esac
  done <<< "$lines"
  tips_state=ok
}
tips_here() { # -> $box/ctips: the tips of the one ls-remote that exist as commits in the repository under evidence; non-zero when it could not be asked
  : > "$box/ctips"
  [ -s "$box/tips" ] || return 0
  cut -f1 "$box/tips" > "$box/tipin" || return 1
  rg_in="$box/tipin" rga cat-file --batch-check='%(objectname) %(objecttype)' > "$box/tipbc" 2>/dev/null || return 1
  awk -F'\t' 'NR == FNR { split($0, a, " "); if (a[2] == "commit") ok[a[1]] = 1; next } ($1 in ok)' "$box/tipbc" "$box/tips" > "$box/ctips"
}
# Five questions per role clone, each with its own failure (rc_bad): is anything uncommitted (git status in the role clone's own folder), does it hold a
# commit that no preserved tip of check 3 holds (rule C: HEAD and every counted ref of the role clone, proved by Git in the holder against the holder's verified
# advertisement), does it hold a stash entry, does its own git directory hold a lock (its codex-role-tmp is scratch), does it hold a linked worktree, a
# populated submodule or an unlisted entry that the move would carry unread. Sets rc_dirty, rc_commits, rc_stash, rc_lock and rc_unread to 1 when any role
# clone of the clone has it, and rc_bad to 1 when a probe failed. The holder is the repository under evidence (rd_path): its Git proves the roots.
rc_dirty=0; rc_commits=0; rc_stash=0; rc_lock=0; rc_unread=0; rc_bad=0
role_clones() { # pipeline-git-dir tips-ok -> reads every role clone of that git directory
  local gd="$1" ok="$2" c d t r
  rc_dirty=0; rc_commits=0; rc_stash=0; rc_lock=0; rc_unread=0; rc_bad=0
  [ -d "$gd/sdg-runs" ] || return 0
  # -type d and find's own refusal to follow links: a link at the root, <issue>, <run> or clone is not entered. That is no evidence that no role clone lies behind it: outside_layout
  # (launcher_linked) keeps the holder trash:not-movable-intact, and nothing behind the link is read (Decision 135)
  find "$gd/sdg-runs" -mindepth 3 -maxdepth 3 -name clone -type d -print0 > "$box/rcs" 2>/dev/null || { rc_bad=1; return 0; }
  while IFS= read -r -d '' c; do
    if has_ctl "$c"; then rc_bad=1; continue; fi   # not an exact path (invariant E)
    # the older-Git guard of the holder covers each child too (lazy_safe): a promisor-configured child is not read at all, and the failed read holds the holder
    if layout_ok "$c" && root_ok "$c" "$c/.git" && lazy_safe "$c"; then
      if gx "$c" status --porcelain=v1 -z > "$box/rcstatus" 2>/dev/null; then [ ! -s "$box/rcstatus" ] || rc_dirty=1; else rc_bad=1; fi
      if gx "$c" stash list --format=%H > "$box/rcstash" 2>/dev/null && d="$(gx "$c" for-each-ref --format='%(objectname)' refs/stash 2>/dev/null)"; then
        { [ ! -s "$box/rcstash" ] && [ -z "$d" ]; } || rc_stash=1   # any entry holds the holder: no per-entry proof for a role clone
      else rc_bad=1; fi
      if unread_probe "$c" "$c/.git" role; then [ "$un_sub$un_wt$un_gd" = 000 ] || rc_unread=1; else rc_bad=1; fi
      if [ "$ok" = 1 ]; then   # skipped when check 3 built no list: unverifiable:ls-remote holds the clone already
        if t="$(gx "$c" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null)" && r="$(counted_refs "$c")"; then
          # the roots are asked of the holder's own object store: a root that the holder does not hold cannot be reached by an advertised tip there
          printf '%s\n' "$t" $r > "$box/rcroots"
          if rg_in="$box/rcroots" rga cat-file --batch-check='%(objectname) %(objecttype)' > "$box/rcbc" 2>/dev/null; then
            if grep -q ' missing$' "$box/rcbc"; then rc_commits=1
            # shellcheck disable=SC2046,SC2086
            elif d="$(rga rev-list $(cut -d' ' -f1 "$box/rcbc") --not $(cut -f1 "$box/ctips") 2>/dev/null)"; then
              [ -z "$d" ] || rc_commits=1
            else rc_bad=1; fi
          else rc_bad=1; fi
        else rc_bad=1; fi
      fi
    else rc_bad=1; fi
    if find "$c/.git" \( -path "$(glob_escape "$c/.git")/codex-role-tmp" \) -prune -o -name '*.lock' -print > "$box/rcl" 2>/dev/null; then
      [ ! -s "$box/rcl" ] || rc_lock=1
    else rc_bad=1; fi
  done < "$box/rcs"
  un_sub=0; un_wt=0; un_gd=0   # what a role clone's probe found is rc_unread, never the holder's own unread:*
}
# The git evidence of one path (A108 D5), one helper for recorded resources, unrecorded paths and the at-stake line.
# Sets ev (the reasons of checks 2-6 in their order, then the role-clone words, comma separated) and ev_unpushed, ev_dirty, ev_stash, ev_heldby.
# It never sets `incomplete`: a recorded resource adds each reason through its own add(), an unrecorded path never does.
# items: the work items to look for an open PR of (empty: those that the local wip/<n>-* branch names give);
# stake 1: also list what holds HEAD (held-by); note-pulls 1: an unreadable PR list is a reason of its own.
ev=''; ev_unpushed=unknown; ev_dirty=unknown; ev_stash=unknown; ev_heldby=unknown
evr() { ev="${ev:+$ev,}$1"; }
git_evidence() { # path canonical-path git-dir items stake note-pulls reader(own: a linked worktree of this checkout; clone: any other repository)
  local p="$1" c="$2" gd="$3" items="$4" stake="$5" note_pulls="$6" reader="$7" d sha name n b refs r pr gp tips_ok=0 hit ok=1 pos heads=0 k roots
  ev=''; ev_unpushed=unknown; ev_dirty=unknown; ev_stash=unknown; ev_heldby=unknown
  rc_dirty=0; rc_commits=0; rc_stash=0; rc_lock=0; rc_unread=0; rc_bad=0; un_sub=0; un_wt=0; un_gd=0
  [ "$reader" != own ] || heads=1
  rd_path="$c"
  # rule E: the folder is read only when it is what it claims to be, and git itself finds its work tree (and its git directory) exactly there
  if [ "$reader" = clone ]; then
    { layout_ok "$c" && root_ok "$c" "$c/.git"; } || { ok=0; evr unverifiable:git; }
  else
    root_ok "$c" '' || { ok=0; evr unverifiable:git; }
  fi
  if [ "$ok" = 1 ] && ! lazy_safe "$c"; then   # a git that cannot suppress lazy fetches must not read a repository whose reads could fetch (a promisor remote)
    ok=0; evr unverifiable:git
  fi
  if [ "$ok" = 1 ]; then
    # check 2: git status in the folder, under its own settings and the account's. Only exit 0 with an empty, captured standard output passes.
    if rg status --porcelain=v1 -z > "$box/status.out" 2>/dev/null; then
      if [ ! -s "$box/status.out" ]; then ev_dirty=no; else ev_dirty=yes; evr dirty; fi
    else evr unverifiable:git; evr unverifiable:status; fi   # a failed read is unverifiable:git; the second word names which read (S1134 pins it, S1135 pins the first)
    # check 3: the tips that count are the remote heads and the heads of merged PRs, read once in this checkout (rule R), and only for a
    # clone whose own effective origin names this checkout's repository; they count when they exist in the clone. Every ref of the clone holds work (rule C).
    if [ "$reader" = own ] || origin_matches "$c"; then
      [ "$tips_state" != new ] || tips_load
      if [ "$tips_state" != ok ]; then evr unverifiable:ls-remote
      elif grafts_at "$c"; then evr unverifiable:rev-list
      elif tips_here && pos="$(cr_heads=$heads counted_refs "$c")"; then   # a linked worktree counts HEAD and refs/heads/*, a clone every ref (rule C)
        tips_ok=1
        # shellcheck disable=SC2046,SC2086
        if d="$(rga rev-list HEAD $pos --not $(cut -f1 "$box/ctips") 2>/dev/null)"; then
          if [ -z "$d" ]; then ev_unpushed=0; else evr local-commits; ev_unpushed="$(printf '%s\n' "$d" | grep -c .)"; fi
        else evr unverifiable:rev-list; fi
      else evr unverifiable:rev-list; fi
    else evr unverifiable:ls-remote; fi   # a clone of another origin is not judged against this repository's tips: its own origin never starts a transport
    if [ "$pulls_ok" = 1 ]; then   # check 4
      if refs="$(rg for-each-ref --format='%(refname:short)' refs/heads 2>/dev/null)"; then
        if [ -z "$items" ]; then
          for b in $refs; do
            case "$b" in wip/[0-9]*-*) n="${b#wip/}"; n="${n%%-*}"; case "$n" in *[!0-9]*) ;; *) items="$items $n" ;; esac ;; esac
          done
          [ -n "$items" ] || items=0
        fi
        pr=1
        for n in $items; do
          # shellcheck disable=SC2086
          open_pr_for "$n" $refs; r=$?
          case $r in 0) pr=0; break ;; 1) ;; *) pr=2; break ;; esac
        done
        case $pr in 0) evr open-pr ;; 2) evr unverifiable:pulls ;; esac
      else evr unverifiable:git; fi
    elif [ "$note_pulls" = 1 ]; then evr unverifiable:pulls; fi
    # check 5: every stash entry (stash list --format=%H, and refs/stash when it stands) must be reachable from an advertised tip (rule P); a disposition is no proof
    if rg stash list --format=%H > "$box/stashes" 2>/dev/null && d="$(rg for-each-ref --format='%(objectname)' refs/stash 2>/dev/null)"; then
      ev_stash=0; roots=''
      while IFS= read -r sha; do
        [ -n "$sha" ] || continue
        ev_stash=$((ev_stash + 1)); roots="$roots $sha"
      done < "$box/stashes"
      if [ -n "$d" ]; then roots="$roots $d"; [ "$ev_stash" != 0 ] || ev_stash=1; fi
      if [ -n "$roots" ]; then
        if [ "$tips_ok" != 1 ]; then evr stash   # no list of advertised tips: nothing proves an entry
        # shellcheck disable=SC2046,SC2086
        elif d="$(rga rev-list $roots --not $(cut -f1 "$box/ctips") 2>/dev/null)"; then [ -z "$d" ] || evr stash
        else evr unverifiable:stash; fi
      fi
    else evr unverifiable:stash; fi
  fi   # a folder that cannot be read as itself reads nothing of the repository (unverifiable:git above); the process and lock checks need no git
  if [ "$lsof_ok" = 0 ]; then evr unverifiable:lsof; elif cwd_under "$p" "$c"; then evr active:lsof; fi   # check 6
  gp="$(glob_escape "$gd")"
  find "$gd" \( -path "$gp/sdg-runs" -o -path "$gp/codex-role-tmp" \) -prune -o -name '*.lock' -print > "$box/locks" 2>/dev/null || evr unverifiable:lock
  [ ! -s "$box/locks" ] || evr active:lock
  if [ "$ok" = 1 ]; then
    # the launcher's role clones inside this clone: one word each however many clones give it; after the lock check, before the owner clause.
    role_clones "$gd" "$tips_ok"
    # a part of the repository that the move would carry unread (a populated or deinitialised submodule, a linked worktree, any entry of the git directory that is on no
    # list, rule L) is named, never guessed; a linked worktree of this checkout has its private directory listed (a main worktree's git directory is a clone's)
    k=worktree; [ -f "$gd/commondir" ] || k=clone
    unread_probe "$c" "$gd" "$k" || evr unverifiable:git
  fi
  [ "$rc_dirty" = 0 ] || evr role-clone:dirty
  [ "$rc_commits" = 0 ] || evr role-clone:local-commits
  [ "$rc_stash" = 0 ] || evr role-clone:stash
  [ "$rc_lock" = 0 ] || evr role-clone:lock
  [ "$rc_unread" = 0 ] || evr role-clone:unread
  [ "$un_sub" = 0 ] || evr unread:submodule
  [ "$un_wt" = 0 ] || evr unread:worktree
  [ "$un_gd" = 0 ] || evr unread:git-dir
  [ "$rc_bad" = 0 ] || evr unverifiable:role-clone
  if [ "$stake" = 1 ] && [ "$tips_ok" = 1 ]; then   # what already holds HEAD: remote heads by name, merged PRs as pr<N>
    hit=''
    while IFS=$'\t' read -r sha name; do
      [ -n "$sha" ] || continue
      rga merge-base --is-ancestor HEAD "$sha" 2>/dev/null && hit="${hit:+$hit,}$name"
    done < "$box/ctips"
    ev_heldby="${hit:-none}"
  fi
}
check_resource() { # one resource: line
  local line="$1" kind path owner agent item scope reasons="" gd r stake=0 reader
  kind="$(kv "$line" kind)"; path="$(kv "$line" path)"; owner="$(kv "$line" session)"
  agent="$(kv "$line" agent)"; item="$(kv "$line" item)"; item="${item#\#}"; scope="$(kv "$line" scope)"
  ev_unpushed=unknown; ev_dirty=unknown; ev_stash=unknown; ev_heldby=unknown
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

  # due event
  if [ "$pulls_ok" = 0 ]; then
    add unverifiable:pulls
  elif [ "$scope" = release ]; then
    if ! pr_merged_release "$item"; then
      case "$(issue_state "$item")" in   # an unavailable lifecycle answer is unverifiable for either scope (addendum 9, point 2), never not-due
        closed) has_disposition "$path" || add closed-unmerged ;;
        open) add not-due ;;
        *) add unverifiable:issue ;;
      esac
    fi
  elif ! pr_merged_item "$item"; then
    case "$(issue_state "$item")" in
      closed) has_disposition "$path" || add closed-unmerged ;;
      open) add not-due ;;
      *) add unverifiable:issue ;;
    esac
  fi

  case "$kind" in
    stash)
      # a standalone stash SHA has no intact folder to move (rule N): kept whatever else holds, with its own evidence beside the word
      if ! git -C "$top" stash list --format=%H > "$box/stashes" 2>/dev/null; then add unverifiable:stash
      elif ! has_line "$box/stashes" "$path"; then add unverifiable:missing
      elif ! has_disposition "$path"; then add stash; fi
      add trash:not-movable-intact ;;
    scratch)
      if [ ! -d "$path" ]; then add unverifiable:missing; else
        if [ "$lsof_ok" = 0 ]; then add unverifiable:lsof; elif cwd_under "$path" "$canon_path"; then add active:lsof; fi
        [ "$owner" = "$session" ] || { [ -n "$agent" ] && agent_returned "$agent"; } || owner_lifted "$scope" "$item" "$path" || add active:owner-unverified
      fi ;;
    *)
      # a clone and a linked worktree are read in their own folder (rule E): a clone only when its .git is what git clone makes, so its git
      # directory is <clone>/.git, and a linked worktree through the git directory that git names for it
      reader=clone; gd="$canon_path/.git"
      if [ "$kind" = worktree ]; then reader=own; gd="$(git_dir_of "$canon_path")" || gd=''; fi
      if [ ! -d "$path" ] || [ -z "$gd" ]; then
        add unverifiable:git
      else
        case ",$reasons," in *,closed-unmerged,*) stake=1 ;; esac
        git_evidence "$path" "$canon_path" "$gd" "$item" "$stake" 0 "$reader"
        while IFS= read -r r; do [ -z "$r" ] || add "$r"; done <<< "${ev//,/$nl}"
        # rule N: a linked worktree's index, HEAD and administrative data lie in the shared repository, outside its folder; a clone whose Git data lies outside likewise
        if [ "$kind" = worktree ] || outside_layout "$canon_path"; then add trash:not-movable-intact; fi
        [ "$owner" = "$session" ] || { [ -n "$agent" ] && agent_returned "$agent"; } || owner_lifted "$scope" "$item" "$path" || add active:owner-unverified
      fi ;;
  esac
  if [ -z "$reasons" ]; then out+=("due $path item=#$item"); printf 'due\t%s\n' "$path" >> "$box/verd"
  else
    out+=("keep $path item=#$item reason=$reasons"); printf 'keep\t%s\n' "$path" >> "$box/verd"
    case ",$reasons," in   # what is at stake and the line to complete, never a due line (A108 D5)
      *,closed-unmerged,*)
        case "$kind" in clone|worktree) out+=("at-stake $path item=#$item unpushed=$ev_unpushed dirty=$ev_dirty stash=$ev_stash held-by=$ev_heldby") ;; esac
        out+=("suggest resource-disposition: path=$path disposition=<archive:<ref>|patch:<path>|discard> decision=<URL>") ;;
    esac
  fi
}
while IFS= read -r l; do check_resource "$l"; done < "$box/res"

# --- 5. unrecorded: worktrees of this checkout, clones and other directories under --scan ------
# Each is reported with one evidence line (A108 D5). Evidence is advice, never a removal reason: it never ends the run incomplete.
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
scan_kind() { # dir -> clone (a plain clone of this checkout's repository), other (another project's clone), directory (no .git) or gitfile (a .git that is no plain clone's)
  # Position and file type decide, no git runs and no repository is discovered from the directory: a `.git` at the scan root
  # or above it is never read for its children.
  local g="$1/.git"
  if [ -L "$g" ] || { [ -e "$g" ] && [ ! -d "$g" ]; }; then echo gitfile; return 0; fi
  [ -d "$g" ] || { echo directory; return 0; }
  if [ -f "$g/config" ] && [ ! -L "$g/config" ] && [ -f "$g/HEAD" ] && [ ! -L "$g/HEAD" ]; then
    if same_repo "$1"; then echo clone; else echo other; fi
  else echo gitfile; fi
}
in_roots() { # physical-path -> 0 when the path lies strictly inside a root of this run (the temporary directory or a --scan root), by device and inode (rule I)
  # Decision 135, option A: in-folder Git belongs to the cleanup account's trust, which is the managed clones, their launcher children and the operator's own
  # inventory roots. A link under a --scan root that leads out of every root is no entry of that root: nothing of its target is trusted, so no git runs there.
  # The argument is the entry's physical path, resolved ONCE by the caller (norm) and passed on to the reader: this check never resolves an alias again, and gx enters that same path
  # (A108 addendum 9 amendment 2, "Directory identity and evidence").
  local r
  has_ctl "$1" && return 1
  while IFS= read -r r; do
    [ -n "$r" ] && [ "$r" != / ] && under "$1" "$r" strict && return 0
  done < "$box/roots"
  return 1
}
report_unrecorded() { # path kind(worktree|clone|directory) [reason of a directory whose .git is no plain clone's] [physical path: resolved once by the caller, in_roots proved it]
  has_ctl "$1" && { note "unrecorded path with a control character: $(printf '%s' "$1" | tr -c ' -~' '?')"; return 0; }
  local n="${4:-}" reasons=none gd
  [ -n "$n" ] || n="$(norm "$1")" || n="$1"
  [ "$n" = "$top_n" ] || [ "$n" -ef "$top" ] && return 0
  seen_dir "$n" && return 0
  printf '%s\n' "$n" >> "$box/seen"
  out+=("unrecorded $1")
  if [ "$2" = directory ]; then   # no git evidence exists for it: only a process in it
    reasons="${3:-}"
    if [ "$lsof_ok" = 0 ]; then reasons="${reasons:+$reasons,}unverifiable:lsof"; elif cwd_under "$1" "$n"; then reasons="${reasons:+$reasons,}active:lsof"; fi
    [ -n "$reasons" ] || reasons=none
  elif [ "$2" = clone ]; then   # read in its own folder, when its layout is what git clone makes: its own git directory is <clone>/.git
    git_evidence "$1" "$n" "$n/.git" '' 0 1 clone
    [ -z "$ev" ] || reasons="$ev"
  elif gd="$(git_dir_of "$n")"; then   # a linked worktree of this checkout
    git_evidence "$1" "$n" "$gd" '' 0 1 own
    [ -z "$ev" ] || reasons="$ev"
  else reasons=unverifiable:git; fi
  out+=("evidence $1 kind=$2 group=$(group_of "$1") reasons=$reasons")
}
if [ "$log_failed" = 0 ]; then
  if [ "$wt_ok" = 1 ]; then
    while IFS= read -r w; do report_unrecorded "$w" worktree; done < "$box/wts"
  fi
  for s in ${scans[@]+"${scans[@]}"}; do
    [ -n "$s" ] && [ -d "$s" ] || continue
    for sub in "$s"/*/; do
      sub="${sub%/}"; [ -d "$sub" ] || continue
      k="$(scan_kind "$sub")"
      if has_ctl "$sub"; then   # not an exact path: dropped; only a clone of this repository ends the run incomplete, as before
        if [ "$k" = clone ]; then report_unrecorded "$sub" clone
        else echo "role-resources.sh: unrecorded directory with a control character: $(printf '%s' "$sub" | tr -c ' -~' '?')" >&2; fi
      else
        case "$k" in
          clone)
            # a matching clone is read in place only when it lies inside a root of this run; a link that leads out of the roots gets its filesystem and
            # process evidence and unverifiable:git (the origin read in scan_kind is data only; no git runs in the target)
            # The alias is resolved once (vn): the root check judges that physical path, and the reader gets the same one, so a rebound alias cannot select another directory.
            if vn="$(norm "$sub")" && in_roots "$vn"; then report_unrecorded "$sub" clone '' "$vn"; else report_unrecorded "$sub" directory unverifiable:git; fi ;;
          other) ;;   # another project's checkout stays unlisted
          gitfile) report_unrecorded "$sub" directory unverifiable:git ;;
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

for l in ${out[@]+"${out[@]}"}; do
  case "$l" in
    'due '*)
      if [ "$incomplete" = 1 ]; then echo "keep ${l#due } reason=unverifiable:run"; continue; fi
      # Rule I, one verdict per resource, the strictest: when any record of this run keeps a directory, no due line is printed for it,
      # whatever the spelling (a link, another letter case) and the same spelling included. A reader that matches the printed paths
      # then never sees a due line next to a keep line of the same directory. A stash is the same stash by its SHA.
      sp="${l#due }"; sp="${sp%% item=#*}"
      held_by_keep "$sp" || echo "$l" ;;
    *) echo "$l" ;;
  esac
done
if [ "$incomplete" = 1 ]; then echo 'result=incomplete'; else echo 'result=complete'; fi
exit 0

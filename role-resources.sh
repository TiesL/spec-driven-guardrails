#!/usr/bin/env bash
# On-request, advisory report on temporary role resources (clone, worktree,
# scratch directory, stash): A68 / #726, #787. Read-only: gh GETs, git reads, lsof.
# No fetch, no ref update, no removal, no log write. Removal is the
# orchestrator's or the cleanup session's, from a `due` line (skills/role-contracts, Temporary role resources).
# A108 / #1065: check 6's owner clause does not apply to a resource whose item's PR is merged into main
# (scope=release: whose release PR is) or whose path a valid resource-disposition covers (its decision a URL of the
# form https://<dotted host>[:<port>]/<path>, never a placeholder); no other check is lifted.
# A clone record of the checkout the reporter runs in is kept with reason=self, not rejected. Check 3 also counts the
# tip of a merged PR's refs/pull/<n>/head. The lock check skips <git dir>/sdg-runs and codex-role-tmp, except that a clone
# the launcher made at <git dir>/sdg-runs/<issue>/<run>/clone is read as part of the clone that holds it (A108 addendum 2):
# role-clone:dirty, role-clone:local-commits, role-clone:stash, role-clone:lock, role-clone:unread, or unverifiable:role-clone.
# Extra output, never `due`: an `evidence` line after each unrecorded path, an `at-stake` and a `suggest` line after each
# closed-unmerged keep. One helper (git_evidence) serves recorded resources, unrecorded paths and the at-stake line.
# Every git call has optional locks off: a report never refreshes an index.
# A108 addendum 3 (Design P), the rules this report keeps, each stated once:
#   T  Git runs with a repository's own configuration only in the checkout the reporter runs in and its linked worktrees. Every
#      other repository (a recorded clone, a clone or directory under --scan, a role clone) is untrusted input: no git process has it
#      as its working directory, as -C or as a place to discover a repository from. It is read through a view that the reporter builds
#      in its own box (vb): a config the reporter writes (four filesystem booleans read as data, no program), links to the objects,
#      refs, packed-refs and logs, copies of HEAD and the index. A part that no read covers (a populated submodule, a linked worktree)
#      is named: unread:submodule, unread:worktree, role-clone:unread. A shape that is not what git clone makes is unverifiable:git.
#   C  Check 3 counts HEAD and every ref of a clone except refs/stash, refs/remotes/origin/* and a tag that origin has with the same
#      object; a role clone is counted the same way, through its holder.
#   I  Two paths are one directory when their device and inode are the same (-ef), never by spelling. One verdict per directory,
#      the strictest: no due line names a directory that a keep line of the same run names, the same spelling included.
#   R  A run reads one repository: the API (gh api repos/{owner}/{repo}), the checkout's origin and each clone's origin must name
#      it. ls-remote runs once, in this checkout. A run that cannot show it reads nothing from gh (the state of gh being unavailable).
#   G  A Pipeline log comment is one whose body matches the heading rule of pipeline-log-fields.sh. A registry line that sits in no
#      recognised comment of an issue that has no recognised log is an unread registry: the run is incomplete.
# A108 addendum 4 (Design Q) and addendum 5 (Decision 94), four more rules and the worktree ref set:
#   L  A resource reads due only when every direct entry of the git directory that its removal deletes (a clone's .git, a role clone's
#      .git, a linked worktree's private directory) is on the list for its kind (gd_listed). modules and worktrees (a worktree's refs)
#      count when empty. Any other entry is kept: modules with an entry unread:submodule, worktrees with an entry unread:worktree,
#      anything else unread:git-dir (role-clone:unread on the holder), a directory that cannot be listed unverifiable:git. An unfinished
#      operation (rebase-merge, MERGE_HEAD, ...) is on no list. These are plain keeps: the run stays complete, the names go to standard error.
#   X  A git process on a view takes its configuration from the view's config and the command line only: vg closes the account's global
#      and system files and the GIT_CONFIG_* variables, and once per run a probe (config --list --show-scope) must show every value
#      as local or command, else no view is read (unverifiable:git). Four values of the account cross as data under rule Y: core.excludesFile,
#      core.attributesFile (each with git's default when unset), core.autocrlf and core.eol, read in this checkout.
#   H  No due line names a directory (rule I) or a stash that an unread registry line names: a line that starts with `resource: ` in a
#      comment of the login that is no recognised log, in an issue on the command line, with exactly one non-empty path= word, and that no
#      accepted record accounts for (same path text, same item). The resource reads keep ... unverifiable:registry and the run is
#      incomplete. The pass runs over the due lines before rule O, so a held path says why.
#   U  The view holds a copy of <git dir>/info/exclude (a pattern list) and of <git dir>/info/attributes (attribute assignments), no program in
#      either, each when info is a real directory and the file a regular file, no link, and nothing else of info.
#      An info/exclude that is not carried exactly also leaves out the global ignore file (rule Z point 6 (a)).
# A108 addendum 6 (Design Y), one more rule:
#   Y  The reference is the account's own `git status --porcelain` in the clone: a view ignores no more than it and converts no more than it.
#      The account's value of core.excludesFile, core.attributesFile, core.autocrlf and core.eol is the one that wins among the scopes system,
#      global and command; the checkout's local and worktree scope never counts. Every view names both files, the account's file or an empty
#      one (/dev/null), and git's default (XDG_CONFIG_HOME/git/<name> when that is not empty, else HOME/.config/git/<name>) is named by the
#      reporter, never left to the view's git. The ignore file is also empty where info/exclude is not carried exactly (rule Z point 6 (a)).
#      A key that is set to a value that cannot be written exactly (relative, empty, a control character,
#      a double quote or a backslash; a conversion value outside the fixed sets) gives the empty file, never the default, for the ignore file; for the
#      attributes file the views close (rule Z point 4), as they do for a path that names an entry that is not a regular file (acct_file tests the kind, never opens it). A clone whose own config
#      (read as data) names a key or holds an include gets no account value for that key, except that the account's command-scope core.attributesFile beats a clone's own (rule Z point 4 (a)),
#      and a clone that holds an include is kept (rule Z point 5). The conversion values cross as a group, only beside an
#      attributes file that the reporter knows exactly (the account's file at a path that names a regular file, or no entry at the path): an attribute can switch a conversion off.
#   A linked worktree counts HEAD and refs/heads/* (P3); removing it loses no other ref of the shared repository.
# A108 addendum 7 (Design Z) and its amendment 1, one more rule:
#   Z  A source is anything that can make the account's own `git status --porcelain` read a clone differently from a view, other than the clone's own
#      files that the view holds. A source that lets the view show less is carried, or keeps the clone, or closes the views, or is a named residual.
#      1 An index entry with the skip-worktree bit (git ls-files -t: S) keeps the clone: unread:skip-worktree, a role clone gives its holder role-clone:unread.
#        No sparse key is read or carried; the bit is read from the view's copy of the index.
#      2 An account (scope system, global or command) that sets attr.tree, in any form, closes the views: unverifiable:git, a role clone unverifiable:role-clone,
#        one line of advice on standard error. The reporter checkout's own scope, and GIT_ATTR_SOURCE, close nothing.
#      3 A view takes each of the four booleans in git's order: the account's command scope first, the clone's own config second and, for core.ignorecase and core.precomposeunicode,
#        the account's system or global value third. The account's values are read in this checkout, once per run, never through GIT_CONFIG (the legacy variable
#        that `git config` alone reads, and the account's own git ignores).
#      4 (amendment 3) A stand-in (the empty file, no line, git's default) is a disposition only for a source that is monotone: its lack makes the view show at least what the account's
#        git shows. The ignore file and the conversion values are monotone and keep theirs. The account's global attributes file is two-sided (it can switch a conversion off as well
#        as on), so where the reporter cannot name exactly the file that the account's git reads (acct_attr_known is not yes: core.attributesFile relative, empty, or a path with a
#        control character, a double quote or a backslash, an unset one whose default path cannot be named, or a path that names an entry that is not a regular file, (b) below) the views close: unverifiable:git, a role clone unverifiable:role-clone,
#        the run incomplete, one line of advice on standard error that names core.attributesFile. The test is made when the first view is asked for, never at the start.
#        (amendment 4) A stand-in has a set: every source that git's order can put in that slot in that clone, given only what the reporter knows there, never what the condition that
#        selects it suggests. It is a disposition only where each member of the set is read as nothing (exact), is monotone, or is named in R19. (a) A clone's own say on a slot counts
#        only where git's order lets it: where the account's value of core.attributesFile is of scope command, the view takes it over the clone's own value (a clone that names the key
#        itself, with no include, is R19 only where the account's value is not of scope command). (b) Known, none means that no entry exists at the path P that the account's git opens (the
#        exact value, or git's exact default): `[ ! -e P ]`, which follows a link as git's open does. A regular file (`[ -f P ]`) is F, and any other entry (a directory, a named pipe, a
#        device, a link to one) is unknown: for the attributes file the views close, for the ignore file the empty file stands. acct_file tests the kind and never opens P (a pipe blocks).
#      5 (amendment 4) A clone whose own config holds an include (include.path, includeIf.*.path) or cannot be read as data is kept: unread:config. The reporter reads that file as data and
#        follows no include, so neither a value that the view takes from it nor a stand-in that it selects is shown to be its owner's reading, for any key. A plain keep, like
#        unread:skip-worktree: the view is still built and read, the other reasons are added, the run stays complete, a role clone gives its holder role-clone:unread and an unrecorded
#        clone's evidence line lists the word. The checkout and its linked worktrees are read in place and are not covered.
#      6 (amendment 5) A stand-in is judged with what the view holds below it in git's order. (a) The ignore order is a top segment: where info/exclude is not carried exactly,
#        the view's global ignore file is empty too. It is exact when copied by rule U, when no entry (a link included) is at info, or when info is a real directory with no
#        entry at info/exclude. Any other shape leaves the layer out; no link is followed. (b) No omission in the attribute order is monotone: every layer is carried exactly,
#        closes, keeps, or is R19. (c) A configuration stand-in is git's default; core.precomposeunicode is two-sided and crosses in git's order as core.ignorecase does (point 3).
#      7 (amendment 6) Establish git's read context before discovery: a present repository, index, object, ref or graph selector, an attributes path override,
#        GIT_TEST_* or an unsupported GIT_ATTR_NOSYSTEM spelling closes the whole run, even when empty or naming the default. The fixed floor is lib/git-env.sh's;
#        after its checks, git's --local-env-vars inventory is read once. An unavailable floor, failed or unusable inventory, or a present unplaced name closes too:
#        result=incomplete alone, exit 0, one unverifiable:git diagnostic naming each blocker once without values, no registry read or repository git call.
#        J48's carried inputs retain their existing paths; rule X's first-view probe still follows this preflight.
# A108 addendum 8 (Design J), the OR20 step after Review rounds 5 and 6, one more rule:
#   J  The account's value of a key is read in one form, for all nine keys that the reporter reads from the account (the four of rule Y, attr.tree and the four booleans):
#      one `git config -z --show-scope [type] --get-all <key>` in this checkout, through agit. Git labels each value that it read with its scope, and the reporter takes
#      that label as given, telling a scope by no other means: no read with --local or --worktree, no read of extensions.worktreeConfig. The account's value is that of the
#      last record labeled system, global or command, and its label is the scope that Z11 needs. A record labeled local or worktree is this checkout's own and never counts,
#      so this checkout's own configuration is invisible to every verdict and closure (the direction test), whatever its value holds. The output is split at NUL only, never
#      at a byte a value can hold.
#      5 (amendment 1) The answer of a read is proved, never defaulted: it starts at fail and is unset or a value only on three proofs. (1) The capture file opened and git started
#        (a redirection that fails runs nothing, and the shell's status 1 is not git's "no such key"). (2) Git's own status is 0 or 1: 1 is unset (nothing is read back), a status
#        above 1 fails. (3) For status 0 the read-back reached the end record that the group writes after git in the same redirection, and nothing follows it. A failure is not listed:
#        a read that shows no proof fails, whatever the cause (a failed open, a directory in the path, a file that is empty or short, a label that is none of the five, a label
#        without its value, a record after the end record). A fail closes the views for every key, as a found attr.tree does (unverifiable:git, a role clone unverifiable:role-clone,
#        the run incomplete), with a line of advice that names the key. No value (nov) is one case only: a winner that holds a control character.
#      6 (amendment 2) The checkout's place is invisible. The account is read in this checkout, and a place that git resolves against the directory it runs in names one file here and another
#        in a clone. GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM and XDG_CONFIG_HOME are each relative when set, not empty and not beginning with /. A run in which one is relative reads no view:
#        unverifiable:git, a role clone unverifiable:role-clone, the run incomplete, no due line, one line of advice on standard error that names each relative variable. The test is of
#        the form only: no file is read, no git is run, git's precedence between the three is not copied, and a set and empty value (it names no file) is not relative. It is made once,
#        when the first view is asked for, never at the start: a read in place (this checkout and its linked worktrees, by the account's own git) and a run with no clone are unchanged.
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

git_read_context() { # rule Z point 7 (J47/J48): prove the inherited selection before the first repository read
  local GIT_LOCAL_ENV_FLOOR='' names n phase inventory blocked=''
  # Load the trusted sibling's floor, never the isolation helper's filtered/fallback inventory: a failed list must close here.
  # shellcheck source=lib/git-env.sh
  if ! . "$(dirname "${BASH_SOURCE[0]}")/lib/git-env.sh" 2>/dev/null || [ -z "$GIT_LOCAL_ENV_FLOOR" ]; then
    echo 'role-resources.sh: git environment floor unavailable (unverifiable:git); restore the trusted library before retrying' >&2
    return 1
  fi
  # The floor is shared with the environment clearer. J48 adds selectors that git need not list; presence, never their value, decides.
  names="$GIT_LOCAL_ENV_FLOOR GIT_NAMESPACE GIT_REFERENCE_BACKEND GIT_REF_PARANOIA GIT_COMMIT_GRAPH_PARANOIA
GIT_NO_LAZY_FETCH GIT_QUARANTINE_PATH GIT_ATTR_GLOBAL GIT_ATTR_SYSTEM GIT_ATTR_NOSYSTEM ${!GIT_TEST_@}"
  for phase in fixed inventory; do
    if [ "$phase" = inventory ]; then
      # The sentinel preserves trailing blank records, and && preserves git's failure even if it printed a plausible list.
      if ! inventory="$(git rev-parse --local-env-vars 2>/dev/null && printf x)"; then
        echo 'role-resources.sh: git environment inventory failed (unverifiable:git); retry once git can list its repository-local names' >&2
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
        GIT_ATTR_NOSYSTEM)
          case "${!n}" in ''|0|1|[fF][aA][lL][sS][eE]|[tT][rR][uU][eE]|[nN][oO]|[yY][eE][sS]|[oO][fF][fF]|[oO][nN]) continue ;; esac ;;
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

# a $(...) capture strips trailing newlines, so a path is captured with a sentinel (invariant E)
top="$(git rev-parse --show-toplevel 2>/dev/null && printf x)" || { echo 'role-resources.sh: not inside a git checkout' >&2; exit 1; }
top="${top%x}"; top="${top%?}"
# The box (views, lists) lies in the temporary directory that TMPDIR names whenever that directory exists: a bare `mktemp -d` is
# not the same on every platform, and the report promises nothing is left there. A TMPDIR that does not exist falls back as before.
box="$(mktemp -d "${TMPDIR:-/tmp}/role-resources.XXXXXX" 2>/dev/null)" || box="$(mktemp -d)" || exit 1
trap 'rm -rf "$box"' EXIT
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
# only when its own origin names it too.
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
: > "$box/res"; : > "$box/disp"; : > "$box/removed"; : > "$box/dispatch"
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
    # grep status 1 is "no match"; 2 or more is an unreadable log
    for g in res disp removed dispatch; do
      case "$g" in
        res) k='resource: ' ;; disp) k='resource-disposition: ' ;;
        removed) k='resource-removed: ' ;; *) k='dispatch: ' ;;
      esac
      grep "^$k" "$box/log.$n" >> "$box/$g"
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
has_removed() { # path -> 0 when a resource-removed: line names exactly this recorded path (anchored on path and head=)
  awk -v p="resource-removed: path=$1 head=" 'index($0, p) == 1 { f = 1 } END { exit !f }' "$box/removed"
}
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
    # A worktree that git no longer lists was removed. Only a resource-removed: line for it keeps the record valid, and
    # check_resource then hides it. Without that line the record stays invalid and the run incomplete (fail-closed; A108 M5).
    grep -qxF -- "$c" "$box/wts_n" || { [ ! -e "$p" ] && has_removed "$p"; } || return 1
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
git_dir_of() { # path -> its absolute git directory, exact; non-zero when git cannot read it or it has a control character
  local g; g="$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null && printf x)" || return 1   # sentinel: invariant E
  g="${g%x}"; g="${g%?}"
  ! has_ctl "$g" || return 1
  printf '%s' "$g"
}
glob_escape() { printf '%s' "$1" | sed 's/[][\*?]/\\&/g'; }   # a path inside a find -path pattern is compared exactly (invariant E)
# Rule T. Only this checkout and its linked worktrees are read in place. Every other repository is untrusted input (a role
# writes its own .git, and git runs the programs that a configuration names, a hook, a filter, a submodule's configuration), so no git
# process has it as working directory, as -C or as a place to discover one from, and none reads its configuration. Git reads a
# view in the box (vb): a config that the reporter writes (never copied), copies of HEAD and the index (cp -p: the index keeps its
# modification time, so a racily clean entry stays detectable) and links to the repository's objects, refs, packed-refs and logs.
# Anything that is not what git clone makes (a gitfile, a link, the wrong file type) is unverifiable, never clean.
cfg_get() { # config-file key [--bool] -> the value of one key, read as data: that file only, no include, no repository, no program
  local v
  v="$(git -C "$top" config --file "$1" --no-includes ${3:+"$3"} --get "$2" 2>/dev/null && printf x)" || return 1   # sentinel: invariant E
  v="${v%x}"; v="${v%?}"
  ! has_ctl "$v" || return 1
  printf '%s' "$v"
}
same_repo() { # clone work tree -> 0 when the clone's own origin (read as data) names the repository of this checkout (rule R)
  local u; u="$(cfg_get "$1/.git/config" remote.origin.url)" || return 1
  [ -n "$u" ] && [ -n "$origin_key" ] && [ "$(repo_key "$u")" = "$origin_key" ]
}
# Rule Y (A108 addendum 6): the account's own `git status` in a clone is the reference. A view ignores no more than it, and converts no more than it.
# The account's value of a key is the one that wins among the scopes system, global and command: the checkout's own local and worktree scope is
# never a clone owner's. The view always names its ignore file and its attributes file (the account's file F, or an empty one), so its git finds no
# global file that the reporter did not name. A value that cannot be written exactly gives the empty file, never git's default.
acct_ign=''; acct_attr=''; acct_attr_known=no; acct_attr_scope=''; acct_crlf=''; acct_eol=''; acct_state=new
acct_tree=0; acct_cmd=''; acct_ic=''; acct_pu=''   # rule Z: attr.tree is set in a scope of the account; the config lines of the command-scope booleans; the account's system or global core.ignorecase and core.precomposeunicode
acct_fail=''   # rule J point 5: the keys whose read of the account failed (acct_read), space separated; any of them closes the views
agit() { env -u GIT_CONFIG git -C "$top" "$@"; }   # the account's own reads, in this checkout: the legacy GIT_CONFIG makes `git config` read that one file and no other, and the account's own git ignores it
exact_path() { # path -> 0 when the reporter can write it into a configuration file exactly: absolute, no control character, no double quote, no backslash
  case "$1" in /*) ;; *) return 1 ;; esac
  ! has_ctl "$1" || return 1
  case "$1" in *\\*|*\"*) return 1 ;; esac
}
acct_read() { # key [git-config-option] -> $ar_st: unset (git ran and no scope of the account sets it), value ($ar_val: the winning value, $ar_scope: its scope: system, global or command), nov (the winner holds a control character) or fail (the answer is not proved: the views close); see rule J
  # Rule J (A108 addendum 8 and its amendment 1): the one form for every key that the reporter reads from the account. One `git config -z --show-scope` call, in this checkout and
  # through agit, prints each value that git read as its scope label, a NUL, the value and a NUL (git states the scope: nothing here derives it). The account's
  # value is the last record labeled system, global or command; a record labeled local or worktree is this checkout's own and never counts, whatever its value holds,
  # whether extensions.worktreeConfig is on and whatever the command scope says of it. The output is split at NUL only, never at a byte a value can hold. The answer is
  # proved, never defaulted: it starts at fail and is unset or a value only on three proofs (point 5), and no failure is listed. The probe of rule X (config --show-scope on
  # the view) is the one per run that S1131 counts; these calls run in this checkout, never on a view.
  #   1 The capture file opened and git started: `ran` is set by the first command of the group, so a redirection that fails (which runs nothing, with the shell's status 1) is no answer of git.
  #   2 Git's own status is 0 or 1: 1 is unset (git ran and no scope sets the key; nothing is read back), a status above 1 (a value that does not fit the type included) fails.
  #   3 For status 0 the read-back reached the end record that the group writes after git, in the same redirection (a failed open writes none), and nothing follows it: the open of the
  #     read-back failed, a directory or another file stands in the path, the file is short, a read ended early, a label is none of the five, a label has no value, all fail.
  # nov is one case only: a winner that holds a control character (the value exists and cannot be written exactly). fail is recorded in acct_fail, which closes the views.
  local f="$box/acct.v" grc=0 s='' v ran=no end=no st='unset' val='' sc=''
  ar_st=fail; ar_val=''; ar_scope=''
  # grc is saved first: the status of the group is the status of its last command, the printf. The group runs in this shell, so `ran` shows whether the open succeeded and git was started.
  { ran=yes; agit config -z --show-scope ${2:+"$2"} --get-all "$1"; grc=$?; printf 'end\0\0'; } > "$f" 2>/dev/null
  if [ "$ran" != yes ]; then :   # proof 1 does not hold: no answer of git, so no key is shown to be unset
  elif [ "$grc" = 1 ]; then ar_st='unset'   # proof 2: git started and no scope sets the key; the end record is not read
  elif [ "$grc" = 0 ]; then
    while IFS= read -r -d '' s; do
      [ "$end" = no ] || { s=x; break; }   # a record after the end record
      IFS= read -r -d '' v || { s=x; break; }   # a label without its value (or an unfinished one)
      case "$s" in
        system|global|command) st=value; val="$v"; sc="$s" ;;   # a later value wins; the command scope is read last
        local|worktree) ;;   # the reporter checkout's own: no clone's owner reads it
        end) [ -z "$v" ] || { s=x; break; }; end=yes ;;
        *) s=x; break ;;
      esac
      s=''
    done < "$f"
    if [ "$end" = yes ] && [ -z "$s" ]; then   # proof 3: the end record was read, nothing follows it and no record is unfinished (s holds what is left)
      ar_st="$st"
      [ "$st" != value ] || { if has_ctl "$val"; then ar_st=nov; else ar_val="$val"; ar_scope="$sc"; fi; }
    fi
  fi
  [ "$ar_st" != fail ] || acct_fail="${acct_fail:+$acct_fail }$1"
}
acct_file() { # key default-name -> $af_path: the account's global file of that kind (F; '' is the empty file); $af_known: yes when the reporter knows exactly which file its owner's git reads (F, or no entry at the path), else no; $af_scope: the scope that won (system, global or command; '' for git's default). For the attributes file, no closes the views (rule Z point 4); for the ignore file, no gives the empty file (monotone)
  local v=''
  af_path=''; af_known=no; af_scope=''
  acct_read "$1" --type=path
  case "$ar_st" in
    value) af_scope="$ar_scope"; exact_path "$ar_val" && v="$ar_val" ;;
    unset)   # git's default: $XDG_CONFIG_HOME/git/<name> when that is set and not empty, else $HOME/.config/git/<name>; a relative or unset one is unknown
      if [ -n "${XDG_CONFIG_HOME:-}" ]; then v="$XDG_CONFIG_HOME/git/$2"
      elif [ -n "${HOME:-}" ]; then v="$HOME/.config/git/$2"
      fi
      exact_path "$v" || v='' ;;
  esac
  # Rule Z point 4 (b), amendment 4: P is the exact path that the account's git opens, the value or git's default. Only its kind is tested, here and never by an open (a named pipe
  # gives each open its own bytes, and one with no writer stops the run): a regular file, through a link as git's open follows it, is F; no entry at all (a link to nothing is none)
  # is known, none; any other entry (a directory, a named pipe, a socket, a device, a link to one of them) is unknown, for what git reads from it is not the reporter's to judge.
  if [ -z "$v" ]; then :
  elif [ -f "$v" ]; then af_path="$v"; af_known=yes
  elif [ ! -e "$v" ]; then af_known=yes
  fi
}
acct_values() { # -> $acct_ign, $acct_attr, $acct_attr_known, $acct_attr_scope, $acct_crlf, $acct_eol: the account's four values that cross to a view as data (rule Y); $acct_tree, $acct_cmd, $acct_ic, $acct_pu (rule Z); read once in this checkout
  local k v
  [ "$acct_state" = new ] || return 0
  acct_state='done'
  # Every read below is rule J's one form (acct_read): the account's value, with git's own label of its scope, and nothing of this checkout's local or worktree scope.
  # Rule Z point 2: attr.tree in any form (an empty value included), in a scope of the account, closes the views. Found is the test, not a non-empty value. A value of the
  # account that cannot be read exactly (nov) is found, so it closes too. A value of scope local or worktree never closes and never makes nov (rule J). A read that fails
  # (rule J point 5) is not found: acct_read records it in acct_fail, for every key, and view_closed closes the views for it with its own advice.
  acct_read attr.tree; case "$ar_st" in unset|fail) ;; *) acct_tree=1 ;; esac
  # Rule Z points 3 and 6 (c), Z11: the four booleans in git's order. The command scope of the account beats the clone's own value; for core.ignorecase and core.precomposeunicode its system or global
  # value is read where the clone's own gives none. A value that is not a boolean makes the typed read fail (acct_fail), and a failed read closes the views: no line is added.
  for k in filemode ignorecase precomposeunicode symlinks; do
    acct_read "core.$k" --type=bool
    case "$ar_st:$ar_val" in value:true|value:false) ;; *) continue ;; esac
    case "$ar_scope" in
      command) acct_cmd="$acct_cmd"$'\t'"$k = $ar_val"$'\n' ;;
      system|global) case "$k" in ignorecase) acct_ic="$ar_val" ;; precomposeunicode) acct_pu="$ar_val" ;; esac ;;
    esac
  done
  acct_file core.excludesFile ignore; acct_ign="$af_path"
  acct_file core.attributesFile attributes; acct_attr="$af_path"; acct_attr_known="$af_known"; acct_attr_scope="$af_scope"
  for k in autocrlf eol; do   # a value outside the fixed sets is no value
    acct_read "core.$k"; v=''
    if [ "$ar_st" = value ]; then
      v="$(printf '%s' "$ar_val" | tr '[:upper:]' '[:lower:]')"
      case "$k:$v" in autocrlf:true|autocrlf:false|autocrlf:input|eol:lf|eol:crlf|eol:native) ;; *) v='' ;; esac
    fi
    if [ "$k" = autocrlf ]; then acct_crlf="$v"; else acct_eol="$v"; fi
  done
}
clone_says() { # clone config file -> $sy_ign, $sy_attr, $sy_crlf, $sy_eol: 1 when that clone's own config names the key in any form (an empty value included) or holds any include, or cannot be read as data; else 0. $sy_unread (rule Z point 5): 1 when it holds an include or cannot be read as data, so the reporter does not read that config whole
  local n l
  sy_ign=1; sy_attr=1; sy_crlf=1; sy_eol=1; sy_unread=1
  n="$(git -C "$top" config --file "$1" --no-includes --list --name-only 2>/dev/null && printf x)" || return 0   # that file only, as data (rule T)
  n="${n%x}"
  sy_ign=0; sy_attr=0; sy_crlf=0; sy_eol=0; sy_unread=0
  while IFS= read -r l; do
    case "$l" in
      core.excludesfile) sy_ign=1 ;;
      core.attributesfile) sy_attr=1 ;;
      core.autocrlf) sy_crlf=1 ;;
      core.eol) sy_eol=1 ;;
      include.path|includeif.*.path) sy_ign=1; sy_attr=1; sy_crlf=1; sy_eol=1; sy_unread=1 ;;   # an include may set any key: its file is not followed, and the clone is kept (unread:config)
    esac
  done <<< "$n"
}
view_state=new   # new, ok or failed
view_closed() { # -> 0 when a git process on a view takes its configuration only from the view's config and the command line (rule X); the probe runs once per run
  local v="$box/probe" l n rel='' an=''
  [ "$view_state" = new ] || { [ "$view_state" = ok ]; return; }
  view_state=failed
  # Rule J point 6: the checkout's place is invisible. A place that git resolves against the directory it runs in (a path that does not begin with /) names one file in
  # this checkout and another in a clone, so no view is read in a run that holds one. The test is of the form of the value only: no file is read, no git is run, and git's
  # precedence between the three is not copied. A set and empty value names no file and is not relative. Checked here, at the first view, and never at the start: an in-place
  # read and a run with no clone are unchanged. view_state stays failed, so the closure is remembered and the advice is printed once.
  for n in GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM XDG_CONFIG_HOME; do
    case "${!n-}" in ''|/*) ;; *) rel="${rel:+$rel }$n" ;; esac
  done
  if [ -n "$rel" ]; then
    echo "role-resources.sh: the path in $rel is relative (git resolves it against the directory it runs in, so this checkout and a clone read different files), so no repository is read through a view in this run (unverifiable:git); make the path absolute or unset it to read clones" >&2
    return 1
  fi
  # Rule Z point 2: a view reads the work tree's .gitattributes where an account that sets attr.tree reads another tree's, so no view is read in that run
  acct_values
  # Rule J point 5: a read of the account's value that is not proved (acct_read: fail) closes the views for every key, as a found attr.tree does.
  # Rule Z point 4 (amendment 3): so does an account attributes file that the reporter cannot name exactly (acct_attr_known is not yes: acct_file decides it, for the value and for
  # the default). The global attributes file is two-sided, so no stand-in for it is a disposition. A failed read of core.attributesFile keeps the advice of its own (J10), the
  # ignore file and a clone's own say (sy_attr) close nothing, and the test is made here, after acct_values, never at the start.
  an=''
  case " $acct_fail " in *' core.attributesFile '*) ;; *) [ "$acct_attr_known" = yes ] || an=1 ;; esac
  if [ "$acct_tree" = 1 ] || [ -n "$acct_fail" ] || [ -n "$an" ]; then
    [ "$acct_tree" != 1 ] || echo 'role-resources.sh: the account sets attr.tree (a scope of the account: system, global or command), so no repository is read through a view in this run (unverifiable:git); unset the key to read clones' >&2
    [ -z "$acct_fail" ] || echo "role-resources.sh: the reporter cannot read the account's value of $acct_fail (the read of git's answer failed or is not whole), so no repository is read through a view in this run (unverifiable:git); run again once the account's configuration reads" >&2
    [ -z "$an" ] || echo "role-resources.sh: the reporter cannot name exactly the global attributes file that the account's git reads (core.attributesFile is relative, is empty or holds a control character, a double quote or a backslash, its default path cannot be named, or the path names an entry that is not a regular file: a directory, a named pipe, a device), so no repository is read through a view in this run (unverifiable:git); set core.attributesFile to an absolute path of a regular file (an empty one if the account wants none) to read clones" >&2
    return 1
  fi
  mkdir "$v" && printf '[core]\n\trepositoryformatversion = 0\n\tbare = false\n' > "$v/config" && printf 'ref: refs/heads/probe\n' > "$v/HEAD" \
    && mkdir "$v/objects" "$v/refs" || return 1
  l="$(vg "$v" "$box" config --list --show-scope 2>/dev/null)" || return 1   # every value in scope local or command; any other scope is a source outside the view
  [ -n "$l" ] || return 1
  while IFS= read -r l; do
    case "$l" in local$'\t'*|command$'\t'*) ;; *) return 1 ;; esac
  done <<< "$l"
  view_state=ok
}
vb() { # work-tree view -> 0 when the view of the repository in work-tree/.git is built at view
  local c="$1" v="$2" g="$1/.git" f k b cfg ign attr
  view_closed || return 1   # rule X: no view is read unless the closure of the configuration sources is shown
  [ -d "$g" ] && [ ! -L "$g" ] && [ -f "$g/config" ] && [ ! -L "$g/config" ] || return 1
  for f in objects refs; do [ -d "$g/$f" ] && [ ! -L "$g/$f" ] || return 1; done
  [ -f "$g/HEAD" ] && [ ! -L "$g/HEAD" ] || return 1
  for f in index packed-refs; do   # each is absent, or a regular file and no link
    { [ ! -e "$g/$f" ] && [ ! -L "$g/$f" ]; } || { [ -f "$g/$f" ] && [ ! -L "$g/$f" ]; } || return 1
  done
  { [ ! -e "$g/logs" ] && [ ! -L "$g/logs" ]; } || { [ -d "$g/logs" ] && [ ! -L "$g/logs" ]; } || return 1
  cfg=$'[core]\n\trepositoryformatversion = 0\n\tbare = false\n'
  for k in filemode ignorecase precomposeunicode symlinks; do   # four settings of the file system, each only when it reads as a boolean; no program, no other key
    if b="$(cfg_get "$g/config" "core.$k" --bool)"; then case "$b" in true|false) cfg="$cfg"$'\t'"$k = $b"$'\n' ;; esac; fi
  done
  # Rule Y: the account's four values cross as data, so a clean clone reads clean, and only where the account's own git reads them in this clone.
  # A clone whose own config names a key (or holds an include, or cannot be read as data) gets no account value for it: the empty file, or no line. Where the clone names the
  # attributes file itself that is the clone's own source (residual R19), except that the account's command scope beats it (rule Z point 4 (a): git reads the command line after every
  # file, so the account's file is what git reads, and the view takes it). A clone that holds an include is kept (rule Z point 5, unread:config). An account value that the reporter
  # cannot name exactly never reaches a view for the attributes file (view_closed closed first, rule Z point 4), and for the ignore file gives the empty file (monotone as the bottom
  # of git's ignore order). The command scope is not applied to the ignore file or the conversion values: they are monotone. Rule Z point 6 (a) also empties the global ignore
  # file where info/exclude is not carried exactly: no layer below an omitted one is held. A link, dangling included, is an entry; no link is followed or opened.
  acct_values; clone_says "$g/config"
  ign="$acct_ign"; [ "$sy_ign" = 0 ] || ign=''
  if [ -L "$g/info" ]; then ign=''
  elif [ -d "$g/info" ]; then
    [ ! -L "$g/info/exclude" ] && { [ ! -e "$g/info/exclude" ] || [ -f "$g/info/exclude" ]; } || ign=''
  elif [ -e "$g/info" ]; then ign=''
  fi
  attr="$acct_attr"; [ "$sy_attr" = 0 ] || [ "$acct_attr_scope" = command ] || attr=''
  cfg="$cfg"$'\texcludesFile = "'"${ign:-/dev/null}"$'"\n\tattributesFile = "'"${attr:-/dev/null}"$'"\n'   # both files are named in every view
  # Rule Z points 3 and 6 (c), Z11: git's order for the four booleans, the last line of a key being the one that wins. core.ignorecase and core.precomposeunicode take the account's system or global value where
  # the clone's own gives none (a clone on a case-sensitive volume is silent); the account's command-scope values come last, so they beat the clone's own lines.
  case "$cfg" in *$'\tignorecase = '*) ;; *) [ -z "$acct_ic" ] || cfg="$cfg"$'\tignorecase = '"$acct_ic"$'\n' ;; esac
  case "$cfg" in *$'\tprecomposeunicode = '*) ;; *) [ -z "$acct_pu" ] || cfg="$cfg"$'\tprecomposeunicode = '"$acct_pu"$'\n' ;; esac
  cfg="$cfg$acct_cmd"
  # The conversion group: autocrlf and eol cross only beside an attributes file that the reporter knows exactly (an attribute can switch a conversion off). With an account value
  # that the reporter cannot name, the views are closed already (rule Z point 4), so here a missing exact file is only the clone's own say (sy_attr), residual R19.
  if [ "$sy_attr" = 0 ] && [ "$acct_attr_known" = yes ]; then
    [ "$sy_crlf" != 0 ] || [ -z "$acct_crlf" ] || cfg="$cfg"$'\tautocrlf = '"$acct_crlf"$'\n'
    [ "$sy_eol" != 0 ] || [ -z "$acct_eol" ] || cfg="$cfg"$'\teol = '"$acct_eol"$'\n'
  fi
  mkdir "$v" && printf '%s' "$cfg" > "$v/config" && cp "$g/HEAD" "$v/HEAD" || return 1
  ln -s "$g/objects" "$v/objects" && ln -s "$g/refs" "$v/refs" || return 1
  [ ! -e "$g/index" ] || cp -p "$g/index" "$v/index" || return 1
  [ ! -e "$g/packed-refs" ] || ln -s "$g/packed-refs" "$v/packed-refs" || return 1
  [ ! -e "$g/logs" ] || ln -s "$g/logs" "$v/logs" || return 1
  # Rule U: ignore rules and attributes are the read repository's data. info/exclude is a pattern list and info/attributes a list of attribute
  # assignments, as a .gitattributes file is (no program: rule X leaves no driver in a view). Each is copied when info is a real directory and it
  # a regular file, no link; any other shape is not copied, and an info/exclude not carried exactly leaves the global ignore file empty too (rule Z point 6 (a), above). Nothing else under info is.
  if [ -d "$g/info" ] && [ ! -L "$g/info" ]; then
    for f in exclude attributes; do
      if [ -f "$g/info/$f" ] && [ ! -L "$g/info/$f" ]; then
        [ -d "$v/info" ] || mkdir "$v/info" || return 1
        cp "$g/info/$f" "$v/info/$f" || return 1
      fi
    done
  fi
}
rg_in=/dev/null; vg_alt=''
vg() { # view work-tree git-args... -> git on the view, which names its git directory itself (no discovery); $vg_alt: object directories added for the one call
  # Rule X: the account's global and system files and the GIT_CONFIG_* variables are closed, so the view's config and the command line are the only sources.
  local v="$1" w="$2"; shift 2
  env -u GIT_DIR -u GIT_COMMON_DIR -u GIT_WORK_TREE -u GIT_INDEX_FILE -u GIT_OBJECT_DIRECTORY -u GIT_ALTERNATE_OBJECT_DIRECTORIES \
    -u GIT_CONFIG_COUNT -u GIT_CONFIG_PARAMETERS -u GIT_CONFIG \
    ${vg_alt:+GIT_ALTERNATE_OBJECT_DIRECTORIES="$vg_alt"} GIT_OPTIONAL_LOCKS=0 GIT_NO_REPLACE_OBJECTS=1 \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_ATTR_NOSYSTEM=1 \
    git --git-dir="$v" --work-tree="$w" -c core.fsmonitor=false "$@" < "$rg_in"
}
# The reader of the repository under evidence: rd_view empty is this checkout or a linked worktree of it, read in place; otherwise the view.
rd_path=''; rd_view=''
rg() { # git-args... -> git in the repository under evidence
  if [ -n "$rd_view" ]; then vg "$rd_view" "$rd_path" "$@"
  else env ${vg_alt:+GIT_ALTERNATE_OBJECT_DIRECTORIES="$vg_alt"} git -C "$rd_path" "$@" < "$rg_in"; fi
}
un_sub=0; un_wt=0; un_gd=0; un_sk=0
gd_listed() { # kind(clone|role|worktree) name -> 0 when the name is on the list of rule L for that kind (the names that hold no work and that a check or a rule reads)
  case "$2" in HEAD|index|logs|ORIG_HEAD|FETCH_HEAD|COMMIT_EDITMSG|REBASE_HEAD|AUTO_MERGE|*.lock) return 0 ;; esac   # a .lock is the lock check's own
  case "$1:$2" in
    worktree:gitdir|worktree:commondir|clone:sdg-runs) return 0 ;;   # sdg-runs only in a clone (the launcher's role clones inside it are read by role_clones)
    worktree:*) return 1 ;;
  esac
  case "$2" in packed-refs|refs|objects|config|info|codex-role-tmp|description|hooks|branches|gc.log|fsmonitor--daemon|fsmonitor--daemon.ipc) return 0 ;; esac
  return 1
}
dir_empty() { # path -> 0 when it is a real directory (no link) that holds no entry; any doubt is not empty (the entry is then kept)
  local x
  [ -d "$1" ] && [ ! -L "$1" ] && [ -r "$1" ] && [ -x "$1" ] || return 1
  for x in "$1"/* "$1"/.[!.]* "$1"/..?*; do { [ -e "$x" ] || [ -L "$x" ]; } && return 1; done
  return 0
}
gd_probe() { # git-dir kind(clone|role|worktree) -> rule L: sets un_sub, un_wt and un_gd to 1 for an entry that is on no list (un_sk is reset here, and set by unread_probe); non-zero when the directory cannot be listed
  # Names are read by shell glob, exactly (invariant E: no splitter). modules and worktrees (for a worktree, refs) are on the list when empty only.
  local g="$1" kind="$2" e name unl=''
  un_sub=0; un_wt=0; un_gd=0; un_sk=0
  [ -d "$g" ] && [ -r "$g" ] && [ -x "$g" ] || return 1
  for e in "$g"/* "$g"/.[!.]* "$g"/..?*; do
    { [ -e "$e" ] || [ -L "$e" ]; } || continue
    name="${e##*/}"
    if gd_listed "$kind" "$name"; then continue; fi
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
unread_probe() { # view work-tree [role] -> sets un_sub, un_wt, un_gd and un_sk to 1 for what no read of the view covers; non-zero when a probe failed
  # Rule L's list of the git directory (a populated submodule's git directory under modules, a linked worktree under worktrees, any unlisted name)
  # and a populated submodule (an index entry of mode 160000 whose path holds a .git entry): their HEAD, index, refs and configuration live
  # outside the view. Rule Z point 1: an index entry with the skip-worktree bit (the tag S of ls-files -t) is one more: the account's own git may
  # clear the bit of a file that is present, which a view, with no sparse key, never does. A person looks; these are facts, not failed probes.
  # With -t each entry starts with its tag and a space, then the mode (-s): `S 100644 <object> 0<TAB><path>`.
  local ent path
  gd_probe "$2/.git" "${3:-clone}" || return 1
  vg "$1" "$2" ls-files -s -t -z > "$box/idx" 2>/dev/null || return 1
  while IFS= read -r -d '' ent; do
    case "$ent" in 'S '*) un_sk=1 ;; esac
    case "$ent" in
      ?' 160000 '*) path="${ent#*$'\t'}"
        if [ -e "$2/$path/.git" ] || [ -L "$2/$path/.git" ]; then un_sub=1; fi ;;
    esac
    [ "$un_sub$un_sk" != 11 ] || break
  done < "$box/idx"
  return 0
}
counted_refs() { # reader... -> the object of every ref that holds work (rule C): all but refs/stash, refs/remotes/origin/* and a tag that origin has with the same object; $cr_heads=1 (a linked worktree, P3): refs/heads/* only
  local name sha
  "$@" for-each-ref --format='%(refname) %(objectname)' > "$box/refs" 2>/dev/null || return 1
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
  rg_in="$box/tipin" rg cat-file --batch-check='%(objectname) %(objecttype)' > "$box/tipbc" 2>/dev/null || return 1
  awk -F'\t' 'NR == FNR { split($0, a, " "); if (a[2] == "commit") ok[a[1]] = 1; next } ($1 in ok)' "$box/tipbc" "$box/tips" > "$box/ctips"
}
# Five questions per role clone, each with its own failure (rc_bad): is anything uncommitted, does it hold a commit that no
# preserved tip of check 3 holds (rule C: HEAD and every ref of the role clone, counted through its holder), does it hold a stash,
# does its own git directory hold a lock (its codex-role-tmp is scratch), does it hold a linked worktree or a populated submodule
# that no read covers. Sets rc_dirty, rc_commits, rc_stash, rc_lock and rc_unread to 1 when any role clone of the clone has it, and
# rc_bad to 1 when a probe failed. The holder is the repository under evidence (rd_path, rd_view): its reader counts the commits.
rc_dirty=0; rc_commits=0; rc_stash=0; rc_lock=0; rc_unread=0; rc_bad=0
role_clones() { # pipeline-git-dir tips-ok -> reads every role clone of that git directory
  local gd="$1" ok="$2" c v="$box/rcview" d t r
  rc_dirty=0; rc_commits=0; rc_stash=0; rc_lock=0; rc_unread=0; rc_bad=0
  [ -d "$gd/sdg-runs" ] || return 0
  # -type d and find's own refusal to follow links: a link at <issue>, <run> or clone is ignored (nothing inside the clone is behind it)
  find "$gd/sdg-runs" -mindepth 3 -maxdepth 3 -name clone -type d -print0 > "$box/rcs" 2>/dev/null || { rc_bad=1; return 0; }
  while IFS= read -r -d '' c; do
    if has_ctl "$c"; then rc_bad=1; continue; fi   # not an exact path (invariant E)
    rm -rf "$v"
    if vb "$c" "$v"; then
      [ "$sy_unread" = 0 ] || rc_unread=1   # rule Z point 5: a role clone whose own config holds an include, or cannot be read as data, is not read whole: its holder reads role-clone:unread
      if d="$(vg "$v" "$c" status --porcelain --untracked-files=normal --ignore-submodules=all 2>/dev/null)"; then [ -z "$d" ] || rc_dirty=1; else rc_bad=1; fi
      if d="$(vg "$v" "$c" for-each-ref --format='%(objectname)' refs/stash 2>/dev/null)"; then [ -z "$d" ] || rc_stash=1; else rc_bad=1; fi
      if unread_probe "$v" "$c" role; then [ "$un_sub$un_wt$un_gd$un_sk" = 0000 ] || rc_unread=1; else rc_bad=1; fi
      if [ "$ok" = 1 ]; then   # skipped when check 3 built no list: unverifiable:ls-remote holds the clone already
        # the holder's object store, with this role clone's objects added for the one command: a commit that was never fetched is seen too
        if t="$(vg "$v" "$c" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null)" \
            && r="$(counted_refs vg "$v" "$c")" \
            && case "$c" in *:*) false ;; esac; then   # a path with a colon cannot be an alternate
          # shellcheck disable=SC2046,SC2086
          if d="$(vg_alt="$c/.git/objects" rg rev-list $t $r --not $(cut -f1 "$box/ctips") 2>/dev/null)"; then
            [ -z "$d" ] || rc_commits=1
          else rc_bad=1; fi
        else rc_bad=1; fi
      fi
    else rc_bad=1; fi
    if find "$c/.git" \( -path "$(glob_escape "$c/.git")/codex-role-tmp" \) -prune -o -name '*.lock' -print > "$box/rcl" 2>/dev/null; then
      [ ! -s "$box/rcl" ] || rc_lock=1
    else rc_bad=1; fi
  done < "$box/rcs"
  rm -rf "$v"; un_sub=0; un_wt=0; un_gd=0; un_sk=0   # what a role clone's probe found is rc_unread, never the holder's own unread:*
}
# The git evidence of one path (A108 D5), one helper for recorded resources, unrecorded paths and the at-stake line.
# Sets ev (the reasons of checks 2-6 in their order, then the role-clone words, comma separated) and ev_unpushed, ev_dirty, ev_stash, ev_heldby.
# It never sets `incomplete`: a recorded resource adds each reason through its own add(), an unrecorded path never does.
# items: the work items to look for an open PR of (empty: those that the local wip/<n>-* branch names give);
# stake 1: also list what holds HEAD (held-by); note-pulls 1: an unreadable PR list is a reason of its own.
ev=''; ev_unpushed=unknown; ev_dirty=unknown; ev_stash=unknown; ev_heldby=unknown
ev_cfg=0   # rule Z point 5: 1 when the repository under evidence has a config that the reporter does not read whole (unread:config); the holder's own flag, saved before role_clones builds a view of its own for each role clone
evr() { ev="${ev:+$ev,}$1"; }
git_evidence() { # path canonical-path git-dir items stake note-pulls reader(own: this checkout or a linked worktree of it; view: any other repository)
  local p="$1" c="$2" gd="$3" items="$4" stake="$5" note_pulls="$6" reader="$7" d lines sha name n b refs r pr gp tips_ok=0 hit stashed ok=1 pos heads=0 k
  ev=''; ev_unpushed=unknown; ev_dirty=unknown; ev_stash=unknown; ev_heldby=unknown
  rc_dirty=0; rc_commits=0; rc_stash=0; rc_lock=0; rc_unread=0; rc_bad=0; un_sub=0; un_wt=0; un_gd=0; un_sk=0; ev_cfg=0
  [ "$reader" != own ] || heads=1
  rd_path="$p"; rd_view=''
  if [ "$reader" = view ]; then   # rule T: an untrusted repository is read through its view, or not at all
    rd_view="$box/pview"; rm -rf "$rd_view"
    # sy_unread is the flag of the call that built this view: role_clones builds a view for each role clone and role_clones and gd_probe reset the un_* flags, so it is saved here
    if vb "$p" "$rd_view"; then ev_cfg="$sy_unread"; else ok=0; evr unverifiable:git; fi
  fi
  if [ "$ok" = 1 ]; then
  if d="$(rg status --porcelain --untracked-files=normal --ignore-submodules=all 2>/dev/null)"; then   # check 2 (the mode is forced: no setting of the clone hides an untracked file)
    if [ -z "$d" ]; then ev_dirty=no; else ev_dirty=yes; evr dirty; fi
  else evr unverifiable:status; fi
  # check 3: the tips that count are the remote heads and the heads of merged PRs, read once in this checkout (rule R), and only for a
  # clone whose own origin names this checkout's repository; they count when they exist in the clone. Every ref of the clone holds work (rule C).
  if [ "$reader" = own ] || same_repo "$p"; then
    [ "$tips_state" != new ] || tips_load
    if [ "$tips_state" != ok ]; then evr unverifiable:ls-remote
    elif tips_here && pos="$(cr_heads=$heads counted_refs rg)"; then   # a linked worktree (reader own) counts HEAD and refs/heads/*, a clone every ref (rule C)
      tips_ok=1
      # shellcheck disable=SC2046,SC2086
      if d="$(rg rev-list HEAD $pos --not $(cut -f1 "$box/ctips") 2>/dev/null)"; then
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
  if rg stash list --format=%H > "$box/stashes" 2>/dev/null; then   # check 5
    ev_stash=0; stashed=0
    while IFS= read -r sha; do
      ev_stash=$((ev_stash + 1))
      [ "$stashed" = 1 ] || has_disposition "$sha" || stashed=1
    done < "$box/stashes"
    [ "$stashed" = 0 ] || evr stash
  else evr unverifiable:stash; fi
  fi   # a view that could not be built reads nothing of the repository (unverifiable:git above); the process and lock checks need no git
  if [ "$lsof_ok" = 0 ]; then evr unverifiable:lsof; elif cwd_under "$p" "$c"; then evr active:lsof; fi   # check 6
  gp="$(glob_escape "$gd")"
  find "$gd" \( -path "$gp/sdg-runs" -o -path "$gp/codex-role-tmp" \) -prune -o -name '*.lock' -print > "$box/locks" 2>/dev/null || evr unverifiable:lock
  [ ! -s "$box/locks" ] || evr active:lock
  if [ "$ok" = 1 ] || [ "$view_state" = failed ]; then
    # the launcher's role clones inside this clone: one word each however many clones give it; after the lock check, before the owner clause.
    # When the closure probe of rule X failed no view is built: each role clone then reads unverifiable:role-clone, and no git runs on any view.
    role_clones "$gd" "$tips_ok"
  fi
  if [ "$ok" = 1 ]; then
    # a part of the repository that no read covers (a populated or deinitialised submodule, a linked worktree, any entry of the git directory that is on no
    # list, rule L) is named, never guessed; a linked worktree of this checkout has its private directory listed (a main worktree's git directory is a clone's)
    if [ "$reader" = view ]; then unread_probe "$rd_view" "$p" || evr unverifiable:git
    else
      k=worktree; [ -f "$gd/commondir" ] || k=clone
      gd_probe "$gd" "$k" || evr unverifiable:git
    fi
  fi
  [ "$rc_dirty" = 0 ] || evr role-clone:dirty
  [ "$rc_commits" = 0 ] || evr role-clone:local-commits
  [ "$rc_stash" = 0 ] || evr role-clone:stash
  [ "$rc_lock" = 0 ] || evr role-clone:lock
  [ "$rc_unread" = 0 ] || evr role-clone:unread
  [ "$un_sub" = 0 ] || evr unread:submodule
  [ "$un_wt" = 0 ] || evr unread:worktree
  [ "$un_gd" = 0 ] || evr unread:git-dir
  [ "$un_sk" = 0 ] || evr unread:skip-worktree
  [ "$ev_cfg" = 0 ] || evr unread:config   # rule Z point 5: a plain keep, the view is still built and read and the run stays complete
  [ "$rc_bad" = 0 ] || evr unverifiable:role-clone
  if [ "$stake" = 1 ] && [ "$tips_ok" = 1 ]; then   # what already holds HEAD: remote heads by name, merged PRs as pr<N>
    hit=''
    while IFS=$'\t' read -r sha name; do
      [ -n "$sha" ] || continue
      rg merge-base --is-ancestor HEAD "$sha" 2>/dev/null && hit="${hit:+$hit,}$name"
    done < "$box/ctips"
    ev_heldby="${hit:-none}"
  fi
  [ -z "$rd_view" ] || rm -rf "$rd_view"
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
  has_removed "$path" && return 0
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
      if [ "$(issue_state "$item")" = closed ]; then has_disposition "$path" || add closed-unmerged
      else add not-due; fi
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
      if ! git -C "$top" stash list --format=%H > "$box/stashes" 2>/dev/null; then add unverifiable:stash
      elif ! has_line "$box/stashes" "$path"; then add unverifiable:missing
      elif ! has_disposition "$path"; then add stash; fi ;;
    scratch)
      if [ ! -d "$path" ]; then add unverifiable:missing; else
        if [ "$lsof_ok" = 0 ]; then add unverifiable:lsof; elif cwd_under "$path" "$canon_path"; then add active:lsof; fi
        [ "$owner" = "$session" ] || { [ -n "$agent" ] && agent_returned "$agent"; } || owner_lifted "$scope" "$item" "$path" || add active:owner-unverified
      fi ;;
    *)
      # a linked worktree of this checkout is read in place (its git directory is asked); a clone is read through its view, so its
      # git directory is <clone>/.git when that is what git clone makes, and no git is asked (rule T)
      reader=view; gd="$path/.git"
      if [ "$kind" = worktree ]; then reader=own; gd="$(git_dir_of "$path")" || gd=''; fi
      if [ ! -d "$path" ] || [ -z "$gd" ]; then
        add unverifiable:git
      else
        case ",$reasons," in *,closed-unmerged,*) stake=1 ;; esac
        git_evidence "$path" "$canon_path" "$gd" "$item" "$stake" 0 "$reader"
        while IFS= read -r r; do [ -z "$r" ] || add "$r"; done <<< "${ev//,/$nl}"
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
  # Position and file type decide, no git runs and no repository is discovered from the directory (rule T): a `.git` at the scan root
  # or above it is never read for its children.
  local g="$1/.git"
  if [ -L "$g" ] || { [ -e "$g" ] && [ ! -d "$g" ]; }; then echo gitfile; return 0; fi
  [ -d "$g" ] || { echo directory; return 0; }
  if [ -f "$g/config" ] && [ ! -L "$g/config" ] && [ -f "$g/HEAD" ] && [ ! -L "$g/HEAD" ]; then
    if same_repo "$1"; then echo clone; else echo other; fi
  else echo gitfile; fi
}
report_unrecorded() { # path kind(worktree|clone|directory) [reason of a directory whose .git is no plain clone's]
  has_ctl "$1" && { note "unrecorded path with a control character: $(printf '%s' "$1" | tr -c ' -~' '?')"; return 0; }
  local n reasons=none gd; n="$(norm "$1")" || n="$1"
  [ "$n" = "$top_n" ] || [ "$n" -ef "$top" ] && return 0
  seen_dir "$n" && return 0
  printf '%s\n' "$n" >> "$box/seen"
  out+=("unrecorded $1")
  if [ "$2" = directory ]; then   # no git evidence exists for it: only a process in it
    reasons="${3:-}"
    if [ "$lsof_ok" = 0 ]; then reasons="${reasons:+$reasons,}unverifiable:lsof"; elif cwd_under "$1" "$n"; then reasons="${reasons:+$reasons,}active:lsof"; fi
    [ -n "$reasons" ] || reasons=none
  elif [ "$2" = clone ]; then   # read through its view: its own git directory is <clone>/.git, no git is asked
    git_evidence "$1" "$n" "$1/.git" '' 0 1 view
    [ -z "$ev" ] || reasons="$ev"
  elif gd="$(git_dir_of "$1")"; then   # a linked worktree of this checkout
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
          clone) report_unrecorded "$sub" clone ;;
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

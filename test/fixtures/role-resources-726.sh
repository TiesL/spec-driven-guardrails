#!/usr/bin/env bash
# #726 / A68 helpers: fixture git world (bare origin, main checkout, scan dir),
# fake gh / lsof / git shim on PATH, reporter runner, verdict assertions.
# Sourced by test/cases/s736-s740. Bash 3.2-compatible.
# Needs: sandbox_create already ran, test/lib.sh sourced.

RR_SCRIPT="${RR_SCRIPT_UNDER_TEST:-$TEST_REPO_ROOT/role-resources.sh}"
RR_SESSION="S-current"
RR_REAL_GIT="$(command -v git)"
RR_REAL_FIND="$(command -v find)"
RR_REAL_AWK="$(command -v awk)"
RR_REAL_GREP="$(command -v grep)"
export RR_REAL_GIT RR_REAL_FIND RR_REAL_AWK RR_REAL_GREP

rr_init() { # builds $W: origin.git, main-checkout, scratch (scan dir), fix, bin
  W="$(cd -P "$SANDBOX" && pwd)/rr"
  ORIGIN="$W/origin.git"; MAIN="$W/main-checkout"; SCRATCH="$W/scratch"; FIX="$W/fix"
  mkdir -p "$SCRATCH" "$FIX" "$W/bin" "$W/wts"
  export RR726_FIXTURE="$FIX" RR_W="$W"
  git init -q --bare "$ORIGIN" && git -C "$ORIGIN" symbolic-ref HEAD refs/heads/main
  git clone -q "$ORIGIN" "$W/seed" 2>/dev/null
  ( cd "$W/seed" && git checkout -q -b main && echo base > f && git add f && git commit -qm base \
    && git push -q origin main && git push -q origin main:refs/heads/release/742-process-hygiene )
  git clone -q "$ORIGIN" "$MAIN" 2>/dev/null
  printf '#!/usr/bin/env bash\nexec python3 -I %q "$@"\n' "$TEST_REPO_ROOT/test/fixtures/role-resources-726-gh.py" > "$W/bin/gh"
  cp "$TEST_REPO_ROOT/test/fixtures/role-resources-726-lsof.sh" "$W/bin/lsof"
  cp "$TEST_REPO_ROOT/test/fixtures/role-resources-726-git.sh" "$W/bin/git"
  cp "$TEST_REPO_ROOT/test/fixtures/role-resources-726-find.sh" "$W/bin/find"   # #787: fake find, pass-through unless RR_FIND_MODE=fail
  cp "$TEST_REPO_ROOT/test/fixtures/role-resources-787-awk.sh" "$W/bin/awk"   # #787 amendment 1: fake awk, pass-through unless RR_AWK_MODE is set
  cp "$TEST_REPO_ROOT/test/fixtures/role-resources-787-grep.sh" "$W/bin/grep"   # #787 amendment 2: fake grep, pass-through unless RR_GREP_MODE is set
  chmod +x "$W/bin/gh" "$W/bin/lsof" "$W/bin/git" "$W/bin/find" "$W/bin/awk" "$W/bin/grep"
  RR_PATH="$W/bin:$PATH"
  : > "$FIX/calls.jsonl"; : > "$FIX/witness.jsonl"; : > "$FIX/unsupported.jsonl"
  : > "$FIX/git-calls.txt"; : > "$FIX/lsof-calls.txt"; : > "$FIX/find-calls.txt"
  RR_PRS=""; RR_ISSUES=""; RR_FAILURE=""
  RR_LOGIN="orch-maintainer"; RR_USER_FAIL=""; RR_FOREIGN_LOGIN="mallory"  # gh api user: login, failure (A68 Addendum 1)
  rr_clone_dirs=""
}

rr_head() { "$RR_REAL_GIT" -C "$1" rev-parse HEAD; }

rr_clone() { # name -> clone of origin in the scan dir, on its own branch wip/726-<name>
  "$RR_REAL_GIT" clone -q "$ORIGIN" "$SCRATCH/$1" 2>/dev/null
  "$RR_REAL_GIT" -C "$SCRATCH/$1" checkout -q -b "wip/726-$1"
  echo "$SCRATCH/$1"
}

rr_commit() { "$RR_REAL_GIT" -C "$1" commit -q --allow-empty -m "${2:-work} in $(basename "$1")"; }

rr_record() { # issue kind path scope [owner-session] [agent] -> one resource: line in that issue's Pipeline log
  local issue="$1" kind="$2" path="$3" scope="$4" owner="${5:-$RR_SESSION}" agent="${6:-}" head
  case "$kind" in stash) head="$(rr_head "$MAIN")" ;; scratch) head="$(rr_head "$MAIN")" ;; *) head="$(rr_head "$path")" ;; esac
  rr_log "$issue" "resource: kind=$kind path=$path session=$owner${agent:+ agent=$agent} item=#$issue scope=$scope base=main head=$head created=2026-11-28T10:00:00Z"
}

rr_dispatch() { # agent -> the OR22 dispatch line after its size was edited in (tokens= and tools= present)
  printf 'dispatch: agent=%s role=Developer stage=Build model=claude-sonnet-5-5 continued=no rule=OR13 tokens=40k tools=12' "$1"
}
rr_rawrec() { # issue fields... -> "resource: <fields>" exactly as given (no defaults, no validation)
  local issue="$1"; shift
  rr_log "$issue" "resource: $*"
}

rr_log() { printf '%s\n' "$2" >> "$FIX/lines.$1"; RR_ISSUES="$RR_ISSUES $1"; }

rr_forge() { # issue line -> the line in a second "Pipeline log" comment by a foreign login (not the gh api user login)
  printf '%s\n' "$2" >> "$FIX/foreign.$1"; RR_ISSUES="$RR_ISSUES $1"
}

rr_pr() { # number state(open|closed) merged(yes|no) head base
  RR_PRS="$RR_PRS$1|$2|$3|$4|$5
"
}
rr_issue() { RR_ISSUES="$RR_ISSUES $1"; printf '%s %s\n' "$1" "$2" >> "$FIX/issue-states"; } # issue open|closed

rr_world() { # (re)writes world.json from the collected lines, PRs and issue states
  RR_PRS_DATA="$RR_PRS" RR_FAILURE_DATA="$RR_FAILURE" RR_LOGIN_DATA="$RR_LOGIN" RR_USER_FAIL_DATA="$RR_USER_FAIL" \
    RR_FOREIGN_DATA="$RR_FOREIGN_LOGIN" python3 -I - "$FIX" <<'PY'
import json, os, sys
from pathlib import Path
fix = Path(sys.argv[1])
pages, issues = {}, {}
for f in sorted(fix.glob('lines.*')):
    n = f.name.split('.', 1)[1]
    log = 'Pipeline log\n\n' + f.open(newline='').read()   # newline='': a CR in a line reaches the reporter (#787 C3)
    decoy = ('Unrelated comment, not the Pipeline log.\n'
             'resource: kind=clone path=%s/scratch/decoy-comment session=S-current item=#%s scope=item '
             'base=main head=%s created=2026-11-28T10:00:00Z\n' % (os.environ.get('RR_W', ''), n, '0' * 40))
    pages[n] = [[{'id': 1, 'body': decoy}], [{'id': 2, 'body': log}]]
for f in sorted(fix.glob('foreign.*')):
    n = f.name.split('.', 1)[1]
    pages.setdefault(n, [[], []])[-1].append(
        {'id': 3, 'login': os.environ['RR_FOREIGN_DATA'], 'body': 'Pipeline log\n\n' + f.open(newline='').read()})
state = fix / 'issue-states'
if state.exists():
    for line in state.read_text().split('\n'):
        if line.strip():
            n, s = line.split()
            issues[n] = {'state': s}
prs = []
for line in os.environ['RR_PRS_DATA'].split('\n'):
    if line.strip():
        num, st, merged, head, base = line.split('|')
        prs.append({'number': int(num), 'state': st, 'merged': merged == 'yes', 'head': head, 'base': base})
(fix / 'world.json').write_text(json.dumps({
    'repo': 'Fixture/repo-726', 'pages': pages, 'issues': issues, 'prs': prs,
    'failure': os.environ.get('RR_FAILURE_DATA', ''),
    'login': os.environ.get('RR_LOGIN_DATA', ''), 'user_failure': bool(os.environ.get('RR_USER_FAIL_DATA'))}))
PY
}

rr_path_without() { # tool-to-omit -> PATH dir with the usual tools, fakes, and without that tool
  local omit="$1" bin="$W/path-without-$1" t p
  mkdir -p "$bin"
  for t in bash sh env python3 jq find sort head tail mktemp rm cat dirname basename tr grep egrep sed awk chmod \
    mkdir cp mv ls readlink realpath cut wc uniq xargs printf sleep date tee diff cmp touch ln stat id uname tar \
    expr test cksum shasum perl od; do
    [ "$t" = "$omit" ] && continue
    p="$(command -v "$t" 2>/dev/null)" && ln -sf "$p" "$bin/$t"
  done
  for t in gh lsof git find awk grep; do [ "$t" = "$omit" ] || ln -sf "$W/bin/$t" "$bin/$t"; done
  [ "$omit" = git ] || true
  echo "$bin"
}

rr_run() { # [--cwd dir] [--path PATH] args... -> $out (stdout) $err (stderr) $rc
  # The reporter runs with TMPDIR=${RR_TMPDIR:-$W} (A68 Addendum 2: clones and scratch directories must lie
  # strictly under the temporary directory or a --scan directory) and HOME=${RR_HOME:-$HOME}.
  local cwd="$MAIN" path="$RR_PATH"
  while [ $# -gt 0 ]; do
    case "$1" in --cwd) cwd="$2"; shift 2 ;; --path) path="$2"; shift 2 ;; *) break ;; esac
  done
  rr_world
  if [ ! -x "$RR_SCRIPT" ]; then
    out=""; err="role-resources.sh is missing or not executable"; rc=127
    return 0
  fi
  if [ -n "${RR_HOME_UNSET:-}" ]; then   # #787 C2: HOME unset in the reporter's environment
    out="$(cd "$cwd" && env -u HOME RR_W="$W" PATH="$path" TMPDIR="${RR_TMPDIR:-$W}" "$RR_SCRIPT" "$@" 2>"$FIX/stderr")"; rc=$?
  else
    out="$(cd "$cwd" && RR_W="$W" PATH="$path" TMPDIR="${RR_TMPDIR:-$W}" HOME="${RR_HOME:-$HOME}" "$RR_SCRIPT" "$@" 2>"$FIX/stderr")"; rc=$?
  fi
  err="$(cat "$FIX/stderr")"
}

rr_verdict() { # path -> verdict lines whose second field is exactly that path
  printf '%s\n' "$out" | awk -v p="$1" '($1=="due"||$1=="keep"||$1=="unrecorded") && $2==p'
}
rr_reasons() { printf '%s\n' "$1" | sed -n 's/.* reason=\([^ ]*\).*/\1/p' | tr ',' '\n'; }
rr_has_reason() { # line token -> token or token:<detail>
  grep -Eq "^$2(:.*)?\$" <<< "$(rr_reasons "$1")"
}
rr_one() { # path desc -> verdict line in $line, fails unless exactly one
  local n; line="$(rr_verdict "$1")"
  n="$(printf '%s' "$line" | grep -c .)"
  if [ "$n" != 1 ]; then fail "$2 — expected one verdict line for $1, got $n (rc=$rc; stderr: $(printf '%s' "$err" | head -n 2))"; return 1; fi
}
expect_due() { rr_one "$1" "$2" || return 0; case "$line" in due\ *) ;; *) fail "$2 — expected due, got: $line" ;; esac; }
expect_keep() { # path token desc
  rr_one "$1" "$3" || return 0
  case "$line" in keep\ *) ;; *) fail "$3 — expected keep, got: $line"; return 0 ;; esac
  rr_has_reason "$line" "$2" || fail "$3 — reason $2 missing: $line"
}
expect_keep_not() { # path token desc: kept, but not for this reason (a keep for another reason is fine)
  rr_one "$1" "$3" || return 0
  case "$line" in
    due\ *) ;;
    keep\ *) rr_has_reason "$line" "$2" && fail "$3 — reason $2 must be absent: $line" ;;
    *) fail "$3 — unexpected verdict: $line" ;;
  esac
}
expect_unrecorded() { rr_one "$1" "$2" || return 0; case "$line" in unrecorded*) ;; *) fail "$2 — expected unrecorded, got: $line" ;; esac; }
expect_no_line() { [ -z "$(rr_verdict "$1")" ] || fail "$2 — unexpected verdict line: $(rr_verdict "$1")"; }
expect_result() { # complete|incomplete desc
  local n; n="$(printf '%s\n' "$out" | grep -cx "result=$1")"
  [ "$n" = 1 ] || fail "$2 — expected one 'result=$1' line (rc=$rc; stderr: $(printf '%s' "$err" | head -n 2))"
  if [ "$1" = incomplete ] && grep -q '^due ' <<< "$out"; then   # #787 amendment 4 F: an incomplete run prints no due line
    fail "$2 — a due line in an incomplete run: $(grep '^due ' <<< "$out" | head -n 1)"
  fi
}
expect_rc() { [ "$rc" = "$1" ] || fail "$2 — exit $rc, expected $1 (stderr: $(printf '%s' "$err" | head -n 2))"; }
expect_rejected() { # path desc [stderr-needle]: a record that does not validate (A68 Addendum 2): no stdout line names the path, stderr names path=<needle> (default the path; unprintable bytes are shown as ?), result incomplete
  if grep -qF -- "$1" <<< "$out"; then fail "$2 — a stdout line names $1: $(grep -F -- "$1" <<< "$out" | head -n 1)"; fi
  grep -qF -- "path=${3:-$1}" <<< "$err" || fail "$2 — stderr does not name path=${3:-$1} (stderr: $(printf '%s' "$err" | head -n 2))"
  expect_result incomplete "$2"
}
expect_rejected_not_due() { # path desc: as expect_rejected, but a line that is not a due or keep verdict may name the path (an `unrecorded` line for a real worktree, the main checkout run from a linked worktree, or a scanned clone)
  [ -z "$(rr_verdict "$1" | grep -E '^(due|keep) ')" ] || fail "$2 — a due or keep line names $1: $(rr_verdict "$1" | head -n 1)"
  grep -qF -- "path=$1" <<< "$err" || fail "$2 — stderr does not name path=$1 (stderr: $(printf '%s' "$err" | head -n 2))"
  expect_result incomplete "$2"
}
expect_no_due() { grep -q '^due ' <<< "$out" && fail "$1 — a due line was printed: $(printf '%s\n' "$out" | grep '^due ')"; return 0; }
expect_no_witness() { [ ! -s "$FIX/witness.jsonl" ] || fail "$1 — write call witnessed: $(head -n 1 "$FIX/witness.jsonl")"; }
expect_no_unsupported() { [ ! -s "$FIX/unsupported.jsonl" ] || fail "$1 — fake gh served no such read: $(head -n 1 "$FIX/unsupported.jsonl")"; }

# Denylist of git subcommands a read-only reporter must never run.
rr_git_write_calls() { # git-calls file -> offending lines
  awk '
    { sub(/^(-C [^ ]+ )+/, ""); sub(/^(-c [^ ]+ )+/, ""); cmd=$1; sub0=$2 }
    cmd ~ /^(fetch|pull|push|commit|add|rm|reset|clean|checkout|switch|restore|merge|rebase|cherry-pick|tag|gc|prune|update-ref|init|clone|apply|am|revert|mv|notes|replace|pack-refs|repack|maintenance)$/ { print; next }
    cmd=="stash" && sub0!="list" && sub0!="show" { print; next }
    cmd=="worktree" && sub0!="list" { print; next }
    cmd=="branch" && $0 ~ / (-d|-D|-m|-M|-c|-C|-f|--delete|--move|--copy|--force|--set-upstream-to|--unset-upstream)( |$)/ { print; next }
    cmd=="remote" && sub0!="get-url" && sub0!="show" && sub0!="-v" && sub0!="" { print; next }
    cmd=="config" && $0 !~ / (--get|--get-all|--list|-l|--get-regexp)( |$)/ { print; next }
  ' "$1"
}

rr_snapshot() { # prints a stable text snapshot of everything the reporter must not change
  local d
  {
    echo "origin: $("$RR_REAL_GIT" -C "$ORIGIN" for-each-ref)"
    for d in "$MAIN" "$SCRATCH"/* "$W"/wts/* "$W"/extra/*; do
      [ -e "$d" ] || continue
      echo "== $d"
      if [ -e "$d/.git" ]; then
        "$RR_REAL_GIT" -C "$d" for-each-ref
        "$RR_REAL_GIT" -C "$d" stash list
        "$RR_REAL_GIT" -C "$d" status --porcelain=v1 --ignored
        "$RR_REAL_GIT" -C "$d" worktree list --porcelain
        (cd "$d" && find .git -type f | sort)
      fi
      (cd "$d" && find . -path ./.git -prune -o -type f -print | sort | xargs cksum 2>/dev/null)
    done
  }
}

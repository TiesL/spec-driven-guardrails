#!/usr/bin/env bash
# S1101 — a closed-unmerged resource comes with an at-stake line (clone and worktree) and a ready-to-complete suggest line (every kind); one decision URL covers a group; a disposition still waives no data-loss check, not even for a role clone inside the clone, and only a decision that follows the grammar of a decision (an https URL with a dotted host and a path) makes a disposition (#1065 AC3; A108 D5, addendum 1 M8, addendum 2 N9, addendum 3 P7)
# Covers: F89
#
# World: issue 1101 closed with its PR closed unmerged. A clone with two commits on no ref, a dirty tree and a stash
# entry; a clone whose commit a remote head holds; a clone held by a remote head and by a merged PR head; a linked
# worktree with one unpushed commit; a scratch directory; two clones one decision URL covers; a dirty clone with a
# valid disposition; and a stash record. Then (A108 addendum 2): a clean clone whose launcher-made role clone holds a
# commit nothing else holds, with and without a valid disposition (the clone's own at-stake line is unchanged); clones
# whose disposition line is no disposition because its decision is the printed placeholder `<URL>` (the suggest line
# with only its action filled in), `TBD`, an http URL or `none`; and stash records with a placeholder and with an https
# decision. Then (A108 addendum 3, P7) a table of decision values that the grammar alone refuses (no host, a host with no
# dot, an empty or hyphen-edged label, a user part, a port that is no number, no path, an angle bracket) or accepts, in clones
# of an issue and a scan directory of their own, and a stash whose decision is `https://x`. Not asserted: the order of the
# at-stake and suggest lines among themselves, the spelling of the placeholders inside the angle brackets, and the order of
# held-by entries.
#
# A108 addendum 9 (falsifier 80/81; the disposition table keeps S1101's advisory evidence and its lifecycle and disposition controls):
# a registered linked worktree and a standalone stash record keep their Git data outside any folder that a Trash move could carry, so the
# reporter never makes either of them due. Pinned here where the resource would otherwise be due: a stash record that a valid decision
# covers is kept trash:not-movable-intact. Every other expectation of this case (the closed-unmerged, at-stake and suggest lines, the
# decision grammar, the role-clone checks) is unchanged.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
trap sandbox_destroy EXIT
rr_init
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1101 — role-resources.sh is missing or not executable at the repository root"
URL=https://github.com/TiesL/spec-driven-guardrails/issues/1065#issuecomment-1101

rr_issue 1101 closed; rr_pr 11 closed no feature/1101-x main
rr_pr 12 closed yes feature/1199-z main     # a merged PR whose head also holds the commit of one clone

ca="$(rr_clone ca)";  rr_commit "$ca" one; rr_commit "$ca" two; echo s >> "$ca/f"; "$G" -C "$ca" stash -q; echo d >> "$ca/f"
cb="$(rr_clone cb)";  rr_commit "$cb" pushed; rr_push_ref "$cb" wip/1101-b
cc="$(rr_clone cc)";  rr_commit "$cc" pushed; rr_push_ref "$cc" wip/1101-c; rr_pr_head "$cc" 12
wd="$W/wts/wd";       "$G" -C "$MAIN" worktree add -q "$wd" -b wip/1101-wd origin/main 2>/dev/null; rr_commit "$wd" wt-work
scr="$SCRATCH/scr-1101"; mkdir -p "$scr"; echo n > "$scr/n"
gi1="$(rr_clone gi1)"; gi2="$(rr_clone gi2)"
dd="$(rr_clone dd)";  echo d >> "$dd/f"
hh="$(rr_clone hh)"
for p in "$ca" "$cb" "$cc" "$gi1" "$gi2" "$dd" "$hh"; do rr_record 1101 clone "$p" item; done
rr_record 1101 worktree "$wd" item
rr_record 1101 scratch "$scr" item
rr_log 1101 "resource-disposition: path=$gi1 disposition=discard decision=$URL"
rr_log 1101 "resource-disposition: path=$gi2 disposition=discard decision=$URL"
rr_log 1101 "resource-disposition: path=$dd disposition=archive:archive/1101-x decision=$URL"

heldby_has() { # at-stake-line ref -> 0 when held-by lists ref (with or without the refs/heads/ prefix)
  local list="${1##* held-by=}" r
  for r in $(printf '%s' "$list" | tr ',' ' '); do
    if [ "$r" = "$2" ] || [ "$r" = "refs/heads/$2" ]; then return 0; fi
  done
  return 1
}
expect_atstake() { # path unpushed dirty stash desc -> the one at-stake line is in $atstake
  local n
  atstake="$(rr_attached "$1" at-stake)"
  n="$(printf '%s' "$atstake" | grep -c .)"
  if [ "$n" != 1 ]; then fail "$5 — expected one at-stake line after the keep line of $1, got $n"; atstake=""; return 0; fi
  case "$atstake" in
    "at-stake $1 item=#1101 unpushed=$2 dirty=$3 stash=$4 held-by="*) ;;
    *) fail "$5 — at-stake line is '$atstake', expected 'at-stake $1 item=#1101 unpushed=$2 dirty=$3 stash=$4 held-by=...'" ;;
  esac
}
expect_suggest() { # path desc -> one suggest line after the keep line, the three words, placeholders for the last two
  local s n
  s="$(rr_attached "$1" suggest)"
  n="$(printf '%s' "$s" | grep -c .)"
  if [ "$n" != 1 ]; then fail "$2 — expected one suggest line after the keep line of $1, got $n"; return 0; fi
  case "$s" in
    "suggest resource-disposition: path=$1 disposition=<"*"> decision=<"*">") ;;
    *) fail "$2 — suggest line is '$s', expected 'suggest resource-disposition: path=$1 disposition=<...> decision=<...>'" ;;
  esac
}

# --- the report: what is at stake, where the work already is, and the line to complete ---------------------------
before="$(rr_snapshot)"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1101
after="$(rr_snapshot)"
expect_rc 0 "S1101"
expect_result complete "S1101"
expect_no_unsupported "S1101"
[ "$before" = "$after" ] || fail "S1101 — the reporter changed the fixture world"
expect_no_witness "S1101"

expect_keep "$ca" closed-unmerged "S1101 a clone with no disposition is closed-unmerged"
expect_keep "$ca" local-commits "S1101 two commits on no ref"
expect_keep "$ca" dirty "S1101 a dirty tree"
expect_keep "$ca" stash "S1101 a stash entry"
expect_atstake "$ca" 2 yes 1 "S1101 two unpushed commits, dirty, one stash entry"
case "$atstake" in *" held-by=none") ;; *) fail "S1101 — work held by no remote ref must read held-by=none: $atstake" ;; esac
expect_suggest "$ca" "S1101 a clone"

expect_keep "$cb" closed-unmerged "S1101 a clean clone whose commit a remote head holds"
expect_atstake "$cb" 0 no 0 "S1101 nothing unpushed when a remote head holds the commit"
heldby_has "$atstake" wip/1101-b || fail "S1101 — held-by lacks the remote head wip/1101-b: $atstake"
expect_suggest "$cb" "S1101 a clone held by a remote head"

expect_keep "$cc" closed-unmerged "S1101 a clone held by a remote head and a merged PR head"
expect_atstake "$cc" 0 no 0 "S1101 held by two places"
heldby_has "$atstake" wip/1101-c || fail "S1101 — held-by lacks the remote head wip/1101-c: $atstake"
heldby_has "$atstake" pr12 || fail "S1101 — held-by lacks the merged PR as pr12: $atstake"

expect_keep "$wd" closed-unmerged "S1101 a linked worktree"
expect_keep "$wd" local-commits "S1101 a worktree with an unpushed commit"
expect_atstake "$wd" 1 no 0 "S1101 a worktree gets an at-stake line"
expect_suggest "$wd" "S1101 a worktree"

expect_keep "$scr" closed-unmerged "S1101 a scratch directory"
[ -z "$(rr_attached "$scr" at-stake)" ] || fail "S1101 — a scratch directory got an at-stake line: $(rr_attached "$scr" at-stake)"
expect_suggest "$scr" "S1101 a scratch directory gets the suggest line only"

# a disposition covers its own path only and waives no data-loss check; a kept line that is not closed-unmerged has no extra lines
expect_keep "$dd" dirty "S1101 a valid disposition does not waive the dirty check"
expect_keep_not "$dd" closed-unmerged "S1101 a covered path is no longer closed-unmerged"
for k in at-stake suggest evidence; do
  [ -z "$(rr_attached "$dd" "$k")" ] || fail "S1101 — a $k line follows a keep line that is not closed-unmerged: $(rr_attached "$dd" "$k")"
done
# one decision URL covers a group (the existing grammar: one line per path, the same URL)
expect_due "$gi1" "S1101 first clone of the group is due with the shared URL"
expect_due "$gi2" "S1101 second clone of the group is due with the same URL"
# every keep line of this world that names closed-unmerged has its suggest line, and nothing else gets one
n_keep="$(grep -c 'reason=.*closed-unmerged' <<<"$out")"
n_sug="$(grep -c '^suggest ' <<<"$out")"
[ "$n_keep" = "$n_sug" ] || fail "S1101 — $n_keep keep lines with closed-unmerged but $n_sug suggest lines"
[ "$(grep -c '^at-stake ' <<<"$out")" = 5 ] || fail "S1101 — expected five at-stake lines (four clones and one worktree, no scratch), got $(grep -c '^at-stake ' <<<"$out")"

# --- the suggest line is text only: a pasted copy is read as nothing, a completed one as a disposition -------------
s="$(rr_attached "$hh" suggest)"
if [ -z "$s" ]; then
  fail "S1101 — no suggest line for the clean closed-unmerged clone; the paste checks cannot run"
else
  rr_log 1101 "$s"
  rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1101
  expect_keep "$hh" closed-unmerged "S1101 a pasted suggest line (with its prefix) is no disposition"
  rr_log 1101 "${s#suggest }"
  rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1101
  expect_keep "$hh" closed-unmerged "S1101 the suggest line without its prefix is still no disposition (the placeholders make it invalid)"
  body="${s#suggest resource-disposition: }"; filled="resource-disposition:"
  set -f
  for w in $body; do
    case "$w" in
      disposition=*) filled="$filled disposition=discard" ;;
      decision=*) filled="$filled decision=$URL" ;;
      *) filled="$filled $w" ;;
    esac
  done
  set +f
  rr_log 1101 "$filled"
  rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1101
  expect_due "$hh" "S1101 the suggest line with its two placeholders filled in is a valid disposition"
fi

# --- a stash record is closed-unmerged too and gets the suggest line only ----------------------------------------
echo s >> "$MAIN/f"; "$G" -C "$MAIN" stash -q
sha="$("$G" -C "$MAIN" rev-parse refs/stash)"
rr_issue 1111 closed; rr_pr 13 closed no feature/1111-x main
rr_record 1111 stash "$sha" item
rr_run --session "$RR_SESSION" 1111
expect_keep "$sha" closed-unmerged "S1101 a stash record without a disposition"
[ -z "$(rr_attached "$sha" at-stake)" ] || fail "S1101 — a stash record got an at-stake line"
expect_suggest "$sha" "S1101 a stash record gets the suggest line only"

# --- A108 addendum 2 (N9): a role clone inside the clone is part of it; a closed-unmerged clone still names its work ----
rc1="$(rr_clone rc1)"; rr_record 1101 clone "$rc1" item
rcl1="$(rr_role_clone "$rc1" 1101 Developer)"; rr_role_commit "$rcl1"   # a commit that only the role clone holds
[ -d "$rcl1/.git" ] || fail "S1101 — the fixture could not make a role clone"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1101
expect_keep "$rc1" closed-unmerged "S1101 a clone whose role clone holds a commit, and no disposition"
expect_keep "$rc1" role-clone:local-commits "S1101 the commit that only the role clone holds is named, next to closed-unmerged"
expect_atstake "$rc1" 0 no 0 "S1101 the at-stake line counts the pipeline clone itself, as before (a clean clone at a remote head)"
expect_suggest "$rc1" "S1101 a closed-unmerged clone with a role clone still gets the suggest line"
rr_log 1101 "resource-disposition: path=$rc1 disposition=discard decision=$URL"
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1101
expect_keep "$rc1" role-clone:local-commits "S1101 a valid disposition waives no data-loss check of the role clone either"
expect_keep_not "$rc1" closed-unmerged "S1101 a covered clone is no longer closed-unmerged"
for k in at-stake suggest evidence; do
  [ -z "$(rr_attached "$rc1" "$k")" ] || fail "S1101 — a $k line follows a keep line that is not closed-unmerged: $(rr_attached "$rc1" "$k")"
done

# --- a disposition needs a real decision: a placeholder, or a value that is no https URL, is no disposition (review r1 finding 3) ---
mkbad() { # name disposition decision -> $p: a clean clone of issue 1101 whose only disposition line carries exactly that decision value
  p="$(rr_clone "$1")"; rr_record 1101 clone "$p" item
  rr_log 1101 "resource-disposition: path=$p disposition=$2 decision=$3"
}
pu="$(rr_clone pd-url)"; rr_record 1101 clone "$pu" item              # its disposition line is made from the suggest line below
mkbad pd-tbd   archive:archive/1101-x TBD;                       pd_tbd="$p"
mkbad pd-http  patch:patch/1101-x.diff http://example.invalid/x; pd_http="$p"
mkbad pd-none  discard none;                                     pd_none="$p"
mkbad pd-ok    discard "$URL";                                   pd_ok="$p"     # control: an https URL
mkbad pd-rev   '<archive:<ref>|patch:<path>|discard>' "$URL";    pd_rev="$p"    # control: the action is still the placeholder
rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1101
s="$(rr_attached "$pu" suggest)"
if [ -z "$s" ]; then
  fail "S1101 — no suggest line for the clean closed-unmerged clone; the half-filled paste check cannot run"
else
  body="${s#suggest resource-disposition: }"; half="resource-disposition:"
  set -f
  for w in $body; do
    case "$w" in
      disposition=*) half="$half disposition=discard" ;;   # the action is filled in; decision=<URL> is left as it was printed
      *) half="$half $w" ;;
    esac
  done
  set +f
  case "$half" in *"decision=<"*) ;; *) fail "S1101 — the suggest line has no decision placeholder to leave in place: $s" ;; esac
  rr_log 1101 "$half"
  rr_run --session "$RR_SESSION" --scan "$SCRATCH" 1101
  expect_keep "$pu" closed-unmerged "S1101 the suggest line with only its action filled in still holds the placeholder decision=<URL>: no disposition"
fi
expect_keep "$pd_tbd" closed-unmerged "S1101 decision=TBD is no disposition"
expect_keep "$pd_http" closed-unmerged "S1101 an http (not https) decision is no disposition"
expect_keep "$pd_none" closed-unmerged "S1101 decision=none is no disposition"
for q in "$pu" "$pd_tbd" "$pd_http" "$pd_none"; do
  expect_suggest "$q" "S1101 a clone whose disposition line is no disposition keeps its suggest line"
done
expect_due "$pd_ok" "S1101 control: the same line with an https URL is a disposition"
expect_keep "$pd_rev" closed-unmerged "S1101 control: a disposition whose action is still the placeholder stays no disposition"

# --- the decision is judged by a positive grammar, not by a list of known placeholders (A108 addendum 3, P7) --------------------
# `https://`, a host of dot-separated labels (A-Za-z0-9-, none empty, none with a leading or trailing hyphen) with at least one dot, an
# optional :<digits>, then `/` and at least one more printable character; no `<`, `>` or user part. Each value below stands for one
# clause of that grammar, in a clone of its own (a scan directory and an issue of their own, so that the report stays small).
SCD="$W/scan-decision"
rr_issue 1120 closed; rr_pr 21 closed no feature/1120-x main
mkdec() { # name decision -> $p: a clean clone of issue 1120 whose only disposition line carries exactly that decision value
  p="$(rr_clone_in "$SCD" "$1")"; rr_record 1120 clone "$p" item
  rr_log 1120 "resource-disposition: path=$p disposition=discard decision=$2"
}
refused=('https:///record' 'https://x' 'https://host' 'https://.com/x' 'https://github.com' 'https://host/x' 'https://host.example/'
  'https://:8443/x' 'https://user@host.example/x' 'https://host.example:x/y' 'https://-host.example/x' 'https://host-.example/x'
  'https://host..example/x' 'https://github.com/<o>/r')
accepted=("$URL" 'https://host.example:8443/x' 'https://a.b/c' 'https://GitHub.com/o/r/issues/1' 'https://gitlab-ci.example.org/o/r/-/issues/1')
ref_p=(); acc_p=(); i=0
for v in "${refused[@]}"; do mkdec "dr$i" "$v"; ref_p[$i]="$p"; i=$((i + 1)); done
i=0
for v in "${accepted[@]}"; do mkdec "da$i" "$v"; acc_p[$i]="$p"; i=$((i + 1)); done
rr_run --session "$RR_SESSION" --scan "$SCD" 1120
expect_rc 0 "S1101 the decision table"
expect_result complete "S1101 the decision table"
i=0
for v in "${refused[@]}"; do
  expect_keep "${ref_p[$i]}" closed-unmerged "S1101 decision=$v is no disposition (it breaks the grammar of a decision)"
  i=$((i + 1))
done
i=0
for v in "${accepted[@]}"; do
  expect_due "${acc_p[$i]}" "S1101 decision=$v follows the grammar: a disposition"
  i=$((i + 1))
done

# the same for a stash record: a placeholder decision leaves it unprotected, a real URL protects it, a value that is no decision does not
echo t >> "$MAIN/f"; "$G" -C "$MAIN" stash -q; sha2="$("$G" -C "$MAIN" rev-parse refs/stash)"
echo u >> "$MAIN/f"; "$G" -C "$MAIN" stash -q; sha3="$("$G" -C "$MAIN" rev-parse refs/stash)"
echo v >> "$MAIN/f"; "$G" -C "$MAIN" stash -q; sha4="$("$G" -C "$MAIN" rev-parse refs/stash)"
rr_record 1111 stash "$sha2" item
rr_record 1111 stash "$sha3" item
rr_record 1111 stash "$sha4" item
rr_log 1111 "resource-disposition: path=$sha2 disposition=discard decision=<URL>"
rr_log 1111 "resource-disposition: path=$sha3 disposition=discard decision=$URL"
rr_log 1111 "resource-disposition: path=$sha4 disposition=discard decision=https://x"
rr_run --session "$RR_SESSION" 1111
expect_keep "$sha2" closed-unmerged "S1101 a stash record whose decision is the placeholder is no disposition"
expect_keep "$sha2" stash "S1101 the stash stays unprotected with a placeholder decision"
expect_keep "$sha3" trash:not-movable-intact "S1101 (A108 addendum 9) a stash record whose https decision covers it is covered, and still never due: the standalone stash has no intact folder to move, so it is kept trash:not-movable-intact (red now: due)"
expect_keep_not "$sha3" closed-unmerged "S1101 control: a stash record with an https decision is covered, so it is no longer closed-unmerged"
expect_keep "$sha4" closed-unmerged "S1101 a stash record whose decision is https://x (no dot, no path) is no disposition"
expect_keep "$sha4" stash "S1101 the stash stays unprotected with a decision that breaks the grammar"

leak_dir_empty "$LEAK" "S1101"
test_done

#!/usr/bin/env bash
# S1110 — the rule text of "Temporary role resources" after Decisions 149 and 156 (A108 addendum 10, Decision 143): register before first use and the launcher's TMPDIR, the record line, the authenticated account and one writer per comment, the two due facts (the owning PR merged or closed, no session in the folder or below it), the report and its `--sessions` input, the manager's cleanup after merges, the recheck, the move to the Trash with `/usr/bin/trash -s -v "$source"`, the log with the head from the registry and `head-source=`, the receipts and the Trash retention; none of the retired clauses (#1065 AC4, AC6, AC7, AC10-AC14; Decision 149)
# Covers: F89, F90
#
# Pins by meaning, one fixed clause per obligation, each exactly once in the subsection (whitespace-normalized) and, where it
# belongs to one paragraph, in that paragraph: the paragraphs open with **Due.**, **Report.**, **Cleanup.** and **Log.** (in that
# order), the record line and the first paragraphs stand before **Due.**, the recheck and the move paragraphs stand between
# **Cleanup.** and **Log.**, and the two receipt lines and the closing paragraph stand after **Log.**. S1111 holds the same text byte for
# byte (the accepted text of Decision 149, test/fixtures/temporary-role-resources-149.txt, as one pair of the freeze chain); this case is
# the part that outlives that chain: it pins the clauses, not the bytes. S741 holds the obligations (the strings that name the reporter,
# the Trash command and the receipt fields) and the Shared sentence.
# Absence pins: the end-of-pipeline vocabulary of the dropped design (`after-merge:`, `pipeline-done:`, `scope=pipeline`,
# `active:pipeline-open`), a `--remove` flag, the destructive commands of the first design (`git worktree remove`, `rm -r`,
# `git stash drop`, never `--force`, `may be dropped`, the old receipt forms), and every clause that Decision 143 retired: the
# disposition line, `closed-unmerged`, the `at-stake` and `suggest` lines, the owner clause, the process and lock scans, Git run in a
# candidate and the checks that read it (`dirty`, `local-commits`, `open-pr`, the stash check, `role-clone:`), the modification-time
# window and the paragraphs of the old text (**Ownership record.**, **Due events.**, **Checks.**, **Removal.**, "Order at a child's
# merge", "Cleanup after the merge", **Leftover report.**).
# Controls run on the accepted text itself, so they hold on any head: the pins accept it, and each removed, duplicated, misplaced or
# planted fragment is reported. Red until the Developer writes the accepted wording (today's file holds the text of addendum 9).
# Decision 156 (the maintainer's "156: 1") changes one invocation of the accepted text: the **Report.** paragraph runs
# `$SPEC_DRIVEN_GUARDRAILS_DIR/role-resources.sh`, not the bare name, because S162 found that the bare name does not resolve in an
# adopter installation. Pin R-command holds that form; it is the only pin that moved, and it is red until SKILL.md carries it.
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
R="$TEST_REPO_ROOT"
SKILL="$R/skills/role-contracts/SKILL.md"
[ -f "$SKILL" ] || { fail "S1110 — skills/role-contracts/SKILL.md is missing"; test_done; }
[ -f "$R/test/fixtures/temporary-role-resources-149.txt" ] || { fail "S1110 — test/fixtures/temporary-role-resources-149.txt is missing"; test_done; }

PINS="$SANDBOX/pins.py"
cat >"$PINS" <<'PY'
import os
import re
import runpy
import sys

sys.dont_write_bytecode = True
SEAM = "test/fixtures/m7-chain-1065.py"
ROOT = os.environ.get("S1110_ROOT", "")
HEADS = ["**Due.**", "**Report.**", "**Cleanup.**", "**Log.**"]
REGION_OF = {"due": "**Due.**", "report": "**Report.**", "cleanup": "**Cleanup.**", "log": "**Log.**"}

# (id, scope, fixed text). scope: sub = the whole subsection; intro = before **Due.**; due, report, cleanup, log = from that
# paragraph's opening word up to the next of the four.
PINS = [
    ("I-register-before-first-use", "intro", "Register it before first use, including the pipeline clone before first dispatch."),
    ("I-orchestrator-records", "intro", "The orchestrator records the creator's facts in the work item's Pipeline log."),
    ("I-role-reports", "intro", "A role reports resources it creates."),
    ("I-launcher-tmpdir", "intro", "Launcher-provided `TMPDIR` is inside the registered clone and its contents are covered by that record."),
    ("I-record-line", "intro", "`resource: kind=<clone|worktree|scratch|stash> path=<absolute-path-or-stash-SHA> session=<creator-id> [agent=<agent-id>] item=#<n> scope=<item|release> base=<ref> head=<40-hex> created=<UTC-RFC3339>`"),
    ("I-authenticated-account", "intro", "Read records and receipts from recognized Pipeline log comments by the authenticated GitHub account."),
    ("I-one-writer", "intro", "Each comment has one writer. The cleanup session creates separate comments."),
    ("I-validate-before-authority", "intro", "Validate the record, exact path, physical identity and containment before assigning move authority."),
    ("I-protect-reporting-checkout", "intro", "Protect the reporting checkout and its worktrees."),
    ("I-unrecorded-stay", "intro", "Report unrecorded resources by kind and group with available evidence. They stay in place."),
    ("D-two-facts", "due", "A valid recorded folder is due when its owning PR is merged or closed on GitHub and the current session list shows no session working in the folder or any descendant."),
    ("D-named-keeps", "due", "Open PRs, active sessions, and missing, ambiguous or unavailable evidence yield a named keep."),
    ("D-issue-closure", "due", "Issue closure alone is insufficient."),
    ("D-child-follows-own-pr", "due", "A child item's folder follows the child's PR, including a release-branch merge. A shared release resource follows its own associated release PR."),
    ("D-no-identity-disposition-end-marker", "due", "Creator identity, disposition and end markers are unnecessary."),
    ("D-no-git-in-folder", "due", "Git runs nowhere inside a candidate folder."),
    ("D-local-work-travels", "due", "Uncommitted, ignored and local-only contents travel with a due folder."),
    ("R-command", "report", "Run `$SPEC_DRIVEN_GUARDRAILS_DIR/role-resources.sh --session <id> [--sessions <file>] [--scan <dir>]... <issue>...` from an outside reporting checkout."),
    ("R-session-list-input", "report", "Supply one absolute working directory per line from a successful current session-list read covering the folders in scope."),
    ("R-empty-list-and-unknown", "report", "A successfully read empty list is valid. An unavailable or malformed list leaves session use unknown."),
    ("R-writes-nothing", "report", "The reporter writes no resource, ref or comment."),
    ("R-verdicts", "report", "It gives `due`, `keep` or `unrecorded` verdicts, with evidence and a `result=complete` or `result=incomplete` line."),
    ("R-incomplete-has-no-due", "report", "An incomplete report has no due paths."),
    ("C-manager-after-merges", "cleanup", "The manager runs cleanup after merges, whoever merged, and includes closed PRs when cleanup runs."),
    ("C-managerless", "cleanup", "In a managerless project, an outside session acts."),
    ("C-role-cannot-remove", "cleanup", "A dispatched role cannot remove resources."),
    ("C-main-merge-completion", "cleanup", "Main merge still means pipeline completion."),
    ("C-outside-executor", "cleanup", "Autonomous cleanup takes place outside the executor and merge-command path after completion."),
    ("C-remote-refs-separate", "cleanup", "Remote-ref cleanup follows the workflow's separate rules."),
    ("C-report-before-acting", "cleanup", "Report before acting. Immediately before each move, run the reporter again with fresh GitHub and session-list evidence for all issues naming the folder or its separately registered descendants."),
    ("C-complete-due-same-directory", "cleanup", "Require a complete due verdict for the same physical directory."),
    ("C-keep-under-any-spelling", "cleanup", "A keep under any spelling or on a registered descendant blocks the move."),
    ("C-not-intact-stays", "cleanup", "Keep resources that cannot move intact, including external-gitdir worktrees and standalone stash SHAs."),
    ("C-trash-command", "cleanup", "Move the whole directory once with `/usr/bin/trash -s -v \"$source\"` on its verified absolute physical path."),
    ("C-success-proof", "cleanup", "Record success only after exit zero, confirmed absence at the source and a verified native Trash destination with the same directory identity."),
    ("C-failed-move-is-keep", "cleanup", "A failed, unavailable or uncertain move is a keep. Preserve all surviving copies and report their observed locations."),
    ("C-no-deletion", "cleanup", "Cleanup uses no permanent deletion, force or destructive Git fallback."),
    ("L-new-comment", "log", "Create a new `Pipeline log (cleanup, session <id>)` comment with the PR and state, merge commit when applicable, before and after reports, and a line for every confirmed move or keep."),
    ("L-actual-trash-location", "log", "Use the actual verified Trash location, including any collision rename."),
    ("L-head-from-registry", "log", "Record the last known SHA from the registry, `unknown` when unavailable, or `none` for non-Git scratch. An unavailable SHA does not block the move."),
    ("L-removed-line-form", "log", "`resource-removed: path=<original-absolute-path> head=<40-hex|unknown|none> head-source=<registry|unknown|none> moved=<UTC-RFC3339> trash=<encoded-absolute-destination> identity=<device>:<inode> [source=<encoded-physical-source>]`"),
    ("L-kept-line-form", "log", "`resource-kept: path=<original-absolute-path> reason=<reason-words>`"),
    ("L-receipt-matches-registration", "log", "Match each receipt to its exact registration. A receipt can explain confirmed absence, including absence of a named physical source."),
    ("L-recreated-and-missing", "log", "Judge a recreated directory on current evidence. A missing path alone is a keep."),
    ("L-retry-receipt", "log", "If posting fails after a verified move, retry the receipt."),
    ("L-trash-retention", "log", "Report the outcomes to the maintainer, who retains the Trash contents for at least seven days or uses Finder's 30-day auto-empty. Cleanup never empties Trash."),
]
# (id, fixed text) that the subsection must not carry
ABSENT = [
    # the end-of-pipeline vocabulary and the flag of the dropped design
    ("after-merge-line", "after-merge:"),
    ("pipeline-done-line", "pipeline-done:"),
    ("scope-pipeline", "scope=pipeline"),
    ("active-pipeline-open", "active:pipeline-open"),
    ("remove-flag", "--remove"),
    # the destructive commands, the by-hand line and the old receipt forms of the first design
    ("worktree-remove-command", "git worktree remove"),
    ("recursive-remove-command", "rm -r"),
    ("stash-drop-command", "git stash drop"),
    ("never-force-list", "never `--force`"),
    ("stash-may-be-dropped", "may be dropped"),
    ("old-receipt-form", "report=<reporter line>"),
    ("removed-by-hand-line", "report=missing"),
    ("old-kept-line-reasons", "reporter reasons"),
    # Decision 143: no disposition, no owner clause, no process or lock scan, no Git in a candidate, no check that reads it
    ("disposition-line", "resource-disposition"),
    ("closed-unmerged-keep", "closed-unmerged"),
    ("at-stake-line", "at-stake"),
    ("suggest-line", "suggest"),
    ("owner-clause", "owner-unverified"),
    ("process-scan", "lsof"),
    ("index-lock-scan", "index.lock"),
    ("head-lock-scan", "HEAD.lock"),
    ("git-status-read", "git status"),
    ("remote-tip-read", "ls-remote"),
    ("dirty-reason", "`dirty`"),
    ("local-commits-reason", "local-commits"),
    ("open-pr-reason", "open-pr"),
    ("role-clone-reason", "role-clone:"),
    ("stash-entry-check", "stash entry"),
    ("modification-time-window", "modification-time"),
    ("no-record-reason", "no-record"),
    ("unverifiable-git-reason", "unverifiable:git"),
    # the paragraphs of the old text
    ("ownership-record-paragraph", "**Ownership record.**"),
    ("due-events-paragraph", "**Due events.**"),
    ("checks-paragraph", "**Checks.**"),
    ("removal-paragraph", "**Removal.**"),
    ("order-at-a-childs-merge", "Order at a child's merge"),
    ("cleanup-after-the-merge", "Cleanup after the merge"),
    ("leftover-report", "Leftover report"),
]


def norm(s):
    return re.sub(r"\s+", " ", s).strip()


def accepted_text():
    try:
        return runpy.run_path(os.path.join(ROOT, SEAM))["accepted"](ROOT)
    except Exception:
        return None


def section(text):
    m = re.search(r"^### Temporary role resources[ \t]*$", text, re.M)
    if not m:
        return None
    rest = text[m.end():]
    n = re.search(r"^#{1,3} ", rest, re.M)
    return rest[:n.start()] if n else rest


def region(body, scope):
    """The text of one paragraph group: up to the next of the four heads, whichever comes first in the file; None when missing."""
    if scope == "sub":
        return body
    pos = [body.find(h) for h in HEADS]
    if scope == "intro":
        found = [p for p in pos if p >= 0]
        return body[:min(found)] if found else None
    start = body.find(REGION_OF[scope])
    if start < 0:
        return None
    later = [p for p in pos if p > start]
    return body[start:min(later)] if later else body[start:]


def problems_body(body):
    out = []
    for pid, scope, needle in PINS:
        where = region(body, scope)
        if where is None:
            out.append("pin:%s: the paragraph %s is missing" % (pid, REGION_OF.get(scope, "**Due.**")))
            continue
        n = where.count(needle)
        if n != 1:
            out.append("pin:%s: expected once in %s, found %d: %s" % (pid, "the subsection" if scope == "sub" else "its paragraph (%s)" % scope, n, needle[:70]))
    for pid, needle in ABSENT:
        if needle in body:
            out.append("absent:%s: the subsection carries '%s'" % (pid, needle))
    pos = [body.find(h) for h in HEADS]
    if -1 in pos or pos != sorted(pos):
        out.append("order: the paragraphs %s are not all there in that order (positions %s)" % (", ".join(HEADS), pos))
    return out


def problems(text):
    sec = section(text)
    if sec is None:
        return ["section: no '### Temporary role resources' subsection"]
    return problems_body(norm(sec))


def reference(root, out):
    text = accepted_text()
    if text is None:
        print("the accepted text cannot be read from the seam", file=sys.stderr)
        return 1
    open(out, "w", encoding="utf-8").write(text + "\n")
    return 0


def controls(text):
    sec = section(text)
    if sec is None:
        return ["control: no subsection in the reference"]
    body = norm(sec)
    undetected = []

    def expect(label, mutated, token):
        if not any(p.startswith(token) for p in problems_body(mutated)):
            undetected.append("control: %s was not detected" % label)

    for pid, scope, needle in PINS:
        if body.count(needle) != 1:
            undetected.append("control: the reference does not carry %s exactly once" % pid)
            continue
        expect("removing %s" % pid, body.replace(needle, "", 1), "pin:%s:" % pid)
        expect("duplicating %s" % pid, body.replace(needle, needle + " " + needle, 1), "pin:%s:" % pid)
        if scope != "sub":
            rest = body.replace(needle, "", 1)
            # a clause moved out of its paragraph: to the front for the last group, to the end for every other
            moved = needle + " " + rest if scope == "log" else rest + " " + needle
            expect("moving %s out of its paragraph" % pid, moved, "pin:%s:" % pid)
    for pid, needle in ABSENT:
        expect("planting %s" % pid, body + " " + needle, "absent:%s:" % pid)
    for head in HEADS:
        if body.count(head) != 1:
            undetected.append("control: the reference does not carry %s exactly once" % head)
            continue
        expect("renaming %s" % head, body.replace(head, "**Renamed.**", 1), "order:")
    swapped = body.replace(HEADS[2], "@@C@@", 1).replace(HEADS[3], HEADS[2], 1).replace("@@C@@", HEADS[3], 1)
    expect("swapping %s and %s" % (HEADS[2], HEADS[3]), swapped, "order:")
    swapped = body.replace(HEADS[0], "@@D@@", 1).replace(HEADS[1], HEADS[0], 1).replace("@@D@@", HEADS[1], 1)
    expect("swapping %s and %s" % (HEADS[0], HEADS[1]), swapped, "order:")
    return undetected


def main(argv):
    if len(argv) == 2 and argv[0] == "check":
        for p in problems(open(argv[1], encoding="utf-8").read()):
            print(p)
        return 0
    if len(argv) == 3 and argv[0] == "ref":
        return reference(argv[1], argv[2])
    if len(argv) == 2 and argv[0] == "controls":
        for p in controls(open(argv[1], encoding="utf-8").read()):
            print(p)
        return 0
    print("usage: pins.py check FILE | ref ROOT OUT | controls FILE", file=sys.stderr)
    return 2


sys.exit(main(sys.argv[1:]))
PY

export S1110_ROOT="$R"
# the accepted wording, read through the seam of S1111: the pins must accept it, and every control must be detected
python3 -I "$PINS" ref "$R" "$SANDBOX/ref.md" || fail "S1110 control — cannot read the accepted text through the seam"
if [ -f "$SANDBOX/ref.md" ]; then
  refp="$(python3 -I "$PINS" check "$SANDBOX/ref.md")"
  [ -z "$refp" ] || fail "S1110 control — the pins reject the accepted wording: $(printf '%s' "$refp" | head -n 3 | tr '\n' ';')"
  ctl="$(python3 -I "$PINS" controls "$SANDBOX/ref.md")"
  [ -z "$ctl" ] || fail "S1110 control — $(printf '%s' "$ctl" | head -n 3 | tr '\n' ';')"
fi
# the whole SKILL.md that the #706 chain composes (the file the Developer must produce; the seam of S1111 builds it in the sandbox,
# which goes away with this run) passes the pins too: the pins and the chain cannot drift apart, and the green side holds on any head
if python3 -I "$R/test/fixtures/m7-chain-1065.py" apply "$R" "$SANDBOX/composed" 2>"$SANDBOX/composed.err"; then
  compp="$(python3 -I "$PINS" check "$SANDBOX/composed/skills/role-contracts/SKILL.md")"
  [ -z "$compp" ] || fail "S1110 control — the pins reject the SKILL.md that the chain composes: $(printf '%s' "$compp" | head -n 3 | tr '\n' ';')"
else
  fail "S1110 control — the seam could not compose the SKILL.md of the chain: $(head -n 3 "$SANDBOX/composed.err" | tr '\n' ' ')"
fi

# the real file
real="$(python3 -I "$PINS" check "$SKILL")"
while IFS= read -r l; do
  [ -z "$l" ] || fail "S1110 — $l"
done <<<"$real"

test_done

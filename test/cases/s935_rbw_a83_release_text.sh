#!/usr/bin/env bash
# S935 — #859 release into main text: the accepted A83 sentence is a bullet under "Merging the release branch into main", anchored to spec-driven-guardrails, and the existing bullets are unchanged
# Covers: F80
set -uo pipefail
# shellcheck source-path=SCRIPTDIR
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
sandbox_create
trap sandbox_destroy EXIT
RBW="$TEST_REPO_ROOT/skills/release-branch-workflow/SKILL.md"
python3 -I - "$RBW" <<'PY' || fail "S935 — the A83 release-to-main bullet under 'Merging the release branch into main' (#859 AC3)"
import os, re, sys

SENTENCE = ("The release PR may use A83 on its own current merge tree; work-item records do not substitute for a "
            "release-wide run. The same human confirmation and holistic review are required.")
ANCHOR = "spec-driven-guardrails"  # the qualifier's anchor only; its wording is the maintainer's (OR43)
# The four bullets of the section at dca779f, whitespace-normalised: they stay unchanged.
EXISTING = [
    "Present the release branch as ready, along with the proposed version bump.",
    "Wait for explicit confirmation.",
    "The maintainer's confirmation covers both the merge itself and the version bump proposal in one step "
    "— don't make this two separate round-trips.",
    "Every merge into `main` gives the runtime-appropriate fresh-context reminder (Claude `/clear`; Codex CLI "
    "`/clear` or `/new`; desktop New chat), and the reminder notes that a release being tagged is tagged first; "
    "it is not a stop. Tagging is a maintainer-requested follow-up that can happen before the reset; it is not "
    "detected and gives no reminder of its own. A work-item merge into `release/*` continues without a reminder. "
    "Complete durable reporting before the merge; context reset stays human.",
]
HEAD = "## Merging the release branch into `main`"
norm = lambda s: re.sub(r"\s+", " ", s).strip()


def items(text):
    """Bullets of the section, whitespace-normalised: a '- ' line plus its indented continuation lines."""
    out, cur, inside = [], None, False
    for line in text.split("\n"):
        if line.startswith("## "):
            if inside:
                break
            inside = line.rstrip() == HEAD
            continue
        if not inside:
            continue
        if line.startswith("- "):
            cur = [line[2:]]
            out.append(cur)
        elif cur is not None and line.startswith(" ") and line.strip():
            cur.append(line)
        else:
            cur = None
    return [norm(" ".join(c)) for c in out]


def problems(text):
    its = items(text)
    if not its:
        return ["the section '%s' is missing or has no bullet" % HEAD]
    out = []
    hit = [i for i in its if SENTENCE in i]
    if len(hit) != 1:
        out.append("%d bullets under '%s' carry the accepted A83 sentence (expected exactly 1)" % (len(hit), HEAD))
    elif ANCHOR not in hit[0].replace(SENTENCE, ""):
        out.append("the A83 bullet does not name %s beside the sentence (the applies-only qualifier)" % ANCHOR)
    for e in EXISTING:
        if e not in its:
            out.append("an existing bullet is missing or changed: %s" % e[:60])
    return out


with open(sys.argv[1], encoding="utf-8") as f:
    real = f.read()
bad = problems(real)
for b in bad:
    print("FAIL: " + b, file=sys.stderr)

# Controls on a reference text: the real file with the accepted bullet planted after the last existing bullet.
# They run on any head, so they hold before and after the production text exists.
after = "\nAfter the merge, release-scope temporary resources"
assert after in real, "reference anchor absent: the paragraph after the list moved"
planted = ("- " + SENTENCE + " This applies in " + ANCHOR + " only.\n")
ref = real.replace(after, planted + after, 1) if SENTENCE not in real else real
ctl = []
if problems(ref):
    ctl.append("control: the reference with the accepted bullet was refused: %s" % problems(ref))
muts = {
    "sentence removed": ref.replace(SENTENCE, ""),
    "anchor removed": ref.replace(ANCHOR, "elsewhere"),
    "sentence reworded": ref.replace("may use A83", "may not use A83"),
    "sentence listed twice": ref.replace(planted, planted + planted),
    "an existing bullet removed": ref.replace("- Wait for explicit confirmation.\n", ""),
    "an existing bullet reworded": ref.replace("Wait for explicit confirmation.", "Wait for confirmation."),
    "last existing bullet cut": ref.replace("context reset stays human.", ""),
    "sentence as a paragraph, not a bullet": ref.replace(planted, planted[2:]),
    "bullet in another section": re.sub(r"(?m)^(## GitHub[^\n]*\n)", lambda m: m.group(1) + "\n" + planted,
                                        ref.replace(planted, ""), count=1),
}
for label, m in muts.items():
    if m == ref:
        ctl.append("control (%s): the mutation changed nothing" % label)
    elif not problems(m):
        ctl.append("deletion control (%s) was not detected" % label)
for c in ctl:
    print("FAIL: S935 " + c, file=sys.stderr)
sys.exit(1 if bad or ctl else 0)
PY
test_done

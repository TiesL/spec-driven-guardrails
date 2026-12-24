#!/usr/bin/env python3
"""test/fixtures/role-process-profile.py — the approved permission profile of
A69 (maintainer decision D4) and of A119 (maintainer decision D179, #1076:
list A, nine rows, Claude only), written out item for item, and a checker.

  role-process-profile.py expected          the approved rows, tab separated
  role-process-profile.py check <tsv>       exit 0 when <tsv> holds exactly them
  role-process-profile.py argv <role> claude <sdg> <argv-file>
                                            exit 0 when the child's argv carries
                                            exactly that role's profile
  role-process-profile.py header <tsv>      exit 0 when the file's comment header is the A69
                                            header with D179 named next to #716 D4 and
                                            no other change (A119, #1076 AC8)
  role-process-profile.py a69-region <arch> print the A69 profile table of ARCHITECTURE.md
  role-process-profile.py a69 <file>        exit 0 when the A69 table region in <file>
                                            (a --a69-region output or ARCHITECTURE.md)
                                            states exactly the D179 rows (C10-C12, D5a),
                                            and no other row names fetch, merge or shasum
                                            (A119 E1, #1076 AC9)
  role-process-profile.py codex-argv <role> <sdg> <argv-file> <clone-git> <model> <effort> <report>
                                            exit 0 when a Codex child's argv is what
                                            codex-role-launch.sh makes of the call
                                            role-process.sh must give it (A69
                                            addendum 3): the profile file's own
                                            Codex rows, never a pinned list, and
                                            after -m <model> exactly one pair
                                            -c model_reasoning_effort=<effort> (A69
                                            addendum 4, A97 addendum 4); <effort> is
                                            the case's own value, never read from
                                            the argv

Rows are `role<TAB>runtime<TAB>kind<TAB>item`; `kind` is mode, allow, deny or
flag; `{SDG}` stays unexpanded in the file. Comment lines (#), blank lines and
a header row whose first field is `role` are ignored. A test fixture, not a
test: run with python3 -I.
"""
import sys

ROLES = ["Product", "Architect", "QA", "Developer", "Reviewer"]
SDG = "{SDG}"
WRITERS = ["Product", "Architect", "QA", "Developer"]
GH_DENY_VERBS = [
    "issue create", "issue edit", "issue comment", "issue close", "issue reopen",
    "issue delete", "pr create", "pr edit", "pr comment", "pr review", "pr merge",
    "pr close", "pr reopen", "pr ready", "pr checkout", "release", "repo", "label",
    "workflow", "run", "secret", "variable", "auth", "gist", "project",
]
C5 = ["Bash(git status)", "Bash(git status *)", "Bash(git diff)", "Bash(git diff *)",
      "Bash(git log)", "Bash(git log *)", "Bash(git show *)", "Bash(git rev-parse *)",
      "Bash(git ls-files *)", "Bash(git merge-base *)", "Bash(git blame *)",
      "Bash(git grep *)", "Bash(git branch --show-current)"]
C6 = ["Bash(git add *)", "Bash(git commit *)", "Bash(git push)", "Bash(git push origin *)"]
C7 = ["Bash(git mv *)", "Bash(git rm *)"]
C8 = ["Bash(gh issue view *)", "Bash(gh pr view *)", "Bash(gh pr diff *)", "Bash(gh pr checks *)"]
C9 = ["Bash(./check)", "Bash(./check *)", "Bash(bash test/*)", "Bash(shellcheck *)"]
D3 = ["Bash(git push --force *)", "Bash(git push -f *)", "Bash(git push --force-with-lease *)",
      "Bash(git push --delete *)", "Bash(git push --mirror *)"]
D5 = ["Edit", "Write", "NotebookEdit", "Bash(git add *)", "Bash(git commit *)",
      "Bash(git push)", "Bash(git push *)"]
# D179 (#1076, A119 E1, list A): Developer and QA each fetch and merge the base, the one deny
# row bounds the release glob (it matches a second ref or an option after the branch name);
# QA alone computes its provenance hashes. Claude rows only; no Codex row changes.
D179_ALLOW = ["Bash(git fetch origin)", "Bash(git merge origin/main)", "Bash(git merge origin/release/*)"]
D179_DENY = ["Bash(git merge * *)"]
D179_QA_ONLY = ["Bash(shasum *)"]


def expected_rows():
    rows = []
    for role in ROLES:
        c = lambda kind, item: rows.append((role, "claude", kind, item))
        c("mode", "dontAsk")
        for i in ["Read", "Glob", "Grep"]:
            c("allow", i)
        if role in WRITERS:
            for i in ["Edit", "Write"]:
                c("allow", i)
        c("allow", "Bash(%s/skills/pre-merge-review/model-record-emit.sh *)" % SDG)
        if role == "Reviewer":
            c("allow", "Bash(%s/skills/pre-merge-review/finding-carryforward-gate.sh *)" % SDG)
        for i in C5:
            c("allow", i)
        if role in WRITERS:
            for i in C6:
                c("allow", i)
        if role in ("QA", "Developer"):
            for i in C7:
                c("allow", i)
        for i in C8:
            c("allow", i)
        if role in ("QA", "Developer", "Reviewer"):
            for i in C9:
                c("allow", i)
        if role in ("QA", "Developer"):
            for i in D179_ALLOW:
                c("allow", i)
        if role == "QA":
            for i in D179_QA_ONLY:
                c("allow", i)
        if role == "Reviewer":
            # Decision 193 (#1129, A122 addendum 1): the one Skill grant, by name
            c("allow", "Skill(security-review)")
        c("deny", "Bash(gh api)")
        c("deny", "Bash(gh api *)")
        for v in GH_DENY_VERBS:
            c("deny", "Bash(gh %s *)" % v)
        for i in D3:
            c("deny", i)
        c("deny", "WebFetch")
        c("deny", "WebSearch")
        if role in ("QA", "Developer"):
            for i in D179_DENY:
                c("deny", i)
        if role == "Reviewer":
            for i in D5:
                c("deny", i)
        rows.append((role, "codex", "flag", "--ephemeral"))
    return rows


def read_rows(path):
    rows = []
    for line in open(path, encoding="utf-8").read().split("\n"):
        if not line.strip() or line.startswith("#"):
            continue
        f = line.split("\t")
        if f[0] == "role":
            continue
        rows.append(tuple(f))
    return rows


def check(path):
    got, want = read_rows(path), expected_rows()
    problems = []
    for r in sorted(set(want) - set(got)):
        problems.append("missing: " + "\t".join(r))
    for r in sorted(set(got) - set(want)):
        problems.append("not approved: " + "\t".join(r))
    if len(got) != len(set(got)):
        problems.append("duplicate rows")
    for r in got:
        if len(r) != 4:
            problems.append("not four columns: " + "\t".join(r))
    for p in problems:
        print(p)
    return 1 if problems else 0


# The comment block of process-profiles.tsv at the base (#716 D4, A69 addendum 3), flattened: the
# only change AC8 allows is that D179 is named next to #716 D4.
OLD_HEADER = ("skills/role-contracts/process-profiles.tsv: the permission profile of every "
              "process-launched role child, read only by role-process.sh (#716, A69). "
              "Columns: role, runtime, kind (mode, allow, deny or flag), item. {SDG} is the "
              "resolved $SPEC_DRIVEN_GUARDRAILS_DIR. These are exactly the items the "
              "maintainer approved (#716 D4); any change needs that approval again. "
              "docs/model-routing.md repeats the rows between its process-profiles markers.")


def header_problems(path):
    import re
    lines = open(path, encoding="utf-8").read().split("\n")
    comments = []
    for line in lines:
        if line.startswith("role\t"):
            break
        if line.startswith("#"):
            comments.append(line[1:].strip())
    flat = re.sub(r"\s+", " ", " ".join(comments)).strip()
    problems = []
    if flat.count("D179") != 1:
        problems.append("header: D179 is named %d times, expected once" % flat.count("D179"))
    if not re.search(r"#716 D4[^.()]{0,14}D179", flat):
        problems.append("header: D179 is not named next to #716 D4")
    stripped = re.sub(r"\s*(?:,|and|\+|/|;)?\s*(?:#1076\s+)?D179", "", flat)
    stripped = re.sub(r"\s+", " ", stripped).strip()
    if stripped != OLD_HEADER:
        problems.append("header: the comment block changed by more than naming D179: %r" % stripped[:120])
    return problems


def a69_region(path):
    text = open(path, encoding="utf-8").read()
    start = text.find("Proposed items, P A Q D R")
    end = text.find("| # | Codex item", start)
    if start < 0 or end < 0:
        return None
    return text[start:end + len("| # | Codex item")]


A69_ROLES = ["Product", "Architect", "QA", "Developer", "Reviewer"]
A69_D179_ROWS = ("C10", "C11", "C12", "D5a")


def a69_problems(path):
    """The A69 table of ARCHITECTURE.md against D179's rows, read by row id and role column."""
    import re
    text = open(path, encoding="utf-8").read()
    region = text if text.startswith("Proposed items, P A Q D R") else a69_region(path)
    if region is None:
        return ["a69: the profile table of A69 was not found"]
    got, other = set(), []
    for line in region.split("\n"):
        m = re.match(r"^\s*\|\s*([A-Z][0-9]+a?)\s*\|\s*(.*?)\s*\|\s*(x?)\s*\|\s*(x?)\s*\|\s*(x?)\s*\|\s*(x?)\s*\|\s*(x?)\s*\|\s*$", line)
        if not m:
            continue
        rid, items, flags = m.group(1), m.group(2), m.groups()[2:]
        kind = re.search(r"\((allow|deny)", items)
        spans = re.findall(r"`([^`]+)`", items)
        if rid in A69_D179_ROWS:
            if not kind:
                got.add(("row " + rid + " names no allow or deny", "", "", ""))
                continue
            for role, flag in zip(A69_ROLES, flags):
                if flag == "x":
                    for it in spans:
                        got.add((role, "claude", kind.group(1), it))
        elif re.search(r"git (fetch|merge )|shasum", items):
            other.append(rid)
    want = {r for r in expected_rows() if r[1] == "claude" and
            (r[3] in D179_ALLOW + D179_DENY + D179_QA_ONLY)}
    problems = []
    for r in sorted(want - got):
        problems.append("a69: the table lacks " + "\t".join(r))
    for r in sorted(got - want):
        problems.append("a69: the table states a row that D179 does not approve: " + "\t".join(r))
    for rid in other:
        problems.append("a69: row %s also names fetch, merge or shasum" % rid)
    for rid in A69_D179_ROWS:
        if not re.search(r"^\s*\|\s*%s\s*\|" % rid, region, re.M):
            problems.append("a69: row %s is missing" % rid)
    return problems


def argv_check(role, runtime, sdg, argfile):
    argv = open(argfile, encoding="utf-8").read().split("\n")
    if argv and argv[-1] == "":
        argv.pop()
    problems = []
    rows = [r for r in expected_rows() if r[0] == role and r[1] == runtime]
    if runtime == "codex":
        problems.append("use codex-argv for a Codex child (A69 addendum 3)")
    else:
        if argv.count("--permission-mode") != 1:
            problems.append("--permission-mode count is %d" % argv.count("--permission-mode"))
        else:
            i = argv.index("--permission-mode")
            if i + 1 >= len(argv) or argv[i + 1] != "dontAsk":
                problems.append("permission mode is not dontAsk")

        def values(*names):
            out, i = [], 0
            while i < len(argv):
                if argv[i] in names:
                    i += 1
                    while i < len(argv) and not argv[i].startswith("--"):
                        out.append(argv[i])
                        i += 1
                else:
                    i += 1
            return "\n".join(out)

        for kind, names in (("allow", ("--allowedTools", "--allowed-tools")),
                            ("deny", ("--disallowedTools", "--disallowed-tools"))):
            text = values(*names)
            items = sorted((r[3].replace(SDG, sdg) for r in rows if r[2] == kind), key=len, reverse=True)
            for it in items:
                if it not in text:
                    problems.append("%s item missing: %s" % (kind, it))
                text = text.replace(it, "", 1)
            if text.strip(" \n,"):
                problems.append("%s has more than the profile: %r" % (kind, text.strip(" \n,")))
    for p in problems:
        print(p)
    return 1 if problems else 0


NEVER_CALLER = ["-s", "--sandbox", "-C", "--cd", "--add-dir", "-c", "--config", "resume", "fork",
                "review", "--continue", "--last", "--fork-session", "--full-auto", "--yolo",
                "--dangerously-bypass-approvals-and-sandbox", "--dangerously-bypass-hook-trust",
                "--ignore-rules", "--ignore-user-config", "--worktree", "danger-full-access"]


def tsv_flags(sdg, role):
    """The role's Codex flag words, in file order, from the profile file itself."""
    path = sdg + "/skills/role-contracts/process-profiles.tsv"
    words = []
    for r in read_rows(path):
        if len(r) == 4 and r[0] == role and r[1] == "codex" and r[2] == "flag":
            words.extend(r[3].split())
    return words


def codex_argv_check(role, sdg, argfile, clone_git, model, effort, report):
    """What the stub codex got: the launcher's inserted set, then the caller's words."""
    import os
    argv = open(argfile, encoding="utf-8").read().split("\n")
    if argv and argv[-1] == "":
        argv.pop()
    problems = []
    if not argv or argv[0] != "exec":
        problems.append("the child's first argument is not exec: %r" % argv[:1])
    # the launcher's inserted set (A87): the sandbox, the rules refusal, one grant
    if argv.count("--add-dir") != 1:
        problems.append("--add-dir appears %d times (only codex-role-launch.sh passes it, once)" % argv.count("--add-dir"))
        return finish(problems)
    i = argv.index("--add-dir")
    prefix, grant, caller = argv[:i], argv[i + 1] if i + 1 < len(argv) else "", argv[i + 2:]
    if os.path.realpath(grant) != os.path.realpath(clone_git):
        problems.append("the one --add-dir is %s, not the role clone's .git %s" % (grant, clone_git))
    if "--ignore-rules" not in prefix or "-s" not in prefix or "workspace-write" not in prefix:
        problems.append("the launcher's inserted set is missing (no -s workspace-write or --ignore-rules before --add-dir)")
    if "-C" in argv or "--cd" in argv or any(a.startswith("-C") and a != "-c" and len(a) > 2 and not a.startswith("--") for a in argv):
        problems.append("a working-directory option is passed (-C or --cd)")
    # the caller's words, exactly: -m <model>, the one effort pair, the profile file's Codex flags,
    # --json -o <report> - (A69 addendum 4: the pair is the only -c the Module passes)
    pair = ["-c", "model_reasoning_effort=" + effort]
    want = ["-m", model] + pair + tsv_flags(sdg, role) + ["--json", "-o"]
    if caller[:len(want)] != want:
        problems.append("the caller words start %r, not %r" % (caller[:len(want)], want))
    elif len(caller) != len(want) + 2 or caller[-1] != "-" or os.path.realpath(caller[len(want)]) != os.path.realpath(report):
        problems.append("the caller words end %r, not [<run>/report.md, '-']" % caller[len(want):])
    # the scan covers every caller word, except indices 2 and 3 when they are exactly that pair
    scanned = caller[:2] + caller[4:] if caller[2:4] == pair else caller
    for a in scanned:
        if a in NEVER_CALLER:
            problems.append("the caller passed a never-passed item: " + a)
    return finish(problems)


def finish(problems):
    for p in problems:
        print(p)
    return 1 if problems else 0


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "expected":
        for r in expected_rows():
            print("\t".join(r))
    elif cmd == "check" and len(sys.argv) == 3:
        sys.exit(check(sys.argv[2]))
    elif cmd == "header" and len(sys.argv) == 3:
        sys.exit(finish(header_problems(sys.argv[2])))
    elif cmd == "a69-region" and len(sys.argv) == 3:
        region = a69_region(sys.argv[2])
        if region is None:
            sys.exit(1)
        sys.stdout.write(region + "\n")
    elif cmd == "a69" and len(sys.argv) == 3:
        sys.exit(finish(a69_problems(sys.argv[2])))
    elif cmd == "argv" and len(sys.argv) == 6:
        sys.exit(argv_check(*sys.argv[2:6]))
    elif cmd == "codex-argv" and len(sys.argv) == 9:
        sys.exit(codex_argv_check(*sys.argv[2:9]))
    else:
        sys.stderr.write(__doc__)
        sys.exit(2)

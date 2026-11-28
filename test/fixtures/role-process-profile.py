#!/usr/bin/env python3
"""test/fixtures/role-process-profile.py — the approved permission profile of
A69 (maintainer decision D4), written out item for item, and a checker.

  role-process-profile.py expected          the approved rows, tab separated
  role-process-profile.py check <tsv>       exit 0 when <tsv> holds exactly them
  role-process-profile.py argv <role> <claude|codex> <sdg> <argv-file>
                                            exit 0 when the child's argv carries
                                            exactly that role's profile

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
        c("deny", "Bash(gh api)")
        c("deny", "Bash(gh api *)")
        for v in GH_DENY_VERBS:
            c("deny", "Bash(gh %s *)" % v)
        for i in D3:
            c("deny", i)
        c("deny", "WebFetch")
        c("deny", "WebSearch")
        if role == "Reviewer":
            for i in D5:
                c("deny", i)
        rows.append((role, "codex", "flag", "-s workspace-write"))
        if role == "Reviewer":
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


def argv_check(role, runtime, sdg, argfile):
    argv = open(argfile, encoding="utf-8").read().split("\n")
    if argv and argv[-1] == "":
        argv.pop()
    problems = []
    rows = [r for r in expected_rows() if r[0] == role and r[1] == runtime]
    if runtime == "codex":
        flags = [r[3] for r in rows]
        text = " ".join(argv)
        for f in flags:
            if f not in text:
                problems.append("missing flag: " + f)
        if ("--ephemeral" in argv) != ("--ephemeral" in flags):
            problems.append("--ephemeral presence is wrong for " + role)
        for a in argv:
            if a in ("danger-full-access", "--full-auto", "--yolo"):
                problems.append("broader flag: " + a)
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


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "expected":
        for r in expected_rows():
            print("\t".join(r))
    elif cmd == "check" and len(sys.argv) == 3:
        sys.exit(check(sys.argv[2]))
    elif cmd == "argv" and len(sys.argv) == 6:
        sys.exit(argv_check(*sys.argv[2:6]))
    else:
        sys.stderr.write(__doc__)
        sys.exit(2)

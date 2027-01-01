# Freeze resets

Append-only ledger of the freeze restarts (A141, A142, #1028). No test case reads it
and no digest pins it: it is the one place that names the retired freeze identities in
full and lists what each restart dropped. A restart adds a section at the end; an
earlier section is never edited.

A restart replaces every freeze base by the full SHA of the commit that carries the
release tag on `main`, empties the chain of links merged before that commit, and
re-pins the four frozen digests to `git show <that commit>:<path>`. The freeze record
and its loader hold the one base; the S1326 probes keep every retired identity out of
the readers of the freeze.

## Reset 1: v0.14.0 (#1028, A141 D1-D8, A142 D1-D8)

- New base (R): `bf05422a82c5b402f196a1e4062581be15ab570c`, the commit that carries
  tag `v0.14.0`, committed 2026-12-25 (UTC).
- Retired identities:
  - table base (the #706 shared table's base): `255040eb0802798a2f81ff408be4008826873b61`
  - protected base A (the merge-risk fixture's base before the restart): `51178851a1f6fba76e87d046788339c02f874f03`
  - S593 recorded preservation base: `b22b4760fa3dcfd79a1c2557899bd735c6fafefc` (retired as a
    base only: the commit is still named as data, see the second kept identity below)
- Kept identity: `16ad3aa0b7f5417c875c25a1ed583c25a4f781c8`, the commit S764's gate,
  guard and session arms run their behavior against. It is a behavior fixture, not a
  freeze base, and S764 keeps it.
- Second kept identity: `b22b4760fa3dcfd79a1c2557899bd735c6fafefc` is retired as S593's
  preservation base, but three lines under `test/` still name the commit, as data and not as a
  freeze base. No freeze reader reads them: they are outside `test/cases/`, or they name
  neither the loader nor the record, so S1326's probes do not see them.
  - `test/completion-hook.py:291` runs `git show b22b476…:hooks/read-command.py` as the
    "main ancestor" reader that S360's legacy differential compares the head's reader with
    (`TEST-SCENARIOS.md` S360; case `test/cases/s355_completion_hook.sh`). It is a behavior
    oracle, the same kind as `16ad3aa`.
  - `test/fixtures/merge-risk-run-1035/matrix.py:569` requires the commit to be in the
    checkout, and `test/fixtures/merge-risk-v2/run-1035/oracle.json:373` names it as the head
    of the real-PR sample `pr-675`. Both are #1035's trial data: the head of a real PR.
  - The list is complete by `git grep -n -E '(255040e|5117885|b22b476)[0-9a-f]{33}' HEAD -- test`
    minus this ledger: at the reviewed head it prints these three lines and none for
    `255040e` or `5117885`.
- Chain after the restart: two links, #1022 and #1169 (both merged after R), which stay.
- Pair-only invariant: `hooks/git-guardrails` keeps the one pair
  (`feature/*|fix/*) ;;` to `feature/*|fix/*|wip/*) ;;`) as `pair_only` in the record.
  The bytes at R already carry the new text, so S725 asserts the chain holds no pair
  for that path and the record's pair is non-empty.
- Every dropped link and file below was merged at or before R (the commits after R
  that touch the freeze files are #1022's and #1169's, so no link merged after R was dropped).

Every row below names its decision record and its repository paths in full. Every path in
a "Paths" or "Held at R in" column exists at R
(`git cat-file -e bf05422a82c5b402f196a1e4062581be15ab570c:<path>`), except
`test/fixtures/backlog-698-exact.py` as it stood at B (`git cat-file -e B:<path>`; B is
stated once, in the derivation section below). Where the text below says `SKILL.md` alone, it means
`skills/role-contracts/SKILL.md`.

### Dropped links (21 links, 88 pairs; one pair file each)

Each pair file is `test/fixtures/backlog-<issue>-substitutions.json`, and the Paths
column holds the keys of its `changes` (and of `fold_into_link2` for #684). The count of
pairs is `git grep -c -E '^      \[$'` on that file at R.

| Issue | Decision record | Paths its pairs edit | Pairs | Pair file at R |
|---|---|---|---|---|
| #724 | A65 | `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/orchestrator-rules.tsv`, `test/behavior/orchestrator-scenarios.md` | 7 | `test/fixtures/backlog-724-substitutions.json` |
| #726 | A68 | `skills/role-contracts/SKILL.md` | 2 | `test/fixtures/backlog-726-substitutions.json` |
| #782 | decision D2 on issue 779 (A68 area) | `skills/role-contracts/SKILL.md` | 1 | `test/fixtures/backlog-782-substitutions.json` |
| #787 | A68 addendum 2 | `skills/role-contracts/SKILL.md` | 2 | `test/fixtures/backlog-787-substitutions.json` |
| #684 | A72 | `skills/role-contracts/SKILL.md`, `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/orchestrator-rules.tsv`, `test/behavior/orchestrator-scenarios.md` | 21 (20 under `changes`, 1 under `fold_into_link2`) | `test/fixtures/backlog-684-substitutions.json` |
| #698 | A78 | `skills/role-contracts/SKILL.md` | 4 | `test/fixtures/backlog-698-substitutions.json` |
| #807 | A80 | `skills/role-contracts/SKILL.md` | 1 | `test/fixtures/backlog-807-substitutions.json` |
| #832 | A82 | `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/orchestrator-rules.tsv`, `test/behavior/orchestrator-scenarios.md` | 4 | `test/fixtures/backlog-832-substitutions.json` |
| #695 | A77 D4, addendum 2 D8 | `skills/role-contracts/SKILL.md`, `hooks/pre-commit` | 2 | `test/fixtures/backlog-695-substitutions.json` |
| #735 | A95, A97 | `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/SKILL.md`, `skills/role-contracts/orchestrator-rules.tsv`, `test/fixtures/orchestrator-core-pins.tsv` | 8 | `test/fixtures/backlog-735-substitutions.json` |
| #699 | A96, A97 addendum 6 section 8 | `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/SKILL.md`, `test/behavior/orchestrator-scenarios.md`, `test/fixtures/orchestrator-core-pins.tsv` | 5 | `test/fixtures/backlog-699-substitutions.json` |
| #953 | A97 addendum 7 | `skills/role-contracts/ORCHESTRATOR.md` | 5 | `test/fixtures/backlog-953-substitutions.json` |
| #988 | D988-1 | `skills/role-contracts/SKILL.md` | 1 | `test/fixtures/backlog-988-substitutions.json` |
| #762 | A92 D3, D4, D5' | `skills/role-contracts/SKILL.md` | 1 | `test/fixtures/backlog-762-substitutions.json` |
| #1010 (with #1108) | A128 D2, D5 item 5, D205 | `skills/role-contracts/SKILL.md` | 4 | `test/fixtures/backlog-1010-substitutions.json` |
| #1047 | A96 addendum 1 decisions 6-7 | `skills/role-contracts/ORCHESTRATOR.md` | 2 | `test/fixtures/backlog-1047-substitutions.json` |
| #1131 | A127 D1 | `skills/role-contracts/ORCHESTRATOR.md` | 1 | `test/fixtures/backlog-1131-substitutions.json` |
| #1076 | A119 addendum 1 | `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/SKILL.md` | 4 | `test/fixtures/backlog-1076-substitutions.json` |
| #1065 | A108 addendum 10, decisions 149 and 156 | `skills/role-contracts/SKILL.md` | 1 | `test/fixtures/backlog-1065-substitutions.json` |
| #1052 | A113 D11 | `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/orchestrator-rules.tsv`, `test/behavior/orchestrator-scenarios.md` | 5 | `test/fixtures/backlog-1052-substitutions.json` |
| #981 | A93 addendum 1 | `skills/role-contracts/SKILL.md`, `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/orchestrator-rules.tsv`, `test/behavior/orchestrator-scenarios.md` | 7 | `test/fixtures/backlog-981-substitutions.json` |

The 21 pair files hold 88 pairs. #684's 21st pair is in its pair file, under
`fold_into_link2`; `merge-risk-646.py` folded it into Link 2's pair at load time (the
earlier wording "1 folded in from the S626 fixture" put it in the wrong place). Two more
pair files went with the links, listed once each in the next table. #1022's and #1169's
pair files stay. At R, `git grep -c` over all 24 JSON pair files (21 link files, the
base table, #979's file and #762's merge-risk file) gives 113 pairs: 88 + 20 + 3 + 2.

### Dropped base table and the other pair files

| Store | Decision record | Paths its pairs edit | Pairs | Held at R in |
|---|---|---|---|---|
| The #706 base table | A64 | `hooks/rules.sh` 3, `hooks/git-guardrails` 1 (kept as the pair-only invariant above), `hooks/pre-commit` 1, `skills/role-contracts/SKILL.md` 6, `skills/role-contracts/ORCHESTRATOR.md` 2, `skills/role-contracts/orchestrator-rules.tsv` 5, `test/behavior/orchestrator-scenarios.md` 2 | 20 | `test/fixtures/wip-706-substitutions.json` |
| #979's pair file | A104 decision 3 (maintainer decision 32) | `hooks/pre-commit` | 3 | `test/fixtures/backlog-979-substitutions.json` |
| #762's merge-risk pair file (S593's `SKILL762` group is the same store, listed here once) | A92 D5 and addendum 3 (the comment of `SKILL762`: "#762 (A92 D5 and addendum 3)") | `skills/pre-merge-review/SKILL.md` | 2 | `test/fixtures/backlog-762-pmr-substitutions.json`, read by `test/fixtures/temporary-panel-645.py` |

The record now holds eight paths with empty lists, plus the pair-only entry.

### Dropped inline groups

Each group is a store of pairs that sat in a fixture beside the chain. The decision record
is the one the group's source comment names at B. S593's groups were
in `test/fixtures/temporary-panel-645.py`; S626's group in `test/fixtures/merge-risk-646.py`.

| Group | Decision record (its source comment) | Paths its pairs edit | Pairs | Held at R in |
|---|---|---|---|---|
| S593, first two pairs of `SUBSTITUTIONS['skills/pre-merge-review/SKILL.md']` | A62 addendum 1 (#713, maintainer D3 2026-11-20) for the `wip/` to `prep/` pair; A71 addendum 1 (#767, D1) for the Link 2 paragraph pair | `skills/pre-merge-review/SKILL.md` | 2 | `test/fixtures/temporary-panel-645.py` |
| S593, `GATE828` | A89 addendum 2 (#828; maintainer D853-10, option A, 2026-12-05; reserved-protection edit, A54 D6) | `skills/pre-merge-review/model-record-gate.sh` | 7 | `test/fixtures/temporary-panel-645.py` |
| S593, `PO759` | A90 addenda 1 D4 and 2 (#759; maintainer Q1 "as recommended", 2026-12-06; reserved-protection edit, A54 D6) | `pipeline-override.sh` | 6 | `test/fixtures/temporary-panel-645.py` |
| S593, `GATE759` | the same A90 addenda 1 D4 and 2 | `skills/pre-merge-review/model-record-gate.sh` | 7 | `test/fixtures/temporary-panel-645.py` |
| S593, `SKILL759` | the same A90 addenda 1 D4 and 2 | `skills/pre-merge-review/SKILL.md` | 2 | `test/fixtures/temporary-panel-645.py` |
| S593, `SKILL735` | A97 (#735; maintainer D8, option A; A97 addendum 1 item 4 and addendum 3; reserved-protection edit, A54 D6) | `skills/pre-merge-review/SKILL.md` | 5 | `test/fixtures/temporary-panel-645.py` |
| S593, `GATE735` | the same A97 (#735) | `skills/pre-merge-review/model-record-gate.sh` | 4 | `test/fixtures/temporary-panel-645.py` |
| S593, `EMIT735` | the same A97 (#735) | `skills/pre-merge-review/model-record-emit.sh` | 7 | `test/fixtures/temporary-panel-645.py` |
| S593, `SKILL1047` (folded into `SKILL735`'s second pair) | A96 addendum 1 Decision 9, with the A97 D8 mechanism (#1047; reserved-protection edit, A54 D6) | `skills/pre-merge-review/SKILL.md` | 2 | `test/fixtures/temporary-panel-645.py` |
| S593, agent-dispatch pairs | #685 Part A (A59) for the role rename; #953 (A97 addendum 7) for the two launch-flag pairs | `hooks/agent-dispatch.py` | 3 | `test/fixtures/temporary-panel-645.py` |
| S593, emitter pairs of #1023 | A132 D3 (#1023) | `skills/pre-merge-review/model-record-emit.sh` | 2 | `test/fixtures/temporary-panel-645.py` |
| S593, pre-push pairs | A107 addendum 4 (#1035), the required-scan mode of A56 addendum 9 section 2 (maintainer D6 on #731) | `hooks/pre-push` | 5 | `test/fixtures/temporary-panel-645.py` |
| S626's `ROLE_CONTRACTS_SUBSTITUTIONS` and its two rename pins | A71 addendum 1 D2 (#767) for the Link 2 pair, with A72 addendum 1 D7 (#684, maintainer Q1) for the fold into it; the other three pairs and the pins name no record in their source (the two `wip/` to `prep/` pairs; the deferred-lows paragraph, equal to #807's pair, A80; the two rename pins turn the retired role name into `Developer`, which is A59 as S593's comment names it) | `skills/role-contracts/SKILL.md` | 4 pairs + 2 rename pins (counts 2 and 10) | `test/fixtures/merge-risk-646.py` |

S593 now compares every pinned path with its bytes at R; its `SUBSTITUTIONS` is empty,
and a link merged after R registers its group there.

### Readers and copies of the stores above (no pairs of their own)

| Reader | Decision record (its source comment at the base) | Paths | What it read | Held at R in |
|---|---|---|---|---|
| S725's `AFTER_TABLE` and its per-link loops | #784 D1 (maintainer, reserved protection) for the Link 2 pair; D695-2 for #695's hook pair; #979 (A104 decision 3, maintainer decision 32) for #979's three hook pairs | `skills/role-contracts/SKILL.md`, `hooks/pre-commit` | 1 Link 2 pair, #695's 1 and #979's 3 hook pairs (5 in all, all counted above) | `test/cases/s725_exact_freeze_allowances.sh` |
| S593's `HOOK695` and `HOOK979` | A77 D4 and addendum 2 D8 (#695); A104 decision 3, maintainer decision 32 (#979) | `hooks/pre-commit` | #695's 1 and #979's 3 pairs (counted above) | `test/fixtures/temporary-panel-645.py` |
| S855's table arms | A77 D4, addendum 2 D8 (#695, the QA-scope pair; the arms asserted the loader names `AMENDMENTS_695`, the pair is the one QA-scope pair on `SKILL.md`, it occurs once in the file and folds once into the #706 table) | `skills/role-contracts/SKILL.md` | #695's QA-scope pair (counted above) | `test/cases/s855_pending_contract_allowance.sh` |

S725 now asserts the record, the chain (#1022 and #1169 only), the pair-only entry and the
duty controls. S855 keeps the QA-scope sentence count and the `qa-scope` pin.

### Retired cases and the checks that compared frozen text with something other than the chain

Retired scenarios (C2): S849, S1015, S1050, S1111, S1189, S1215. Five of them held
checks that compared the frozen text with something other than the chain: S849 (copies of
pairs), S1015 (fact and forbidden-token sets), S1050 (written-out copies of the old and
the new D6 sentences and of plant strings, and the meaning scan of #981's three sentences),
S1111 (equality with an accepted-text file) and S1215 (written-out copies of the four
pairs of #1076 and of plant strings). S1189 held none of its own: its checks were on the
chain's pair file and the loader (the `release-ancestry-1052.py` row). None of the five is
replaced by a case that reads the same oracle; each row says what is left. The checks of
S849, S1015 and S1111 are described in the paragraphs below; those of S1050 and S1215 are in
their rows of the derivation section (its `Compared` cell names each copy and plant string).

S849's copies of the dropped links' pairs (`test/cases/s849_chain_exact_allowance.sh`
and `test/fixtures/backlog-698-exact.py`, both at R; every pair is on
`skills/role-contracts/SKILL.md`). Each copy was "written out here so the pin does not
trust the pair file" and came with omission, reverse and extra-byte controls:

| Link | Decision record (its source comment) | Pairs copied |
|---|---|---|
| #807 | A80 (accepted 2026-12-01, issue 807 comment 7302162258) | 1 |
| #695 | A77 D4 | 1 |
| #735 | A97 addendum 2 and addendum 4 finding 5 | 1 |
| #699 | A97 addendum 6, sections 4 and 8 | 1 |
| #988 | D988-1 (issue 988 comment 7579483713) | 1 |
| #1010 (with #1108) | A128 D2 and D5 items 5 and 6 (D205), with the place controls of A128 D5 item 5 | 4 |
| #1076 | A119 addendum 1 (E13 item 4, E14; D180 option (a), "180: 1") | 3 (its SKILL.md pairs) |
| #1065 | A108 addendum 10, Decision 149 (equal to `test/fixtures/temporary-role-resources-149.txt`) | 1 |
| #981 | A93 addendum 1 | 1 |

That is 14 pairs of nine dropped links. Two more links were compared by S849 against their
pair files only, with no copy: #698 (A78, 4 pairs) and #762 (A92 D4, addendum 3, 1 pair;
the case held it "in its own JSON, not learned from the file"). What is left of them: S725, S626 and S659 hold the bytes of `SKILL.md` at R whole-file, and
a later link adds its pair file and chain entry. A later link whose pair file and
`SKILL.md` change together is accepted by every case; the pair file's diff is what Review
reads.

S849's copies of the kept links' pairs: #1022 (A134 D9 and D10) 2 pairs and #1169 (A146
decision 1, addendum 1) 1 pair, all on `skills/role-contracts/SKILL.md`, written out a
second time in `test/fixtures/backlog-698-exact.py` with their place, omission, reverse and
extra-byte controls. They went with S849 (A142 D7, addendum 4) although the links stay. The
copies were not at R; the fixture is read at B, where `git cat-file -e B:<path>` finds it. The shared
consumers (S725, S626, S659) hold the links' bytes through the chain. Known limit: a change
to the checklist text in `SKILL.md` together with `new` in the pair file is accepted, as for
every link after a restart; the pair file's diff and S1352's fenced block are what Review reads.

S1015's checks (`test/cases/s1015_contract_pair_exact.sh`, through the `d4` group of
`test/fixtures/read-block-762.py`; decision record #762 AC5 and AC7, A92 D4 and addendum 3;
paths `skills/role-contracts/SKILL.md`, `test/fixtures/backlog-762-substitutions.json`
and `test/fixtures/wip-706-substitutions.py`, all at R). The `d4` group and its sets went
with the case; `read-block-762.py` keeps its `policy` and `policy-text` groups:

- eight rule facts of the read-restriction paragraph, as regexes on its meaning: refused
  read as the trigger, stop the work, report the path, report the tool, report the refusal
  text, never read the file through another tool, never change a setting, never add a
  directory;
- nine facts of the literal-path paragraph: type the value, never the variable; no other
  `$` expansion; why (a read-restricted project refuses or asks); the dispatch prompt as the
  source; `printenv SPEC_DRIVEN_GUARDRAILS_DIR`; an empty value stops the step; the report
  says the variable is empty; it names the script; no search for the checkout another way;
- five forbidden tokens in the literal-path paragraph: `readlink`, `find`,
  `.guardrails/source`, a Codex branch and a read of the checkout;
- the shape of the pair (one path, one pair, the new text is the anchor and exactly two
  paragraphs) and that `SKILL.md` carries the new text once, with the omit, duplicate and
  wrong-byte plants.

S1111's check (`test/cases/s1111_m7_pairs_enter_the_706_chain.sh`, through
`test/fixtures/m7-chain-1065.py`; decision record A108 addendum 10, Decisions 149 and 156;
paths `skills/role-contracts/SKILL.md`, `test/fixtures/backlog-1065-substitutions.json`
and `test/fixtures/temporary-role-resources-149.txt`, all at R). It compared the
"Temporary role resources" subsection and the pair's new text with the maintainer-accepted
text `test/fixtures/temporary-role-resources-149.txt` byte for byte, and refused four
forbidden tokens in the new text (`after-merge:`, `pipeline-done:`, `scope=pipeline`,
`active:pipeline-open`). The accepted-text file stays in the tree; at the head only S742
(`test/cases/s742_resource_core_unchanged_log_fields.sh`) reads it, as the control that its
own check is satisfiable. Nothing compares the subsection with it any more. The
subsection's guard is now S1298's rows `s741.3` to `s741.14` (#1028), one per paragraph,
each red when a sentence it names is deleted from the subsection in a scratch copy; S725,
S626 and S659 still hold the whole file.

Group judgment for S1013 and S1014 (write-spec, "Which criteria get a test"; QA's
proposal, for the Reviewer to check). Both scenarios say what an agent does when a read is
refused (stop, report, never read the file through another tool, never change a setting,
never add a directory) and how it runs a guardrails script (the literal value, never the
variable; stop when it is empty). Losing a sentence has an effect, so neither is group A.
The effect is not high: it is not on the scenario artifact, test provenance, the test
oracle or a review-only scenario's group and guard, so Review sees it in the pair file's
diff and in `SKILL.md`. A whole-file freeze is a guard for an effect that is not high, and
S725 (with S626 and S659) compares `skills/role-contracts/SKILL.md` whole-file with R's
bytes plus the chain, with no allowance for a changed paragraph. Both are therefore group B,
"guarded by S725", which is what their markers say; S1015 was a second named guard and its
meaning checks are gone. The limit is the one every link carries after a restart: a link
that rewords the paragraph and changes `SKILL.md` with it passes every case, and the pair
file's diff, read at thorough Review, is what stops it. Adding rows to S1298 for the two
paragraphs would make that stop mechanical; it costs two rows and is the maintainer's call,
not part of this decision.

Group judgment for the `states`, `flag` and `limit` scans of #981's three D6 sentences
(S1044, S1046 and S1047; write-spec, "Which criteria get a test"; QA's proposal, for the
Reviewer to check). The three scans are groups of `test/fixtures/d6-texts-981.py` that
`d6-chain-981.py` ran on a copy of the real tree through S1050's case. S1044, S1046 and S1047
are review-only and have no case; S1045's case runs the group `phrase` alone
(`d981_real phrase S1045`), and `git grep -n 'd6-texts-981' HEAD -- test`, minus this ledger,
finds no reader but S1045's case and its helper file `d6-texts-981-cases.sh`. After S1050 is
retired, no case runs `states`, `flag` or `limit`. What each checked:

- `states`: in the Shared D6 sentence and in OR46(e), that a project with no `./check` yet has
  none to run (state (a)); that the other conditions stand outside the flag's group (a clean
  exact committed head; every affected case named in the brief, or every affected check in
  brief exit 0; OR48(1) behavior evidence, current; in OR46(e) the logged full SHA, exact
  commands and results); and the same three states in the policy sentence.
- `flag`: that each contract file names `--no-tests` once, inside the changed sentence, with
  its condition, and that the policy's flag sentence names it once.
- `limit`: that OR48(2) keeps "at most once before PR opens" and "never per commit", names no
  flag, and excepts the whole `./check` that D6 requires at each promotion.

Losing or reversing one of these has an effect: a role in state (a) or (b) would run a check
that does not exist, or none, or be told by OR48(2) not to run the whole `./check` that D6
requires. So none is group A. The effect is not high: it is not on the scenario artifact,
test provenance, the test oracle or a review-only scenario's group and guard, and Review
sees it in the pair file's diff, in the three files and in the commands that OR46(e) has
logged at each promotion. A whole-file freeze is a guard for an effect that is not high, so
the three are group B, guarded by the scenarios named here: the bytes by S725 and S548
(`ORCHESTRATOR.md`) and S725, S626 and S659 (`SKILL.md`), the policy paragraph by S721, the
condition phrase in both contract units by S1045, and the duty lines of OR46 and OR48 by
S722. The limit is the one every link carries after a restart, with one addition: S1045 is
satisfied by any contract text that keeps D6's condition phrase in the group of the flag, so
a link that drops state (a), an other condition or OR48(2)'s exception, or adds a second
flag, and changes the file with its pair file, passes every case. The pair file's diff, read
at thorough Review, is what stops it. A case that runs the three groups on the real tree
(`d981_real states`, `flag` and `limit` through the helper that stays in
`test/fixtures/d6-texts-981-cases.sh`), or rows in S1298, would make that stop mechanical;
the first changes the entries of S1044, S1046 and S1047, and both are the maintainer's call,
not part of this decision.

### Derivation of everything this reset dropped (A142 addendum 7, #1028)

The tables above are the AC7 view of the stores. This section is the completeness view:
every file, scenario and named guard that the diff between B and the head drops or changes
has one row, derived by three single `git` commands, never listed by hand.

**B** is `git merge-base origin/main H`, stated here once as a full SHA:
`1aa7220eb489b3e1d6ffd84fd0176438afde9a72`. Everywhere else the ledger says "B". H is the
head that is reviewed; the keys below were derived at
`6e7abfc7b40e710373fdc072a3d315f1ac4ee85f`. A later commit that touches only this file
(status `A`, so never a key) or an entry of `TEST-SCENARIOS.md` that no K2 command removes
prints the same keys.

Commands (E1 and E3 of addendum 7; replace B and H by the SHAs above):

1. `git merge-base origin/main H`
2. K1, files: `git diff --name-status B...H -- test/`, statuses `D`, `M` and the old side of
   `R`. Status `A` is no key (`s1326`, `s1327`, this file and `freeze-synthetic-1028.py`).
3. K2, retired scenarios: the S-number of each deleted `test/cases/s<n>_*.sh` in K1, and of
   each `### S<n>` heading that `git diff -U0 B...H -- TEST-SCENARIOS.md` removes.
4. K3, lost guards: `git grep -n -w -E 'S(849|1015|1050|1111|1189|1215)' B -- TEST-SCENARIOS.md test policy skills hooks`
   (the K2 numbers), minus hits in retired files (the deleted K1 files) and in the entries of
   the retired scenarios. A hit in `TEST-SCENARIOS.md` is assigned to its naming scenario by
   the line ranges of `git grep -n -E '^### S[0-9]+' B -- TEST-SCENARIOS.md`. Key:
   `<naming S-number or path> names S<n>`. K3 runs at B, so no file this PR adds appears.
5. Presence: `git grep -n -o -F -e '<key 1>' -e '<key 2>' ... -- test/fixtures/freeze-resets.md`
   with every printed key as a pattern; a key that is not printed is missing, and each match
   is read for its place in the first column.

Counts: K1 48 keys (33 `D`, 15 `M`, no `R`); K2 6 scenarios; K3 23 keys (15 naming
scenarios in `TEST-SCENARIOS.md`, 8 naming files). The `TEST-SCENARIOS.md` diff removes no
`### S<n>` heading. Its one removed heading line is the old side of S1298's changed heading
(39 rows became 52), and S1298 stays, so it is changed and not retired; its case is a K1 `M`
key. A cell may hold several keys of one file or scenario; a deleted case's cell holds its
path and its S-number.

K2: S849, S1015, S1050, S1111, S1189, S1215 (the deleted cases `s849_`, `s1015_`, `s1050_`,
`s1111_`, `s1189_` and `s1215_`).

The Compared column is QA's reading of the removed text at B (the whole file for `D`, the
`-` lines of `git diff -U0 B...H -- <path>` for `M`): its `fail` labels and plant or control
names, the texts it held as copies of frozen or contract text and where those live, and every
other path it read as an oracle. Pair files (`test/fixtures/*substitutions*.json`) are stores:
their rows name the store and what guards it now, and their content is not read as copies or
oracles. Named limits (addendum 7 E4): the Compared column is a reading and not proved
complete; a file that reads a changed `M` fixture is not a key, and is named in that
fixture's row only where the reading found it consumed the removed part; checks outside
`test/`, guard names in decision prose and issue and PR comments are not searched; a guard
that names a retired scenario other than by its `S<n>` token is not found.

Holders of the bytes at R, used in the "Guards now" cells below (their rows in the sections
above): `skills/role-contracts/SKILL.md` is held whole-file by S725, S626 and S659;
`skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/orchestrator-rules.tsv`,
`test/behavior/orchestrator-scenarios.md` and `test/fixtures/orchestrator-core-pins.tsv` by S725
and, as digests, by S548; `hooks/pre-commit` and `hooks/rules.sh` by S725 and `hooks/git-guardrails`
by S725's pair-only invariant; `skills/pre-merge-review/*`, `pipeline-override.sh`,
`hooks/agent-dispatch.py` and `hooks/pre-push` by S593 against R. The one limit that every dropped
link shares: a later link that rewords a held path and changes the path with it passes these
cases, and its pair file's diff, read at thorough Review, is what stops it.

#### Deleted cases, deleted fixtures and the one changed fixture of S1015 (K1 `D` and one `M`, K2)

| Key (K1 path, K2 number) | Compared (QA's reading of the removed text at B) | Decision record | Guards now |
|---|---|---|---|
| `test/cases/s849_chain_exact_allowance.sh` (S849) | Two parts. First it ran `test/fixtures/backlog-698-exact.py` (next row) and failed with `S849 — A78 exact allowance failed`. Then an inline arm, label `S849 — non-table-base Git resolution control failed`, patched `subprocess.run` so that only `git merge-base --is-ancestor <base>` and `git show <base>:<path>` resolve, the base being the `base` of `test/fixtures/wip-706-substitutions.json`, and required that a release-only commit (`7e82af9d…`) is refused (`S849: only the table base resolves; release-only commit killed`). Oracles: the record `test/fixtures/wip-706-substitutions.json` and `test/fixtures/backlog-698-exact.py`. | A78 (scenario heading: #698 AC5; A78) | The Git-resolution arm: nothing. It guarded the old chain's two Git calls; S1326 holds that the base is the one record and S1327 the loader's functions, and no case asserts which Git calls the freeze makes. Its pair comparison: see the next row. |
| `test/fixtures/backlog-698-exact.py` | Assert messages start `S849:` (no `fail` calls). Written-out copies on `skills/role-contracts/SKILL.md`, "so the pin does not trust the pair file" (14 pairs of nine dropped links): #807 1 (A80, issue 807 comment 7302162258), #695 1 (A77 D4), #735 1 (A97 addendum 2 and addendum 4 finding 5), #699 1 (A97 addendum 6 sections 4 and 8), #988 1 (D988-1, issue 988 comment 7579483713), #1010 4 (A128 D2 and D5 items 5 and 6, D205), #1076 3 (A119 addendum 1 E13 item 4, E14; D180 option (a)), #1065 1 (equal to `test/fixtures/temporary-role-resources-149.txt`, A108 addendum 10 Decision 149), #981 1 (A93 addendum 1). Copies of the kept links: #1022 2 pairs (A134 D9 and D10, AC10) and #1169 1 pair (A146 Decision 1, addendum 1). #698 (4 pairs) and #762 (1 pair; A92 D4, addendum 3) had no copy and were read from their pair files. Controls by name: per link an omission control (`S849: … omission control escaped`), a reverse control, an extra-byte control, a count-1 and a new-text-once assert; place controls of #1010 and #1022 (the composed bytes equal with the link directly before #1076, and a refusal with it before #684); registration asserts (#1010 after #684 and before #1076, #1065 and #981; #1022 after #1010 and before #1047, #1131, #1076, #1065 and #981; #1169 once, after #1022); `compose(path, N)` prefixes 684, 698, 807, 695, 735, 699, 988, 762, 1065 and 981 each equal to the stepwise result. Oracles read: 13 pair files (`backlog-698`, `-807`, `-695`, `-735`, `-699`, `-988`, `-762`, `-1010`, `-1022`, `-1169`, `-1076`, `-1065`, `-981`), `test/fixtures/wip-706-substitutions.py` and its `.json`, `test/fixtures/merge-risk-646.py` (the Link 2 pair), `test/fixtures/temporary-role-resources-149.txt`, `skills/role-contracts/SKILL.md` and `git show <base>:skills/role-contracts/SKILL.md`. | per link as listed; the case: A78 | The bytes of `SKILL.md`: S725, S626 and S659 whole-file at R. The written-out copies of the nine dropped links: nothing compares a written-out copy with a pair file any more (the pair files are gone); the limit above applies. The two kept links' copies: nothing; their pair files' diff and the bytes held through the chain (S725, S626, S659; named by S1352's marker) are what is left. Place and registration controls of #1010, #1022 and #1169: nothing for the real chain; the regions are disjoint, so the order changes no byte, and S1327 shows that `compose` refuses a link registered before the link it needs, on a synthetic chain. |
| `test/cases/s1015_contract_pair_exact.sh` (S1015) | Sourced `test/fixtures/read-block-762-cases.sh` and ran group `d4` of `test/fixtures/read-block-762.py` through `rb_real`, `rb_pos` and three plants (`omit`, `duplicate`, `wrong-byte` on `file-pair`); then its own pair-file controls, labels `S1015/pair-<name>`: `two-pairs` (`pair-count`), `second-path` (`pair-paths`), `new-not-after-anchor` (`pair-shape`), `one-paragraph` (`pair-paragraphs`), `no-literal-path` (`pair-literal/source-printenv`), `fallback-back` (`pair-literal/readlink`). Oracles: `test/fixtures/backlog-762-substitutions.json`, `skills/role-contracts/SKILL.md`, `test/fixtures/wip-706-substitutions.py`. | A92 D4 (heading: #762 AC5, AC7; A92 D4; the group's record: #762 AC5 and AC7, A92 D4 and addendum 3) | The bytes of the two Shared paragraphs: S725, S626 and S659 whole-file. Their meaning facts (8, 9 and 5, listed with `read-block-762.py` below): nothing (the group-B judgment for S1013 and S1014 above; the optional two S1298 rows are the maintainer's call). The pair shape and the plants: nothing, the pair file is gone. |
| `test/fixtures/read-block-762.py` (status `M`; the fixture S1015 ran) | Removed: group `d4` with `AC5_FACTS` (8 regex facts: `trigger-refused-read`, `stop-the-work`, `report-path`, `report-tool`, `report-refusal-text`, `never-through-another-tool`, `never-change-setting`, `never-add-directory`), `AC7_FACTS` (9: `literal-value-not-variable`, `no-other-dollar-expansion`, `why-read-restricted`, `source-dispatch-prompt`, `source-printenv`, `empty-stops-the-step`, `empty-reports-variable-empty`, `empty-names-the-script`, `no-search-for-checkout`) and `AC7_FORBIDDEN` (5 tokens: `readlink`, `find`, `.guardrails/source`, a Codex branch, a read of the checkout); `d4_check` with its labels `pair-file-unreadable`, `pair-paths`, `pair-count`, `pair-shape`, `pair-paragraphs`, `pair-rule/<fact>`, `pair-literal/<fact>`, `chain-missing`, `chain-pair`, `file-pair`; the helpers `apply_pair`, `skill_put`, `skill_mutate` (`omit`, `duplicate`, `wrong-byte`) and the `--json` option. Kept: groups `policy` and `policy-text`. Oracles read by the removed part: `test/fixtures/backlog-762-substitutions.json`, `test/fixtures/wip-706-substitutions.py` (`AMENDMENT_CHAIN`, `TABLE`) and `skills/role-contracts/SKILL.md`. | #762 AC5 and AC7, A92 D4 and addendum 3 (its source comment) | As the S1015 row: the bytes by S725, S626 and S659; the facts and forbidden tokens: nothing (limit above). `policy` and `policy-text` stay live as S1019's groups (`test/cases/s1019_policy_sentence_in_all_copies.sh`, the one case that sources `test/fixtures/read-block-762-cases.sh`): they read step 3 of "Wrapping up" in `policy/WORKFLOW.md` and its three generated copies, not the role-contracts paragraphs. S1013 and S1014 have no case and no group of this fixture. |
| `test/cases/s1050_d6_pairs_enter_the_706_chain.sh` (S1050) | Ran `test/fixtures/d6-chain-981.py check` on the real tree (`S1050 — <problem>`; `S1050 — the seam could not read the tree`); a positive control on a copy with the pair file applied (`S1050/control — the pairs could not be applied to the copy`, `…the real files with the pairs applied do not pass`); nine pair-file variants, label `S1050/pair-<name>`: `two-pairs`, `second-path`, `flag-twice`, `or46-no-condition`, `or48-no-exception`, `tsv-unknown-ob`, `scenario-no-ob106`, `shared-old-changed`, `wording-drift` (the last also checked not to be reported by the scan); eight file plants, label `S1050/<name>`: `shared-twice`, `shared-old-back` (the old D6 sentence written out as `OLDS`), `or46-byte`, `tsv-cell-missing`, `scenario-section-gone`, `chain-without-981`, `compose-refuses-981`, `table-not-through-981`. Oracles: `test/fixtures/backlog-981-substitutions.json`, `test/fixtures/wip-706-substitutions.py`, `test/fixtures/d6-chain-981.py`, `policy/WORKFLOW.md`, the four files below. Written out in the case itself (copies, not read from a file): `OLDS`, the old Shared D6 sentence of release head `0ff5ba2` (a copy of text in `skills/role-contracts/SKILL.md`, planted back as `shared-old-back`); the plant strings `log full SHA, exact commands/results.` (a copy of OR46 text in `skills/role-contracts/ORCHESTRATOR.md`), `,OB105,OB106` (a cell of `skills/role-contracts/orchestrator-rules.tsv`) and `## Promotion check by project state (#981)` (a heading of `test/behavior/orchestrator-scenarios.md`); and the registration lines of `test/fixtures/wip-706-substitutions.py` (`(981, AMENDMENTS_981)`, `988, 762, 981)`, `compose(path, 981) for path`). Its header names `test/fixtures/d6-texts-981.py` as the second holder of the three `new` sentences (its `SAMPLE`), which `d6-chain-981.py` imports and compares with the pair file. | A93 addendum 1, decision 4 (heading and case header: #981 AC5, AC7) | See the `d6-chain-981.py` row. The case's own written-out copies and plant strings: nothing, the store is dropped (limit above); `d6-texts-981.py` itself stays in the tree, read by S1045 alone (through `test/fixtures/d6-texts-981-cases.sh`, group `phrase`); its groups `states`, `flag` and `limit` are run by no case (the `d6-chain-981.py` row). |
| `test/fixtures/d6-chain-981.py` | Problem names: `pair-count`, `pair-paths`, `pair-literal/<unit>`, `pair-scan/<group>`, `pair-tsv`, `pair-scenarios`, `chain-registration`, `file-carries`. Copies: `OLD`, three sentences of release head `0ff5ba2` written out in the file, split over source lines: the Shared D6 sentence (a copy of text in `skills/role-contracts/SKILL.md`), OR46(e) and OR48(2) (copies of text in `skills/role-contracts/ORCHESTRATOR.md`); `SAMPLE`, the three proposed `new` sentences, held in `test/fixtures/d6-texts-981.py` and compared with the pair file's `new` ("two places on purpose: neither trusts the other"). Other checks: the pair file changes exactly `SKILL.md` 1, `ORCHESTRATOR.md` 2, `orchestrator-rules.tsv` 2 and `orchestrator-scenarios.md` 2 pairs; the tsv cells `OR46` `,OB105,OB106` and `OR48` `,OB105`; the scenario file's section `## Promotion check by project state (#981)` with exactly OB105 (OR46, OR48) and OB106 (OR46) and the two items after OB104; the scan that the scenarios S1044 to S1047 name (`d6-texts-981.py check states`, `phrase`, `flag`, `limit`; those scenarios have no case, so this was the only place the four groups ran together) run on a copy of the real tree with the three `new` sentences put in; registration (#981 last in `AMENDMENT_CHAIN`, its entry equal to the pair file, `TABLE` composed through 981); `carries` (each of the four real files holds the new text once and the three old sentences nowhere). Oracles read: `test/fixtures/backlog-981-substitutions.json`, `test/fixtures/wip-706-substitutions.py`, `test/fixtures/d6-texts-981.py`, `policy/WORKFLOW.md`, `skills/role-contracts/SKILL.md`, `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/orchestrator-rules.tsv`, `test/behavior/orchestrator-scenarios.md`. | A93 addendum 1 (docstring and case header: decision 4) | The bytes: S725, S626 and S659 for `SKILL.md`; S725 and S548 for the three orchestrator files. The scan of the meaning facts: only group `phrase` still runs on the real tree, through S1045 (`test/cases/s1045_d6_condition_phrase_equal.sh`, with `test/fixtures/d6-texts-981-cases.sh`): D6's condition phrase in the Shared sentence and OR46(e). The groups `states`, `flag` and `limit` ran only here (`scan()`); S1044, S1046 and S1047 are review-only and have no case, so nothing runs them now (the group judgment for the three D6 scans above, and the K3 rows of S1044, S1046 and S1047). The written-out copies, the tsv-cell and scenario-section pins, registration and place: nothing, the store is dropped (limit above). |
| `test/cases/s1111_m7_pairs_enter_the_706_chain.sh` (S1111) | Ran `test/fixtures/m7-chain-1065.py check` on the real tree (`S1111 — <problem>`); positive control in a copy that is a repository with the real objects borrowed (`S1111/control — …`); six pair-file variants `second-path`, `missing-pair`, `extra-pair`, `new-reworded`, `new-byte`, `forbidden-token`; plants labelled `S1111/<name>`: `new-twice`, `old-back`, `new-byte-in-file`, `extra-line-in-file`, `oracle-reworded`, `old-reworded-in-pair-file`, `chain-without-1065`, `chain-1065-twice`, `chain-1065-after-981`, `chain-skill-pair-between`, `chain-entry-not-the-pair-file`. Oracles: `test/fixtures/backlog-1065-substitutions.json`, `test/fixtures/temporary-role-resources-149.txt`, `test/fixtures/wip-706-substitutions.py`, `skills/role-contracts/SKILL.md`. | A108 addendum 10, Decision 149 (case header; Decision 156 amends one invocation; amendment 2, Decision 177 for the place) | See the `m7-chain-1065.py` row. |
| `test/fixtures/m7-chain-1065.py` | Problem names: `pair-paths`, `pair-count`, `pair-source`, `pair-literal/D149`, `pair-forbidden/D149`, `chain-registration`, `chain-controls`, `chain-freeze`, `file-carries/D149`. It compared the "Temporary role resources" subsection and the pair's `new` with the accepted text `test/fixtures/temporary-role-resources-149.txt` byte for byte (accepted-text file, kept in the tree); four forbidden tokens in the new text (`after-merge:`, `pipeline-done:`, `scope=pipeline`, `active:pipeline-open`); `old` is one whole subsection; registration as a property (listed once, before #981, no entry between them with a `SKILL.md` pair); the whole `SKILL.md` equal to the base plus the composed table plus the Link 2 pair (`chain-freeze`, with `chain-controls` run through `controls`). Oracles read: `test/fixtures/backlog-1065-substitutions.json`, `test/fixtures/temporary-role-resources-149.txt`, `test/fixtures/wip-706-substitutions.py` and `.json`, `test/fixtures/merge-risk-646.py` (`ROLE_CONTRACTS_SUBSTITUTIONS`, the Link 2 pair), `skills/role-contracts/SKILL.md`, `git show <base>:skills/role-contracts/SKILL.md`. | A108 addendum 10, Decisions 149 and 156 (its docstring) | The bytes of `SKILL.md`: S725, S626 and S659. The subsection's meaning: S1298 rows `s741.3` to `s741.14`, one per paragraph (the S741 marker names S1298). Byte equality with the accepted text and the four forbidden tokens: nothing. The accepted-text file stays in the tree and only S742 reads it, as the control that its own check is satisfiable. Registration and place: nothing, the store is dropped. |
| `test/cases/s1189_release_pairs_enter_706_chain.sh` (S1189) | A thin case: it ran `python3 -I test/fixtures/release-ancestry-1052.py <root> 1189` and failed with the label `S1189 — the #1052 pairs enter the #706 freeze chain directly before #981's link (#1052 AC11)`. All checks are in the removed `s1189()` of `release-ancestry-1052.py` (its row below). | A113 D11 (heading: #1052 AC11; A113 D11; A96 addendum 1) | See the `release-ancestry-1052.py` row. |
| `test/cases/s1215_d180_pairs_enter_the_706_chain.sh` (S1215) | Ran `test/fixtures/d180-chain-1076.py check` on the real tree (`S1215 — <problem>`); positive control on a copy with the pairs applied; ten pair-file variants `S1215/pair-<name>` (`extra-pair`, `second-path`, `qa-pair-dropped`, `a12-pair-dropped`, `or11-new-changed`, `qa-new-changed`, `dev-old-changed`, `a12-new-changed`, `pairs-swapped`, `a12-anchor-widened`); three format variants (`pair-indent4`, `pair-no-lf`, `pair-compact`, each `pair-format`); plants `S1215/<name>`: `or11-twice`, `or11-old-back`, `or11-pair-unapplied`, `qa-clause-gone`, `dev-old-back`, `a12-twice`, `chain-without-1076`, `chain-1076-after-1065`, `chain-1076-between-1052-and-981`, `chain-1076-after-981`, `compose-tuple-extended`, `chain-loads-another-file`, `chain-entry-another-dict`. Oracles: `test/fixtures/backlog-1076-substitutions.json`, `test/fixtures/wip-706-substitutions.py`, `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/SKILL.md`. Written out in the case itself (copies, not read from a file): the OR11 pair, `Dispatched roles never merge.` and `Dispatched roles never merge a PR.` (a copy of text in `skills/role-contracts/ORCHESTRATOR.md`, planted as `or11-twice`, `or11-old-back` and `or11-pair-unapplied`); three strings of `skills/role-contracts/SKILL.md` (the QA clause `report, and the integration branch merged into the shared WIP branch, as the profile permits;`, the Developer text `as the vehicle for the other three.`, the A12 anchor `nothing in scope can settle.` with `A base merge`, planted as `qa-clause-gone`, `dev-old-back` and `a12-twice`); and the registration lines of `test/fixtures/wip-706-substitutions.py` (`(1076, AMENDMENTS_1076)`, `988, 762, 1076, 981)`). Its header says the four pairs are written out in the `WANT` of `d180-chain-1076.py`, in S849 and in S1214's seam (`EDITS`). | A119 addendum 1 E13 and addendum 3 part 2 (case header; #1076 AC10, AC16) | See the `d180-chain-1076.py` row, which also says what holds the wording now. The case's own written-out copies and plant strings: nothing, the store is dropped (limit above). |
| `test/fixtures/d180-chain-1076.py` | `WANT`, D180's four pairs "written out here from E13's JSON (never read from the pair file or the candidate)": OR11's two words in `skills/role-contracts/ORCHESTRATOR.md` (1 pair, a copy of text in `ORCHESTRATOR.md`), the QA and Developer A4 clauses and the A12 sentence in `skills/role-contracts/SKILL.md` (3 pairs, copies of text in `SKILL.md`); problem names `pair-count`, `pair-paths`, `pair-literal/<name>` (`or11`, `qa-a4`, `dev-a4`, `a12`), `pair-format` (`json.dumps(indent=2)` plus one LF), `chain-registration` (listed once, before #1065 and so before #981, which stays last, no `SKILL.md` pair between #1065 and #981; the `compose` tuple unchanged; `AMENDMENTS_1076` equal to the pair file), `chain-effect` (the composed table gains one pair for OR11 and one for A12; the QA and Developer clauses fold into earlier pairs) and `file-carries` (each real file holds each new text once and the replaced text nowhere). Oracles read: `test/fixtures/backlog-1076-substitutions.json`, `test/fixtures/wip-706-substitutions.py`, `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/SKILL.md`. | A119 addendum 1 E13 (docstring), addendum 3 part 2 for the place | The bytes: S725, S626 and S659 for `SKILL.md`; S725 and S548 for `ORCHESTRATOR.md`. The wording itself, once and at its place: S1214, whose own copy of E14's edits is `test/fixtures/d180-wording-1076.py` (still live). Format, registration and place of the pair file: nothing, the store is dropped. |

#### Changed fixtures (K1 `M`; `read-block-762.py` is in the table above and the pair file `wip-706-substitutions.json` in the pair-file table)

| Key (K1 path; K3 keys of the same file) | Compared (QA's reading of the removed text at B) | Decision record | Guards now |
|---|---|---|---|
| `test/fixtures/wip-706-substitutions.py`; K3 `test/fixtures/wip-706-substitutions.py names S849`, `test/fixtures/wip-706-substitutions.py names S1050` | Removed: the loader lines `AMENDMENTS_<n>` of the 21 dropped links and their entries of `AMENDMENT_CHAIN` (kept: #1022 and #1169); the `through` argument of `compose(path, through)` with its prefix tuple assert `unsupported #706 amendment prefix` and its `break`; in `protected_a_checks` the literal protected base A (`5117885…`), the table base read, the assert `S627: A differs from #706 historical base: <path>` and the control named `historical stamp` (now `earlier stamp`, derived from the base's stamp line by lowering its `scenarios=` count by one; its message `S627: no scenarios count in the base stamp to derive an earlier stamp from`); the label `S627 — protected A plus exact #706 allowance mismatch` (now `protected base plus exact allowance mismatch`). Its two comments that named S849 (`S849's place control`, in #1022's comment) and S1050 (`S1050 pins the tail of the tuple on the next line verbatim, so the prefix S849 composes through for #1065 is added after it`) went with those lines; the K3 keys name them. Other paths read as oracles: `test/fixtures/backlog-<n>-substitutions.json` of the dropped links (loaded, not copied). | A141 D1 and D5, A142 D2 (its source comments); the dropped lines: the per-link records in the "Dropped links" table above | The loader is read by S725, S764, S627, S709 and S1326, and through fixtures by S593 (`temporary-panel-645.py`), S626 and S659 (`merge-risk-646.py`) and S548, S544 and S534 (`stage-selection-647.py`); S1327 runs `compose`, `apply`, `restore` and `controls` on a synthetic chain and on mutants of their source; S1326 holds that no reader names a loader variable or a pair file. The removed prefix assert and the S627 historical-stamp control: nothing for the assert (no prefix remains); S627's earlier-stamp control is its replacement. |
| `test/fixtures/temporary-panel-645.py` | Removed: S593's inline `SUBSTITUTIONS` for six paths, all counts are the "Dropped inline groups" table above: `skills/pre-merge-review/SKILL.md` (the `wip/` to `prep/` pair and the Link 2 paragraph `LINK2_ANCHOR` and `LINK2_PARAGRAPH`, `SKILL735` 5, `SKILL759` 2, `SKILL762` 2 read from `test/fixtures/backlog-762-pmr-substitutions.json`, `SKILL1047` 2 folded by `fold_pairs` into `SKILL735`'s second pair), `hooks/agent-dispatch.py` 3, `skills/pre-merge-review/model-record-gate.sh` (`GATE828` 7, `GATE735` 4, `GATE759` 7), `pipeline-override.sh` (`PO759` 6), `skills/pre-merge-review/model-record-emit.sh` (`EMIT735` 7 and the two #1023 pairs), `hooks/pre-push` 5; and `HOOK695` and `HOOK979` for `hooks/pre-commit`, read from `test/fixtures/backlog-695-substitutions.json` and `test/fixtures/backlog-979-substitutions.json`. Every group is a written-out copy of the change to a pinned file. Controls by name: `593/D8/hook-pair/count-1`, `…/applies-once`, `…/omitted`, `…/wrong`, `…/extra-byte`; `593/979/hook-pair/count-1/<n>`, `…/applies-once`, `…/omitted`, `…/this-omitted/<n>`, `…/wrong/<n>`; `593/1047/skill-pair/count-1/<n>`, `…/this-omitted/<n>`, `…/wrong/<n>`; asserts `593/1047: exactly two #1047 SKILL pairs`, `593/1047: a fold target holds the old text once`, `593/D8: exactly one #695 native hook pair`, `593/979: exactly three #979 native hook pairs`. Changed: `PRESERVATION_BASE` (`b22b476…`) is now `WIP706['BASE']`; the `593/protected-byte/<path>` mutant is built from the expected bytes, and a `593/released/exempt/<path>` arm is new. | The records of the "Dropped inline groups" table above, from each group's source comment at B (A62 addendum 1 #713; A59 #685 Part A; A71 addendum 1 #767 D1; A89 addendum 2 #828; A90 addenda 1 D4 and 2 #759; A92 D5 and addendum 3 #762; A97 #735; A96 addendum 1 Decision 9 #1047; A132 D3 #1023; A107 addendum 4 #1035 with A56 addendum 9 §2; A77 D4 and addendum 2 D8 #695; A104 decision 3 #979) | S593 compares every pinned path (`skills/pre-merge-review/*`, `pipeline-override.sh`, `hooks/*`) with its bytes at R, with `SUBSTITUTIONS = {}`, and keeps `593/protected-byte/<path>` and `593/released/exempt/<path>`. The per-pair count-1, omission, wrong-byte and extra-byte controls of the dropped groups: nothing (no pair is left in any group). A later link registers its group in `SUBSTITUTIONS`; the S593 route has no case that exercises it (the Review finding `s593-substitutions-route-unexercised`, deferred). |
| `test/fixtures/merge-risk-646.py` | Removed: the protected base literal `A = '5117885…'` (now `WIP706['BASE']`); `ROLE_CONTRACTS_LINK2`, the nine-line Link 2 paragraph (a copy of text in `skills/role-contracts/SKILL.md`'s QA entry); `ROLE_CONTRACTS_SUBSTITUTIONS`, four pairs (two `wip/` to `prep/` pairs, the Link 2 pair, the deferred-lows paragraph, equal to #807's pair) with the `fold_into_link2` pair of `test/fixtures/backlog-684-substitutions.json` folded in at load time; the two rename pins (the retired two-word role name of #685 to `Developer`, counts 2 and 10); `role_contracts_partial` and `role_contracts_partials` (variants `all-but-substitution-<i>` and `substitution-<i>-wrong`); the variants `unmodified-A` and `substitution-<i>-only` of `role_contracts_mutants` and `role_contracts_wiring_mutant`; the checks `role-contracts pin substitution count`, `role-contracts rename pin count` and `role-contracts one-substitution mutant source count`. Kept: the variants `extra-byte` and `one-byte` (`role_contracts_variants`). Oracles read: `test/fixtures/backlog-684-substitutions.json` and `git show <A>:skills/role-contracts/SKILL.md`. | A71 addendum 1 D2 (#767) for the Link 2 pair and A72 addendum 1 D7 (#684, maintainer Q1) for the fold; the deferred-lows pair equals #807's (A80); the three other pairs and the pins name no record in their source (A59 for the renames, as S593's comment names it) | The base commit already carries all four pairs and the renames, and `SKILL.md` is held whole-file by S725, S626 and S659 (S626 reads this fixture's expected bytes: base plus the chain through `controls`; its two byte variants stay). The one-substitution and all-but-one variants: nothing; the unmodified-base variant is one that only one chain state can refuse (the file's own comment). |
| `test/fixtures/release-ancestry-1052.py` | Removed: function `s1189()`, called by the deleted case S1189. Checks by label: `pair-file-shape` (`backlog-1052-substitutions.json` is `{"changes": …}` written as `json.dumps(indent=2)` plus a newline), `pair-counts` (exactly `ORCHESTRATOR.md` 1, `orchestrator-rules.tsv` 1 and `orchestrator-scenarios.md` 3 pairs), `chain-loader` (the loader holds `AMENDMENTS_1052 = json.loads(…backlog-1052-substitutions.json…)`), `chain-place` (`(1052, AMENDMENTS_1052),` stands directly before `(981, AMENDMENTS_981))`), `compose/<path>` (for each of the three files, `controls(path, <the file at the base>)` equals the real file) and `chain` (the chain's own refusal). Oracles read: `test/fixtures/backlog-1052-substitutions.json`, `test/fixtures/wip-706-substitutions.py` and `.json`, and the three files. The file's other scenario functions stay. | A113 D11 (S1189's heading; the fixture's A113 D13 for the hook scenarios) | The three files' bytes: S725 whole-file, S548 digests. The pair file's shape, counts, loader line and place before #981: nothing, the store is dropped. |
| `test/fixtures/stage-selection-647.py` | Removed: four SHA-256 digests of `SNAPSHOTS`, replaced by the digests of `git show bf05422a82c5b402f196a1e4062581be15ab570c:<path>` (the "Re-pinned digests" table above has both values); the previous values stay in comments. Paths: `skills/role-contracts/ORCHESTRATOR.md`, `skills/role-contracts/orchestrator-rules.tsv`, `test/behavior/orchestrator-scenarios.md`, `test/fixtures/orchestrator-core-pins.tsv`. No text copy. | A141 D3 and A142 D3 (its source comment); #647 for the snapshot mechanism | S548 (and S534, S544 through the same file) compare the four files with the new digests. |
| `test/fixtures/old-role-name-allow.tsv` | Removed: two allowance rows, `test/fixtures/temporary-panel-645.py 2` and `test/fixtures/merge-risk-646.py 1`: the number of occurrences of the retired two-word role name of #685 that each file may hold. Both files lost the text (S593's agent-dispatch pair and S626's rename pins), so the rows would be stale. | #685 (A70, the guard's docstring) | `test/fixtures/old-role-name-guard.py` through S756's fixture `old-role-name-685.py`: a path without a row has maximum 0 and a row whose file has no occurrence is stale, so the removal is required; at the head neither file names the role (searched). |
| `test/fixtures/critical-rules.tsv` | Nothing removed (`git diff -U0` shows 13 added lines): the rows `s741.3` to `s741.14` (the twelve paragraphs of the "Temporary role resources" subsection of `SKILL.md`) and `s1028.1` (the release-branch-workflow step). | A134 D7b and D14 (S1298's heading); Review round 1 of PR #1186, finding `s741-marker-loses-its-only-subsection-guard` | S1298 (52 rows, each with controls (a) and (c)); it is the guard for the subsection after S1111. |

#### Changed cases (K1 `M`)

| Key (K1 path; K3 keys of the same file) | Compared (QA's reading of the removed text at B) | Decision record | Guards now |
|---|---|---|---|
| `test/cases/s725_exact_freeze_allowances.sh` | Removed: the Link 2 pair read from `test/fixtures/merge-risk-646.py` (`ROLE_CONTRACTS_SUBSTITUTIONS` and `ROLE_CONTRACTS_LINK2`; assert `S725/D1: exactly one Link 2 pair in ROLE_CONTRACTS_SUBSTITUTIONS`), the hook pairs read from `test/fixtures/backlog-695-substitutions.json` (assert `S725/D8: exactly one hook pair`) and `test/fixtures/backlog-979-substitutions.json` (assert `S725/#979: exactly three hook pairs`), `AFTER_TABLE` and `apply_after`, and the controls `S725/D1 omitted`, `D1 wrong`, `D1 extra byte` and `D1 this pair omitted` (each printing `KILLED: S725/<path>/…`). Changed: the duty controls take the base commit's `OR46` and `OR48` lines from `git show <base>:skills/role-contracts/ORCHESTRATOR.md` and no pair of the chain; the pair-only invariant reads the record's `pair_only`. Oracles removed: the three files named above. | #784 D1 and D2 (its source comment); D695-2; A104 decision 3, maintainer decision 32 | S725: `TABLE` paths whole-file with their bytes at R, the omission, wrong-byte and extra-byte controls through `controls`, the pair-only invariant. The hook pair controls (`hooks/pre-commit`): nothing, the pairs are gone; the hook is held whole-file against R. |
| `test/cases/s764_link2_not_yes_unchanged.sh` | Removed: the assert `S764/D3 no sanctioned pairs for <path>`; the merge-base argument (the arm now takes `BASE` from the loader); the label `S764 — orchestrator files differ from the merge base plus the #706/#724 pairs`. The three behavior arms keep `16ad3aa`. Oracles: `git show <base>:<path>` for the orchestrator files, `test/fixtures/wip-706-substitutions.py` (`TABLE`, `controls`). | #784 D3, moved by #1028 | S764's own arm, with the base from the record. The assert that pairs exist: nothing, it cannot hold once the chain is empty. |
| `test/cases/s855_pending_contract_allowance.sh` | Removed: the loader contains `AMENDMENTS_695` (`S855: #695 not loaded into exact allowance chain`), the #695 pair file is exact (one pair, `needle` in `new` and not in `old`; `S855: #695 pair not exact`), `role.count(new) == 1` (`S855: #695 replacement does not occur once`) and the pair folds once into the historical allowance (`S855: #695 pair did not fold once into the historical allowance`); the label `S855 — contract/freeze allowance failed` is now `contract wording check failed`. Oracles removed: `test/fixtures/backlog-695-substitutions.json`, `test/fixtures/wip-706-substitutions.py` (its text and `TABLE`). Kept: the QA scope sentence occurs once in `SKILL.md` and its `qa-scope` pin (S465) matches. | A77 D4 and addendum 2 D8 (#695); the case's QA-scope call by #1028 (A141 D7, A142 D7) | S855 (sentence once, `qa-scope` pin); the bytes of `SKILL.md` by S725, S626 and S659. The pair, its loader line and its fold: nothing, the store is dropped. |
| `test/cases/s1109_leak_witness_for_the_cases_of_this_item.sh`; K3 `test/cases/s1109_leak_witness_for_the_cases_of_this_item.sh names S1111` | Removed: S1111 from the list of scenarios the case runs, and the count: `-ge 15` with the label `S1109 — only <n> scenarios of this item were found (S1100-S1108, S1111, S1113, S1114, S1130, S1132 and S1134 expected: fifteen; …)` is now `-ge 14` (fourteen; S1111 joins S1110 among the retired). Oracle: the `test/cases/s11*` files found by name. | A108 addendum 1 D6 (heading: #1065 AC8, AC9) | S1109 still runs the other fourteen scenarios of its item with an empty `TMPDIR`. The leak witness for S1111: nothing needed, the case is deleted. |
| `test/cases/s1214_role_base_merge_contract_wording.sh`; K3 `test/cases/s1214_role_base_merge_contract_wording.sh names S1215`, `test/cases/s1214_role_base_merge_contract_wording.sh names S849` | Removed: only a comment line (the name `backlog-1076-substitutions.json`, now "the #1076 pair file"). Its checks (E14's four edits written out in `test/fixtures/d180-wording-1076.py`, each variant reported by name) are unchanged. Its header comment (lines 10 and 14) still names S1215's pair file and S849's whole-file freezes as live, which the K3 keys show; the Review finding `kept-pair-provenance-names-dropped-stores` (round 2, `code`, low) lists that line. | A119 addendum 1 E14 (heading: #1076 AC13, AC14, AC15) | S1214 itself, with its own exact copy of E14. A comment is no guard: nothing. The stale comment lines are not edited by this run (the dispatch names the ledger and `TEST-SCENARIOS.md` as the files to change). |
| `test/cases/s1298_shared_rule_check_meaning_and_controls.sh` | Removed: the heading's `39` and `EXPECTED_ROWS=39` (now 52): the count oracle of `critical-rules.tsv`. | A134 D7b and D14 (heading: #1022 AC1, AC3, AC11); the twelve rows by Review round 1 | S1298 itself, with 52 rows. |

#### Pair files (K1: 23 `D` and `wip-706-substitutions.json` `M`; stores, their content is not read as copies or oracles)

In this table a bare `SKILL.md`, `ORCHESTRATOR.md` or `orchestrator-rules.tsv` is under
`skills/role-contracts/`, `orchestrator-scenarios.md` is under `test/behavior/` and
`orchestrator-core-pins.tsv` under `test/fixtures/`. The bytes of the edited paths are held at
R as stated above the tables: `SKILL.md` by S725, S626 and S659; the other four files by S725
and S548's digests; `hooks/pre-commit` by S725 (S593 pins `hooks/`); `skills/pre-merge-review/SKILL.md` by S593.
The pairs themselves are held by nothing once the store is dropped (the limit above).

| Key (pair file) | Store (what it held) | Decision record (the Dropped links, Base table and Dropped inline groups tables above) | Guards now |
|---|---|---|---|
| `test/fixtures/backlog-724-substitutions.json` | #724, 7 pairs on `ORCHESTRATOR.md`, `orchestrator-rules.tsv`, `orchestrator-scenarios.md` | A65 | the three files' bytes: S725 and S548 |
| `test/fixtures/backlog-726-substitutions.json` | #726, 2 pairs on `SKILL.md` | A68 | `SKILL.md`: S725, S626, S659 |
| `test/fixtures/backlog-782-substitutions.json` | #782, 1 pair on `SKILL.md` | decision D2 on issue 779 (A68 area) | `SKILL.md`: S725, S626, S659 |
| `test/fixtures/backlog-787-substitutions.json` | #787, 2 pairs on `SKILL.md` | A68 addendum 2 | `SKILL.md`: S725, S626, S659 |
| `test/fixtures/backlog-684-substitutions.json` | #684, 21 pairs (20 under `changes`, 1 under `fold_into_link2`) on `SKILL.md`, `ORCHESTRATOR.md`, `orchestrator-rules.tsv`, `orchestrator-scenarios.md` | A72 | `SKILL.md`: S725, S626, S659; the other three: S725 and S548 |
| `test/fixtures/backlog-698-substitutions.json` | #698, 4 pairs on `SKILL.md` | A78 | `SKILL.md`: S725, S626, S659 |
| `test/fixtures/backlog-807-substitutions.json` | #807, 1 pair on `SKILL.md` | A80 | `SKILL.md`: S725, S626, S659 |
| `test/fixtures/backlog-832-substitutions.json` | #832, 4 pairs on `ORCHESTRATOR.md`, `orchestrator-rules.tsv`, `orchestrator-scenarios.md` | A82 | the three files: S725 and S548 |
| `test/fixtures/backlog-695-substitutions.json` | #695, 2 pairs on `SKILL.md` and `hooks/pre-commit` | A77 D4, addendum 2 D8 | `SKILL.md`: S725, S626, S659; the hook: S725 |
| `test/fixtures/backlog-735-substitutions.json` | #735, 8 pairs on `ORCHESTRATOR.md`, `SKILL.md`, `orchestrator-rules.tsv`, `orchestrator-core-pins.tsv` | A95, A97 | `SKILL.md`: S725, S626, S659; the other three: S725 and S548 |
| `test/fixtures/backlog-699-substitutions.json` | #699, 5 pairs on `ORCHESTRATOR.md`, `SKILL.md`, `orchestrator-scenarios.md`, `orchestrator-core-pins.tsv` | A96, A97 addendum 6 section 8 | `SKILL.md`: S725, S626, S659; the other three: S725 and S548 |
| `test/fixtures/backlog-953-substitutions.json` | #953, 5 pairs on `ORCHESTRATOR.md` | A97 addendum 7 | `ORCHESTRATOR.md`: S725 and S548 |
| `test/fixtures/backlog-988-substitutions.json` | #988, 1 pair on `SKILL.md` | D988-1 | `SKILL.md`: S725, S626, S659 |
| `test/fixtures/backlog-762-substitutions.json` | #762, 1 pair on `SKILL.md` | A92 D3, D4, D5' | `SKILL.md`: S725, S626, S659 |
| `test/fixtures/backlog-1010-substitutions.json` | #1010 (with #1108), 4 pairs on `SKILL.md` | A128 D2, D5 item 5, D205 | `SKILL.md`: S725, S626, S659 |
| `test/fixtures/backlog-1047-substitutions.json` | #1047, 2 pairs on `ORCHESTRATOR.md` | A96 addendum 1 decisions 6-7 | `ORCHESTRATOR.md`: S725 and S548 |
| `test/fixtures/backlog-1131-substitutions.json` | #1131, 1 pair on `ORCHESTRATOR.md` | A127 D1 | `ORCHESTRATOR.md`: S725 and S548 |
| `test/fixtures/backlog-1076-substitutions.json` | #1076, 4 pairs on `ORCHESTRATOR.md` (1) and `SKILL.md` (3) | A119 addendum 1 | `ORCHESTRATOR.md`: S725 and S548; `SKILL.md`: S725, S626, S659; the wording: S1214's own copy |
| `test/fixtures/backlog-1065-substitutions.json` | #1065, 1 pair on `SKILL.md` | A108 addendum 10, decisions 149 and 156 | `SKILL.md`: S725, S626, S659; its meaning by paragraph: S1298 rows `s741.3` to `s741.14` |
| `test/fixtures/backlog-1052-substitutions.json` | #1052, 5 pairs on `ORCHESTRATOR.md`, `orchestrator-rules.tsv`, `orchestrator-scenarios.md` | A113 D11 | the three files: S725 and S548 |
| `test/fixtures/backlog-981-substitutions.json` | #981, 7 pairs on `SKILL.md`, `ORCHESTRATOR.md`, `orchestrator-rules.tsv`, `orchestrator-scenarios.md` | A93 addendum 1 | `SKILL.md`: S725, S626, S659; the other three: S725 and S548; the three D6 sentences' condition phrase: S1045 (group `phrase`); their other meaning facts (groups `states`, `flag` and `limit`): nothing, S1044, S1046 and S1047 have no case (the group judgment for the three D6 scans above) |
| `test/fixtures/backlog-979-substitutions.json` | #979, 3 pairs on `hooks/pre-commit` | A104 decision 3 (maintainer decision 32) | the hook: S725 (S593 pins `hooks/`) |
| `test/fixtures/backlog-762-pmr-substitutions.json` | #762's merge-risk store, 2 pairs on `skills/pre-merge-review/SKILL.md` (read by `test/fixtures/temporary-panel-645.py`; S593's `SKILL762` group is the same store) | A92 D5 and addendum 3 (the comment of `SKILL762`: "#762 (A92 D5 and addendum 3)") | `skills/pre-merge-review/SKILL.md`: S593 against R |
| `test/fixtures/wip-706-substitutions.json` (status `M`) | The #706 base table, 20 pairs (`hooks/rules.sh` 3, `hooks/git-guardrails` 1, `hooks/pre-commit` 1, `SKILL.md` 6, `ORCHESTRATOR.md` 2, `orchestrator-rules.tsv` 5, `orchestrator-scenarios.md` 2), emptied; the record now holds the new base, `tag`, `date`, `base_provenance`, eight empty path lists and `pair_only` | A64 | the paths' bytes at R: S725 (and S548, S626, S659 as above); the record: S1326 (fields) and S725 (the pair-only entry is non-empty and carries no chain pair) |

#### Lost guards (K3): scenarios and files that named a retired scenario at B

K3 keys are `<naming S-number or path> names S<n>`. Five keys that name a K1 file sit in
that file's row above: `test/cases/s1109_leak_witness_for_the_cases_of_this_item.sh names S1111`,
`test/cases/s1214_role_base_merge_contract_wording.sh names S1215` and `… names S849`,
`test/fixtures/wip-706-substitutions.py names S849` and `… names S1050`. The other 18 are
here. A hit inside the entry of a retired scenario (S849, S1015, S1050, S1111, S1189,
S1215: their entries stay in `TEST-SCENARIOS.md` as history) is not a key. The Compared
cell says what the naming scenario or file lost. "Prose" means a sentence that names the
retired scenario but is no guard claim; nothing guards prose.

| Key | Compared (what the naming scenario or file lost, from its text at B and at the head) | Decision record (the naming scenario's heading, else its source comment) | Guards now |
|---|---|---|---|
| `S721 names S1050` | Its "Case file" bullet says "S1048-S1050 cover the two project states in the behavior file and the pair chain". Prose, unchanged by the PR; S1050 is retired (S1048 and S1049 are not). S721's own rows (`test/fixtures/wip-promotion-706.py`) are unchanged. | #706 D6, AC1 to AC4; A93 (#903) in the bullet | S721 itself. The pair chain that S1050 covered for #981: nothing, the store is dropped (the limit above). |
| `S725 names S1050` | An amendment bullet for #1047 (A96 addendum 1) says "#981 stays last and `d6-chain-981.py` and S1050's anchors hold". Prose, unchanged; it describes a link that is dropped. | #706 AC8 to AC11 and AC2; A96 addendum 1 for the bullet | S725 itself, with the chain now holding #1022 and #1169 only. S1050's anchors: nothing, #981's place is no longer a pin. |
| `S741 names S1111` | The marker named S1111 beside S1298 (`guarded by S1298, S1111 (#1022)` at B). S1111 compared the "Temporary role resources" subsection with `test/fixtures/temporary-role-resources-149.txt` byte for byte, and was the subsection's only guard (Review round 1, finding `s741-marker-loses-its-only-subsection-guard`). The marker is now `guarded by S1298 (#1028)` and the entry has a #1028 bullet. | A108 addendum 10, Decision 149 (the entry's amendment); group C of write-spec "Which criteria get a test" | S1298's rows `s741.3` to `s741.14`, one per paragraph, each red when a sentence it names is deleted in a scratch copy (control (a)) and when its key term is reversed (control (c)); S725, S626 and S659 hold the bytes. Nothing: byte equality with the accepted text and the four forbidden tokens of S1111; S1298 pins one key sentence per paragraph, not the whole text. |
| `S1003 names S1050` | Its marker named S1050 (`guarded by S721, S1045, S1050 (#1022)`); the PR dropped it (`S721, S1045`). S1050 held the three sentences' written-out copies and `carries` for #981 (the `d6-chain-981.py` row). | #903 AC1, AC3, AC8 | S721 and S1045 (its marker); the bytes S725, S626, S659 and S725 with S548. |
| `S1005 names S1050` | Marker `S721, S1050` became `S721`. | #903 AC3 | S721 (its marker). |
| `S1007 names S1050` | Marker `S1045, S1050` became `S1045`. | #903 AC8, AC9 | S1045 (its marker). |
| `S1044 names S1050` | Marker `S1045, S721, S1050, S725, S548` became `S1045, S721, S725, S548`. S1044 is review-only and has no case. S1050 ran its group `states` of `d6-texts-981.py` (through `d6-chain-981.py`'s `scan()`) on a copy of the real tree with the three `new` sentences put in: the three project states in the policy sentence, the Shared D6 sentence and OR46(e), state (a) "a project with no `./check` yet has none to run", and the other conditions outside the flag's group. | #981 AC1, AC2, AC3 | The marker's scenarios hold part: S1045 runs group `phrase` only (D6's condition phrase in both contract units, in the flag's group); S721 reads the policy's D6 paragraph (`flag-conditional` and `no-check-yet` among its rows); S722 reads OR46's duty lines (`clean-committed-head`, `affected-case-brief`, `current-behavior`, `evidence-identity`); the bytes by S725 and S548 (`ORCHESTRATOR.md`) and S725, S626 and S659 (`SKILL.md`). Nothing: the `states` group on the real tree. Held by the bytes alone: state (a) and the other conditions in the Shared D6 sentence, and state (a) in OR46(e). The limit and the group judgment: the paragraph for the three D6 scans above. |
| `S1046 names S1050` | Marker `S1050, S725, S548` became `S725, S548`. S1046 is review-only and has no case. S1050 ran its group `flag` through `scan()`: each contract file names `--no-tests` once, inside the changed sentence and with its condition ("defines that mode", "otherwise"), and the policy's flag sentence names it once. | #981 AC4 | S725 and S548 (its marker), for the bytes. S1045 holds the condition phrase in both units but not the count of the flag. Nothing: the flag named once per contract file and inside its sentence, on the real tree. Same limit and judgment as the row above. |
| `S1047 names S1050` | Marker `S721, S1050, S548, S725` became `S721, S548, S725`. S1047 is review-only and has no case. S1050 ran its group `limit` through `scan()`: OR48(2) keeps "at most once before PR opens" and "never per commit", names no flag, and excepts the whole `./check` that D6 requires at each promotion. | #981; A93 addendum 1, decision 2 | S721 (the policy paragraph's `full-check-once` and `full-check-whole-promotion` rows: the exception as D6 words it), S722 (OR48's `full-check-limit` row: the two clauses of the limit), S548 and S725 (the bytes). Nothing: that OR48(2)'s sentence carries the exception for the whole `./check` at each promotion, and that it names no flag, on the real tree. Same limit and judgment as the row above. |
| `S1013 names S1015` | Marker `S1015, S725` became `S725`. S1015 held the read-restriction paragraph's eight facts as regexes (`AC5_FACTS`, the `read-block-762.py` row above) and refused nothing else. Its entry still says "The exact bytes are pinned by S1015 and S725" (prose, unchanged). | #762 AC5 | S725, with S626 and S659: group B, "guarded by S725" (the group judgment for S1013 and S1014 above). Nothing: the meaning of the paragraph; the limit of the group judgment applies. |
| `S1014 names S1015` | Marker `S1015, S725` became `S725`. S1015 held the literal-path paragraph's nine facts (`AC7_FACTS`) and five forbidden tokens (`AC7_FORBIDDEN`). | #762 AC7; A92 D5 prime | As S1013: S725, S626, S659. Nothing: the meaning of the paragraph and the forbidden tokens; the same limit. |
| `S1109 names S1111` | Its Given and Then count "the sixteen other scenarios of this item" and name S1110 and S1111 among them, and require at least sixteen scenario files. Both are retired (S1110 has no case at B and S1111's case is deleted); the case, a K1 `M` file, now runs fourteen and requires fourteen. The entry was stale before (it already named S1110 with the case at fifteen); this PR adds an amendment bullet to the entry (AC8). | A108 addendum 1 D6 (heading: #1065 AC8, AC9) | S1109 itself, running S1100 to S1108, S1113, S1114, S1130, S1132 and S1134 with an empty `TMPDIR`. |
| `S1110 names S1111` | S1110 is review-only at B and at the head, and has no case: `git cat-file -e B:test/cases/s1110_cleanup_rule_text_pins.sh` exits 128. At B its marker named S1111 beside S725 (`guarded by S1111, S725 (#1022)`) and its Seam says "the accepted-text file read through the seam of S1111" and "Not asserted: the bytes (S1111)". S1111 and its seam `m7-chain-1065.py` are retired, so both pointers dangle (AC8 coherence); the marker is now `guarded by S725 (#1022)` and this PR adds an amendment bullet to the entry. | A108 addendum 10, Decision 149 (heading: #1065 AC4, AC6, AC7, AC10 to AC14) | S1298's rows `s741.3` to `s741.14` for the subsection's meaning and S725, S626 and S659 for its bytes. Nothing: the 46 clause pins and 38 absence pins of the entry (no case at B), and byte equality with the accepted text; the limit is the one in the `S741 names S1111` row. |
| `S1214 names S849` | Its entry says "The whole-file freezes (S725, S627, S548, S849) already carry the bytes". Prose, unchanged; S849's freeze is gone and S725, S626 and S659 hold the bytes. | #1076 AC13, AC14, AC15; A119 addendum 1 E14 | S1214 itself (its own copy of E14), S725, S627 and S548. |
| `S1352 names S849` | Marker `guarded by S849 (#1169)` became `guarded by S725, S626, S659 (#1169)`. S849 held #1169's pair written out a second time (`backlog-698-exact.py`) with place, omission, reverse and extra-byte controls. | #1169 AC1 to AC5; A146 | S725, S626 and S659 (its marker). The limit stated with the kept links above: a change to the checklist text with `new` in the pair file passes. |
| `test/cases/s742_resource_core_unchanged_log_fields.sh names S1111` | A comment (line 63) calls `test/fixtures/temporary-role-resources-149.txt` "the oracle of S1111", beside a control that its `resource:` line carries no `model=`. The file stays and S742 still reads it; only the other reader, S1111, is gone. Prose. | its source comment names Decision 149 (A108 addendum 10) | S742's control on the accepted-text file. The comment is no guard: nothing. |
| `test/fixtures/d180-wording-1076.py names S1215` | Its docstring (lines 11 and 12) says the seam trusts neither "the pair file of S1215" nor "the whole-file freezes of S849 and S725". Both cases are retired. Prose; the fixture's `EDITS` and checks are unchanged. | A119 addendum 1 E14 (its docstring) | S1214, the case that reads the fixture. The docstring is no guard: nothing; Review round 2, finding `kept-pair-provenance-names-dropped-stores`, lists these lines and they are not edited by this run. |
| `test/fixtures/d180-wording-1076.py names S849` | The same docstring lines (S849's whole-file freezes). | A119 addendum 1 E14 | As the row above. |

### Re-pinned digests (S548's snapshots)

SHA-256 of `git show bf05422a82c5b402f196a1e4062581be15ab570c:<path>`:

| Path | Digest | Replaced |
|---|---|---|
| `skills/role-contracts/ORCHESTRATOR.md` | `852e58030cd1cdaaa30b1758ce56656e5dc8169a261503430ea179f6a601af7f` | `7f9e938a251c1c8f67dc57d4bb65d6dfff14873c7fa5b7e17fdab0231cadd56e` |
| `skills/role-contracts/orchestrator-rules.tsv` | `f18817b978caa1e1cb443d2226ba56dfe257aeece15320e92d5d69fed5d7642e` | `a41764d85b4392adcf557389d5d69d84fb8445750cff7bcfe8a1ad4771cd3f99` |
| `test/behavior/orchestrator-scenarios.md` | `0c18ab51ec69e3ac3eb90718ac5f5b073dcec7f1470bdfef1b879549698ecfbd` | `35c9f032e3344764c2a919d25beb68c8169f3076a46a54d49368c6c7237eb638` |
| `test/fixtures/orchestrator-core-pins.tsv` | `95327f050e64412cb917cbf7fd5f946ad22f68b288f0683386c160bec46bfa7e` | `2e1a30b503bd1c294db97e50111fc2759777592b8fffb8597b1cda3a514228d7` |

## Reset 2: v0.15.0 (#1232, A182; follows A141, A142 and addenda 3, 6 and 7)

- New base (R): `929e340d3afb8ebb8f6bcc4b68b3b51d789f5402`, the commit that carries
  tag `v0.15.0`, committed 2026-12-31 (UTC).
- Retired identity: `bf05422a82c5b402f196a1e4062581be15ab570c`, the base of Reset 1 (the table
  base and, through it, S593's preservation base). The identities Reset 1 retired stay retired.
  S1326 refuses all of them in a freeze reader.
- Kept identity: `16ad3aa0b7f5417c875c25a1ed583c25a4f781c8`, unchanged (see Reset 1).
- Chain after the restart: none. `AMENDMENT_CHAIN` is empty and S593's `SUBSTITUTIONS` is
  empty.
- Pair-only invariant: kept. `hooks/git-guardrails` keeps the one pair as `pair_only` in the
  record. A change to that file that leaves the pair intact takes no freeze registration
  (A182 amendment).
- Every link and pair dropped below was merged at or before R. The one commit after R on `main`
  at this reset (#1223) changes no frozen path and adds no link.

### Dropped links and groups (6 pairs)

Every path in the two path columns exists at R
(`git cat-file -e 929e340d3afb8ebb8f6bcc4b68b3b51d789f5402:<path>`).

| Store | Decision record | Path its pairs edit | Pairs | Held at R in |
|---|---|---|---|---|
| Chain link #1022 | A134 D9, D10 | `skills/role-contracts/SKILL.md` | 2 | `test/fixtures/backlog-1022-substitutions.json` |
| Chain link #1169 | A146 Decision 1, addendum 1 | `skills/role-contracts/SKILL.md` | 1 | `test/fixtures/backlog-1169-substitutions.json` |
| S593 `GATE1190` | A151 amendment 1 (#1190) | `skills/pre-merge-review/model-record-gate.sh` | 1 | `test/fixtures/temporary-panel-645.py` |
| S593 `GATE1219` | A174 (#1219) | `skills/pre-merge-review/model-record-gate.sh` | 2 | `test/fixtures/temporary-panel-645.py` |

The base table's lists were already empty at R. No scenario is retired and no case is deleted.

### Digests (S548's snapshots): none changed

SHA-256 of `git show 929e340d3afb8ebb8f6bcc4b68b3b51d789f5402:<path>`. Each equals the value
already stored in `test/fixtures/stage-selection-647.py`, so no digest is re-pinned.

| Path | Digest |
|---|---|
| `skills/role-contracts/ORCHESTRATOR.md` | `852e58030cd1cdaaa30b1758ce56656e5dc8169a261503430ea179f6a601af7f` |
| `skills/role-contracts/orchestrator-rules.tsv` | `f18817b978caa1e1cb443d2226ba56dfe257aeece15320e92d5d69fed5d7642e` |
| `test/behavior/orchestrator-scenarios.md` | `0c18ab51ec69e3ac3eb90718ac5f5b073dcec7f1470bdfef1b879549698ecfbd` |
| `test/fixtures/orchestrator-core-pins.tsv` | `95327f050e64412cb917cbf7fd5f946ad22f68b288f0683386c160bec46bfa7e` |

### Derivation of everything this reset dropped (A142 addenda 6 and 7)

**B** is `git merge-base origin/main H`, H the reviewed head, stated here once as a full SHA:
`71457a03a52485e7de9e996ff292c1424425c19f`. Everywhere else in this section it is "B". The
keys below were derived against the tree of this item's reset commit. A later commit that
changes only this file, or `TEST-SCENARIOS.md` without removing a `### S<n>` heading, prints
the same keys.

Commands (replace B and H by the SHAs). The pathspec that excludes
`test/fixtures/merge-risk-v2` keeps the read ban on that folder; this item changes nothing in
it.

1. `git merge-base origin/main H`
2. K1, files: `git diff --name-status B...H -- test/ ':!test/fixtures/merge-risk-v2'`, statuses
   `D`, `M` and the old side of `R`. Status `A` is no key.
3. K2, retired scenarios: the S-number of each deleted `test/cases/s<n>_*.sh` in K1, and of
   each `### S<n>` heading that `git diff -U0 B...H -- TEST-SCENARIOS.md` removes.
4. K3, lost guards: `git grep -n -w -E 'S(<K2 numbers>)' B -- TEST-SCENARIOS.md test policy skills hooks ':!test/fixtures/merge-risk-v2'`,
   minus hits in retired files and in the entries of retired scenarios.
5. Presence: `git grep -n -o -F -e '<key 1>' -e '<key 2>' ... -- test/fixtures/freeze-resets.md`
   with every printed key as a pattern. Only matches below the "Reset 2" heading count; each is
   read for its place in the first column.

Counts: K1 8 keys (2 `D`, 6 `M`, no `R`); K2 none, because no case is deleted and no heading
removed; K3 therefore has no pattern and is empty. Coverage result: every K1 key is in the
first column below, and every first-column cell is a printed key.

The limits of addendum 7 E4 apply: the Compared column is a reading and not proved complete,
and a file that reads a changed `M` fixture is not a key.

| Key (K1 path) | Compared (the removed text at B and what it was compared against) | Decision record | Guards now |
|---|---|---|---|
| `test/cases/s1326_freeze_base_record_and_registration.sh` | One line, the identity probe's tuple of three retired 7-character prefixes, replaced by a tuple of four. Compared against the text of every freeze reader. No `fail` label, plant or control is removed, no copy of frozen or contract text, no other path read as an oracle. | A142 addendum 1 (the probes); A182 decision 4 | S1326 itself, with `bf05422` added. |
| `test/fixtures/freeze-resets.md` | No removed line: this section is appended. Nothing compared it. | A141 and A142 (the header of this file); A182 decision 5 | Nothing: no case reads it and no digest pins it, so a change to an earlier line passes every case. Review reads the diff. |
| `test/fixtures/backlog-1022-substitutions.json` | A pair file (a store): 2 pairs on `skills/role-contracts/SKILL.md`, applied to the old base `bf05422` to give the expected bytes. | A134 D9, D10 | `SKILL.md` whole-file at R: S725, S626, S659. The pairs themselves: nothing. |
| `test/fixtures/backlog-1169-substitutions.json` | A pair file (a store): 1 pair on `skills/role-contracts/SKILL.md`, used the same way. | A146 Decision 1, addendum 1 | As the row above. |
| `test/fixtures/stage-selection-647.py` | One comment line that named the old base as 40 hex digits, now in the 7-character form. No digest, code line, `fail` label or control changes, and the line compared nothing. | A141 D3, A142 D3 (its source comment); A182 decision 4 | S548, S534 and S544 with the unchanged digests. S1326 keeps the 40-hex form out. |
| `test/fixtures/temporary-panel-645.py` | Removed: `GATE1190` (1 pair) and `GATE1219` (2 pairs) with their comments, and the `SUBSTITUTIONS` entry of the merge gate that held them. They were written-out copies of old and new text of `skills/pre-merge-review/model-record-gate.sh`, compared with that file's bytes at the old base and at the head. No `fail` label or control name is removed from the code; no other path was read as an oracle. | A151 amendment 1 (#1190); A174 (#1219) | S593 compares the gate whole-file with R, with its one-byte, extra-byte and early-`exit 0` controls. The per-pair controls (unapplied, wrong byte, old text twice or absent, further line) have no pair to run on: nothing until a later change registers one. |
| `test/fixtures/wip-706-substitutions.json` | A pair file (a store), the base record: the old `base`, `tag`, `date` and `base_provenance` are replaced. Its eight empty lists and `pair_only` are unchanged. Every freeze reader compares with the base it names. | A141 D1; A182 decision 1 | S1326 (the fields and the retired identities), S725 (the pair-only entry). That `tag` points at `base`: nothing; it is checked once at each restart. |
| `test/fixtures/wip-706-substitutions.py` | Removed: the loader lines `AMENDMENTS_1022` and `AMENDMENTS_1169`, their comments and their two entries of `AMENDMENT_CHAIN`. It held no copy of frozen text (it loaded the two pair files, its only oracles here) and no `fail` label or control is removed. The consumers of `TABLE` that compare `SKILL.md` (S725, S626, S659) now compare it with its bytes at R and no link. | A134 D9, D10; A146 Decision 1; A182 decision 2 | S725, S626 and S659 for the bytes; S1327 runs `compose` on a synthetic chain, so the next link goes through tested code; S1326 keeps pair files and loader variables out of the readers. |

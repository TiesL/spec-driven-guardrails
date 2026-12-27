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
  - S593 recorded preservation base: `b22b4760fa3dcfd79a1c2557899bd735c6fafefc`
- Kept identity: `16ad3aa0b7f5417c875c25a1ed583c25a4f781c8`, the commit S764's gate,
  guard and session arms run their behavior against. It is a behavior fixture, not a
  freeze base, and S764 keeps it.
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

Retired scenarios (C2): S849, S1015, S1050, S1111, S1189, S1215. Three of them held
checks that compared the frozen text with something other than the chain: S849 (copies of
pairs), S1015 (fact and forbidden-token sets) and S1111 (equality with an accepted-text
file). None of the three is replaced by a case that reads the same oracle; each row says
what is left.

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

### Re-pinned digests (S548's snapshots)

SHA-256 of `git show bf05422a82c5b402f196a1e4062581be15ab570c:<path>`:

| Path | Digest | Replaced |
|---|---|---|
| `skills/role-contracts/ORCHESTRATOR.md` | `852e58030cd1cdaaa30b1758ce56656e5dc8169a261503430ea179f6a601af7f` | `7f9e938a251c1c8f67dc57d4bb65d6dfff14873c7fa5b7e17fdab0231cadd56e` |
| `skills/role-contracts/orchestrator-rules.tsv` | `f18817b978caa1e1cb443d2226ba56dfe257aeece15320e92d5d69fed5d7642e` | `a41764d85b4392adcf557389d5d69d84fb8445750cff7bcfe8a1ad4771cd3f99` |
| `test/behavior/orchestrator-scenarios.md` | `0c18ab51ec69e3ac3eb90718ac5f5b073dcec7f1470bdfef1b879549698ecfbd` | `35c9f032e3344764c2a919d25beb68c8169f3076a46a54d49368c6c7237eb638` |
| `test/fixtures/orchestrator-core-pins.tsv` | `95327f050e64412cb917cbf7fd5f946ad22f68b288f0683386c160bec46bfa7e` | `2e1a30b503bd1c294db97e50111fc2759777592b8fffb8597b1cda3a514228d7` |

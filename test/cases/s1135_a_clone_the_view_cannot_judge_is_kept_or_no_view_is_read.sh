#!/usr/bin/env bash
# S1135 — a view never reads a clone clean that the account's own `git status` shows as changed, for a reason that no key of the view can carry: an index entry with the skip-worktree bit keeps the clone (`unread:skip-worktree`; a role clone gives its holder `role-clone:unread`; an unrecorded clone's evidence lists the word), an account's `attr.tree` (scope system, global or command, in each form that the account's own git survives) closes every view (`unverifiable:git`, a role clone `unverifiable:role-clone`, the run `incomplete`, a line of advice on standard error), and so does a read of any of the nine keys of the account that the reporter cannot show whole (the open of the file that takes the read fails, the file is removed after git ended, a directory, an empty file or a file with no end record stands in its place, the file cannot be read, git ends with a status above 1, or a record carries a label that git does not give), and so does a place that git resolves against the directory it runs in (`GIT_CONFIG_GLOBAL`, `GIT_CONFIG_SYSTEM` or `XDG_CONFIG_HOME` set to a relative path closes every view by its form alone, at the first view and never at the start; an absolute, an empty and an unset place close none, and a linked worktree is read in place as before), and so does a global attributes file that the reporter cannot name exactly (a `core.attributesFile` that is relative, empty or holds a double quote or a backslash, or an `XDG_CONFIG_HOME` that holds one while the key is unset: a global `-text` switches off a conversion that a tracked `eol=lf` turns on, so a view that names the empty file converts away a change that the account's own git shows; an exact path and a silent account close none), and an `attr.tree` that only the reporter checkout's own scopes hold, whatever the value holds, closes none, the account's `core.ignorecase` crosses where the clone's own configuration gives none, and so does its `core.precomposeunicode` (where a git and a file system that precompose read a decomposed name that an ignore file holds as untracked), the account's command scope is read above a clone's own value of each of `core.ignorecase`, `core.filemode`, `core.symlinks` and `core.precomposeunicode`, and the legacy `GIT_CONFIG` decides no value that crosses, and a clone whose own `config` holds an include (`include.path` or `includeIf`) or cannot be read as data is kept (`unread:config`, whatever the included file sets; a role clone gives its holder `role-clone:unread`, an unrecorded clone's evidence lists the word), and the account's `core.attributesFile` of scope command is carried over a clone's own (its global value is not), and an account attributes path that holds an entry that is not a regular file (a named pipe, a directory) closes every view and is never opened (a link is followed as git's open follows it, and a link to nothing is no entry: both close none), and so does an environment that selects what git reads (a repository-local variable that is set, whatever its value, `GIT_INDEX_FILE` first: the whole run closes before any git call, `unverifiable:git`, the report exactly `result=incomplete`, one line of standard error that names the variables; what J48 carries closes none) (#1065 AC1, AC4, AC6, AC10, AC12; A108 addendum 7 Z2, Z7 and its amendment 1 Z11, Z15; addendum 8 J2, J3, J7, its amendment 1 J9, J10, J14 and its amendment 2 J16, J17, J18, J21; Review round 5 findings `cleanup-view-hides-present-skip-worktree-changes`, `cleanup-view-misses-account-attribute-selection-keys`, `cleanup-account-values-read-through-git-config-env`; round 6 findings `cleanup-scoped-config-splits-multiline-values`, `cleanup-worktree-scope-hidden-by-extension-override`; round 7 finding `cleanup-account-capture-failure-treated-as-unset`; round 8 finding `cleanup-account-capture-reopen-failure-treated-as-unset`; round 9 finding `cleanup-relative-global-config-hides-untracked-work`; addendum 8 amendment 3 J23-J30 and round 10 finding `cleanup-relative-account-attributes-hide-tracked-edit`; addendum 8 amendment 4 J31-J37 and round 11 findings `cleanup-clone-include-suppresses-account-attributes` and `cleanup-readable-default-attributes-treated-as-absent`; addendum 8 amendment 5 J38-J45 (the Pre arms: the Architect's second member of the class that round 12 found, `core.precomposeunicode`, reported by no round; the first member, finding `cleanup-omitted-info-exclude-negation-hides-untracked-work`, is S1133's Neg arms); the Architect's ruling on QA's design question, check (47); addendum 8 amendment 6 J46-J51 (the Env arms: Review round 13 finding `cleanup-alternate-index-hides-staged-work`))
# Covers: F89, F90
#
# The reference is the account's own git: `git status --porcelain --untracked-files=normal --ignore-submodules=all` run in the clone with the HOME,
# XDG_CONFIG_HOME and GIT_CONFIG_* of the reporter's run (and GIT_CONFIG or GIT_ATTR_SOURCE, in the arms that set them on purpose and nowhere else).
# Every arm prints a premise line, what that status prints. A Skip arm and a Tree arm print it as information only: their verdict is a keep or a
# closure that holds whatever this git does (Z7: red whatever this git does). A Case arm and a GIT_CONFIG arm fail with `premise broken` when the status is
# not what the arm needs, since without it the arm shows only that a clone reads dirty, not that its owner's git would. Every fixture isolates HOME,
# XDG_CONFIG_HOME and GIT_CONFIG_*: the host's own git configuration cannot reach an arm. One reporter run per account configuration.
#   Skip arms (Z2 point 1; one clone each, otherwise due: a merged item, the reporter's own session; expected `keep ... unread:skip-worktree`, no due line):
#     Skip 1  the finding's case: an old-style sparse clone (its own config sets core.sparseCheckout=true, info/sparse-checkout excludes docs/, `git read-tree -mu HEAD`
#             sets the bit) with docs/x.md present and changed; the premise prints ` M docs/x.md` where this git clears the bit of a present file;
#     Skip 2  the account's key: the bit set by `git update-index --skip-worktree`, core.sparseCheckout=true only in the account's global file (sibling without the bit: due);
#     Skip 3  the bit set by hand, sparse checkout nowhere, docs/x.md present and changed (kept by design, a false keep, W2 item 1);
#     Skip 4  the bit set and nothing present: by hand (docs/x.md removed) and by an old-style sparse clone with nothing written back (kept by design);
#     Skip 5  a role clone, made the launcher's way, with the bit: its holder reads role-clone:unread; an unrecorded clone under --scan with the bit: its evidence lists the word;
#     controls, green: core.sparseCheckout=true in the clone's config and no entry with the bit (due); a plain clone (due, S1131 run 0); a clone made by `git sparse-checkout
#             set` stays `keep ... unread:git-dir` (S1130, rule L: config.worktree is on no list; it may read the new word as well, the order is not asserted).
#   Tree arms (Z2 point 2; oracle-free: the verdict does not depend on what any git does with the key, so the arms run on a git that lacks it). One world each:
#     a recorded clone with a CRLF-only change on a branch whose tracked .gitattributes holds `*.txt text`, a recorded clone with a role clone, an unrecorded clone;
#     Tree 1  the account sets attr.tree (to refs/remotes/origin/main, whose tree holds no attributes) in its global file, in a system file (GIT_CONFIG_SYSTEM), in scope
#             command (GIT_CONFIG_COUNT) and as an empty value: both recorded clones read `keep ... unverifiable:git` (the holder also `unverifiable:role-clone`), the
#             unrecorded clone's evidence lists unverifiable:git, the run is incomplete with no due line, standard error names attr.tree; an unrecorded clone alone ends
#             nothing: the run is complete (the line of advice is no note, and a note ends a run incomplete); the form "a key with no value" is built where the account's own
#             git survives it (Z2 point 2 and Z7 Tree 1 as corrected by amendment 1, Z14 item 2) and dropped where that git dies on it (on QA's git: `error: missing value for
#             'attr.tree'` from every command that reads the configuration, `git rev-parse` too, so the reporter ends at `not inside a git checkout` before it reads anything,
#             nothing is judged and nothing is removed: it fails closed);
#     Tree 2  controls, green: the same account without the key; the key only in the reporter checkout's own local configuration; GIT_ATTR_SOURCE alone (naming HEAD, which
#             resolves in every fixture clone): all due, complete.
#     Tree 2b (A108 addendum 8 J3 and J7, the direction test of J2: the reporter checkout's own scopes are invisible to every verdict and closure; last but Trees 3 to 6) the key only in the
#             checkout's own configuration, with a value that the read of the account's value must not mistake for the account's: (i) <ref>, a newline, `command`, a tab, <ref> (what `git config
#             --show-scope` prints as two lines, the second shaped like a record of scope command); (ii) <ref>, a newline, `foo`; (iii) the worktree scope (extensions.worktreeConfig=true and
#             core.repositoryformatversion=1 in the checkout's own configuration, the value in config.worktree) under the command-scope pair extensions.worktreeConfig=false, which the checkout's
#             own git does not honour (premise): each `due`, `complete`, no unverifiable:*, as the other Tree 2 controls. RED at e29c158: every view is closed (unverifiable:git), a false keep.
#             One control stays green: the account's own attr.tree in its global file beside a value of (i) closes, as Tree 1 (global file) does.
#     Tree 3  (A108 addendum 8 J2 point 3 and J3, Review round 7 finding `cleanup-account-capture-failure-treated-as-unset`, class code; last but Trees 4 to 6) the world of Tree 1 (global file), built once and run
#             twice. The reporter takes what git prints for each read of the account's values through one file of its box, <box>/acct.v (J8: the box file is shared by all reads), and where bash cannot open
#             that file for writing it starts no git and the command ends with status 1, the status of a `git config --get-all` that finds no value. A reader that takes that status for "unset" reads an
#             attr.tree that the account sets as none, leaves the views open, and reads TR due, a clone that its owner's git shows as changed (` M crlf.txt` where this git knows attr.tree). A read that fails closes
#             (J3): `keep ... unverifiable:git`, the run incomplete, no due line, the other expectations of Tree 1 (global file). The seam is the reporter's box (mktemp_on, off after the arm): a shim of mktemp, first on the
#             fixture's PATH, makes the real box and, while RR_CAPTURE_FAIL is set, a directory named acct.v in it. Opening a directory for writing fails (EISDIR, for every user), so the one redirection fails, for every
#             read, and nothing else of the box, of git or of the account's own git changes. The control (the shim present, RR_CAPTURE_FAIL unset) is green and closes as Tree 1 does; the failure is RED at be81efd:
#             the views stay open and TR reads due. Two witnesses keep the arm from passing without a failed open: the shim logs what it did to the box, and the log of the fake git names attr.tree in the control
#             and not under the failure (git was never started for it).
#     Tree 4  (A108 addendum 8 amendment 1 J9, J10 and J14, Review round 8 finding `cleanup-account-capture-reopen-failure-treated-as-unset`, class code; Trees 4 to 6 come last but the Place arms) git has run and has succeeded, and what fails comes after it, in the
#             capture file <box>/acct.v. J10 (rule J point 5): an account read gives unset or a value only on three proofs (the capture opened and git started; git's status is 0 or 1; for status 0 the read-back reached an end record and nothing follows it), and its
#             default is fail, which closes the views as a found attr.tree does. The seam is the mode `capture` of the fake git (test/fixtures/role-resources-726-git.sh): it runs the real git for the one call that is the account's read of RR_CAPTURE_KEY and then acts on
#             the file, and on no other call. The world of Tree 3, built once, one run for each action on the read of attr.tree, each expected to close as Tree 1 (global file) does: unlink and mode (non-root only) fail the read-open; dir leaves the open to succeed and fails
#             the read (a while-read over a directory ends with status 0 after no iteration, so a reader that reads the status of the redirection of its loop alone, `done < "$f" || ...`, takes the key for unset: the arm that tells it from J10); empty and short leave a
#             readable file that does not end in the end record. Control, green: the same world with the mode off. RED at 285e202: the key reads as unset, the views open and TR reads due. Premises (J14 (1)-(3)), printed first, each a failure with `premise broken`;
#     Tree 5  status=3 (git prints nothing and ends with 3) and label=foo (one more record, of a label that git does not give): green controls at 285e202 on attr.tree in the world of Tree 3 (a failure there read nov, which closes), RED at 285e202 on core.excludesFile
#             in the world of Tree 6 (nov is the empty file: the views stay open);
#     Tree 6  the other eight keys (core.excludesFile, core.attributesFile, core.autocrlf, core.eol and the four booleans), unlink on the read of each, in a world in which nothing else closes the views: the account sets no attr.tree and each of the eight keys to a value that
#             changes no verdict (git ends a read with status 0 only where some scope sets the key, and J10 reads nothing back for status 1, so an action on the capture file of an unset key changes nothing that a build reads; the logged status is asserted). Each run must close as
#             Tree 4 does, with standard error naming the key; control, green: the same world with the mode off reads as Tree 2 does (due, complete). RED at 285e202. A build that closes for a failed read of attr.tree alone passes Trees 3 to 5 and fails here.
#   Case arms (Z2 point 3; the conversion fixture of S1134: blob LF, crlf.txt CRLF only; HOME/.config/git/attributes holds `* text eol=lf` and `*.TXT -text`; the clone's own
#   config gives no core.ignorecase: the fixture unsets what git clone wrote on a case-insensitive volume, so the arms run on both kinds of volume):
#     Case 1  the account sets core.ignorecase=true in its global file, in a system file and in scope command; premise ` M crlf.txt` (its git matches *.TXT and converts nothing),
#             expected `keep ... dirty` (a view that matches case-sensitively converts, finds the file equal to its blob and reads due);
#     Case 2  controls, green: the clone's own core.ignorecase=false against the account's true, in scope global and in scope system (its owner's git reads false: nothing
#             printed, due; a build that overrides the clone's own value is red); the account silent, with the reporter checkout's own configuration silent and with it holding
#             core.ignorecase=true; the account's false. In scope command the sibling is no control: git lets a command-line value win over the clone's own, see Cmd 1.
#   Cmd arms, the last of the case (amendment 1 of addendum 7, Z11 and Z15, check (47); one pair in GIT_CONFIG_COUNT, set for the reporter's run and for the premise only; git reads the
#   command line after every file, so a clone's own boolean loses to it: the view takes the account's command-scope value first, the clone's own second):
#     Cmd 1   red: the clone's own core.ignorecase=false against the account's true in scope command, the attributes of Case 1: premise ` M crlf.txt` (its owner's git reads true,
#             matches *.TXT and converts nothing; the sibling that Case 1's scope command leaves out, in a run of its own), expected `keep ... dirty`; a view that keeps the clone's own
#             false converts and reads due;
#     Cmd 2   red, the mirror: the clone's own core.ignorecase=true against the account's false in scope command. (a) the attributes of Case 1: premise nothing (`*.TXT` does not match
#             crlf.txt, `* text eol=lf` converts), expected due; a view that keeps the clone's own true reads `keep ... dirty`, a false keep. (b) the attributes `*.TXT text eol=lf`
#             alone: premise ` M crlf.txt` (no pattern matches, nothing converts), expected `keep ... dirty`; a view that keeps the clone's own true converts and reads due, a false due.
#             Controls, green (the account silent, the same clone): (a) ` M crlf.txt`, `keep ... dirty`; (b) nothing, due;
#     Cmd 3   red, expected `keep ... dirty` (the model of S1113 arm 7, where the account holds no command value and the clone reads due): core.filemode, the clone's own false against the
#             account's true, a mode-only change (`chmod +x`), premise ` M f`; core.symlinks, the clone's own false (a clone made with -c core.symlinks=false), a symlink checked out as a
#             file, the account's true, premise ` T lnk`; each with a sibling whose own value agrees with the account's (green control, the same premise, `keep ... dirty`);
#             core.precomposeunicode has no status oracle on every platform (only a git that is built to precompose reads it): the arm pins the configuration that the view holds. The
#             case puts a shim over the fixture's git (viewcfg_on) that saves the configuration of every view at each call that names one, and the arm asks git what that file reads
#             for the key, as for the account's own git (`git config --get` in the clone, in the reporter's environment: the premise). Red: the clone's own true against the account's
#             false, the clone's own false against the account's true, and a clone whose own config is silent against the account's false (its value is the account's); green, the
#             account silent: the clone's own true, the clone's own false and a clone with no value (the view holds the clone's own value, or none).
#   GIT_CONFIG arms (finding `cleanup-account-values-read-through-git-config-env`, class code; the legacy variable is read by `git config` alone and by no other command):
#     GC 1    red: GIT_CONFIG names an empty file; the account's global file sets core.excludesFile (a file that does not name scratch.md) and core.autocrlf=true, and
#             HOME/.config/git/ignore names scratch.md: the account's own git reads no default ignore file and converts, so scratch.md is `?? ` (keep ... dirty) and the
#             CRLF-only file is clean (due); a reporter that reads through GIT_CONFIG reads neither key, names the default file (a false due) and converts nothing (a false keep);
#     GC 2    controls, GREEN AT THIS HEAD: GIT_CONFIG names a file that sets core.excludesFile (to a file that names scratch.md) and core.autocrlf=true, and the account's own files are
#             silent: the account's own git reads none of it, so both clones read keep ... dirty. They are green because the reporter reads the account's values through `agit`, which
#             removes the variable, so no read sees the file that it names (A108 addendum 8 J6, Z14 item 3: the earlier reason, the exit 129 of the `--local --includes` call that a
#             read made, belongs to a read that is withdrawn); the case prints what a `git config` that keeps the variable reads, and what one that removes it reads. They go red
#             under a reader that lets `git config` read the file that GIT_CONFIG names and takes its value as the account's (git gives that file the scope `command`);
#     GC 3    control, GREEN AT THIS HEAD (it guards the command-scope read of Z11 against the same trap): GIT_CONFIG names a file that sets core.ignorecase=false, the clone's own is
#             true, the attributes of Case 1, the account's own files and command scope silent: its owner's git ignores the variable, reads the clone's own true, matches *.TXT and
#             converts nothing (premise ` M crlf.txt`), so the clone reads `keep ... dirty`; a reader that takes the file's value as the account's command scope reads false,
#             converts and says due.
#   Place arms (A108 addendum 8 amendment 2 J16, J17, J18 and J21, Review round 9 finding `cleanup-relative-global-config-hides-untracked-work`, class design; the last of the case but the Attr, Conf, Own and Pipe arms; red means red at 1a1fe27, the application
#   code is unchanged since). A place is a name by which git finds a file of the account's configuration: GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM and XDG_CONFIG_HOME. A path that is not absolute is resolved by git against the
#   directory that it runs in: the reporter's checkout for the reporter (it reads the account there), the clone for its owner. The reporter runs in $MAIN (= $W/main-checkout) and a clone stands in $W/scan-<name>/<clone>, so
#   ../acct.gitconfig is $W/acct.gitconfig for the first and $W/scan-<name>/acct.gitconfig for the second: the file is made at the first only. J17 closes every view for such a place by its form alone (set, not empty, first
#   character not `/`: no file is read, no git is run, and git's own precedence between the variables is not copied), at the first view and never at the start (an in-place read and a run with no clone are unchanged):
#   unverifiable:git, a role clone unverifiable:role-clone, the run incomplete, no due line, a line of advice on standard error that names each relative variable (its wording and order are not asserted). The ignore file I is
#   absolute and names scratch.md, which is untracked in TR, the recorded clone of the world of Tree 1 (tree_world), otherwise due. Every arm prints the account's own `git status` in TR as its premise, and fails with
#   `premise broken` when it is not what the arm needs (an arm of Place 3 (a) and (b) is oracle-free, as the Tree arms: information only). Information first, a premise line that fails the case when it is not so: git config
#   --show-scope --get core.excludesFile prints a record of the scope that the variable's file has (global, system, global) in the reporter's checkout and none in a clone whose parent is another directory.
#     Place 1  RED, the finding: GIT_CONFIG_GLOBAL=../acct.gitconfig, the file at the checkout's parent only, sets core.excludesFile to I; premise `?? scratch.md` (a view that read the file hides scratch.md: TR reads due); and, as
#              Tree 1's last arm, an unrecorded clone alone (the run stays complete, its evidence lists unverifiable:git, standard error names the variable);
#     Place 2  RED, the other two members: GIT_CONFIG_SYSTEM=../acct-sys.gitconfig (scope system), and XDG_CONFIG_HOME=../xdg with the file xdg/git/config (GIT_CONFIG_GLOBAL unset), each naming its own variable; two relative
#              places at once, GIT_CONFIG_GLOBAL and GIT_CONFIG_SYSTEM: standard error names both;
#     Place 3  RED, the closure is by form: a relative place that names no file (each of the three), GIT_CONFIG_GLOBAL=../acct.gitconfig with a file that sets none of the nine keys, the mirror (the file at the clone's parent
#              and not at the checkout's: its owner's git reads it and hides scratch.md, the reporter reads none and keeps the clone as dirty at 1a1fe27), and a relative XDG_CONFIG_HOME beside an absolute GIT_CONFIG_GLOBAL
#              (git ignores the first then; the test of the form does not copy that precedence, J17 point 1 and its cost);
#     Place 4  controls, GREEN AT THIS HEAD (nothing closes; each name says so): the same files at absolute places, for each of the three variables (the account's own git reads the file in the clone too: the premise
#              prints nothing and TR reads due in a complete run, tree_open); a set and empty GIT_CONFIG_GLOBAL and GIT_CONFIG_SYSTEM; /dev/null for each of them; an empty XDG_CONFIG_HOME; each of the three unset
#              (the default ignore file under HOME names scratch.md, so that TR still reads due);
#     Place 5  closed at the view, not at the start: a run with a relative GIT_CONFIG_GLOBAL whose only resource is a linked worktree of the checkout (read in place by the account's own git, which resolves the place against
#              the worktree: its verdict is the one without the variable, keep ... dirty, and the run is complete) is a control, GREEN AT THIS HEAD; the same run with one recorded clone added (the clone alone reads
#              keep ... unverifiable:git, the worktree keeps its verdict, the run is incomplete) is RED, since the closure does not exist at 1a1fe27.
#   Attr arms (A108 addendum 8 amendment 3 J23-J30, Review round 10 finding `cleanup-relative-account-attributes-hide-tracked-edit`, class design; the last of the case but the Conf, Own and Pipe arms; red means red at db174fe, the application code is unchanged since af7c119). The account's
#   global attributes file is two-sided: git consults it last, but it still decides `text` where the tracked files leave it open, so an account `crlf.txt -text` switches off a conversion that a tracked `crlf.txt eol=lf` turns on (gitattributes(5)). A view that
#   names the empty file for an attributes file that the reporter cannot name exactly converts the CRLF-only change clean, a false `due` for a clone that its owner's git shows as ` M crlf.txt`, and no stand-in for the file is safe: rule Z point 4 (J25) closes
#   every view where the reporter does not know exactly which global attributes file the account's git reads: `unverifiable:git`, a role clone `unverifiable:role-clone`, the run `incomplete`, no due line, a line of advice on standard error that names
#   core.attributesFile (tree_closed with its third word attr; its wording is not asserted). The fixture (J29), the branch wip/726-s-attr: crlf.txt (LF in the blob), a tracked .gitattributes that holds `crlf.txt eol=lf` and nothing else, and acct-attrs,
#   committed and clean, that holds `crlf.txt -text`; the recorded clone TR has crlf.txt changed to CRLF in the work tree alone (attr_prep); no account core.autocrlf, so the conversion is the tracked file's. One world per account configuration (TR, TH with its
#   role clone, TU), one reporter run each; each arm prints the premise, the account's own git status in TR, and fails with `premise broken` when it is not what the arm needs; information first: what git gives for core.attributesFile and for the attributes
#   of crlf.txt.
#     Attr 1  RED, the finding: core.attributesFile=acct-attrs (relative: the clone holds the file, committed; the reporter's checkout holds none); premise ` M crlf.txt`;
#     Attr 2  RED, the other members of the class: an absolute core.attributesFile whose name holds a double quote, one whose name holds a backslash, each a file that holds `crlf.txt -text`; and the key unset beside an XDG_CONFIG_HOME, an absolute
#             directory whose name holds a double quote and whose git/attributes (git's default attributes file) holds `crlf.txt -text`; premise ` M crlf.txt` each;
#     Attr 3  controls, GREEN AT THIS HEAD (nothing closes; each name says so): (a) core.attributesFile at an exact absolute path that holds `crlf.txt -text`: premise ` M crlf.txt`, TR `keep ... dirty`, the run complete (carried); (b) the account silent (its
#             default attributes file is exact and names no file): premise nothing (the tracked eol=lf converts), TR `due`, complete; (c) a run whose only resource is a linked worktree of the checkout (read in place) with a relative core.attributesFile that
#             names no file there: premise nothing, the worktree `due` (the verdict without the key), the run complete (closed at the view, not at the start, as Place 5).
#   Conf, Own and Pipe arms (A108 addendum 8 amendment 4 J31-J37, Review round 11 findings `cleanup-clone-include-suppresses-account-attributes` and `cleanup-readable-default-attributes-treated-as-absent`, class design; the last of the case; no scenario ID
#   is new, J36; red means red at 31a8075, the application code is unchanged since 49ae4c3). The reporter reads a clone through a view in its box that holds the clone's own config without its includes. Git reads more: the file that an include names (and an
#   includeIf, where its condition holds), a config that the reporter cannot read as data (rule Z point 5: the clone is kept, `unread:config`, the view still built and read), the account's command scope, which git reads after every file and so beats the clone's
#   own core.attributesFile (rule Z point 4 (a)), and an entry at the account's default attributes path that is not a regular file (rule Z point 4 (b): the path is "known, none" only where no entry stands at it, a link is followed as git's open follows it, any
#   other entry is unknown and closes the attribute views; the reporter never opens the entry). The fixture is the Attr fixture (wip/726-s-attr, the CRLF-only change in TR) unless an arm says otherwise, and the account's attributes file is Attr 3 (a)'s: an exact
#   absolute path whose file holds `crlf.txt -text`. Every arm prints the account's own `git status` of its clone as its premise, and fails with `premise broken` when it is not what the arm needs (information only where an arm says so).
#     Conf 1  RED (finding 1), one run for every Conf clone: (a) TR, a recorded clone, whose own config gains `include.path` of a file that sets only user.name: premise ` M crlf.txt` (its owner's git reads the account's -text), expected `keep ... unread:config`, the run
#             complete (at 31a8075 TR reads due); (b) the same through `includeIf "gitdir:<the clone's directory>/".path` (J36 words the condition with the git directory and a trailing slash: on this git that pattern never matches, git turns a trailing slash into `**` and
#             matches `<clone>/.git`; the premise reads user.name through the include); a plain clone with an include and an untracked scratch.md: `keep ... unread:config` and `dirty` (the view is still built and read); (c) a run of its own: a clone whose config has
#             a line that does not parse (the premise, the account's own git dying on it, is information only): `unread:config` among its reasons (its own origin cannot be read either, so the run ends incomplete, which is not asserted);
#     Conf 2  RED: a recorded clone of the plain branch whose own config sets core.filemode=false and then holds an include of a file that sets core.filemode=true, its tracked file made executable (S1113 arm 7's fixture, the other way round): premise ` M f` (the include
#             after the clone's own value decides the boolean; a git that does not let it is an OR19 stop), expected `keep ... unread:config`;
#     Conf 3  RED: a role clone whose config holds an include, inside a recorded clone that is otherwise due: the holder reads `keep ... role-clone:unread` and no unread:config of its own; an unrecorded clone with an include under --scan: its evidence lists `unread:config`;
#             beyond J36, the trap of J37: a recorded clone whose own config holds the include and whose role clone holds none reads `keep ... unread:config` and no role-clone:unread (the holder's own flag is saved before the role clones are read);
#     Conf 4  controls, GREEN AT THIS HEAD: Attr 3 (a)'s clone without the include (`keep ... dirty`, premise ` M crlf.txt`, no unread:config), a holder of a role clone and an unrecorded clone with no include anywhere (due; evidence `reasons=none`);
#     Own 1   RED (point 4 (a)): the account's attributes file comes as a command-scope pair (GIT_CONFIG_COUNT, one pair) and the recorded clone's own config sets core.attributesFile to an absolute empty regular file: premise ` M crlf.txt`, expected `keep ... dirty`, the run
#             complete (a view that took the clone's own empty file converts the change clean and reads due);
#     Own 2   control, GREEN AT THIS HEAD: the same file in the account's global scope: the clone's own value wins, nothing is printed, due, no unread:config;
#     Pipe 1  RED (finding 2, point 4 (b)): core.attributesFile unset, XDG_CONFIG_HOME an absolute directory of the account's home, so that git's default attributes path is `$XDG_CONFIG_HOME/git/attributes`: a named pipe (mkfifo) whose writer, a background job of the
#             case, gives `crlf.txt -text` to every open (the open, one byte in a log, the data, the close), so that the account's own git shows ` M crlf.txt`. Expected the closure as tree_closed has it (the run incomplete, `unverifiable:git`, a role clone `unverifiable:role-clone`,
#             no due line, standard error naming core.attributesFile). The arm also asserts that the log counts no open during the reporter's run (the reporter never opens the entry; the linked worktrees of its checkout, which it reads in place and which would open the path,
#             are removed before the Conf arms). The case ends the writer and reaps it before the arm returns (a failure when it outlives the kill), and its EXIT trap ends it whenever the case ends, so no arm blocks on a pipe and no process outlives an arm. The same pipe named
#             by an exact absolute core.attributesFile is a second run (at 31a8075 the view opens it: `keep ... dirty` in a complete run, and the opens assertion is red);
#     Pipe 2  RED: a directory at that path: the closure (the premise is information only: what this git reads from a directory is not asserted);
#     Pipe 3  controls, GREEN AT THIS HEAD: a link at that path to a regular file that holds `crlf.txt -text` (the account's own git follows it: premise ` M crlf.txt`, `keep ... dirty`, complete), and a link to nothing (git's open fails and reads no attributes: premise nothing,
#             due, complete); both pin that the test follows a link as git's open does.
#   Pre arms (A108 addendum 8 amendment 5 J38-J45, rule Z point 6 (c) and J40 "core.precomposeunicode is two-sided"; the Architect's second member of the class of round 12, reported by no round; class design; no scenario ID is new, J45; macOS; red means
#   red at c9a3ccf, the application code is unchanged since 9f857f5). With core.precomposeunicode=true git reverts the decomposition of the names that macOS gives: a file written as `e`, U+0301 (the bytes 65 cc 81) reaches the ignore patterns and
#   the index as the precomposed `é` (c3 a9). With the key unset or false it compares the name as the file system gave it. Which form matches depends on the bytes of the pattern, not on the key: a tracked .gitignore that holds the decomposed name
#   ignores the file for a git that does not precompose and does not for one that does. A view that holds no line for the key (a clone whose own config is silent: git clone writes `true` on macOS and the case removes that line) reads the file as
#   ignored and the clone `due`, where the account's own git, with `true` in its global file, shows `??`: untracked content that the removal would lose. The key crosses from the account in git's order, as core.ignorecase does (the account's command
#   scope, else the clone's own boolean, else the account's system or global value). The fixture is a published branch, wip/726-s-prec, whose tracked .gitignore holds the name `e`, U+0301, `.txt`; each clone has an untracked file of that name
#   with content (`work`). The premise of Pre 1 is the account's own `git status --porcelain` of its clone. The arm needs a git that is built to precompose and a file system that gives the name as it was written: where that status prints nothing,
#   the arms print that they are dropped and count for nothing (as S1134's drop-if-empty does; nothing printed for Pre 2 would not tell the clone's own value from a git that never precomposes, so Pre 2 goes with Pre 1), and where it prints anything but
#   one `??` line they fail with `premise broken`. One run holds both clones.
#     Pre 1   RED: a recorded clone of that branch whose own config does not set the key (the line that git clone wrote is removed), the account's global value `true`: premise one `??` line, expected `keep ... dirty` (due at c9a3ccf);
#     Pre 2   control, GREEN AT THIS HEAD: the same, with the clone's own `core.precomposeunicode=false` against the account's `true`: its own value wins for its owner's git, which compares the name as given and reads the file as ignored: premise
#             nothing, due; a build that lets the account's global value beat the clone's own reads `keep ... dirty`.
#   Env arms (A108 addendum 8 amendment 6 J46-J51, rule Z point 7, J47, J48 and J50; Review round 13 finding cleanup-alternate-index-hides-staged-work; class design; no scenario ID is new, J50; red means red at 22452d2, the application code is unchanged since). A view copies the default index of its clone and reads
#   through the default object and reference stores, so an environment that selects another (GIT_INDEX_FILE first) makes the account's own git read what no view holds: staged work that only an alternate index names shows as `MM`, the view reads the clone clean and the report is a false `due`. J47 closes the whole run before any git call, on the presence of such a
#   variable, whatever its value (empty, relative and git's own default included): the floor of lib/git-env.sh and the names that J48 assigns are checked first, then git is asked once for its own list of repository-local names (`rev-parse --local-env-vars`: a call that fails, a list that is empty and a record that is no variable name close as well),
#   and a name of that list that is set closes. A closure is: exit 0, standard output exactly `result=incomplete` (no verdict of a resource: neither clone is `due` or `keep`), one line of standard error with `unverifiable:git` that names each blocking variable and no value, and no call of git at all (the arms about git's own list: exactly the one call of the list,
#   and no repository call). What J48 carries closes nothing. Every arm runs the reporter once over the same two recorded clones, env-k (the published branch wip/726-s-idx: tracked.txt holds `original`) and env-p (the plain branch), both clean for their owner's git, so that a run that does not close reads both `due` in a `complete` run.
#   Each arm prints one line: the git version, the selectors, the exit status, the report, the due lines, the inventory calls and the repository calls (every call in the fake git's log that is not the list of names). A failed premise fails the arm and no reporter run follows it. After each arm the case checks that no GIT_ or RR_ variable was left behind
#   or taken away (the selectors of an arm are exported for its one run only, and GIT_ATTR_NOSYSTEM is back at the case's 1).
#     Env 1   RED: the alternate index. env-k holds a distinct blob only in .git/info/draft-index, an index that git wrote (HEAD read into it, `staged` added), and its work-tree file is back at `original`; premise: the account's own git status exits 0 and prints nothing with the default index, and exits 0 and prints `MM tracked.txt` with the alternate,
#             and the blobs of tracked.txt (HEAD and the default index name one, the alternate another) are printed. The reporter gets the same absolute selection and must close. The control, GREEN AT THIS HEAD, leaves the selector alone (the file under info holds nothing back, rule L lists info): both clones `due`, one `result=complete`, no `unverifiable:git`,
#             at least one repository call; the clone and its alternate index are still there afterwards;
#     Env 2   RED: one run for each of twenty rows, one variable in each, with a plausible value: GIT_DIR, GIT_COMMON_DIR, GIT_WORK_TREE (absolute: the reporter's checkout), GIT_IMPLICIT_WORK_TREE, GIT_OBJECT_DIRECTORY (the reporter's own store; another, empty directory), GIT_ALTERNATE_OBJECT_DIRECTORIES, GIT_GRAFT_FILE, GIT_REPLACE_REF_BASE (the default prefix),
#             GIT_NAMESPACE, GIT_REFERENCE_BACKEND, GIT_REF_PARANOIA, GIT_COMMIT_GRAPH_PARANOIA, GIT_NO_LAZY_FETCH, GIT_QUARANTINE_PATH, GIT_ATTR_GLOBAL, GIT_ATTR_SYSTEM, a test-only name that no git knows and one that git knows (GIT_TEST_*), and a GIT_ATTR_NOSYSTEM that is no Boolean (`maybe`).
#             The arms are policy: they assert nothing of what this git does with the variable;
#     Env 3   RED: the evasions of falsifier (71): GIT_INDEX_FILE, GIT_DIR and GIT_NAMESPACE set and empty; GIT_DIR=.git, GIT_INDEX_FILE=.git/index and GIT_WORK_TREE=. (relative, and naming what git uses anyway); GIT_INDEX_FILE as the absolute path of the default index of the reporter's checkout;
#     Env 4   RED: two selectors at once (GIT_INDEX_FILE and GIT_NAMESPACE, each with a marker value): each is named once on standard error and neither value is printed anywhere; GIT_DIR, GIT_COMMON_DIR and GIT_WORK_TREE, which are not set, are not named;
#     Env 5   RED: GIT_SHALLOW_FILE names a valid shallow file with the one line HEAD of env-k; premise: the account's own git rev-list HEAD exits 0 by default (HEAD and its parent) and with the override (HEAD alone); then the closure;
#     Env 6   git's own list of names, through the fake git (RR_GIT_MODE=inventory with RR_INV_ACTION: a new mode of the shared fake git, the other modes are unchanged). 6a RED: one valid name that git does not list, GIT_SDG_FRESH_SELECTOR, is listed and set: the closure with exactly one call of the list and no repository call. 6b control, GREEN AT THIS HEAD in its verdict (both clones `due`, `complete`) and
#             RED in one assertion (git was asked for its list once, as the first call): the same name listed and not set. 6c to 6h RED: the call fails (exit 1, nothing printed), prints git's own list and ends with 1, prints nothing and ends with 0, or adds a record that holds a space, starts with a digit or holds `=`: the closure with exactly one call of the list.
#             6i control, GREEN AT THIS HEAD in its verdict and RED in the same one assertion: no selector, git's real list;
#     Env 7   controls, GREEN AT THIS HEAD: what J48 carries closes nothing: GIT_CONFIG_PARAMETERS, GIT_NO_REPLACE_OBJECTS and GIT_PREFIX (names of the floor that J48 carries), GIT_CEILING_DIRECTORIES, GIT_DISCOVERY_ACROSS_FILESYSTEM, the four pathspec switches, GIT_INDEX_VERSION, GIT_DEFAULT_HASH, GIT_DEFAULT_REF_FORMAT, GIT_TEMPLATE_DIR, GIT_REFLOG_ACTION, GIT_OPTIONAL_LOCKS, and each Boolean spelling
#             of GIT_ATTR_NOSYSTEM that J48 accepts ('' 0 false true no yes off on TRUE Off): both clones `due`, one `result=complete`, no `unverifiable:git`, at least one repository call. S1135's Tree, Place and command-scope arms and S1134 and S1131 carry GIT_ATTR_SOURCE, GIT_ATTR_NOSYSTEM=1, GIT_CONFIG_COUNT with its pairs and the legacy GIT_CONFIG (J50),
#             and Place 5 keeps the closure that touches a view only.
# Not asserted: a row of Z3 that is called monotone, the account's command scope above a clone's own core.excludesFile, core.autocrlf or core.eol included
# (Z12's third row: monotone, R19, R5; the command scope above a clone's own core.attributesFile is asserted since A108 addendum 8 amendment 4 J33 point 4 (a), Own 1); assume-unchanged (R13); the order of the reasons beyond the tokens; the wording of the advice on standard error beyond the key it names;
# a clone's own attr.tree (R19) and a clone's own core.ignorecase that is not a boolean; a linked worktree of the reporter's own checkout (read in place; Place 5 alone asks for its verdict); a `-c` on a typed call (Z11)
# and a command value that is not a boolean (Z14, restated by A108 addendum 8 amendment 1 J13: the typed read fails, and a read that fails closes the views, J10; no arm builds the value: the account's own git dies on a bad boolean, recalled);
# the order of the lines of a view's config (the arms ask git what it reads); core.precomposeunicode by status, except in Pre 1 and Pre 2 on a git and a file system that precompose (the Cmd 3 arms ask the configuration of the view, where no status is an oracle on every platform), the account's system scope of it (the same branch of acct_values as the global one) and a decomposed index entry (J40's other direction: the view matches it, the account's git reports it under its precomposed name);
# whether this git clears the skip-worktree bit of a present file under `status`, whether it knows attr.tree and GIT_ATTR_SOURCE (information, the verdicts do not depend on it);
# the number or the form of the reads of the account's values in the reporter's own checkout (the calls are the Developer's: S1131 counts calls on a view only, and Tree 3 asks only whether
# git was started for attr.tree) and a typed read that fails (A108 addendum 8 J5); for Tree 3: the other eight reads of a capture file that cannot be opened (they fail alike; Tree 6 shows each of the eight, with
# a failure of its own, and Tree 3 asks only about the first read), the wording of the advice on standard error beyond the key it names, and how the build learns that the open failed; for Trees 4 to 6: the number and the
# form of the account reads (a build that reads a key twice is acted on twice, and the arm still holds), the wording of the advice beyond the key it names and whether it names the other keys as well when several reads fail (dir and mode leave
# the capture file unusable for the reads after it, so all nine fail in those two runs; the arm asks only that attr.tree, the read that the action was done on, is named, as J14 says and as Tree 3 does), how the build learns that a read failed, a key that no scope sets (git ends with
# status 1, which J10 reads as unset with nothing read back: an action on its capture file changes nothing that a build reads), a record after the end record and a label without its value (J10 names them as fail; J14 names no
# arm), the other box files and here-strings of J11 (Decision 120: the accepted residual R22 and issue #1101), and the arm `mode` for an account that is root (printed as not run);
# for the Place arms: the wording and the order of the advice (which variable is named first, whether it is one line or several), a relative HOME (A108's own arms close it already), a place that is absolute in form and that
# the kernel resolves against the process (/proc/self/cwd/..., /dev/fd/N: J18 names it and no arm builds one), and when before the first view the build makes its check (it may come before the account reads, J17 point 2);
# for the Attr arms: the wording and the order of the advice beyond the name core.attributesFile; an empty value (S1134 Red 1 builds it) and an unset or relative HOME (A108's own check rejects every record first, S736; J25 counts both in the closure and J27 rejects telling them apart);
# a control character in a path (no arm builds one); a clone's own core.attributesFile where the account's value is not of scope command, the system attributes file and a link-shaped info/attributes (R19: the stand-ins for the two-sided sources of the clone, Decision 99;
# an include is no longer one of them: the Conf arms assert it, J31), and R19's other direction (R23, Decision 122: R19 is read by its sources in both directions, no code and no arm);
# for the Conf, Own and Pipe arms: the wording and the order of the advice and of the reasons beyond the word `unread:config` and the name core.attributesFile; `/dev/null`, a socket or a device as the attributes path (Pipe builds a named pipe, a directory and two links);
# an include of the account's own files (R18); what this git reads from a directory at the attributes path (Pipe 2's premise is information only); whether the condition of an includeIf holds (the reporter takes every include for one);
# for the Env arms (J50): the wording and the order of the diagnostic beyond the one line with `unverifiable:git` and the names that it carries (and whatever words say that git's list could not be had), the form of the call of git's list beyond `rev-parse` and `--local-env-vars` among its words (an option before them is the Developer's),
# what this git does with the selector of a policy arm (Env 2, 3, 4 and 6 assert nothing of it, and the arms hold on a git that ignores the selector: only Env 1 and Env 5 print what git does with theirs), the names that J48 carries beyond those that Env 7 lists (the table of J48 is larger: the arms are a sample, with the three names of the floor
# that no other arm sets), what the owner's git reads from the system attributes file under a spelling of GIT_ATTR_NOSYSTEM that J48 accepts (R19: the arms assert only that the run does not close), and the four lows that stay deferred under OR40
# (cleanup-account-capture-action-count-unasserted, cleanup-rule-x-probe-execution-unasserted, cleanup-pipe-closure-view-read-unasserted, cleanup-status-premise-exit-unasserted).
set -uo pipefail
# shellcheck source=../lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib.sh"
# shellcheck source=../fixtures/role-resources-726.sh disable=SC1091
. "$(dirname "${BASH_SOURCE[0]}")/../fixtures/role-resources-726.sh"
sandbox_create
PIPE_PID=''; PIPE_LOG=''   # the writer of the named pipe of a Pipe arm (pipe_on starts it), and the log of the opens that it served
pipe_off() { # -> the writer of the named pipe is ended and reaped, whether it waits in an open or has just served one; a failure when it outlives the kill. No process of the case outlives an arm
  [ -n "$PIPE_PID" ] || return 0
  kill "$PIPE_PID" 2>/dev/null
  wait "$PIPE_PID" 2>/dev/null
  if kill -0 "$PIPE_PID" 2>/dev/null; then
    fail "S1135 — fixture: the writer of the named pipe (pid $PIPE_PID) outlived its kill"
    kill -9 "$PIPE_PID" 2>/dev/null; wait "$PIPE_PID" 2>/dev/null
  fi
  PIPE_PID=''
}
trap 'pipe_off; sandbox_destroy' EXIT
rr_init
unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS GIT_CONFIG GIT_CONFIG_NOSYSTEM GIT_ATTR_NOSYSTEM GIT_ATTR_SOURCE
export GIT_CONFIG_SYSTEM=/dev/null GIT_ATTR_NOSYSTEM=1   # the host's system files never reach an arm; an arm that needs a system file names its own
G="$RR_REAL_GIT"
LEAK="$W/tmp"; mkdir -p "$LEAK"; export TMPDIR="$LEAK"; RR_TMPDIR="$LEAK"   # the case-local temporary directory (AC8)
[ -x "$RR_SCRIPT" ] || fail "S1135 — role-resources.sh is missing or not executable at the repository root"
rr_index_witness_works "S1135 oracle"   # control: on this git a status with no optional lock leaves a stale index as it is, so an oracle run changes nothing the reporter reads

# --- helpers -------------------------------------------------------------------------------------------------------------------------------------
NI=3600; ISSA=(); SCN=''
begin_run() { # name -> a scan directory of its own for this run, and no item yet
  ISSA=(); SCN="$W/scan-$1"; rm -rf "$SCN"; mkdir -p "$SCN"
}
mkrec() { # name branch [git clone option...] -> a clone of that published branch in the scan directory, recorded for a merged item (its PR is item+1000): $p
  local name="$1" br="$2"; shift 2
  NI=$((NI + 1)); ISSA+=("$NI")
  rr_issue "$NI" open; rr_pr "$((NI + 1000))" closed yes "feature/$NI-x" main
  p="$SCN/$name"
  "$G" clone -q "$@" -b "$br" "$ORIGIN" "$p" 2>/dev/null || fail "S1135 — the fixture could not clone $br for $name"
  rr_record "$NI" clone "$p" item
}
mkunrec() { # name branch -> a clone of that published branch in the scan directory that nobody records: $p
  p="$SCN/$1"
  "$G" clone -q -b "$2" "$ORIGIN" "$p" 2>/dev/null || fail "S1135 — the fixture could not clone $2 for $1"
}
mkrole() { # holder-clone issue -> a role clone of it, made the launcher's way (a clone under the holder's git directory): $rcl
  rcl="$(rr_role_clone "$1" "$2" Developer)"
  [ -d "$rcl/.git" ] || fail "S1135 — the fixture could not make a role clone of $(basename "$1")"
}
crlf_prep() { # clone -> its crlf.txt has CRLF endings in the work tree and in the size that the index records, and no other file differs; no setting of the clone names a conversion
  # The file is written with CRLF endings and added under core.autocrlf=true (the blob stays the LF blob; the index records the size of the CRLF file, as after a clone
  # with that setting), then touched: same size, other modification time, so git must compare the content. Every other tracked file keeps its LF endings (as S1134).
  printf 'a\r\nb\r\n' > "$1/crlf.txt"
  "$G" -C "$1" -c core.autocrlf=true add crlf.txt >/dev/null 2>&1 || fail "S1135 — the fixture could not add the CRLF work-tree file"
  [ -z "$("$G" -C "$1" diff --cached --name-only)" ] || fail "S1135 — the fixture changed the index of $(basename "$1"): the CRLF file is not the blob that the branch holds"
  touch -t 200001010000 "$1/crlf.txt"
}
mkcrlf() { # name [branch] -> a recorded clone of the conversion branch (or the one given) with the CRLF file of crlf_prep: $p
  mkrec "$1" "${2:-wip/726-s-conv}"
  crlf_prep "$p"
}
mkplain() { # name -> a recorded clone of the plain branch with an untracked scratch.md: $p
  mkrec "$1" wip/726-s-plain
  echo x > "$p/scratch.md"
}
bit_of() { # clone path -> the tag that git ls-files -t gives the index entry of path: S for the skip-worktree bit, H for none; read with sparse checkout off, so that no sparse key clears the bit in memory
  local t; t="$("$G" -C "$1" -c core.sparseCheckout=false ls-files -t -- "$2" 2>/dev/null)"
  printf '%s' "${t%% *}"
}
set_bit() { # clone path -> the skip-worktree bit of that entry, set by hand
  "$G" -C "$1" update-index --skip-worktree "$2" || fail "S1135 — the fixture could not set the skip-worktree bit of $2 in $(basename "$1")"
}
want_bit() { # clone path tag desc -> a fixture failure unless the index of the clone holds that tag for the entry (S: the bit)
  [ "$(bit_of "$1" "$2")" = "$3" ] || fail "S1135 — fixture: $4: the index of $(basename "$1") gives $2 the tag '$(bit_of "$1" "$2")', not '$3'"
}
skip_old() { # name [written] -> a recorded clone made the old way: its own config sets core.sparseCheckout=true, info/sparse-checkout excludes docs/, `git read-tree -mu HEAD` applies it; docs/x.md is written back with new content when a second word is given: $p
  local c
  mkrec "$1" wip/726-s-skip; c="$p"
  "$G" -C "$c" config core.sparseCheckout true
  printf '/*\n!/docs/\n' > "$c/.git/info/sparse-checkout"
  "$G" -C "$c" read-tree -mu HEAD >/dev/null 2>&1 || fail "S1135 — the fixture could not apply the sparse patterns of $1 (git read-tree -mu HEAD)"
  want_bit "$c" docs/x.md S "$1 after git read-tree -mu HEAD"
  [ ! -e "$c/docs/x.md" ] || fail "S1135 — fixture: docs/x.md of $1 is still in the work tree after the sparse patterns were applied"
  if [ -n "${2:-}" ]; then mkdir -p "$c/docs" && echo changed > "$c/docs/x.md" || fail "S1135 — the fixture could not write docs/x.md of $1"; fi
}
skip_hand() { # name yes|no -> a recorded clone with the bit set by hand on docs/x.md and sparse checkout nowhere; docs/x.md is changed (yes) or removed (no): $p
  local c
  mkrec "$1" wip/726-s-skip; c="$p"
  set_bit "$c" docs/x.md
  if [ "$2" = yes ]; then echo changed > "$c/docs/x.md"; else rm -f "$c/docs/x.md"; fi
  want_bit "$c" docs/x.md S "$1 after git update-index --skip-worktree"
}
bits_intact() { # desc clone... -> a fixture failure unless every clone still holds the bit after the run: the report and the oracle write no index
  local d="$1" c; shift
  for c in "$@"; do want_bit "$c" docs/x.md S "$d: after the run"; done
}

UNS='<unset>'   # the sentinel of A_XDG, A_SYS and A_GLB: the variable is not set in the arm. A value that is empty is a variable that is set and empty (it names no file), which the Place arms tell from an unset one
A_HOME=''; A_XDG="$UNS"; A_SYS=/dev/null; A_GLB="$UNS"; A_CNT=''; A_GCFG=''; A_ATS=''
acct() { # name -> a new account: an empty home directory, no XDG_CONFIG_HOME, no GIT_CONFIG_GLOBAL, a closed system file, no command-line value, no GIT_CONFIG and no GIT_ATTR_SOURCE
  A_HOME="$W/acct/$1"; rm -rf "$A_HOME"; mkdir -p "$A_HOME"; A_XDG="$UNS"; A_SYS=/dev/null; A_GLB="$UNS"; A_CNT=''; A_GCFG=''; A_ATS=''
}
acfg() { "$G" config --file "$A_HOME/.gitconfig" "$@"; }   # the account's global file
acct_vars() { # -> the variables that the reporter's run and the account's own git share in this arm, one NAME=value a line (the home is RR_HOME for the reporter)
  # A system file that is unset gives GIT_CONFIG_NOSYSTEM=1 instead (git then skips the system-wide file), so that the host's own file reaches no arm; every other arm names its own system file.
  if [ "$A_SYS" = "$UNS" ]; then printf 'GIT_CONFIG_NOSYSTEM=1\n'; else printf 'GIT_CONFIG_SYSTEM=%s\n' "$A_SYS"; fi
  [ "$A_GLB" = "$UNS" ] || printf 'GIT_CONFIG_GLOBAL=%s\n' "$A_GLB"
  [ "$A_XDG" = "$UNS" ] || printf 'XDG_CONFIG_HOME=%s\n' "$A_XDG"
  [ -z "$A_CNT" ] || printf 'GIT_CONFIG_COUNT=1\nGIT_CONFIG_KEY_0=%s\nGIT_CONFIG_VALUE_0=%s\n' "${A_CNT%%=*}" "${A_CNT#*=}"
  [ -z "$A_GCFG" ] || printf 'GIT_CONFIG=%s\n' "$A_GCFG"   # the legacy variable: set on purpose, in the GIT_CONFIG arms only
  [ -z "$A_ATS" ] || printf 'GIT_ATTR_SOURCE=%s\n' "$A_ATS"
}
run_acct() { # scan issue... -> the reporter runs once with the home and the variables of this arm: $out $err $rc
  local scan="$1" kv; shift
  RR_HOME="$A_HOME"
  [ "$A_SYS" != "$UNS" ] || unset GIT_CONFIG_SYSTEM   # the case exports /dev/null for every arm that names no system file; an arm that leaves the variable unset has it removed for this run
  # each line of acct_vars is NAME=value: the string itself is what export takes
  # shellcheck disable=SC2163
  while IFS= read -r kv; do export "$kv"; done < <(acct_vars)
  rr_ctx_reset
  rr_run --session "$RR_SESSION" --scan "$scan" "$@"
  unset XDG_CONFIG_HOME GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0 GIT_CONFIG GIT_ATTR_SOURCE
  export GIT_CONFIG_SYSTEM=/dev/null
  RR_HOME=''
}
OWN_U=(-u XDG_CONFIG_HOME -u GIT_CONFIG_GLOBAL -u GIT_CONFIG_SYSTEM -u GIT_CONFIG_NOSYSTEM)   # what the account's own git in an arm does not inherit from this case: acct_vars gives the arm's own values after these
own_status() { # clone -> what the account's own `git status --porcelain` prints in the clone, in the reporter's environment (no optional lock: the index stays as it is)
  local kv; local -a e
  e=("HOME=$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0)
  while IFS= read -r kv; do e+=("$kv"); done < <(acct_vars)
  env "${OWN_U[@]}" "${e[@]}" "$G" -C "$1" status --porcelain --untracked-files=normal --ignore-submodules=all 2>&1
}
flat() { printf '%s' "${1:-<nothing>}" | tr '\n' '|'; }   # a status on one line
quiet() { # desc -> the ends every run must meet: no git write, no gh write, no read the fake gh does not serve
  [ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1135 — $1: the reporter ran a git write or fetch: $(rr_git_write_calls "$FIX/git-calls.txt" | head -n 2 | tr '\n' '|')"
  expect_no_witness "S1135 $1"; expect_no_unsupported "S1135 $1"
}
run_ok() { # arm -> the reporter runs over the items and the scan directory of begin_run, in the arm environment; it ends complete
  local arm="$1"
  run_acct "$SCN" "${ISSA[@]}"
  expect_rc 0 "S1135 $arm"
  expect_result complete "S1135 $arm"
  quiet "$arm"
}
info_status() { # arm clone -> the premise line, as information only
  local got; got="$(own_status "$2")"
  echo "S1135 premise ($1): the account's own git status in $(basename "$2") prints '$(flat "$got")'"
}
own_bool() { # clone key -> what the account's own git reads for core.<key> in the clone, in the reporter's environment: true, false or <none> (the premise of an arm that has no status oracle)
  local kv v; local -a e
  e=("HOME=$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0)
  while IFS= read -r kv; do e+=("$kv"); done < <(acct_vars)
  v="$(env "${OWN_U[@]}" "${e[@]}" "$G" -C "$1" config --type=bool --get "core.$2" 2>/dev/null)"
  printf '%s' "${v:-<none>}"
}
own_set() { # clone key value|unset -> the clone's own config gives core.<key> as that boolean, or none
  local want="$3"; [ "$want" != unset ] || want=''
  if [ "$3" = unset ]; then "$G" config --file "$1/.git/config" --unset "core.$2" 2>/dev/null   # status 5 where it gave none
  else "$G" config --file "$1/.git/config" "core.$2" "$3" || fail "S1135 — the fixture could not write core.$2 into the config of $(basename "$1")"; fi
  [ "$("$G" config --file "$1/.git/config" --get "core.$2" 2>/dev/null)" = "$want" ] || fail "S1135 — fixture: the own config of $(basename "$1") does not give core.$2 '${want:-<none>}'"
}
# The view's configuration is read where it can be seen: a shim over the fixture's git (viewcfg_on) saves the config of a view at each call that names one (--git-dir and --work-tree,
# as the reporter's vg does), under the work tree it reads. It runs the fixture's shim after that, so every other log and mode is as before. Pure shell builtins, as the shim itself.
view_cfg() { printf '%s/viewcfg/%s' "$FIX" "${1//\//%}"; }   # the file that holds the configuration of the view that last read the clone (its path, / written as %)
viewcfg_on() {
  mkdir -p "$FIX/viewcfg"; rm -f "$FIX/viewcfg"/*
  mv "$W/bin/git" "$W/bin/git-fixture" || fail "S1135 — fixture: the git shim could not be moved aside"
  cat > "$W/bin/git" <<'SHIM'
#!/usr/bin/env bash
s_gd=''; s_wt=''; s_prev=''
for s_a in "$@"; do
  case "$s_a" in --git-dir=*) s_gd="${s_a#--git-dir=}" ;; --work-tree=*) s_wt="${s_a#--work-tree=}" ;; esac
  [ "$s_prev" != --git-dir ] || s_gd="$s_a"
  [ "$s_prev" != --work-tree ] || s_wt="$s_a"
  s_prev="$s_a"
done
if [ -n "$s_gd" ] && [ -n "$s_wt" ] && [ -f "$s_gd/config" ]; then
  while IFS= read -r s_l || [ -n "$s_l" ]; do printf '%s\n' "$s_l"; done < "$s_gd/config" > "$RR726_FIXTURE/viewcfg/${s_wt//\//%}"
fi
exec "$RR_W/bin/git-fixture" "$@"
SHIM
  chmod +x "$W/bin/git"
}
viewcfg_off() { rm -f "$W/bin/git"; mv "$W/bin/git-fixture" "$W/bin/git"; }
judge_view() { # arm clone key want desc -> the premise (what the account's own git reads for core.<key> in the clone), then a failure unless git reads the same value from the configuration that the view had
  local arm="$1" c="$2" k="$3" want="$4" desc="$5" f own got all
  own="$(own_bool "$c" "$k")"
  echo "S1135 premise ($arm): the account's own git reads core.$k '$own' in $(basename "$c")"
  if [ "$own" != "$want" ]; then
    fail "S1135 — premise broken ($arm): the account's own git reads core.$k as '$own' in $(basename "$c"), not '$want': the arm proves nothing about the view"
    return 0
  fi
  f="$(view_cfg "$c")"
  if [ ! -f "$f" ]; then fail "S1135 — fixture ($arm): the git shim saved no configuration of a view that read $(basename "$c"), so the arm cannot judge"; return 0; fi
  all="$("$G" config --file "$f" --type=bool --get-all "core.$k" 2>/dev/null | tr '\n' ' ')"; all="${all% }"
  got="$("$G" config --file "$f" --type=bool --get "core.$k" 2>/dev/null)"; got="${got:-<none>}"
  echo "S1135 view: the view of $(basename "$c") holds core.$k '${all:-<none>}', git reads '$got'"
  [ "$got" = "$want" ] || fail "S1135 $arm: $desc — expected core.$k '$want' in the view, git reads '$got' (its lines: ${all:-<none>})"
}
judge() { # arm clone want premise desc -> the premise line, then the verdict: want is due, dirty (keep ... dirty) or keep:<reason> (keep with that reason); premise INFO asserts nothing about it
  local arm="$1" c="$2" want="$3" prem="$4" desc="$5" got tok
  got="$(own_status "$c")"
  echo "S1135 premise ($arm): the account's own git status in $(basename "$c") prints '$(flat "$got")'"
  if [ "$prem" != INFO ] && [ "$got" != "$prem" ]; then
    fail "S1135 — premise broken ($arm): the account's own git status in $(basename "$c") prints '$(flat "$got")', not '$(flat "$prem")': the arm proves nothing about the view"
    return 0
  fi
  rr_one "$c" "S1135 $arm" || return 0
  case "$want" in
    due) case "$line" in due\ *) ;; *) fail "S1135 $arm: $desc — expected due, got: ${line//"$W"/…}" ;; esac ;;
    *)
      tok="$want"; case "$want" in keep:*) tok="${want#keep:}" ;; esac
      case "$line" in
        keep\ *) rr_has_reason "$line" "$tok" || fail "S1135 $arm: $desc — expected keep ... $tok, got: ${line//"$W"/…}" ;;
        *) fail "S1135 $arm: $desc — expected keep ... $tok, got: ${line//"$W"/…}" ;;
      esac ;;
  esac
}
evidence_of() { printf '%s\n' "$out" | awk -v p="$1" '$1 == "evidence" && $2 == p'; }
ev_is() { # path reasons desc -> a failure unless the evidence line of the unrecorded clone ends in exactly these reasons
  local l; l="$(evidence_of "$1")"
  case "$l" in *" reasons=$2") ;; *) fail "S1135 — $3: the evidence of $1 is '${l//"$W"/…}', expected reasons=$2" ;; esac
}
ev_has() { # path token desc -> a failure unless the evidence line of the unrecorded clone lists the token among its reasons
  local l r; l="$(evidence_of "$1")"
  if [ -z "$l" ]; then fail "S1135 — $3: no evidence line for $1"; return 0; fi
  r="$(printf '%s' "$l" | sed -n 's/.* reasons=\([^ ]*\).*/\1/p' | tr ',' '\n')"
  grep -Fxq -- "$2" <<<"$r" || fail "S1135 — $3: the reasons of ${1//"$W"/…} lack $2: ${l//"$W"/…}"
}

# --- the data: published branches ----------------------------------------------------------------------------------------------------------------
# plain: the base (one tracked file, f). skip: docs/x.md, docs/y.md and other/z.md. conv: crlf.txt (LF endings in the blob). tree: crlf.txt and a tracked .gitattributes
# that holds `*.txt text`, so that a view that reads the work tree's attributes converts a CRLF file and reads it clean, while another tree's attributes do not.
# link: a tracked symbolic link, lnk, to f (a clone made with core.symlinks=false checks it out as a file).
# attr (A108 addendum 8 amendment 3 J29, the Attr arms): crlf.txt (LF endings in the blob), a tracked .gitattributes that holds `crlf.txt eol=lf` and nothing else, so that the conversion of a CRLF work-tree file
# comes from the tracked file alone (no setting names one), and acct-attrs, committed and clean, that holds `crlf.txt -text`: the attributes file that a relative core.attributesFile = acct-attrs names from inside a clone.
SEED="$(rr_clone_in "$W/seedx" s)"
BASE_SHA="$(rr_head "$SEED")"
seed_branch() { "$G" -C "$SEED" checkout -q "$BASE_SHA" 2>/dev/null && "$G" -C "$SEED" checkout -q -B "$1" 2>/dev/null; }   # a new branch off the base commit, checked out
if rr_push_ref "$SEED" wip/726-s-plain "$BASE_SHA" \
    && seed_branch b-skip && mkdir -p "$SEED/docs" "$SEED/other" && printf 'x\n' > "$SEED/docs/x.md" && printf 'y\n' > "$SEED/docs/y.md" && printf 'z\n' > "$SEED/other/z.md" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "docs and other" && rr_push_ref "$SEED" wip/726-s-skip \
    && seed_branch b-conv && printf 'a\nb\n' > "$SEED/crlf.txt" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "conversion data" && rr_push_ref "$SEED" wip/726-s-conv \
    && seed_branch b-tree && printf 'a\nb\n' > "$SEED/crlf.txt" && printf '*.txt text\n' > "$SEED/.gitattributes" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "conversion data and a text rule" && rr_push_ref "$SEED" wip/726-s-tree \
    && seed_branch b-link && ln -s f "$SEED/lnk" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "a symbolic link" && rr_push_ref "$SEED" wip/726-s-link \
    && seed_branch b-attr && printf 'a\nb\n' > "$SEED/crlf.txt" && printf 'crlf.txt eol=lf\n' > "$SEED/.gitattributes" && printf 'crlf.txt -text\n' > "$SEED/acct-attrs" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "conversion data, a tracked eol rule and an attributes file" && rr_push_ref "$SEED" wip/726-s-attr; then :
else fail "S1135 — the fixture could not publish the branches"; fi

# --- Skip arms, run 1: an account that says nothing about sparse checkout --------------------------------------------------------------------------
# Z2 point 1: an index entry with the skip-worktree bit keeps the clone, whatever the work tree holds and whatever any setting says. Red whatever this git does.
acct sk; mkdir -p "$A_HOME"
begin_run sk
skip_old sk1 written; k1="$p"                          # Skip 1: the old way, the file present and changed
skip_hand sk3 yes; k3="$p"                             # Skip 3: by hand, sparse nowhere, the file present and changed
skip_hand sk4a no; k4a="$p"                            # Skip 4: by hand, nothing present
skip_old sk4b; k4b="$p"                                # Skip 4: an old-style sparse clone with nothing written back
mkrec sk5-holder wip/726-s-skip; k5h="$p"; mkrole "$k5h" "$NI"; k5r="$rcl"; set_bit "$k5r" docs/x.md   # Skip 5: a role clone with the bit; its holder has none
want_bit "$k5r" docs/x.md S "the role clone of sk5-holder"; want_bit "$k5h" docs/x.md H "the holder of the role clone"
mkunrec sk5-un wip/726-s-skip; k5u="$p"; set_bit "$k5u" docs/x.md                                          # Skip 5: an unrecorded clone with the bit
want_bit "$k5u" docs/x.md S "the unrecorded clone sk5-un"
mkrec ctl-nobit wip/726-s-skip; c1="$p"; "$G" -C "$c1" config core.sparseCheckout true; printf '/*\n' > "$c1/.git/info/sparse-checkout"   # control: the key, no bit
want_bit "$c1" docs/x.md H "the control with the key and no bit"
mkrec ctl-plain wip/726-s-skip; c2="$p"                                                                   # control: a plain clone
mkrec ctl-cone wip/726-s-skip; c3="$p"; "$G" -C "$c3" sparse-checkout set other >/dev/null 2>&1 || fail "S1135 — the fixture could not run git sparse-checkout set in ctl-cone"
want_bit "$c3" docs/x.md S "the clone that git sparse-checkout set made"
if [ -e "$c3/.git/config.worktree" ]; then echo "S1135 information: git sparse-checkout set wrote .git/config.worktree (an entry on no list of rule L: unread:git-dir)"
else echo "S1135 information: git sparse-checkout set wrote no .git/config.worktree on this git"; fi
run_ok "Skip 1-5, controls"
judge "Skip 1 (old-style sparse clone, file present and changed)" "$k1" keep:unread:skip-worktree INFO "the view of a clone with a skip-worktree entry reads clean (its sparse key is not in the view), the account's own git can show the change"
judge "Skip 3 (the bit by hand, sparse nowhere, file present and changed)" "$k3" keep:unread:skip-worktree INFO "kept by design, whatever the work tree holds and whatever any setting says"
judge "Skip 4 (the bit by hand, nothing present)" "$k4a" keep:unread:skip-worktree INFO "kept by design: a clean clone with a skip-worktree entry"
judge "Skip 4 (an old-style sparse clone, nothing present)" "$k4b" keep:unread:skip-worktree INFO "kept by design: the clean old-style sparse clone is one reading, not two, with its modern twin"
judge "Skip 5 (the holder of a role clone with the bit)" "$k5h" keep:role-clone:unread '' "a role clone with a skip-worktree entry is unread: its holder reads role-clone:unread"
ev_has "$k5u" unread:skip-worktree "S1135 Skip 5: the evidence line of an unrecorded clone with a skip-worktree entry lists the word"
judge "Skip control (core.sparseCheckout=true in the clone's config, no entry with the bit)" "$c1" due '' "the key without a bit keeps nothing: it reads due"
judge "Skip control (a plain clone)" "$c2" due '' "a plain clone reads due (S1131 run 0)"
judge "Skip control (git sparse-checkout set)" "$c3" keep:unread:git-dir INFO "a clone that git sparse-checkout set made stays kept by rule L (S1130); it may read unread:skip-worktree as well"
bits_intact "Skip run 1" "$k1" "$k3" "$k5r" "$k5u" "$c3"

# --- Skip 2: the account's own key --------------------------------------------------------------------------------------------------------------
# The bit is set by hand, and core.sparseCheckout=true is only in the account's global file: the clone's own config says nothing about sparse checkout.
acct sk2; acfg core.sparseCheckout true
begin_run sk2
skip_hand sk2 yes; k2="$p"
mkrec sk2-ctl wip/726-s-skip; c1="$p"; want_bit "$c1" docs/x.md H "the control of Skip 2 (no entry with the bit)"
run_ok "Skip 2"
judge "Skip 2 (the account's global core.sparseCheckout=true, the bit by hand, file present and changed)" "$k2" keep:unread:skip-worktree INFO "the key is only in the account's file, so the view carries none: the bit stays and the view reads clean"
judge "Skip 2 control (the account's key, no bit)" "$c1" due '' "the account's core.sparseCheckout=true alone keeps nothing: the clone has no entry with the bit"
bits_intact "Skip 2" "$k2"

# --- Tree 1: an account that sets attr.tree closes every view ------------------------------------------------------------------------------------
# One world per way of setting the key. The recorded clone TR has a CRLF-only change on the branch whose tracked .gitattributes holds `*.txt text`: its work tree's attributes convert it
# clean, and where this git knows attr.tree the account's own git reads the attributes of another tree (refs/remotes/origin/main holds none), converts nothing and shows ` M crlf.txt`.
AT=refs/remotes/origin/main
tree_world() { # name -> a scan directory with a recorded clone with the CRLF-only change (TR), a recorded clone with a role clone (TH) and an unrecorded clone (TU)
  begin_run "$1"
  mkrec "$1-rec" wip/726-s-tree; TR="$p"; crlf_prep "$TR"
  mkrec "$1-holder" wip/726-s-plain; TH="$p"; mkrole "$TH" "$NI"
  mkunrec "$1-un" wip/726-s-plain; TU="$p"
}
tree_closed() { # arm [key [attr]] -> every view is closed in this run: nothing is read through a view, and no due line is printed (rule O); standard error names the key (attr.tree unless the arm says another: Trees 4-6 name the key whose read fails, the Place arms the variable that holds a relative place, the Attr arms core.attributesFile with the third word attr)
  local key="${2:-attr.tree}" why='an account that sets attr.tree closes the views' ctx='a run whose account sets attr.tree'
  case "$key" in
    attr.tree) ;;
    GIT_CONFIG_GLOBAL|GIT_CONFIG_SYSTEM|XDG_CONFIG_HOME) why="a relative $key closes the views (J17)"; ctx="a run whose $key is a relative path" ;;
    *) why="a read of the account's $key that fails closes the views"; ctx="a run in which the read of the account's $key fails" ;;
  esac
  [ "${3:-}" != attr ] || { why="an account attributes file that the reporter cannot name exactly closes the views (A108 addendum 8 amendment 3 J25)"; ctx="a run whose account's core.attributesFile the reporter cannot name exactly"; }
  run_acct "$SCN" "${ISSA[@]}"
  expect_rc 0 "S1135 $1"
  expect_result incomplete "S1135 $1: $why, so a recorded clone ends the run incomplete"
  expect_keep "$TR" unverifiable:git "S1135 $1: a recorded clone is not read through a view in $ctx"
  expect_keep "$TH" unverifiable:git "S1135 $1: the holder of a role clone is not read through a view either"
  expect_keep "$TH" unverifiable:role-clone "S1135 $1: its role clone is not read"
  ev_has "$TU" unverifiable:git "S1135 $1: the evidence line of an unrecorded clone"
  expect_no_due "S1135 $1"
  grep -qiF -- "$key" <<< "$err" || fail "S1135 $1: standard error does not name $key: a line of advice says why every clone is unverifiable (stderr: $(printf '%s' "$err" | head -n 2))"
  quiet "$1"
}
tree_open() { # arm -> nothing is closed in this run: the clones read as they do for any account that does not set the key
  run_acct "$SCN" "${ISSA[@]}"
  expect_rc 0 "S1135 $1"
  expect_result complete "S1135 $1"
  expect_due "$TH" "S1135 $1: the holder of a role clone"
  ev_is "$TU" none "S1135 $1: the unrecorded clone"
  quiet "$1"
  judge "$1" "$TR" due '' "the recorded clone with the CRLF-only change reads due: its work tree's attributes convert it, as they do for its owner"
}
acct t1g; acfg attr.tree "$AT"
tree_world t1g; info_status "Tree 1 (global)" "$TR"; tree_closed "Tree 1 (global file)"
acct t1s; A_SYS="$A_HOME/system.cfg"; "$G" config --file "$A_SYS" attr.tree "$AT"
tree_world t1s; tree_closed "Tree 1 (scope system, GIT_CONFIG_SYSTEM)"
acct t1c; A_CNT="attr.tree=$AT"
tree_world t1c; tree_closed "Tree 1 (scope command, GIT_CONFIG_COUNT)"
acct t1e; acfg attr.tree ""
tree_world t1e; tree_closed "Tree 1 (an empty value)"
acct t1n; printf '[attr]\n\ttree\n' > "$A_HOME/.gitconfig"
tree_world t1n
# A key with no value is one more form, where the account's own git survives it. Where git dies on it (git_config_string refuses a missing value, and every command that reads the
# configuration reports `bad config variable`), the account has no git to compare with, and the reporter ends at `not inside a git checkout` before it reads a clone: the variant is dropped.
if got="$(own_status "$TR")"; then tree_closed "Tree 1 (a key with no value)"
elif grep -qF 'attr.tree' <<< "$got"; then echo "S1135 variant dropped (Tree 1, a key with no value): the account's own git dies on it ('$(flat "${got%%$'\n'*}")'), so no clone is read for it and none is removed"
else fail "S1135 — fixture: the account's own git status failed in the Tree 1 world with a key with no value, and its message does not name attr.tree: '$(flat "$got")'"; fi
# an unrecorded clone alone ends nothing: the line of advice is no note (a note ends a run incomplete); an open item without a record gives the run its one issue
acct t1u; acfg attr.tree "$AT"
begin_run t1u; ISSA=(3699); rr_issue 3699 open; mkunrec t1u-un wip/726-s-plain; TU="$p"
run_acct "$SCN" "${ISSA[@]}"
expect_rc 0 "S1135 Tree 1 (an unrecorded clone alone)"
expect_result complete "S1135 Tree 1 (an unrecorded clone alone): no recorded resource, so nothing ends the run incomplete (the advice on standard error is no note)"
ev_has "$TU" unverifiable:git "S1135 Tree 1 (an unrecorded clone alone): its evidence line"
grep -qF 'attr.tree' <<< "$err" || fail "S1135 Tree 1 (an unrecorded clone alone): standard error does not name attr.tree (stderr: $(printf '%s' "$err" | head -n 2))"
quiet "Tree 1 (an unrecorded clone alone)"

# --- Tree 2: controls, nothing is closed ---------------------------------------------------------------------------------------------------------
acct t2n
tree_world t2n; tree_open "Tree 2 control (the same account without the key)"
acct t2l; "$G" -C "$MAIN" config attr.tree "$AT"
tree_world t2l; tree_open "Tree 2 control (the key only in the reporter checkout's own local configuration)"
"$G" -C "$MAIN" config --unset attr.tree
acct t2a; A_ATS=HEAD
tree_world t2a; tree_open "Tree 2 control (GIT_ATTR_SOURCE alone, naming HEAD)"

# --- Case 1 and Case 2: the account's core.ignorecase ---------------------------------------------------------------------------------------------
# The account's attributes file holds `* text eol=lf` and `*.TXT -text`. With core.ignorecase=true its own git matches *.TXT for crlf.txt, applies -text and converts nothing: ` M crlf.txt`.
# A view that matches case-sensitively matches `*` only, converts the CRLF file and reads it equal to its blob. The clone's own config gives no core.ignorecase unless an arm says so.
case_attrs() { mkdir -p "$A_HOME/.config/git"; printf '* text eol=lf\n*.TXT -text\n' > "$A_HOME/.config/git/attributes"; }
mkconv() { # name [value] -> a recorded clone of the conversion branch with the CRLF-only file whose own config gives no core.ignorecase (git clone writes it on a case-insensitive volume), or the value given: $p
  local c
  mkcrlf "$1"; c="$p"
  "$G" config --file "$c/.git/config" --unset core.ignorecase 2>/dev/null   # status 5 where git clone wrote none
  [ -z "${2:-}" ] || "$G" config --file "$c/.git/config" core.ignorecase "$2"
  [ "$("$G" config --file "$c/.git/config" --get core.ignorecase 2>/dev/null)" = "${2:-}" ] || fail "S1135 — fixture: the own config of $1 does not give core.ignorecase '${2:-}' (unset)"
}
for sc in global system command; do
  acct "c1$sc"; case_attrs
  case "$sc" in
    global) acfg core.ignorecase true ;;
    system) A_SYS="$A_HOME/system.cfg"; "$G" config --file "$A_SYS" core.ignorecase true ;;
    command) A_CNT="core.ignorecase=true" ;;
  esac
  begin_run "c1$sc"; mkconv "c1$sc-silent"; c1="$p"
  [ "$sc" = command ] || { mkconv "c1$sc-false" false; c2="$p"; }   # in scope command the sibling is no control: git reads a command-line value after the clone's own (Cmd 1, last)
  run_ok "Case 1 ($sc)"
  judge "Case 1 (scope $sc)" "$c1" dirty ' M crlf.txt' "the account's core.ignorecase=true ($sc) is the only reason why its own git matches *.TXT and converts nothing: the view must read the pattern as it does"
  [ "$sc" = command ] || judge "Case 2 control (the clone's own core.ignorecase=false against the account's true, scope $sc)" "$c2" due '' "the clone's own value wins: its owner's git reads false, matches *, converts and reads the file clean"
done
mc_orig="$("$G" -C "$MAIN" config --local --get core.ignorecase 2>/dev/null)"   # what the reporter checkout's own config holds: git clone wrote true on a case-insensitive volume
acct c2n; case_attrs
"$G" -C "$MAIN" config --unset core.ignorecase 2>/dev/null   # status 5 where the checkout's own config gives none (a case-sensitive volume)
[ -z "$("$G" -C "$MAIN" config --local --get core.ignorecase 2>/dev/null)" ] || fail "S1135 — fixture: the reporter checkout's own config still gives core.ignorecase"
begin_run c2n; mkconv c2n-silent; c1="$p"
run_ok "Case 2 (the account silent)"
judge "Case 2 control (the account silent, the reporter checkout's own configuration silent)" "$c1" due '' "no scope of the account sets the key: its owner's git reads the default, false"
acct c2s; case_attrs
"$G" -C "$MAIN" config core.ignorecase true   # on a case-sensitive volume too: the checkout's own value is never the account's
begin_run c2s; mkconv c2s-silent; c1="$p"
run_ok "Case 2 (the key only in the reporter checkout's own configuration)"
judge "Case 2 control (the account silent, core.ignorecase=true in the reporter checkout's own configuration)" "$c1" due '' "the reporter checkout's local scope is no clone owner's: the account's value is none"
if [ -n "$mc_orig" ]; then "$G" -C "$MAIN" config core.ignorecase "$mc_orig"; else "$G" -C "$MAIN" config --unset core.ignorecase; fi
acct c2f; case_attrs; acfg core.ignorecase false
begin_run c2f; mkconv c2f-silent; c1="$p"
run_ok "Case 2 (the account's false)"
judge "Case 2 control (the account's core.ignorecase=false)" "$c1" due '' "false is the account's value, and the default"

# --- the GIT_CONFIG arms: the account's values are read as its own git reads them ----------------------------------------------------------------
# `git config` with no location option reads the file that GIT_CONFIG names and no other (legacy; every other git command ignores the variable). The account's own status therefore reads its
# global file, and the reporter must read the same four values, not the ones of the file that GIT_CONFIG names.
acct gc1; mkdir -p "$A_HOME/.config/git"; echo scratch.md > "$A_HOME/.config/git/ignore"   # git's default ignore file names scratch.md ...
echo other.txt > "$A_HOME/acct-ignore"; acfg core.excludesFile "$A_HOME/acct-ignore"; acfg core.autocrlf true   # ... but the key is set, so the account's own git reads no default
: > "$A_HOME/empty-config"; A_GCFG="$A_HOME/empty-config"
begin_run gc1; mkplain gc1-ign; c1="$p"; mkcrlf gc1-crlf; c2="$p"
run_ok "GC 1"
judge "GC 1 (GIT_CONFIG names an empty file; the account's core.excludesFile names another file)" "$c1" dirty '?? scratch.md' "a reader that asks git config with GIT_CONFIG set reads no core.excludesFile, names the default ignore file and reads the untracked file as ignored"
judge "GC 1 (GIT_CONFIG names an empty file; the account's core.autocrlf=true)" "$c2" due '' "a reader that asks git config with GIT_CONFIG set reads no core.autocrlf, converts nothing and reads the CRLF-only file as modified"
acct gc2; echo scratch.md > "$A_HOME/gc-ignore"
"$G" config --file "$A_HOME/gc-config" core.excludesFile "$A_HOME/gc-ignore"; "$G" config --file "$A_HOME/gc-config" core.autocrlf true; A_GCFG="$A_HOME/gc-config"
# Direction 2 is green at this head, and this is why (A108 addendum 8 J6, Z14 item 3): the reporter reads every value of the account through `agit`, which removes GIT_CONFIG, so no read
# sees the file that the variable names and nothing crosses. (The reason that this case gave before, the exit 129 of a `--local --includes` call that a read made, belongs to a read that is
# withdrawn.) What the arm guards against is printed, for the report: a `git config` that keeps the variable reads that one file and no other, and one that removes it reads none of it.
gi="$(env HOME="$A_HOME" GIT_CONFIG="$A_GCFG" "$G" -C "$MAIN" config --get-all core.excludesFile 2>&1)"; grc=$?
gu="$(env HOME="$A_HOME" GIT_CONFIG="$A_GCFG" env -u GIT_CONFIG "$G" -C "$MAIN" config --get-all core.excludesFile 2>&1)"; gurc=$?
echo "S1135 information: git config --get-all core.excludesFile exits $grc and reads '${gi%%$'\n'*}' while GIT_CONFIG names a file (that one file); through env -u GIT_CONFIG (agit) it exits $gurc and reads '${gu%%$'\n'*}'"
begin_run gc2; mkplain gc2-ign; c1="$p"; mkcrlf gc2-crlf; c2="$p"
run_ok "GC 2"
judge "GC 2 control, green at this head (GIT_CONFIG names a file that sets core.excludesFile; the account's own files are silent)" "$c1" dirty '?? scratch.md' "the account's own git never reads the file that GIT_CONFIG names: scratch.md is untracked for it"
judge "GC 2 control, green at this head (GIT_CONFIG names a file that sets core.autocrlf=true; the account's own files are silent)" "$c2" dirty ' M crlf.txt' "the account's own git never reads the file that GIT_CONFIG names: the CRLF-only file is modified for it"

# --- Cmd arms: the account's command scope above a clone's own boolean (A108 addendum 7, amendment 1: Z11, Z15; check (47)) --------------------------------------------------------
# Git reads the command line (GIT_CONFIG_COUNT, -c) after every file, so a command-scope value beats the clone's own config; the view takes each of the four booleans of P2 point 2 from the
# account's command-scope value first and from the clone's own config second. The pair is set for the reporter's run and for the premise alone (acct_vars: one pair, as in Case 1): the clones are
# made without it. These arms come last, so that the end of a long log shows every one of them. A sibling whose own value agrees with the account's, or an account with no command value, is a control.
case_attrs_tc() { mkdir -p "$A_HOME/.config/git"; printf '*.TXT text eol=lf\n' > "$A_HOME/.config/git/attributes"; }   # one pattern, which matches crlf.txt where core.ignorecase=true and turns a conversion on
acct cmd1; case_attrs; A_CNT="core.ignorecase=true"
begin_run cmd1; mkconv cmd1-false false; c1="$p"
run_ok "Cmd 1"
judge "Cmd 1 (own ignorecase=false, account true)" "$c1" dirty ' M crlf.txt' "its owner's git reads the command-line true and converts nothing; a view that keeps the clone's own false converts: a false due"
acct cmd2a; case_attrs; A_CNT="core.ignorecase=false"
begin_run cmd2a; mkconv cmd2a-true true; c1="$p"
run_ok "Cmd 2 (a)"
judge "Cmd 2 (a) (own ignorecase=true, account false)" "$c1" due '' "its owner's git reads the command-line false and converts; a view that keeps the clone's own true does not: a false keep"
acct cmd2ac; case_attrs
begin_run cmd2ac; mkconv cmd2ac-true true; c1="$p"
run_ok "Cmd 2 (a) control"
judge "Cmd 2 (a) control (account silent, own ignorecase=true)" "$c1" dirty ' M crlf.txt' "no command value: its owner's git reads the clone's own true, matches *.TXT and converts nothing"
acct cmd2b; case_attrs_tc; A_CNT="core.ignorecase=false"
begin_run cmd2b; mkconv cmd2b-true true; c1="$p"
run_ok "Cmd 2 (b)"
judge "Cmd 2 (b) (own ignorecase=true, account false, *.TXT text eol=lf alone)" "$c1" dirty ' M crlf.txt' "its owner's git reads the command-line false: nothing converts; a view that keeps the clone's own true converts: a false due"
acct cmd2bc; case_attrs_tc
begin_run cmd2bc; mkconv cmd2bc-true true; c1="$p"
run_ok "Cmd 2 (b) control"
judge "Cmd 2 (b) control (account silent, own ignorecase=true)" "$c1" due '' "no command value: its owner's git reads the clone's own true, matches *.TXT and converts the file clean"
# core.filemode and core.symlinks, with the status oracle (the models: the clones fm-off and sy-off of S1113 arm 7, where the account holds no command value and the clone reads due).
acct cmd3f; A_CNT="core.filemode=true"
begin_run cmd3f
mkrec cmd3f-off wip/726-s-plain; c1="$p"; own_set "$c1" filemode false; chmod +x "$c1/f"
mkrec cmd3f-on wip/726-s-plain; c2="$p"; own_set "$c2" filemode true; chmod +x "$c2/f"
run_ok "Cmd 3 core.filemode"
judge "Cmd 3 filemode (own false, account true, a mode-only change)" "$c1" dirty ' M f' "its owner's git reads the command-line true and sees the change of mode; the view keeps the clone's own false"
judge "Cmd 3 filemode control (own true, account true)" "$c2" dirty ' M f' "both read true: the view sees the change of mode"
acct cmd3s; A_CNT="core.symlinks=true"
begin_run cmd3s
mkrec cmd3s-off wip/726-s-link -c core.symlinks=false; c1="$p"; own_set "$c1" symlinks false
[ -f "$c1/lnk" ] && [ ! -L "$c1/lnk" ] || fail "S1135 — fixture: lnk of cmd3s-off is not checked out as a file under core.symlinks=false"
mkrec cmd3s-on wip/726-s-link; c2="$p"; own_set "$c2" symlinks true; rm -f "$c2/lnk"; printf 'f' > "$c2/lnk"
[ -f "$c2/lnk" ] && [ ! -L "$c2/lnk" ] || fail "S1135 — fixture: lnk of cmd3s-on is not a file"
run_ok "Cmd 3 core.symlinks"
judge "Cmd 3 symlinks (own false, account true, a symlink checked out as a file)" "$c1" dirty ' T lnk' "its owner's git reads the command-line true and sees the change of type; the view keeps the clone's own false"
judge "Cmd 3 symlinks control (own true, account true, the link replaced by a file)" "$c2" dirty ' T lnk' "both read true: the view sees the change of type"
# core.precomposeunicode has no status oracle on every platform (only a git that is built to precompose reads it): the arm asks what git reads from the configuration that the view had (viewcfg_on
# saves it at each call that names a view), against what the account's own git reads for the key in the clone (the premise). A view holds the clone's own line and then the command-scope line,
# or no line; the value that counts is the one that git reads from it, the last.
viewcfg_on
acct cmdpf; A_CNT="core.precomposeunicode=false"
begin_run cmdpf
mkrec cmdpf-true wip/726-s-plain; c1="$p"; own_set "$c1" precomposeunicode true
mkrec cmdpf-none wip/726-s-plain; c2="$p"; own_set "$c2" precomposeunicode unset
run_ok "Cmd 3 core.precomposeunicode (the account's false)"
judge_view "Cmd 3 precomposeunicode (own true, account false)" "$c1" precomposeunicode false "its owner's git reads the command-line false; the view keeps the clone's own true"
judge_view "Cmd 3 precomposeunicode (own silent, account false)" "$c2" precomposeunicode false "its owner's git reads the command-line false whatever the clone's own config holds"
acct cmdpt; A_CNT="core.precomposeunicode=true"
begin_run cmdpt
mkrec cmdpt-false wip/726-s-plain; c1="$p"; own_set "$c1" precomposeunicode false
run_ok "Cmd 3 core.precomposeunicode (the account's true)"
judge_view "Cmd 3 precomposeunicode (own false, account true)" "$c1" precomposeunicode true "its owner's git reads the command-line true; the view keeps the clone's own false"
acct cmdps
begin_run cmdps
mkrec cmdps-true wip/726-s-plain; c1="$p"; own_set "$c1" precomposeunicode true
mkrec cmdps-false wip/726-s-plain; c2="$p"; own_set "$c2" precomposeunicode false
mkrec cmdps-none wip/726-s-plain; c3="$p"; own_set "$c3" precomposeunicode unset
run_ok "Cmd 3 core.precomposeunicode controls (the account silent)"
judge_view "Cmd 3 precomposeunicode control (account silent, own true)" "$c1" precomposeunicode true "the clone's own value is the one that its owner's git reads, and the view holds it"
judge_view "Cmd 3 precomposeunicode control (account silent, own false)" "$c2" precomposeunicode false "the clone's own value is the one that its owner's git reads, and the view holds it"
judge_view "Cmd 3 precomposeunicode control (account silent, own silent)" "$c3" precomposeunicode '<none>' "no scope gives a value: its owner's git reads git's default, and the view holds no line"
viewcfg_off
# GC 3, the last of the GIT_CONFIG arms (it guards the command-scope read of Z11 against the trap of finding 2, so it stands with the Cmd arms): `git config --show-scope` gives the file that
# GIT_CONFIG names the scope command (recalled), and the account's own git never reads it. A reader that takes its value as the account's command scope puts core.ignorecase=false above the clone's own true.
acct gc3; case_attrs
"$G" config --file "$A_HOME/gc3-config" core.ignorecase false; A_GCFG="$A_HOME/gc3-config"
begin_run gc3; mkconv gc3-true true; c1="$p"
run_ok "GC 3"
judge "GC 3 control, green now (GIT_CONFIG file: ignorecase=false; own true)" "$c1" dirty ' M crlf.txt' "the account's own git never reads the file that GIT_CONFIG names: it reads the clone's own true and converts nothing (a reader that takes the file's false as the account's command scope converts and reads the file clean)"

# --- Tree 2b: the key only in the reporter checkout's own scopes, in each form that a read of the account's value must not mistake for the account's (A108 addendum 8 J3 and J7) ---------------------
# The direction test of J2: the checkout's own local and worktree configuration is invisible to every verdict and closure, whatever a value of it holds, whether the extension is on, and whatever the
# command scope says of it. Tree 2 holds the plain value; here the value is (i) <ref>, a newline, `command`, a tab, <ref> (what `git config --show-scope` prints as two lines, the second shaped like a
# record of scope command; attr.tree is not parsed when git loads the configuration, so the checkout's own git goes on), (ii) <ref>, a newline, `foo`, and (iii) in the worktree scope (the checkout's own
# configuration holds extensions.worktreeConfig=true and core.repositoryformatversion=1, the value is in config.worktree) under the account's command-scope pair extensions.worktreeConfig=false, which the
# checkout's own git does not honour (the premise). Each reads as the other Tree 2 controls do: due, complete, no unverifiable:* (tree_open). RED at e29c158: every view is closed, a false keep. The
# control that stays green: the account's own attr.tree in its global file beside a value of (i) closes (tree_closed), as Tree 1 (global file) does. These arms come after the Cmd arms; Trees 3 to 6 and the Place arms are the last.
forged() { # first second -> a value that spans two lines: <first>, a newline, the word command, a tab and <second> (git config --show-scope prints it as two lines, the second shaped like a record of scope command)
  printf '%s\ncommand\t%s' "$1" "$2"
}
vis() { # string -> the string on one line, a newline shown as \n and a tab as \t
  local s="$1" nl='\n' tb='\t'
  s="${s//$'\n'/$nl}"; s="${s//$'\t'/$tb}"
  printf '%s' "$s"
}
main_set() { # key value -> the local configuration of the reporter checkout holds exactly that value of the key (git config writes a newline and a tab as escapes and reads them back)
  "$G" -C "$MAIN" config "$1" "$2" || fail "S1135 — fixture: git config could not set $1 in the local configuration of the reporter checkout"
  [ "$("$G" -C "$MAIN" config --local --get-all "$1" 2>/dev/null; printf x)" = "$2"$'\n'x ] || fail "S1135 — fixture: the local configuration of the reporter checkout does not give $1 exactly the value that the arm sets"
}
main_unset() { "$G" -C "$MAIN" config --unset-all "$1" 2>/dev/null; }   # status 5 where it gave none
wt_ver=0
wt_on() { # key value -> the reporter checkout's own configuration holds the extension worktreeConfig (with the format version that git writes beside it) and the value in the worktree scope, config.worktree
  wt_ver="$("$G" -C "$MAIN" config --local --get core.repositoryformatversion 2>/dev/null)"; wt_ver="${wt_ver:-0}"
  "$G" -C "$MAIN" config core.repositoryformatversion 1 && "$G" -C "$MAIN" config extensions.worktreeConfig true && "$G" -C "$MAIN" config --worktree "$1" "$2" \
    || fail "S1135 — fixture: git config could not write $1 into the worktree scope of the reporter checkout"
  [ -f "$MAIN/.git/config.worktree" ] || fail "S1135 — fixture: the reporter checkout has no config.worktree after git config --worktree"
  [ "$("$G" -C "$MAIN" config --worktree --get-all "$1" 2>/dev/null; printf x)" = "$2"$'\n'x ] || fail "S1135 — fixture: the worktree scope of the reporter checkout does not give $1 exactly the value that the arm sets"
}
wt_off() { # -> the file, the extension and the format version of the reporter checkout are as they were
  rm -f "$MAIN/.git/config.worktree"
  "$G" -C "$MAIN" config --unset extensions.worktreeConfig
  "$G" -C "$MAIN" config core.repositoryformatversion "$wt_ver"
}
own_at() { # dir git-config-argument... -> `git config` in that directory, in the environment of the arm (the HOME, XDG_CONFIG_HOME and GIT_CONFIG_* of the account, a command-scope pair included): what the account's own git reads there
  local d="$1" kv; local -a e
  shift
  e=("HOME=$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0)
  while IFS= read -r kv; do e+=("$kv"); done < <(acct_vars)
  env "${OWN_U[@]}" "${e[@]}" "$G" -C "$d" config "$@" 2>&1
}
own_main() { own_at "$MAIN" "$@"; }   # the same in the reporter's own checkout
wt_premise() { # arm key -> the premise line; 0 when the reporter checkout's own git reads the key in the scope worktree in the environment of the arm (the pair of the command scope included), else a failure and 1
  local arm="$1" key="$2" got
  got="$(own_main --show-scope --get-all "$key")"
  echo "S1135 premise ($arm): the reporter checkout's own git reads $key as '$(vis "$got")' (command-scope pair: ${A_CNT:-none})"
  case $'\n'"$got" in *$'\n'worktree$'\t'*) return 0 ;; esac
  fail "S1135 — premise broken ($arm): the reporter checkout's own git does not read $key in the scope worktree with extensions.worktreeConfig=true in its configuration and the pair '${A_CNT:-none}': the arm proves nothing about the reader's treatment of the worktree scope (A108 addendum 8 J7)"
  return 1
}
acct t2b1; main_set attr.tree "$(forged "$AT" "$AT")"
echo "S1135 information (Tree 2b (i): attr.tree only in the reporter checkout's own local configuration, <ref>, a newline, command, a tab, <ref>): git config --show-scope --get-all attr.tree there prints '$(vis "$(own_main --show-scope --get-all attr.tree)")'"
tree_world t2b1; tree_open "Tree 2b (i)"
main_unset attr.tree
acct t2b2; main_set attr.tree "$(printf '%s\nfoo' "$AT")"
echo "S1135 information (Tree 2b (ii): attr.tree only in the reporter checkout's own local configuration, <ref>, a newline, foo): git config --show-scope --get-all attr.tree there prints '$(vis "$(own_main --show-scope --get-all attr.tree)")'"
tree_world t2b2; tree_open "Tree 2b (ii)"
main_unset attr.tree
acct t2b3; A_CNT="extensions.worktreeConfig=false"
wt_on attr.tree "$AT"
tree_world t2b3
echo "S1135 information (Tree 2b (iii): attr.tree only in the worktree scope of the reporter checkout's own configuration, the account's command scope sets extensions.worktreeConfig=false)"
if wt_premise "Tree 2b (iii)" attr.tree; then tree_open "Tree 2b (iii)"; fi
wt_off
acct t2b4; acfg attr.tree "$AT"
main_set attr.tree "$(forged "$AT" "$AT")"
echo "S1135 information (Tree 2b control, green now: the account's own attr.tree in its global file beside the local value of (i))"
tree_world t2b4; info_status "Tree 2b control" "$TR"; tree_closed "Tree 2b control"
main_unset attr.tree

# --- Tree 3: the open of the capture file of the account's values fails (Review round 7 finding cleanup-account-capture-failure-treated-as-unset; A108 addendum 8 J2 point 3 and J3) -----------------
# J3: a read that fails closes the views, because the reporter cannot show that no scope of the account sets attr.tree. The reporter takes what git prints for each read of the account's values through one
# file of its box, <box>/acct.v (J8: the box file is shared by all reads and each read truncates it): `agit config -z --show-scope ... > "$f"`. Where bash cannot open that file for writing it does not start git
# and the command ends with status 1, which is what `git config --get-all` reports for a key that no scope sets (J2 point 1: unset). A reader that tells the two apart by the status alone reads the attr.tree that
# the account sets as none, leaves every view open, and reads TR, which its owner's git shows as changed (it reads the attributes of another tree and converts nothing: ` M crlf.txt` where this git knows attr.tree),
# through a view that converts it: due, a clone that holds a change, queued for removal. The seam is the reporter's own box, which it makes with `mktemp -d $TMPDIR/role-resources.XXXXXX`: a shim of mktemp
# (mktemp_on, off after the arm), first on the fixture's PATH for this arm only, runs the real one and, while RR_CAPTURE_FAIL is set, makes a directory named acct.v in the new box. Opening a directory for writing
# fails (EISDIR) for every user, so the one redirection fails, for each read, and nothing else changes: no other file of the box, no call of git, nothing that the account's own git reads. The world is that of Tree 1
# (global file), built once and run twice with the shim in place: the control (RR_CAPTURE_FAIL unset) is green and closes as Tree 1 does; the failure is red. Two witnesses keep the arm from passing without a
# failed open (a build that moves its capture file leaves the arm red, with a message, until QA re-aims the seam): the shim logs what it did to the box, and the log of the fake git names attr.tree in the control
# and not under the failure.
mktemp_on() { # -> a shim of mktemp over the fixture's: the real mktemp makes the reporter's box and, while RR_CAPTURE_FAIL is set, a directory acct.v stands in it; each call is logged with what the shim did to the box
  RR_REAL_MKTEMP="$(command -v mktemp)"; export RR_REAL_MKTEMP
  : > "$FIX/mktemp-calls.txt"
  cat > "$W/bin/mktemp" <<'SHIM'
#!/usr/bin/env bash
box="$("${RR_REAL_MKTEMP:?}" "$@")" || exit $?
what=other
case "$*" in
  *role-resources.XXXXXX*)   # the reporter's box
    what=untouched
    if [ -n "${RR_CAPTURE_FAIL:-}" ]; then
      mkdir "$box/acct.v" || { echo "mktemp shim: cannot make $box/acct.v" >&2; exit 1; }
      what=directory
    fi ;;
esac
printf '%s\t%s\n' "$what" "$box" >> "$RR726_FIXTURE/mktemp-calls.txt"
printf '%s\n' "$box"
SHIM
  chmod +x "$W/bin/mktemp"
}
mktemp_off() { rm -f "$W/bin/mktemp"; unset RR_REAL_MKTEMP RR_CAPTURE_FAIL; }
capture_run() { # arm control|failure -> the reporter's run over the world, closed as Tree 1 closes it (tree_closed), then the witnesses of the seam
  local arm="$1" kind="$2" want=untouched calls reads named
  : > "$FIX/mktemp-calls.txt"
  if [ "$kind" = failure ]; then want=directory; export RR_CAPTURE_FAIL=1; fi
  tree_closed "$arm"
  unset RR_CAPTURE_FAIL
  calls="$(cat "$FIX/mktemp-calls.txt")"
  reads="$(grep -cF -- 'attr.tree' "$FIX/git-ctx.txt")"
  named="$(grep -cF -- 'acct.v' <<< "$err")"
  echo "S1135 information ($arm): the mktemp shim left the reporter's box '${calls%%[[:space:]]*}'; standard error names the capture file on $named line(s); git was started for attr.tree $reads time(s)"
  case "$calls" in
    "$want"$'\t'*) case "$calls" in *$'\n'*) fail "S1135 — fixture ($arm): the mktemp shim logged more than one call: $(vis "$calls")" ;; esac ;;
    *) fail "S1135 — fixture ($arm): the mktemp shim did not log '$want' for the reporter's box, it logged '$(vis "$calls")': the seam did not act" ;;
  esac
  if [ "$kind" = failure ]; then
    [ "$reads" = 0 ] || fail "S1135 — fixture ($arm): git was started $reads time(s) for attr.tree although <box>/acct.v was a directory: the reporter no longer takes its reads through that file, so the arm no longer fails the open of the capture (QA re-aims the seam)"
  else
    [ "$reads" -ge 1 ] || fail "S1135 — fixture ($arm): git was never started for attr.tree: the world does not read the key through git, so the failure run would prove nothing"
  fi
}
acct t3; acfg attr.tree "$AT"
mkdir "$W/t3-dir" || fail "S1135 — fixture: the directory of the Tree 3 premise could not be made"
# shellcheck disable=SC2016
t3_redir="$(bash -c 'ran=no; probe() { ran=yes; }; probe > "$1" 2>/dev/null; echo "$? $ran"' _ "$W/t3-dir" 2>/dev/null)"   # the shape of the reporter's read: a function called with its output redirected
rmdir "$W/t3-dir"
own_main -z --show-scope --get-all attr.treeprobe-no-such-key > /dev/null; t3_nokey=$?   # in the account's environment: no scope sets this key
echo "S1135 premise (Tree 3 seam): in this bash a redirection to a directory ends with status '${t3_redir%% *}' and the command ran '${t3_redir#* }'; git config --get-all of a key that no scope sets ends with status '$t3_nokey'"
[ "$t3_redir" = '1 no' ] && [ "$t3_nokey" = 1 ] || fail "S1135 — premise broken (Tree 3 seam): a failed open of the capture file must end with status 1 and run nothing ('1 no', got '$t3_redir') and git config must end with status 1 for a key that no scope sets (got '$t3_nokey'): the arm would not show that the two are told apart"
tree_world t3
t3_own="$(own_status "$TR")"
info_status "Tree 3, before the control" "$TR"
mktemp_on
capture_run "Tree 3 control (the world of Tree 1, global file; the capture file opens)" control
capture_run "Tree 3 (the world of Tree 1, global file; the open of the capture file fails)" failure
mktemp_off
info_status "Tree 3, after the failure" "$TR"
[ "$(own_status "$TR")" = "$t3_own" ] || fail "S1135 — premise broken (Tree 3): the account's own git status in $(basename "$TR") is not the one that it printed before the control: the arm changed what the account's own git reads"

# --- Tree 4, Tree 5 and Tree 6: a read of the account's values that the reporter cannot show whole closes the views, for each of the nine keys (Review round 8 finding cleanup-account-capture-reopen-failure-treated-as-unset; A108 addendum 8 amendment 1 J9, J10, J14) ---
# J10, rule J point 5: an account read gives unset or a value only on three proofs (the capture opened and git started; git's status is 0 or 1; for status 0 the read-back reached an end record and nothing follows it), and its
# default is fail, which closes the views as a found attr.tree does, for every key. Tree 3 failed the open for WRITING, before git ran. Here git has run and has succeeded, and what fails comes after it, in the capture file
# <box>/acct.v that `agit config -z --show-scope ... > "$f"` fills and a loop reads back (J9: the capture has four steps, and each fails on its own). The seam is the mode `capture` of the fake git
# (test/fixtures/role-resources-726-git.sh): for the one call that is the account's read of RR_CAPTURE_KEY (it asks for scopes, names no git directory other than by -C and ends with the key) it runs the real git and then acts on
# the file, and it touches no other call, so every other read of the run is whole. unlink and mode fail the read-open (a reader that reads the status of the redirection of its loop, `done < "$f" || ...`, closes on them);
# dir lets the open succeed and fails the read (a `while read` over a directory ends with status 0 after no iteration, so that reader takes the key for unset: the arm that tells it from J10); empty and short leave a readable
# file that does not end in the end record (short holds one record of scope local, the checkout's own, and no other). status=3 (git prints nothing and ends with 3) and label=foo (one more record, of a label that git does not give)
# are the other two causes of fail. The premises of J14 (1)-(3) come first, and fail with `premise broken` when this bash does not do what the build is told it does.
# Tree 4, red at 285e202: the world of Tree 3 (the account sets attr.tree in its global file; TR is the recorded clone that its owner's git shows as ` M crlf.txt` where this git knows attr.tree), built once, one run for each action on
# the read of attr.tree, each expected to close as Tree 1 (global file) does: the run is incomplete, TR and TH read keep ... unverifiable:git, TH also unverifiable:role-clone, the evidence of TU lists unverifiable:git, no due line, standard
# error names attr.tree. The control is the same world with the mode off. At 285e202 every run reads attr.tree as unset, opens the views and reads TR due. Witnesses (a run in which the seam did not act proves nothing): git was started for the
# key, and the fake git logged the action on that read, git's status and whether git wrote anything (once for a build that reads the key once; a build that reads it twice is acted on twice).
# Tree 5: status=3 and label=foo. For attr.tree both are green at 285e202 (a failure there read nov, which closes), so they are controls, run in the world of Tree 3. They are run again for core.excludesFile in the world of Tree 6, where they are
# red at 285e202 (nov is the empty file, and the views stay open).
# Tree 6, red at 285e202: the other eight keys, with unlink on the read of each. The world is one in which nothing else closes the views: the account sets no attr.tree, and TR, TH and TU read as in Tree 2 (due, complete). The account's global
# file sets each of the eight keys to a value that changes no verdict (a premise: the account's own git status in TR prints nothing, as in Tree 2): git ends a read with status 0 only where some scope sets the key, and for a key that no scope
# sets it ends with status 1, which J10 takes for unset with nothing read back, so a file removed after it would change nothing that a build reads (the logged status is asserted). A build that closes for a failed read of attr.tree alone
# passes Trees 3-5 and fails here. The control, the same world with the mode off, reads as Tree 2 does. The other box files (J11) are no arm: Decision 120 makes them the accepted residual R22 and issue #1101.
cap_log="$FIX/capture-calls.txt"
cap_on() { export RR_GIT_MODE=capture RR_CAPTURE_KEY="$1" RR_CAPTURE_ACTION="$2"; }   # key action -> the fake git acts on the account's read of that key, as the action says
cap_off() { unset RR_GIT_MODE RR_CAPTURE_KEY RR_CAPTURE_ACTION; }
cap_check() { # arm key action -> a failure unless the fake git acted on the read of the key (git started, its status and output as the action starts from them) and git was started for the key
  local arm="$1" key="$2" act="$3" n=0 bad='' a k p rc b want_rc=0 want_b=yes reads first=''
  case "$act" in status=*) want_rc="${act#status=}"; want_b=no ;; esac
  while IFS=$'\t' read -r a k p rc b; do
    [ -n "$a" ] || continue
    n=$((n + 1)); [ -n "$first" ] || first="$a on $k, git's status $rc, git wrote bytes: $b"
    if [ "$a" != "$act" ] || [ "$k" != "$key" ] || [ "$rc" != "$want_rc" ] || [ "$b" != "$want_b" ]; then bad="$bad [$a $k status=$rc bytes=$b]"; fi
    case "$act" in
      status=*|label=*) ;;
      *) case "$p" in "$LEAK"/role-resources.*/acct.v) ;; *) bad="$bad [file ${p//"$W"/…}]" ;; esac ;;
    esac
  done < "$cap_log"
  # a call of the account's read of the key asks for scopes and ends with the key (a clone's own configuration is read for core.filemode and the others too, with --file and no scope)
  reads="$(awk -F'\t' -v k="$key" 'index($4, " --show-scope ") > 0 { n = split($4, a, " "); if (a[n] == k) c++ } END { print c + 0 }' "$FIX/git-ctx.txt")"
  echo "S1135 information ($arm): the fake git acted on the read of $key $n time(s)${first:+ (the first: $first)}; git was started for that read $reads time(s); standard error names $key on $(grep -ciF -- "$key" <<< "$err") line(s)"
  if [ "$n" = 0 ]; then fail "S1135 — fixture ($arm): the fake git did not act on the read of $key, so nothing failed after git and the arm proves nothing"
  elif [ -n "$bad" ]; then fail "S1135 — fixture ($arm): the fake git did not do '$act' on the read of $key from git's status $want_rc with bytes written '$want_b':$bad"; fi
  [ "$reads" -ge 1 ] || fail "S1135 — fixture ($arm): git was never started for the account's read of $key: the world does not read the key through git, so the failure proves nothing"
}
cap_run() { # arm key action -> one reporter run in the current world with the fake git acting on the account's read of the key: the views are closed (tree_closed, standard error names the key), then the witnesses of the seam
  local arm="$1" key="$2" act="$3"
  : > "$cap_log"
  cap_on "$key" "$act"
  tree_closed "$arm" "$key"
  cap_off
  cap_check "$arm" "$key" "$act"
}
cap_control() { # arm closed|open -> one run in the current world with the mode off: the views close as in Tree 1 (closed), or the clones read as in Tree 2 (open), and the fake git acted on no call
  : > "$cap_log"
  cap_off
  if [ "$2" = closed ]; then tree_closed "$1"; else tree_open "$1"; fi
  [ ! -s "$cap_log" ] || fail "S1135 — fixture ($1): the fake git acted in a run in which its mode is off: $(vis "$(cat "$cap_log")")"
}
# The premises of J14 (1)-(3), in the bash that the reporter runs in: printed as information, each a failure when it is not so
t4_dir="$W/t4-dir"; mkdir "$t4_dir" || fail "S1135 — fixture: the directory of the Tree 4 premise could not be made"
# shellcheck disable=SC2016
t4_p1d="$(bash -c 'n=0; while IFS= read -r -d "" s; do n=$((n + 1)); done < "$1"; echo "$? $n"' _ "$t4_dir" 2>/dev/null)"   # a loop over a directory
# shellcheck disable=SC2016
t4_p1m="$(bash -c 'n=0; while IFS= read -r -d "" s; do n=$((n + 1)); done < "$1"; echo "$? $n"' _ "$W/t4-no-such-file" 2>/dev/null)"   # a loop over a missing file
rmdir "$t4_dir"
echo "S1135 premise (Tree 4 seam, 1): in this bash a while-read loop over a directory ends with status '${t4_p1d% *}' after '${t4_p1d#* }' iteration(s), and over a missing file with status '${t4_p1m% *}' after '${t4_p1m#* }'"
[ "$t4_p1d" = '0 0' ] && [ "$t4_p1m" = '1 0' ] || fail "S1135 — premise broken (Tree 4 seam, 1): a while-read loop over a directory must end with status 0 after no iteration ('0 0', got '$t4_p1d') and over a missing file with status 1 after none ('1 0', got '$t4_p1m'): a status of the redirection alone does not tell a directory from a key that no scope sets"
t4_p2n="$(bash -c 'printf "end\0\0"' | wc -c | tr -d ' ')"
t4_p2x="$(bash -c 'printf "end\0\0"' | od -An -tx1 | tr -d ' \n')"
echo "S1135 premise (Tree 4 seam, 2): printf 'end\\0\\0' writes '$t4_p2n' byte(s), '$t4_p2x' in hexadecimal"
[ "$t4_p2n" = 5 ] && [ "$t4_p2x" = 656e640000 ] || fail "S1135 — premise broken (Tree 4 seam, 2): printf 'end\\0\\0' must write five bytes, the last two NUL (656e640000), not '$t4_p2n' byte(s) '$t4_p2x': the end record of J10 would not be the record that the build reads"
# shellcheck disable=SC2016
t4_p3="$(bash -c 'f="$1"; n=0; { exec 3< "$f"; printf "a\0"; command -p rm -f "$f"; printf "end\0\0"; } > "$f"; wrc=$?; while IFS= read -r -d "" s; do n=$((n + 1)); done < "$f" 2>/dev/null; lrc=$?; [ -e "$f" ] && gone=no || gone=yes; echo "$wrc $gone $n $lrc $(od -An -tx1 <&3 | tr -d " \n")"' _ "$W/t4-removed" 2>/dev/null)"
read -r t4_wrc t4_gone t4_n t4_lrc t4_hex <<< "$t4_p3"
echo "S1135 premise (Tree 4 seam, 3): a brace group that holds a file open for writing and sees it removed ends with status '$t4_wrc'; the file is gone '$t4_gone'; what the group wrote after the removal reached the removed file ('$t4_hex' in hexadecimal); a while-read loop over its path runs '$t4_n' time(s) and ends with status '$t4_lrc'"
[ "$t4_p3" = '0 yes 0 1 6100656e640000' ] || fail "S1135 — premise broken (Tree 4 seam, 3): a file removed while a brace group holds it open for writing must take the group's later writes (status 0; the removed file holds 6100656e640000) and the later loop must find none ('0 yes 0 1 6100656e640000', got '$t4_p3'): an unlink after git would not fail only the read-open"
t4_mf="$W/t4-mode"; : > "$t4_mf"; chmod 0200 "$t4_mf"
if { : < "$t4_mf"; } 2>/dev/null; then t4_mode=no; else t4_mode=yes; fi   # for root a mode does not stop a read
rm -f "$t4_mf"

info_status "Tree 4, before the first run" "$TR"
cap_control "Tree 4 control (the world of Tree 3, the mode capture of the fake git off)" closed
cap_run "Tree 4 (unlink: the capture file of the read of attr.tree is removed after git ended)" attr.tree unlink
cap_run "Tree 4 (dir: a directory stands where the capture file was)" attr.tree dir
cap_run "Tree 4 (empty: an empty file stands where the capture file was)" attr.tree empty
cap_run "Tree 4 (short: a file with one local record and no end record stands where the capture file was)" attr.tree short
if [ "$t4_mode" = yes ]; then
  echo "S1135 premise (Tree 4, mode): a file of mode 0200 cannot be read by this account: { : < file; } fails"
  cap_run "Tree 4 (mode: the capture file is write-only after git ended)" attr.tree mode
else
  echo "S1135 not run (Tree 4, mode): the account is root, for whom a mode does not stop a read"
fi
cap_run "Tree 5 control, green at 285e202 (attr.tree, status 3: git prints nothing and ends with 3)" attr.tree status=3
cap_run "Tree 5 control, green at 285e202 (attr.tree, label foo: one more record after git's own, of a label that git does not give)" attr.tree label=foo
info_status "Tree 5, after the last run in the world of Tree 3" "$TR"
[ "$(own_status "$TR")" = "$t3_own" ] || fail "S1135 — premise broken (Tree 4, Tree 5): the account's own git status in $(basename "$TR") is not the one that it printed before the control of Tree 3: an arm changed what the account's own git reads"

# Tree 6: the account sets each of the eight other keys to a value that changes no verdict, and no attr.tree
acct t6
printf '*.nothing\n' > "$A_HOME/t6-ignore"; printf '*.nothing -text\n' > "$A_HOME/t6-attributes"
acfg core.excludesFile "$A_HOME/t6-ignore"; acfg core.attributesFile "$A_HOME/t6-attributes"; acfg core.autocrlf false; acfg core.eol lf
acfg core.filemode true; acfg core.ignorecase false; acfg core.precomposeunicode false; acfg core.symlinks true
tree_world t6
t6_own="$(own_status "$TR")"
info_status "Tree 6, before the control" "$TR"
cap_control "Tree 6 control (the account sets the eight keys and no attr.tree, the mode capture of the fake git off)" open
for t6_key in core.excludesFile core.attributesFile core.autocrlf core.eol core.filemode core.ignorecase core.precomposeunicode core.symlinks; do
  cap_run "Tree 6 ($t6_key: the capture file of its read is removed after git ended)" "$t6_key" unlink
done
cap_run "Tree 5 (core.excludesFile, status 3: git prints nothing and ends with 3)" core.excludesFile status=3
cap_run "Tree 5 (core.excludesFile, label foo: one more record after git's own, of a label that git does not give)" core.excludesFile label=foo
info_status "Tree 6, after the last run" "$TR"
[ "$(own_status "$TR")" = "$t6_own" ] || fail "S1135 — premise broken (Tree 6): the account's own git status in $(basename "$TR") is not the one that it printed before the control: an arm changed what the account's own git reads"

# --- Place 1-5: a place that git resolves against the directory it runs in (Review round 9 finding cleanup-relative-global-config-hides-untracked-work; A108 addendum 8 amendment 2 J16, J17, J18, J21) -------------
# The rule (J17, rule J point 6) and the fixture are in the header. One world per account configuration (TR, TH and TU of tree_world, with scratch.md untracked in TR), one reporter run each. The account's file sits at the
# reporter checkout's parent ($W) and is no file of a clone's parent ($SCN) unless an arm puts it there; plc_clear removes the files of the last arm. The case-local TMPDIR witness of S1109 holds for every run.
PLC_I="$W/place-ignore"; echo scratch.md > "$PLC_I"   # I: an absolute ignore file that names scratch.md
plc_rel() { # var -> the relative value that the arms give the variable: one file from the reporter's checkout and another from a clone
  case "$1" in GIT_CONFIG_GLOBAL) printf '%s' '../acct.gitconfig' ;; GIT_CONFIG_SYSTEM) printf '%s' '../acct-sys.gitconfig' ;; XDG_CONFIG_HOME) printf '%s' '../xdg' ;; esac
}
plc_file() { # var -> the file of the account's configuration that the variable's place names from the reporter's checkout: at the checkout's parent
  case "$1" in GIT_CONFIG_GLOBAL) printf '%s' "$W/acct.gitconfig" ;; GIT_CONFIG_SYSTEM) printf '%s' "$W/acct-sys.gitconfig" ;; XDG_CONFIG_HOME) printf '%s' "$W/xdg/git/config" ;; esac
}
plc_abs() { # var -> the absolute value of the variable that names that same file (for XDG_CONFIG_HOME the directory above git/config)
  case "$1" in XDG_CONFIG_HOME) printf '%s' "$W/xdg" ;; *) plc_file "$1" ;; esac
}
plc_scope() { case "$1" in GIT_CONFIG_SYSTEM) printf '%s' system ;; *) printf '%s' global ;; esac; }   # the scope that git gives a value of that variable's file
plc_set() { # var value -> the arm's account sets that variable to that value
  case "$1" in GIT_CONFIG_GLOBAL) A_GLB="$2" ;; GIT_CONFIG_SYSTEM) A_SYS="$2" ;; XDG_CONFIG_HOME) A_XDG="$2" ;; esac
}
plc_account() { # name var -> a new account whose variable holds its relative place
  acct "$1"; plc_set "$2" "$(plc_rel "$2")"
}
plc_clear() { rm -rf "$W/acct.gitconfig" "$W/acct-sys.gitconfig" "$W/xdg"; }   # the files of an arm at the checkout's parent
plc_write() { # file ign|other -> a configuration file at that path: ign sets core.excludesFile to I, other sets user.name (none of the nine keys that the reporter reads)
  mkdir -p "$(dirname "$1")" || fail "S1135 — fixture: cannot make the directory of $1"
  case "$2" in
    ign) "$G" config --file "$1" core.excludesFile "$PLC_I" ;;
    *) "$G" config --file "$1" user.name place ;;
  esac || fail "S1135 — fixture: cannot write $1"
}
plc_dflt() { # -> git's default ignore file under the account's HOME, which names scratch.md (an account whose own git hides scratch.md with no key set)
  { mkdir -p "$A_HOME/.config/git" && echo scratch.md > "$A_HOME/.config/git/ignore"; } || fail "S1135 — fixture: cannot write the default ignore file under $A_HOME"
}
place_world() { # name -> the world of Tree 1 (TR, TH, TU), with scratch.md untracked in TR (otherwise TR reads due)
  tree_world "$1"; echo x > "$TR/scratch.md"
}
place_info() { # arm var scope clone main-want clone-want [same] -> J21's information first, a premise line that fails the case when it is not so: git config --show-scope --get core.excludesFile prints a record of that scope (record) or nothing (none) in the reporter's checkout and in the clone; same: and the two records are one
  local arm="$1" var="$2" sc="$3" c="$4" wm="$5" wc="$6" same="${7:-}" gm gc bad=0 val
  val="$(acct_vars | sed -n "s/^$var=//p")"
  gm="$(own_at "$MAIN" --show-scope --get core.excludesFile)"
  gc="$(own_at "$c" --show-scope --get core.excludesFile)"
  echo "S1135 premise ($arm): with $var='${val:-<unset>}', git config --show-scope --get core.excludesFile prints '$(vis "${gm:-<nothing>}")' in the reporter's checkout and '$(vis "${gc:-<nothing>}")' in $(basename "$c") (a directory under another parent)"
  case "$wm" in record) case "$gm" in "$sc"$'\t'*) ;; *) bad=1 ;; esac ;; *) [ -z "$gm" ] || bad=1 ;; esac
  case "$wc" in record) case "$gc" in "$sc"$'\t'*) ;; *) bad=1 ;; esac ;; *) [ -z "$gc" ] || bad=1 ;; esac
  [ -z "$same" ] || [ "$gm" = "$gc" ] || bad=1
  [ "$bad" = 0 ] && return 0
  fail "S1135 — premise broken ($arm): git config --show-scope --get core.excludesFile must print a record of scope $sc in the reporter's checkout ($wm) and in $(basename "$c") ($wc)${same:+, the same record in both}: on this git the place is not resolved against the directory that git runs in, so the arm proves nothing about the reporter"
  return 1
}
place_prem() { # arm clone want -> the premise line (what the account's own git status prints in the clone), and 0 when it is exactly want; else a failure with `premise broken` and 1
  local arm="$1" c="$2" want="$3" got
  got="$(own_status "$c")"
  echo "S1135 premise ($arm): the account's own git status in $(basename "$c") prints '$(flat "$got")'"
  [ "$got" = "$want" ] && return 0
  fail "S1135 — premise broken ($arm): the account's own git status in $(basename "$c") prints '$(flat "$got")', not '$(flat "$want")': the arm proves nothing about the reporter's view"
  return 1
}
plc_closed() { # arm var prem [var2] -> the premise (prem: what the account's own git status in TR must print; INFO: printed only, as the Tree arms), then one run: every view is closed (tree_closed) and standard error names the variable, and var2 as well when given
  local arm="$1" var="$2" prem="$3"
  if [ "$prem" = INFO ]; then info_status "$arm" "$TR"
  elif ! place_prem "$arm" "$TR" "$prem"; then return 0; fi
  tree_closed "$arm" "$var"
  [ -z "${4:-}" ] || grep -qiF -- "$4" <<< "$err" || fail "S1135 $arm: standard error does not name $4, the second relative place (stderr: $(printf '%s' "$err" | head -n 2))"
}
mkwtp() { # name [ref] -> a linked worktree of the reporter's own checkout on wip/726-<name>, at origin/main or at the ref given, recorded for a merged item: $p
  NI=$((NI + 1)); ISSA+=("$NI")
  rr_issue "$NI" open; rr_pr "$((NI + 1000))" closed yes "feature/$NI-x" main
  p="$W/wts/$1"
  "$G" -C "$MAIN" worktree add -q "$p" -b "wip/726-$1" "${2:-origin/main}" >/dev/null 2>&1 || { fail "S1135 — the fixture could not add the linked worktree $1 to the reporter's checkout"; return 0; }
  rr_record "$NI" worktree "$p" item
}

# Place 1, red (the finding): the account's global file is a relative place, at the checkout's parent only, and names an ignore file that hides scratch.md
plc_clear; plc_account pl1 GIT_CONFIG_GLOBAL; plc_write "$(plc_file GIT_CONFIG_GLOBAL)" ign
place_world pl1
place_info "Place 1" GIT_CONFIG_GLOBAL global "$TR" record none \
  && plc_closed "Place 1 (the finding, red at 1a1fe27: GIT_CONFIG_GLOBAL=../acct.gitconfig, a file at the checkout's parent only that sets core.excludesFile to an ignore file that names scratch.md)" GIT_CONFIG_GLOBAL '?? scratch.md'
# an unrecorded clone alone, as Tree 1's last arm: the run stays complete (the advice is no note), its evidence says why it is unverifiable, and standard error names the variable
plc_account pl1u GIT_CONFIG_GLOBAL
begin_run pl1u; ISSA=(3801); rr_issue 3801 open; mkunrec pl1u-un wip/726-s-plain; TU="$p"; echo x > "$TU/scratch.md"
if place_prem "Place 1 (an unrecorded clone alone)" "$TU" '?? scratch.md'; then
  run_acct "$SCN" "${ISSA[@]}"
  expect_rc 0 "S1135 Place 1 (an unrecorded clone alone)"
  expect_result complete "S1135 Place 1 (an unrecorded clone alone): no recorded resource, so nothing ends the run incomplete (the advice on standard error is no note)"
  ev_has "$TU" unverifiable:git "S1135 Place 1 (an unrecorded clone alone): its evidence line"
  grep -qF 'GIT_CONFIG_GLOBAL' <<< "$err" || fail "S1135 Place 1 (an unrecorded clone alone): standard error does not name GIT_CONFIG_GLOBAL (stderr: $(printf '%s' "$err" | head -n 2))"
  quiet "Place 1 (an unrecorded clone alone)"
fi

# Place 2, red (the other two members of the class, and two at once)
plc_clear; plc_account pl2s GIT_CONFIG_SYSTEM; plc_write "$(plc_file GIT_CONFIG_SYSTEM)" ign
place_world pl2s
place_info "Place 2 (GIT_CONFIG_SYSTEM)" GIT_CONFIG_SYSTEM system "$TR" record none \
  && plc_closed "Place 2 (red at 1a1fe27: GIT_CONFIG_SYSTEM=../acct-sys.gitconfig, a file at the checkout's parent only that sets core.excludesFile to an ignore file that names scratch.md)" GIT_CONFIG_SYSTEM '?? scratch.md'
plc_clear; plc_account pl2x XDG_CONFIG_HOME; plc_write "$(plc_file XDG_CONFIG_HOME)" ign
place_world pl2x
place_info "Place 2 (XDG_CONFIG_HOME)" XDG_CONFIG_HOME global "$TR" record none \
  && plc_closed "Place 2 (red at 1a1fe27: XDG_CONFIG_HOME=../xdg, GIT_CONFIG_GLOBAL unset, the file xdg/git/config at the checkout's parent only sets core.excludesFile to an ignore file that names scratch.md)" XDG_CONFIG_HOME '?? scratch.md'
plc_clear; plc_account pl2b GIT_CONFIG_GLOBAL; plc_set GIT_CONFIG_SYSTEM "$(plc_rel GIT_CONFIG_SYSTEM)"
plc_write "$(plc_file GIT_CONFIG_GLOBAL)" ign; plc_write "$(plc_file GIT_CONFIG_SYSTEM)" ign
place_world pl2b
plc_closed "Place 2 (red at 1a1fe27: two relative places at once, GIT_CONFIG_GLOBAL and GIT_CONFIG_SYSTEM, each a file at the checkout's parent only: standard error names both)" GIT_CONFIG_GLOBAL '?? scratch.md' GIT_CONFIG_SYSTEM

# Place 3, red (the closure is by the form of the place and by nothing else)
for plc_v in GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM XDG_CONFIG_HOME; do
  plc_clear; acct "pl3a-$plc_v"; plc_set "$plc_v" nowhere.gitconfig
  [ "$plc_v" != XDG_CONFIG_HOME ] || plc_set "$plc_v" nowhere
  place_world "pl3a-$plc_v"
  plc_closed "Place 3 (a, red at 1a1fe27: a relative $plc_v that names no file anywhere)" "$plc_v" INFO
done
plc_clear; plc_account pl3b GIT_CONFIG_GLOBAL; plc_write "$(plc_file GIT_CONFIG_GLOBAL)" other
place_world pl3b
plc_closed "Place 3 (b, red at 1a1fe27: GIT_CONFIG_GLOBAL=../acct.gitconfig, a file at the checkout's parent that sets none of the nine keys)" GIT_CONFIG_GLOBAL INFO
plc_clear; plc_account pl3m GIT_CONFIG_GLOBAL
place_world pl3m; plc_write "$SCN/acct.gitconfig" ign   # the file at the clone's parent and not at the checkout's
place_info "Place 3 (the mirror)" GIT_CONFIG_GLOBAL global "$TR" none record \
  && plc_closed "Place 3 (the mirror, red at 1a1fe27: the file at the clone's parent and not at the checkout's; its owner's git reads it and hides scratch.md, the reporter reads none and keeps the clone as dirty)" GIT_CONFIG_GLOBAL ''
plc_clear; acct pl3c; plc_set XDG_CONFIG_HOME "$(plc_rel XDG_CONFIG_HOME)"; plc_set GIT_CONFIG_GLOBAL "$(plc_abs GIT_CONFIG_GLOBAL)"; plc_write "$(plc_file GIT_CONFIG_GLOBAL)" ign
place_world pl3c
plc_closed "Place 3 (c, red at 1a1fe27: a relative XDG_CONFIG_HOME beside an absolute GIT_CONFIG_GLOBAL, which git reads in every directory and which makes it ignore the first: the form is tested, not git's precedence)" XDG_CONFIG_HOME ''

# Place 4, controls, green at 1a1fe27 and to stay green (nothing closes): one world, one run per account
plc_clear; acct pl4; place_world pl4
for plc_v in GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM XDG_CONFIG_HOME; do
  plc_clear; plc_write "$(plc_file "$plc_v")" ign
  acct "pl4a-$plc_v"; plc_set "$plc_v" "$(plc_abs "$plc_v")"
  place_info "Place 4 control, green now ($plc_v absolute)" "$plc_v" "$(plc_scope "$plc_v")" "$TR" record record same \
    && tree_open "Place 4 control, green now (an absolute $plc_v: the file is one file from every directory, so nothing closes)"
done
plc_clear
acct pl4ge; plc_dflt; A_GLB=''
tree_open "Place 4 control, green now (GIT_CONFIG_GLOBAL set and empty: it names no file)"
acct pl4gn; plc_dflt; A_GLB=/dev/null
tree_open "Place 4 control, green now (GIT_CONFIG_GLOBAL=/dev/null)"
acct pl4se; plc_dflt; A_SYS=''
tree_open "Place 4 control, green now (GIT_CONFIG_SYSTEM set and empty: it names no file)"
acct pl4sn; plc_dflt; A_SYS=/dev/null
tree_open "Place 4 control, green now (GIT_CONFIG_SYSTEM=/dev/null)"
acct pl4xe; plc_dflt; A_XDG=''
tree_open "Place 4 control, green now (XDG_CONFIG_HOME set and empty: git reads it as unset)"
acct pl4un; plc_dflt; A_SYS="$UNS"
tree_open "Place 4 control, green now (GIT_CONFIG_GLOBAL, GIT_CONFIG_SYSTEM and XDG_CONFIG_HOME all unset)"

# Place 5: closed at the view, not at the start. A linked worktree of the reporter's checkout is read in place, by the account's own git, which resolves a relative place against the worktree
plc_clear; plc_account pl5 GIT_CONFIG_GLOBAL; plc_write "$(plc_file GIT_CONFIG_GLOBAL)" ign
begin_run pl5; mkwtp p5-wt; P5W="$p"; echo x > "$P5W/scratch.md"
place_info "Place 5 (the linked worktree)" GIT_CONFIG_GLOBAL global "$P5W" record none \
  && place_prem "Place 5 (the linked worktree)" "$P5W" '?? scratch.md' \
  && {
    run_acct "$SCN" "${ISSA[@]}"
    expect_rc 0 "S1135 Place 5 control, green now (a linked worktree alone)"
    expect_result complete "S1135 Place 5 control, green now (a linked worktree alone): a relative GIT_CONFIG_GLOBAL closes at the first view, and no view is asked for, so nothing closes the run"
    expect_keep "$P5W" dirty "S1135 Place 5 control, green now (a linked worktree alone): the worktree's verdict is the one without the variable: its own git shows the untracked file, and the file at the checkout's parent is none of its owner's"
    expect_keep_not "$P5W" unverifiable:git "S1135 Place 5 control, green now (a linked worktree alone)"
    quiet "Place 5 control, green now (a linked worktree alone)"
  }
mkrec p5-rec wip/726-s-plain; P5C="$p"; echo x > "$P5C/scratch.md"
place_prem "Place 5 (a linked worktree and one clone: the clone)" "$P5C" '?? scratch.md' \
  && {
    run_acct "$SCN" "${ISSA[@]}"
    expect_rc 0 "S1135 Place 5 (a linked worktree and one clone, red at 1a1fe27)"
    expect_result incomplete "S1135 Place 5 (a linked worktree and one clone, red at 1a1fe27): the clone is read through a view, the first view closes, so the run ends incomplete"
    expect_keep "$P5C" unverifiable:git "S1135 Place 5 (a linked worktree and one clone, red at 1a1fe27): the clone alone is closed"
    expect_keep "$P5W" dirty "S1135 Place 5 (a linked worktree and one clone, red at 1a1fe27): the worktree keeps the verdict that it had without the clone"
    expect_keep_not "$P5W" unverifiable:git "S1135 Place 5 (a linked worktree and one clone, red at 1a1fe27): the worktree is read in place, never through a view"
    expect_no_due "S1135 Place 5 (a linked worktree and one clone, red at 1a1fe27)"
    grep -qiF -- GIT_CONFIG_GLOBAL <<< "$err" || fail "S1135 Place 5 (a linked worktree and one clone, red at 1a1fe27): standard error does not name GIT_CONFIG_GLOBAL (stderr: $(printf '%s' "$err" | head -n 2))"
    quiet "Place 5 (a linked worktree and one clone, red at 1a1fe27)"
  }
plc_clear

# --- Attr 1-3: an account attributes file that the reporter cannot name exactly (Review round 10 finding cleanup-relative-account-attributes-hide-tracked-edit; A108 addendum 8 amendment 3 J23-J30) ---------------------
# The rule (J25, rule Z point 4) and the fixture (J29) are in the header. The account's own git applies the tracked `crlf.txt eol=lf` and converts the CRLF-only change clean, so its status prints nothing (Attr 3 (b): the premise of the
# silent account). An attributes file of the account that holds `crlf.txt -text` decides `text` where the tracked file leaves it open, and an unset `text` ends every conversion (gitattributes(5): the global file has the lowest precedence, per attribute),
# so its status prints ` M crlf.txt`. A view that names the empty file for an attributes file that the reporter cannot name exactly converts it clean: a false `due` for a clone that holds a change. Nothing of this world sets core.autocrlf, so no arm of
# S1134 (Red 3 uses it) reaches the conversion by the tracked file. One world per account configuration (TR, the recorded clone of wip/726-s-attr with the CRLF-only change; TH with its role clone; TU), one reporter run each.
attr_prep() { # clone -> its crlf.txt has CRLF endings in the work tree and in the size that the index records, and no other file differs: the tracked eol=lf turns the CRLF file into the blob that the branch holds when it is added, and no setting names a conversion
  printf 'a\r\nb\r\n' > "$1/crlf.txt"
  "$G" -C "$1" add crlf.txt >/dev/null 2>&1 || fail "S1135 — the fixture could not add the CRLF work-tree file of $(basename "$1")"
  [ -z "$("$G" -C "$1" diff --cached --name-only)" ] || fail "S1135 — the fixture changed the index of $(basename "$1"): the tracked eol=lf did not turn the CRLF file into the blob that the branch holds"
  touch -t 200001010000 "$1/crlf.txt"
}
attr_world() { # name -> a scan directory with a recorded clone of wip/726-s-attr with the CRLF-only change (TR), a recorded clone with a role clone (TH) and an unrecorded clone (TU), as tree_world builds them
  begin_run "$1"
  mkrec "$1-rec" wip/726-s-attr; TR="$p"; attr_prep "$TR"
  mkrec "$1-holder" wip/726-s-plain; TH="$p"; mkrole "$TH" "$NI"
  mkunrec "$1-un" wip/726-s-plain; TU="$p"
}
attr_info() { # arm clone -> information only, in the environment of the arm: the core.attributesFile that git gives in the reporter's checkout and in the clone, and the attributes that git reads for crlf.txt in the clone
  local arm="$1" c="$2" gm gc ca kv; local -a e
  gm="$(own_at "$MAIN" --show-scope --get core.attributesFile)"
  gc="$(own_at "$c" --show-scope --get core.attributesFile)"
  e=("HOME=$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0)
  while IFS= read -r kv; do e+=("$kv"); done < <(acct_vars)
  ca="$(env "${OWN_U[@]}" "${e[@]}" "$G" -C "$c" check-attr text eol -- crlf.txt 2>&1 | tr '\n' '|')"
  echo "S1135 information ($arm): git config --show-scope --get core.attributesFile prints '$(vis "${gm:-<nothing>}")' in the reporter's checkout and '$(vis "${gc:-<nothing>}")' in $(basename "$c"); git check-attr text eol -- crlf.txt there prints '${ca:-<nothing>}'"
}
attr_closed() { # arm -> the premise first (the account's own git status in TR prints ` M crlf.txt`, else a failure: premise broken), then one run in which every view is closed (tree_closed) and standard error names core.attributesFile
  place_prem "$1" "$TR" ' M crlf.txt' || return 0
  tree_closed "$1" core.attributesFile attr
}
attr_open() { # arm want prem desc -> one run in which nothing is closed (complete; TH reads due; the evidence of TU lists no reason), and TR reads want (due, or dirty) with the premise prem
  local arm="$1"
  run_acct "$SCN" "${ISSA[@]}"
  expect_rc 0 "S1135 $arm"
  expect_result complete "S1135 $arm"
  expect_due "$TH" "S1135 $arm: the holder of a role clone"
  ev_is "$TU" none "S1135 $arm: the unrecorded clone"
  quiet "$arm"
  judge "$arm" "$TR" "$2" "$3" "$4"
}

# Attr 1, red (the finding): a relative core.attributesFile that names a file of the clone (acct-attrs: committed, clean, holds `crlf.txt -text`) and no file of the reporter's checkout
acct at1; acfg core.attributesFile acct-attrs
attr_world at1
attr_info "Attr 1" "$TR"
attr_closed "Attr 1 (the finding, red at db174fe: a relative core.attributesFile=acct-attrs, a tracked file of the clone that holds crlf.txt -text, beside a tracked .gitattributes that holds crlf.txt eol=lf)"

# Attr 2, red (the other members of the class): an absolute path whose name holds a double quote and one that holds a backslash, each a file that holds `crlf.txt -text`; and the key unset beside an
# XDG_CONFIG_HOME, an absolute directory whose name holds a double quote and whose git/attributes (git's default attributes file) holds `crlf.txt -text`
for at_v in quote backslash; do
  acct "at2-$at_v"
  case "$at_v" in
    quote) at_val="$A_HOME/at\"trs" ;;
    backslash) at_val="$A_HOME/at\\trs" ;;
  esac
  printf 'crlf.txt -text\n' > "$at_val"
  acfg core.attributesFile "$at_val"
  attr_world "at2-$at_v"
  attr_info "Attr 2 ($at_v)" "$TR"
  attr_closed "Attr 2 (red at db174fe: an absolute core.attributesFile whose name holds a $at_v, a file that holds crlf.txt -text)"
done
acct at2x; A_XDG="$A_HOME/xd\"g"; mkdir -p "$A_XDG/git"; printf 'crlf.txt -text\n' > "$A_XDG/git/attributes"
attr_world at2x
attr_info "Attr 2 (XDG_CONFIG_HOME)" "$TR"
attr_closed "Attr 2 (red at db174fe: core.attributesFile unset, XDG_CONFIG_HOME an absolute directory whose name holds a quote, its git/attributes, git's default attributes file, holds crlf.txt -text)"

# Attr 3, controls, green at db174fe and to stay green (nothing closes; each name says so)
acct at3a; printf 'crlf.txt -text\n' > "$A_HOME/acct-attrs-abs"; acfg core.attributesFile "$A_HOME/acct-attrs-abs"
attr_world at3a
attr_info "Attr 3 (a)" "$TR"
attr_open "Attr 3 (a) control, green now (core.attributesFile at an exact absolute path that holds crlf.txt -text: the view carries it)" dirty ' M crlf.txt' "the account's attributes file is carried as its owner's git reads it: -text switches off the conversion that the tracked eol=lf turns on, so the CRLF-only change keeps the clone"
acct at3b
attr_world at3b
attr_info "Attr 3 (b)" "$TR"
attr_open "Attr 3 (b) control, green now (the account silent: its default attributes file is exact and names no file)" due '' "no attributes file of the account: the tracked eol=lf converts the CRLF file, as it does for its owner, so the clone reads due"
"$G" -C "$MAIN" fetch -q origin wip/726-s-attr:refs/remotes/origin/wip/726-s-attr >/dev/null 2>&1 || fail "S1135 — the fixture could not fetch wip/726-s-attr into the reporter's checkout"
acct at3c; acfg core.attributesFile no-such-attrs
begin_run at3c; mkwtp at3c-wt origin/wip/726-s-attr; AW="$p"; attr_prep "$AW"
attr_info "Attr 3 (c)" "$AW"
if place_prem "Attr 3 (c) control, green now (a linked worktree alone: a relative core.attributesFile that names no file there)" "$AW" ''; then
  run_acct "$SCN" "${ISSA[@]}"
  expect_rc 0 "S1135 Attr 3 (c) control, green now (a linked worktree alone)"
  expect_result complete "S1135 Attr 3 (c) control, green now (a linked worktree alone): a relative core.attributesFile closes at the first view, and no view is asked for, so nothing closes the run"
  expect_due "$AW" "S1135 Attr 3 (c) control, green now (a linked worktree alone): the worktree's verdict is the one without the key: its own git resolves the relative file in the worktree, finds none and reads the tracked eol=lf alone, so the CRLF-only change is clean"
  expect_keep_not "$AW" unverifiable:git "S1135 Attr 3 (c) control, green now (a linked worktree alone)"
  quiet "Attr 3 (c) control, green now (a linked worktree alone)"
fi

# --- Conf, Own and Pipe: a clone whose config holds an include is kept, the account's command scope beats a clone's own attributes file, an attributes path that is not a regular file closes the views -------------------
# (A108 addendum 8 amendment 4 J31-J37, Review round 11 findings cleanup-clone-include-suppresses-account-attributes and cleanup-readable-default-attributes-treated-as-absent; no scenario ID is new, J36.) The rules are in the header. Red means red at
# 31a8075 (the application code is unchanged since 49ae4c3). The fixture is the Attr fixture (wip/726-s-attr, the CRLF-only change in TR) unless an arm says otherwise, and the account's attributes file is Attr 3 (a)'s: an exact absolute path whose
# file holds `crlf.txt -text`. Every arm prints the account's own `git status` of its clone as its premise, and fails with `premise broken` when it is not what the arm needs (the premise of an arm that names none is information only).

for wt in "$P5W" "$AW"; do   # the two linked worktrees of the reporter's checkout that Place 5 and Attr 3 (c) made are read in place by every later run, and each such read opens the account's attributes path: they go, so that the opens of a named pipe in a Pipe run are the clones' and the reporter's own
  "$G" -C "$MAIN" worktree remove --force "$wt" >/dev/null 2>&1 || fail "S1135 — the fixture could not remove the linked worktree $(basename "$wt") of the reporter's checkout"
done
[ "$("$G" -C "$MAIN" worktree list --porcelain | grep -c '^worktree ')" = 1 ] || fail "S1135 — fixture: the reporter's checkout still has a linked worktree"
cf_inc() { # clone tag [if] -> the clone's own config gains an include of a file that sets only user.name: include.path, or with a third word includeIf "gitdir:<the clone's directory>/".path. Premise: the account's own git reads that name through the include
  # git turns a pattern that ends in `/` into `<pattern>**` and matches it against the git directory (<clone>/.git, no trailing slash): `<clone>/` matches it, `<clone>/.git/` does not (the premise shows it)
  local c="$1" f="$A_HOME/cf-$2.cfg" key=include.path gd
  printf '[user]\n\tname = cf-%s\n' "$2" > "$f" || { fail "S1135 — the fixture could not write the file that $2 includes"; return 0; }
  if [ -n "${3:-}" ]; then
    gd="$("$G" -C "$c" rev-parse --show-toplevel)" || { fail "S1135 — the fixture could not name the directory of $2"; return 0; }
    key="includeIf.gitdir:$gd/.path"
  fi
  "$G" config --file "$c/.git/config" "$key" "$f" || { fail "S1135 — the fixture could not add the include of $2 to the config of $(basename "$c")"; return 0; }
  [ "$(own_at "$c" --get user.name)" = "cf-$2" ] || fail "S1135 — premise broken (the include of $2): the account's own git does not read user.name 'cf-$2' through the include in the config of $(basename "$c"), so the include is not live"
}

# Conf 1 to 4, one run (the account's exact absolute attributes file, `crlf.txt -text`): a clone whose own config holds an include is kept with the reason unread:config, whatever the file that it includes sets
acct cf1; printf 'crlf.txt -text\n' > "$A_HOME/acct-attrs-abs"; acfg core.attributesFile "$A_HOME/acct-attrs-abs"
begin_run cf1
mkrec cf1-inc wip/726-s-attr; CF_INC="$p"; attr_prep "$CF_INC"; cf_inc "$CF_INC" inc                  # Conf 1 (a): include.path
mkrec cf1-if wip/726-s-attr; CF_IF="$p"; attr_prep "$CF_IF"; cf_inc "$CF_IF" if if                    # Conf 1 (b): includeIf "gitdir:<the clone's directory>/".path (J36 words it with the git directory: that pattern never matches on this git)
mkplain cf1-seen; CF_SEEN="$p"; cf_inc "$CF_SEEN" seen                                                # Conf 1 (a), the view still read: an untracked file beside the include
mkrec cf1-fm wip/726-s-plain; CF_FM="$p"; own_set "$CF_FM" filemode false; chmod +x "$CF_FM/f"         # Conf 2: the clone's own false, then an include that sets true (S1113 arm 7's fixture, the other way round)
printf '[core]\n\tfilemode = true\n' > "$A_HOME/cf-fm.cfg"
"$G" config --file "$CF_FM/.git/config" include.path "$A_HOME/cf-fm.cfg" || fail "S1135 — the fixture could not add the include of cf1-fm to its config"
mkrec cf1-holder wip/726-s-plain; CF_H="$p"; mkrole "$CF_H" "$NI"; cf_inc "$rcl" role                  # Conf 3: a role clone with an include, its holder with none
mkrec cf1-hinc wip/726-s-plain; CF_HX="$p"; mkrole "$CF_HX" "$NI"; cf_inc "$CF_HX" hinc                # Conf 3 (beyond J36, the trap of J37): the holder with the include, its role clone with none
mkunrec cf1-un wip/726-s-plain; CF_UN="$p"; cf_inc "$CF_UN" un                                        # Conf 3: an unrecorded clone with an include
mkrec cf1-ctl wip/726-s-attr; CF_CTL="$p"; attr_prep "$CF_CTL"                                        # Conf 4 controls: no include
mkrec cf1-hctl wip/726-s-plain; CF_HC="$p"; mkrole "$CF_HC" "$NI"
mkunrec cf1-uc wip/726-s-plain; CF_UC="$p"
attr_info "Conf" "$CF_INC"
run_ok "Conf run"
judge "Conf 1 (a, red at 31a8075: TR's own config gains include.path of a file that sets only user.name)" "$CF_INC" keep:unread:config ' M crlf.txt' "a clone whose own config holds an include is kept: its owner's git reads the account's -text and shows the change, a view that took the empty file for it converts the change clean and reads due"
judge "Conf 1 (b, red at 31a8075: the same through includeIf gitdir:<the clone's directory>/)" "$CF_IF" keep:unread:config ' M crlf.txt' "an includeIf is an include: the clone is kept"
judge "Conf 1 (a, red at 31a8075 for the word: a plain clone with an include and an untracked file)" "$CF_SEEN" keep:unread:config '?? scratch.md' "the clone is kept for its include"
expect_keep "$CF_SEEN" dirty "S1135 Conf 1 (a, green now: the view is still built and read): the untracked file is a reason beside unread:config"
judge "Conf 2 (red at 31a8075: the clone's own core.filemode=false, then include.path of a file that sets core.filemode=true)" "$CF_FM" keep:unread:config ' M f' "the include after the clone's own false decides the boolean for its owner's git: a view that reads the own false only sees no mode change and reads due"
judge "Conf 3 (red at 31a8075: a role clone whose config holds an include, its holder's own config none)" "$CF_H" keep:role-clone:unread '' "the role clone is not read whole: its holder reads role-clone:unread"
expect_keep_not "$CF_H" unread:config "S1135 Conf 3 (a role clone with an include): the include is the role clone's, so the holder reads role-clone:unread and no unread:config of its own"
judge "Conf 3 (beyond J36, J37's trap, red at 31a8075: the holder's own config holds the include, its role clone none)" "$CF_HX" keep:unread:config '' "the holder's own include is its own word, saved before the role clones are read"
expect_keep_not "$CF_HX" role-clone:unread "S1135 Conf 3 (the holder with the include, its role clone with none): the role clone holds no include, so its holder reads no role-clone:unread"
ev_has "$CF_UN" unread:config "S1135 Conf 3 (red at 31a8075: an unrecorded clone with an include under --scan): its evidence line lists the word"
judge "Conf 4 control, green now (Attr 3 (a) without the include)" "$CF_CTL" dirty ' M crlf.txt' "no include: the account's file is carried, -text switches off the tracked conversion, the change keeps the clone"
expect_keep_not "$CF_CTL" unread:config "S1135 Conf 4 control, green now (no include): a clone with no include never reads unread:config"
expect_due "$CF_HC" "S1135 Conf 4 control, green now (a holder of a role clone, no include anywhere)"
ev_is "$CF_UC" none "S1135 Conf 4 control, green now (an unrecorded clone with no include)"

# Conf 1 (c): a config that `git config --file` cannot read as data. A run of its own: the clone's own origin cannot be read either, so a recorded clone also reads unverifiable:ls-remote and the run ends incomplete (not asserted)
acct cf1c; printf 'crlf.txt -text\n' > "$A_HOME/acct-attrs-abs"; acfg core.attributesFile "$A_HOME/acct-attrs-abs"
begin_run cf1c
mkplain cf1c-bad; CF_BAD="$p"
printf '[unterminated\n' >> "$CF_BAD/.git/config"   # after mkrec: its recording runs git in the clone
if "$G" config --file "$CF_BAD/.git/config" --no-includes --list --name-only >/dev/null 2>&1; then fail "S1135 — fixture: git config --file reads the config of cf1c-bad, a line of which does not parse"; fi
info_status "Conf 1 (c)" "$CF_BAD"
run_acct "$SCN" "${ISSA[@]}"
expect_rc 0 "S1135 Conf 1 (c)"
quiet "Conf 1 (c)"
expect_keep "$CF_BAD" unread:config "S1135 Conf 1 (c, red at 31a8075: a config that git config --file cannot read): the clone is kept, the word is among its reasons"
expect_keep "$CF_BAD" dirty "S1135 Conf 1 (c, green now): the view is still built and read, so the untracked file is a reason beside it"

# Own 1 and 2: the account's value of core.attributesFile where it is of scope command beats the clone's own (git reads the command line after every file); a global or system value does not
ow_own() { # clone -> its own config names core.attributesFile as the empty regular file of the account's home (an exact absolute path, no include)
  "$G" config --file "$1/.git/config" core.attributesFile "$A_HOME/empty-attrs" || fail "S1135 — the fixture could not write core.attributesFile into the config of $(basename "$1")"
  [ -f "$A_HOME/empty-attrs" ] && [ ! -s "$A_HOME/empty-attrs" ] || fail "S1135 — fixture: $A_HOME/empty-attrs is not an empty regular file"
}
acct ow1; printf 'crlf.txt -text\n' > "$A_HOME/acct-attrs-abs"; : > "$A_HOME/empty-attrs"; A_CNT="core.attributesFile=$A_HOME/acct-attrs-abs"
attr_world ow1; ow_own "$TR"
attr_info "Own 1" "$TR"
attr_open "Own 1 (red at 31a8075: the account's attributes file in scope command, the clone's own core.attributesFile the empty file)" dirty ' M crlf.txt' "the command scope wins over the clone's own value, so the account's -text switches off the tracked conversion and the change keeps the clone; a view that took the clone's own empty file converts it clean and reads due"
acct ow2; printf 'crlf.txt -text\n' > "$A_HOME/acct-attrs-abs"; : > "$A_HOME/empty-attrs"; acfg core.attributesFile "$A_HOME/acct-attrs-abs"
attr_world ow2; ow_own "$TR"
attr_info "Own 2" "$TR"
attr_open "Own 2 control, green now (the same file in the account's global scope, the clone's own core.attributesFile the empty file)" due '' "the clone's own value wins over a global one, the tracked eol=lf converts the CRLF file, as it does for its owner; a view that lets every account scope beat the clone's own reads dirty"
expect_keep_not "$TR" unread:config "S1135 Own 2 control, green now (no include in any config): the clone reads no unread:config"

# Pipe 1 to 3: the account's attributes path (the exact value, or git's exact default $XDG_CONFIG_HOME/git/attributes) names an entry that exists and is not a regular file: no view is read (J33 (b)); an entry that git follows to a regular file is that file, and a link to nothing is no entry
PP_DEF=''
pp_world() { # name -> a new account whose XDG_CONFIG_HOME is an absolute directory of its home with git/ made and nothing at git's default attributes path: $PP_DEF
  acct "$1"; A_XDG="$A_HOME/xdg"; mkdir -p "$A_XDG/git" || fail "S1135 — the fixture could not make $A_XDG/git"
  PP_DEF="$A_XDG/git/attributes"
}
pipe_writer() { # fifo log -> (the body of a background job) every open of the fifo for reading is served with `crlf.txt -text`: the open, one `x` in the log, the data, the close. It ends when the fifo is gone, and by pipe_off's kill while it waits in an open
  local p="$1" l="$2"
  trap '' PIPE
  while [ -p "$p" ]; do
    { exec 3> "$p"; } 2>/dev/null || break
    printf 'x' >> "$l"
    printf 'crlf.txt -text\n' >&3 2>/dev/null
    exec 3>&-
  done
}
pipe_on() { # path -> a named pipe at that path and its writer, started in the background: its pid is PIPE_PID, its log PIPE_LOG (one byte for each open that it served)
  [ -z "$PIPE_PID" ] || { fail "S1135 — fixture: the writer of an earlier named pipe still runs"; return 1; }
  { mkfifo "$1" && [ -p "$1" ]; } 2>/dev/null || { fail "S1135 — fixture: mkfifo could not make a named pipe at ${1//"$W"/…}"; return 1; }
  PIPE_LOG="$W/pipe-opens.log"; : > "$PIPE_LOG"
  pipe_writer "$1" "$PIPE_LOG" </dev/null >/dev/null 2>&1 &
  PIPE_PID=$!
}
pipe_opens() { local n; n="$(wc -c < "$PIPE_LOG")"; echo $((n)); }   # the opens that the writer has served so far
pipe_closed() { # arm prem -> the premise (prem: what the account's own git status in TR must print; INFO: printed only), then one run in which every view is closed (tree_closed, standard error naming core.attributesFile) and the reporter opened the pipe not once
  local arm="$1" prem="$2" before after
  if [ "$prem" = INFO ]; then info_status "$arm" "$TR"
  elif ! place_prem "$arm" "$TR" "$prem"; then return 0; fi
  before="$(pipe_opens)"
  tree_closed "$arm" core.attributesFile attr
  after="$(pipe_opens)"
  echo "S1135 information ($arm): the named pipe served $((after - before)) opens during the reporter's run; the fake git logged $(rr_ctx_calls "$MAIN" "$LEAK" | awk -F'\t' '$1 == "own" && $2 == "status"' | wc -l | tr -d ' ') status calls in the reporter's checkout and its worktrees and $(rr_ctx_calls "$MAIN" "$LEAK" | awk -F'\t' '$1 == "view" && $2 == "status"' | wc -l | tr -d ' ') on a view"
  [ "$after" = "$before" ] || fail "S1135 $arm: the reporter opened the named pipe ($((after - before)) opens served during its run): it never opens an entry that is not a regular file (a pipe gives each open its own bytes, and a pipe with no writer stops the run), and no linked worktree of its checkout is read in place in this run"
}
# Pipe 1, red (finding 2): git's default attributes path holds a named pipe whose writer gives `crlf.txt -text` to every open; the premise is ` M crlf.txt` (the account's own git reads the writer's bytes)
pp_world pp1; attr_world pp1
if pipe_on "$PP_DEF"; then
  attr_info "Pipe 1" "$TR"
  pipe_closed "Pipe 1 (red at 31a8075: core.attributesFile unset, XDG_CONFIG_HOME an absolute directory, git/attributes a named pipe whose writer gives crlf.txt -text)" ' M crlf.txt'
fi
pipe_off
# Pipe 1, explicit: the same pipe named by an exact absolute core.attributesFile (at 31a8075 the view opens it: the writer serves it, the verdict is keep ... dirty in a complete run)
acct pp1e; acfg core.attributesFile "$A_HOME/attrs-fifo"; attr_world pp1e
if pipe_on "$A_HOME/attrs-fifo"; then
  attr_info "Pipe 1 (explicit)" "$TR"
  pipe_closed "Pipe 1 (explicit, red at 31a8075: core.attributesFile an exact absolute path that names the named pipe)" ' M crlf.txt'
fi
pipe_off
# Pipe 2, red (the kind, not the content): a directory at git's default attributes path; the premise is information only (what this git reads from a directory is not asserted)
pp_world pp2; mkdir "$PP_DEF" || fail "S1135 — the fixture could not make the directory $PP_DEF"
attr_world pp2
attr_info "Pipe 2" "$TR"
info_status "Pipe 2" "$TR"
tree_closed "Pipe 2 (red at 31a8075: core.attributesFile unset, git/attributes a directory)" core.attributesFile attr
# Pipe 3, controls, green at 31a8075 and to stay green: the test follows a link as git's open does
pp_world pp3a; printf 'crlf.txt -text\n' > "$A_HOME/real-attrs"; ln -s "$A_HOME/real-attrs" "$PP_DEF" || fail "S1135 — the fixture could not make the link $PP_DEF"
attr_world pp3a
attr_info "Pipe 3 (a)" "$TR"
attr_open "Pipe 3 (a) control, green now (git/attributes a link to a regular file that holds crlf.txt -text: the link is that file)" dirty ' M crlf.txt' "the entry is a regular file through a link: the account's -text is carried, the change keeps the clone"
expect_keep_not "$TR" unread:config "S1135 Pipe 3 (a) control, green now (no include in any config): the clone reads no unread:config"
pp_world pp3b; ln -s "$A_HOME/no-such-attrs" "$PP_DEF" || fail "S1135 — the fixture could not make the link $PP_DEF"
attr_world pp3b
attr_info "Pipe 3 (b)" "$TR"
attr_open "Pipe 3 (b) control, green now (git/attributes a link to nothing: no entry, so no file that the account's git reads)" due '' "a link to nothing is no entry: git's open fails and reads no attributes, the tracked eol=lf converts, the clone reads due"
expect_keep_not "$TR" unread:config "S1135 Pipe 3 (b) control, green now (no include in any config): the clone reads no unread:config"

# --- Pre 1 and Pre 2: the account's core.precomposeunicode crosses where the clone's own configuration gives none (Review round 12; A108 addendum 8 amendment 5 J39 point 6 (c), J40, J45; the header has the rule) -------------------
# macOS only: where the account's own git prints nothing for Pre 1's clone, both arms are dropped with a printed line and count for nothing. A name in decomposed form (`e`, U+0301, `.txt`: the bytes 65 cc 81 2e 74 78 74) is
# written into a tracked .gitignore of the published branch wip/726-s-prec, and each clone holds an untracked file of that name with content. The account's own git, with core.precomposeunicode=true, precomposes the name that it reads from
# the file system (c3 a9 for 65 cc 81), which the decomposed pattern does not match: `??`. A view that holds no line for the key compares the name as the file system gave it, matches the pattern and reads the clone clean.
PRE_NAME="$(printf 'e\314\201.txt')"
[ "$(printf '%s' "$PRE_NAME" | od -An -tx1 | tr -d ' \n')" = 65cc812e747874 ] || fail "S1135 — fixture: the name of the Pre arms is not the bytes 65 cc 81 2e 74 78 74"
if seed_branch b-prec && printf '%s\n' "$PRE_NAME" > "$SEED/.gitignore" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "a tracked .gitignore that holds a name in decomposed form" && rr_push_ref "$SEED" wip/726-s-prec; then :
else fail "S1135 — the fixture could not publish the branch wip/726-s-prec"; fi
acct pre1; acfg core.precomposeunicode true   # the account's global value: its own git precomposes the names that it reads from the file system
begin_run pre1
mkrec pre1-silent wip/726-s-prec; PR1="$p"; own_set "$PR1" precomposeunicode unset   # Pre 1: git clone writes core.precomposeunicode=true on macOS; the clone's own config is made silent on the key
mkrec pre1-false wip/726-s-prec; PR2="$p"; own_set "$PR2" precomposeunicode false    # Pre 2: the clone's own false against the account's true
printf 'work\n' > "$PR1/$PRE_NAME"; printf 'work\n' > "$PR2/$PRE_NAME"
{ [ -f "$PR1/$PRE_NAME" ] && [ -f "$PR2/$PRE_NAME" ] && grep -qxF -- "$PRE_NAME" "$PR1/.gitignore" && grep -qxF -- "$PRE_NAME" "$PR2/.gitignore"; } || fail "S1135 — fixture: a Pre clone lacks the untracked file of decomposed name or the tracked .gitignore that holds it"
[ "$(own_bool "$PR1" precomposeunicode)" = true ] || fail "S1135 — fixture: the account's own git does not read core.precomposeunicode 'true' in pre1-silent, whose own config is silent and whose account sets true (it reads '$(own_bool "$PR1" precomposeunicode)')"
[ "$(own_bool "$PR2" precomposeunicode)" = false ] || fail "S1135 — fixture: the account's own git does not read core.precomposeunicode 'false' in pre1-false, whose own config sets false against the account's true (it reads '$(own_bool "$PR2" precomposeunicode)')"
pre_probe="$(own_status "$PR1")"
case "$pre_probe" in
  '') PRE_ON=no ;;
  '?? '*) case "$pre_probe" in *$'\n'*) PRE_ON=bad ;; *) PRE_ON=yes ;; esac ;;
  *) PRE_ON=bad ;;
esac
case "$PRE_ON" in
  yes)
    run_ok "Pre"
    judge "Pre 1 (red at c9a3ccf: the clone's own config is silent on core.precomposeunicode, the account's global value is true, a tracked .gitignore holds a name in decomposed form and an untracked file has that name)" "$PR1" dirty "$pre_probe" "its owner's git precomposes the name that the file system gives, the decomposed pattern does not match it, and the file is untracked; a view that holds no line for the key compares the name as the file system gave it, matches the pattern and reads the clone clean: a false due"
    judge "Pre 2 control, green now (the clone's own core.precomposeunicode=false against the account's true)" "$PR2" due '' "the clone's own value wins for its owner's git, which compares the name as given and reads the file as ignored; a view that lets the account's global value beat the clone's own precomposes and keeps the clone"
    ;;
  no)
    echo "S1135 premise (Pre 1): the account's own git status in $(basename "$PR1") prints '<nothing>'"
    echo "S1135 Pre 1 and Pre 2: dropped, and they count for nothing: with core.precomposeunicode=true the account's own git reads the file of decomposed name as ignored by the decomposed pattern, so this git does not precompose or this file system gives the name in another form than it was written ($("$G" --version), $(uname -s))"
    ;;
  *)
    echo "S1135 premise (Pre 1): the account's own git status in $(basename "$PR1") prints '$(flat "$pre_probe")'"
    fail "S1135 — premise broken (Pre 1): the account's own git status in $(basename "$PR1") prints '$(flat "$pre_probe")', neither nothing nor one ?? line: the arm proves nothing about the view"
    ;;
esac

# --- Env 1 to Env 7: the environment that selects what git reads (Review round 13, finding cleanup-alternate-index-hides-staged-work; A108 addendum 8 amendment 6 J46-J51, rule Z point 7, J50; the header has the rule) ---------------
# Red means red at 22452d2, where no preflight exists (the application code is unchanged since): the reporter runs, reads each clone through a view that names the default index, objects and refs, and prints `due`.
# Every arm runs the reporter once over the same two recorded clones, env-k (the published branch wip/726-s-idx: tracked.txt) and env-p (the plain branch), both clean for their owner's git, so that a run which closes holds both and a control reads both `due`.
# A closing arm asserts what J47 points 1 and 2 and J50 name: exit 0, the whole report exactly `result=incomplete`, one standard-error line with `unverifiable:git` that names the blocking variables, no git call at all (the floor and the names of J48 are
# checked before git is asked for anything), or, where the arm is about git's own inventory of names, exactly one call of `rev-parse --local-env-vars` and no repository call. Each arm prints one line: the git version, the selectors, the reporter's exit status,
# its report, the due lines, the inventory calls and the repository calls (a repository call is every call of the fake git's log that is not the inventory). A failed premise fails the arm and no reporter run follows it.
EVFX="$W/envfx"; rm -rf "$EVFX"; mkdir -p "$EVFX/quarantine" "$EVFX/objects" "$EVFX/no-templates" "$EVFX/no-ceiling" || fail "S1135 — the fixture could not make $EVFX"
: > "$EVFX/graft"; : > "$EVFX/attr-global"; : > "$EVFX/attr-system"
GITV="$("$G" --version)"; GITV="${GITV#git version }"
unset RR_GIT_MODE RR_INV_ACTION RR_CAPTURE_KEY RR_CAPTURE_ACTION   # the fake git acts only where an arm names a mode
if seed_branch b-idx && printf 'original\n' > "$SEED/tracked.txt" \
    && "$G" -C "$SEED" add . >/dev/null 2>&1 && "$G" -C "$SEED" commit -q -m "a tracked file for the Env arms" && rr_push_ref "$SEED" wip/726-s-idx; then :
else fail "S1135 — the fixture could not publish the branch wip/726-s-idx"; fi
acct env
begin_run env
mkrec env-k wip/726-s-idx; EK="$p"
mkrec env-p wip/726-s-plain; EP="$p"
{ [ "$(cat "$EK/tracked.txt" 2>/dev/null)" = original ] && [ -d "$EK/.git/info" ]; } || fail "S1135 — fixture: env-k lacks tracked.txt with the content 'original' or an info directory"
ENV_BASE="$(compgen -e | grep -E '^(GIT_|RR_)' | LC_ALL=C sort | tr '\n' ' ')"   # the exported GIT_ and RR_ variables before the first Env arm: no arm may leave one behind or take one away
is_inv() { # arguments of a git call as one string -> 0 when it is the call that asks git for its repository-local names: rev-parse and --local-env-vars among the words
  case " $1 " in *" rev-parse "*) case " $1 " in *" --local-env-vars "*) return 0 ;; esac ;; esac
  return 1
}
word_count() { # word text -> how many times the word stands in the text as a whole word (a name ends at anything that is not a letter, a digit or an underscore)
  printf '%s\n' "$2" | tr -c 'A-Za-z0-9_\n' ' ' | tr ' ' '\n' | grep -cx -- "$1"
}
ids() { printf '%s\n' "$1" | cut -c1-12 | tr '\n' ' '; }   # object names, shortened, on one line
env_show() { local s='' kv; for kv in "$@"; do s="$s${s:+ }${kv//"$W"/…}"; done; printf '%s' "${s:-<none>}"; }   # the selectors of an arm on one line
env_first_repo_call() { awk -F'\t' '$4 !~ /(^| )rev-parse( |$)/ || $4 !~ /(^| )--local-env-vars( |$)/ { print substr($4, 1, 70); exit }' "$FIX/git-ctx.txt"; }   # the first call of the last run that is not the inventory
own_git() { # clone [NAME=value]... -- git-args... -> $own_out (standard output and error together) and $own_rc of the account's own git in the clone, in the reporter's environment (as own_status) plus the variables given
  local c="$1" kv; local -a e
  shift
  e=("HOME=$A_HOME" LC_ALL=C GIT_OPTIONAL_LOCKS=0)
  while IFS= read -r kv; do e+=("$kv"); done < <(acct_vars)
  while [ "$#" -gt 0 ] && [ "$1" != -- ]; do e+=("$1"); shift; done
  [ "$#" -eq 0 ] || shift
  own_out="$(env "${OWN_U[@]}" "${e[@]}" "$G" -C "$c" "$@" 2>&1)"; own_rc=$?
}
env_leak_check() { # arm -> a failure when the arm left a GIT_ or RR_ variable behind or took one away, or the case's two baseline values changed
  local now; now="$(compgen -e | grep -E '^(GIT_|RR_)' | LC_ALL=C sort | tr '\n' ' ')"
  [ "$now" = "$ENV_BASE" ] || fail "S1135 Env $1 — fixture: the exported GIT_ and RR_ variables of the case are '$now' after the arm, they were '$ENV_BASE' before the Env arms"
  { [ "${GIT_ATTR_NOSYSTEM-<unset>}" = 1 ] && [ "${GIT_CONFIG_SYSTEM-<unset>}" = /dev/null ]; } || fail "S1135 Env $1 — fixture: GIT_ATTR_NOSYSTEM or GIT_CONFIG_SYSTEM is not at the baseline of the case after the arm"
}
env_run() { # [NAME=value]... -> the reporter runs once over the items of begin_run with those variables exported for this run only (then unset; GIT_ATTR_NOSYSTEM is back at 1): $out $err $rc, and of the fake git's log of the run $n_all calls, $n_inv of them the inventory, $n_repo the others, $n_due due lines
  local kv
  for kv in "$@"; do
    # shellcheck disable=SC2163
    export "$kv"
  done
  run_acct "$SCN" "${ISSA[@]}" </dev/null
  for kv in "$@"; do unset "${kv%%=*}"; done
  export GIT_ATTR_NOSYSTEM=1
  n_all="$(awk 'END { print NR }' "$FIX/git-ctx.txt")"
  n_inv="$(awk -F'\t' '$4 ~ /(^| )rev-parse( |$)/ && $4 ~ /(^| )--local-env-vars( |$)/ { n++ } END { print n + 0 }' "$FIX/git-ctx.txt")"
  n_repo=$((n_all - n_inv))
  n_due="$(printf '%s\n' "$out" | grep -c '^due ')"
}
env_closed() { # arm want-inventory-calls blocking-names distinctive-values once|any [NAME=value]... -> the reporter runs once with those variables set and the run closes before any repository is read (J47 points 1 and 2): one failure line for every condition that does not hold
  local arm="$1" winv="$2" names="$3" novals="$4" times="$5" bad='' n v c shown; shift 5
  env_run "$@"
  shown="${out//"$W"/…}"
  echo "S1135 Env $arm: git $GITV; selectors $(env_show "$@"); reporter exit $rc, report '$(flat "$shown" | cut -c1-90)', due lines $n_due, inventory calls $n_inv, repository calls $n_repo"
  [ "$rc" = 0 ] || bad="$bad; exit $rc, not 0"
  [ "$out" = result=incomplete ] || bad="$bad; the report is not exactly result=incomplete"
  [ "$n_due" = 0 ] || bad="$bad; $n_due due lines"
  c="$(printf '%s\n' "$err" | grep -c 'unverifiable:git')"
  [ "$c" = 1 ] || bad="$bad; $c lines of standard error carry unverifiable:git, not one"
  # shellcheck disable=SC2086
  for n in $names; do
    c="$(word_count "$n" "$err")"
    if [ "$times" = once ]; then [ "$c" = 1 ] || bad="$bad; standard error names $n $c times, not once"
    else [ "$c" -ge 1 ] || bad="$bad; standard error does not name $n"; fi
  done
  # shellcheck disable=SC2086
  for v in $novals; do
    case "$out"$'\n'"$err" in *"$v"*) bad="$bad; the value $v is printed" ;; esac
  done
  [ "$n_inv" = "$winv" ] || bad="$bad; $n_inv inventory calls, not $winv"
  [ "$n_repo" = 0 ] || bad="$bad; $n_repo repository calls, not 0 (the first: $(env_first_repo_call))"
  [ -z "$bad" ] || fail "S1135 Env $arm: ${bad#; }"
  env_leak_check "$arm"
}
env_unnamed() { # arm name... -> a failure for each name that standard error of the last run names: a variable that is not set in the run blocks nothing
  local arm="$1" n; shift
  for n in "$@"; do [ "$(word_count "$n" "$err")" = 0 ] || fail "S1135 Env $arm: standard error names $n, which is not set in this run"; done
}
env_carried() { # arm inventory(yes|no) [NAME=value]... -> control: the reporter runs once with those variables set and reads both clones as it does without them, due and complete (green now); with yes it also asserts that git's list of names was asked for once, as the first call (red now)
  local arm="$1" inv="$2" bad='' badinv='' c first rs; shift 2
  env_run "$@"
  rs="$(printf '%s\n' "$out" | grep '^result=' | tr '\n' ' ')"; rs="${rs% }"
  echo "S1135 Env $arm: git $GITV; selectors $(env_show "$@"); reporter exit $rc, due lines $n_due, report line '${rs:-<none>}', inventory calls $n_inv, repository calls $n_repo"
  [ "$rc" = 0 ] || bad="$bad; exit $rc, not 0"
  [ "$(printf '%s\n' "$out" | grep -cx 'result=complete')" = 1 ] || bad="$bad; the report does not hold one result=complete line"
  for c in "$EK" "$EP"; do
    case "$(rr_verdict "$c" | head -n 1)" in due\ *) ;; *) bad="$bad; $(basename "$c") is not due: '$(rr_verdict "$c" | head -n 1 | cut -c1-90)'" ;; esac
  done
  [ "$(printf '%s\n' "$err" | grep -c 'unverifiable:git')" = 0 ] || bad="$bad; standard error carries unverifiable:git: $(printf '%s' "$err" | head -n 1 | cut -c1-120)"
  [ "$n_repo" -gt 0 ] || bad="$bad; no repository was read"
  [ -z "$bad" ] || fail "S1135 Env $arm: ${bad#; }"
  if [ "$inv" = yes ]; then
    [ "$n_inv" = 1 ] || badinv="$badinv; git was asked for its list of variable names $n_inv times, not once"
    first="$(awk -F'\t' 'NR == 1 { print $4 }' "$FIX/git-ctx.txt")"
    is_inv "$first" || badinv="$badinv; the first git call is '${first:0:60}', not the list of names"
    [ -z "$badinv" ] || fail "S1135 Env $arm (the inventory of names, red at 22452d2): ${badinv#; }"
  fi
  quiet "Env $arm"
  env_leak_check "$arm"
}

# Env 1: the alternate index (the finding). env-k holds a distinct blob only in .git/info/draft-index, an index that git itself wrote, and its work-tree file is back at the content of HEAD: the account's own git, with the selector, reports `MM tracked.txt`;
# the default index, which a view of the clone copies, says nothing. The reporter is given the same absolute selection. The paired control leaves the selector alone: the file under info does not hold the clone back (rule L lists info), both clones are due.
EIDX="$EK/.git/info/draft-index"; EV_PREM=yes
env GIT_INDEX_FILE="$EIDX" "$G" -C "$EK" read-tree HEAD >/dev/null 2>&1 || { fail "S1135 — the fixture could not read HEAD into the alternate index of env-k"; EV_PREM=no; }
printf 'staged\n' > "$EK/tracked.txt"
env GIT_INDEX_FILE="$EIDX" "$G" -C "$EK" add tracked.txt >/dev/null 2>&1 || { fail "S1135 — the fixture could not stage tracked.txt in the alternate index of env-k"; EV_PREM=no; }
printf 'original\n' > "$EK/tracked.txt"
b_head="$("$G" -C "$EK" rev-parse HEAD:tracked.txt 2>&1)"
own_git "$EK" -- ls-files -s -- tracked.txt; b_def="$(awk '{ print $2 }' <<<"$own_out")"; x_ld=$own_rc
own_git "$EK" "GIT_INDEX_FILE=$EIDX" -- ls-files -s -- tracked.txt; b_alt="$(awk '{ print $2 }' <<<"$own_out")"; x_la=$own_rc
own_git "$EK" -- status --porcelain --untracked-files=normal --ignore-submodules=all; s_def="$own_out"; x_sd=$own_rc
own_git "$EK" "GIT_INDEX_FILE=$EIDX" -- status --porcelain --untracked-files=normal --ignore-submodules=all; s_alt="$own_out"; x_sa=$own_rc
echo "S1135 premise (Env 1): git $GITV; selector GIT_INDEX_FILE=${EIDX//"$W"/…}; the account's own git status in env-k: default index exit $x_sd prints '$(flat "$s_def")', alternate index exit $x_sa prints '$(flat "$s_alt")'; blobs of tracked.txt: HEAD ${b_head:0:12}, default index ${b_def:0:12} (ls-files exit $x_ld), alternate index ${b_alt:0:12} (ls-files exit $x_la)"
bad=''
{ [ "$x_sd" = 0 ] && [ "$x_sa" = 0 ]; } || bad="$bad; status exits $x_sd with the default index and $x_sa with the alternate, not 0 and 0"
[ -z "$s_def" ] || bad="$bad; the default index shows '$(flat "$s_def")', not nothing"
[ "$s_alt" = 'MM tracked.txt' ] || bad="$bad; the alternate index shows '$(flat "$s_alt")', not 'MM tracked.txt'"
{ [ "$x_ld" = 0 ] && [ "$x_la" = 0 ]; } || bad="$bad; ls-files exits $x_ld and $x_la, not 0 and 0"
{ [ -n "$b_head" ] && [ "$b_def" = "$b_head" ]; } || bad="$bad; the default index names blob '${b_def:0:12}', not the committed blob '${b_head:0:12}'"
{ [ -n "$b_alt" ] && [ "$b_alt" != "$b_head" ]; } || bad="$bad; the alternate index names '${b_alt:0:12}', not a blob other than the committed one"
if [ -n "$bad" ] || [ "$EV_PREM" = no ]; then
  fail "S1135 — premise broken (Env 1): ${bad#; }: the arm proves nothing about the reporter"
else
  env_closed "1 (alternate index, red at 22452d2: a view copies the default index, the owner's git reads the alternate; the report is a false due)" 0 GIT_INDEX_FILE '' any "GIT_INDEX_FILE=$EIDX"
  env_carried "1 control, green now (the same clone, the selector unset: the file under info holds nothing back)" no
  { [ -d "$EK" ] && [ -f "$EIDX" ]; } || fail "S1135 Env 1 control: the clone or its alternate index is gone after the run"
fi

# Env 2: one selector in each run, each of them a name that the floor or J48 closes, with a value that is a plausible one (an absolute path, the default of the reporter's checkout, a false-looking Boolean). The arms are policy only: a selector that this git
# ignores still closes (J50), and no arm asserts what git does with it. No git call is made at all: the inventory is asked for only when the floor and the names of J48 pass.
EV_TABLE=(
  "GIT_DIR|GIT_DIR=$MAIN/.git"
  "GIT_COMMON_DIR|GIT_COMMON_DIR=$MAIN/.git"
  "GIT_WORK_TREE|GIT_WORK_TREE=$MAIN"
  "GIT_IMPLICIT_WORK_TREE|GIT_IMPLICIT_WORK_TREE=0"
  "GIT_OBJECT_DIRECTORY (the object directory of the reporter's checkout)|GIT_OBJECT_DIRECTORY=$MAIN/.git/objects"
  "GIT_OBJECT_DIRECTORY (another, empty directory)|GIT_OBJECT_DIRECTORY=$EVFX/objects"
  "GIT_ALTERNATE_OBJECT_DIRECTORIES|GIT_ALTERNATE_OBJECT_DIRECTORIES=$ORIGIN/objects"
  "GIT_GRAFT_FILE|GIT_GRAFT_FILE=$EVFX/graft"
  "GIT_REPLACE_REF_BASE (the default prefix)|GIT_REPLACE_REF_BASE=refs/replace/"
  "GIT_NAMESPACE|GIT_NAMESPACE=sdg-env-ns"
  "GIT_REFERENCE_BACKEND (files)|GIT_REFERENCE_BACKEND=files"
  "GIT_REF_PARANOIA (1)|GIT_REF_PARANOIA=1"
  "GIT_COMMIT_GRAPH_PARANOIA (0)|GIT_COMMIT_GRAPH_PARANOIA=0"
  "GIT_NO_LAZY_FETCH (0)|GIT_NO_LAZY_FETCH=0"
  "GIT_QUARANTINE_PATH|GIT_QUARANTINE_PATH=$EVFX/quarantine"
  "GIT_ATTR_GLOBAL|GIT_ATTR_GLOBAL=$EVFX/attr-global"
  "GIT_ATTR_SYSTEM|GIT_ATTR_SYSTEM=$EVFX/attr-system"
  "GIT_TEST_SDG_ENV_ARM (a test-only name that no git knows)|GIT_TEST_SDG_ENV_ARM=1"
  "GIT_TEST_DEFAULT_HASH (a test-only name that git knows)|GIT_TEST_DEFAULT_HASH=sha1"
  "GIT_ATTR_NOSYSTEM (a spelling that is no Boolean: maybe)|GIT_ATTR_NOSYSTEM=maybe"
)
for row in "${EV_TABLE[@]}"; do
  sel="${row#*|}"
  env_closed "2 ${row%%|*}" 0 "${sel%%=*}" '' any "$sel"
done

# Env 3: the evasions. A selector counts as present when it is set and empty, when its value is relative, and when it names what git would use anyway (J47 point 1, falsifier 71). The reporter runs in the checkout $MAIN, whose git directory .git, default index and work tree
# the relative forms name.
EV_ODD=(
  "GIT_INDEX_FILE, set and empty|GIT_INDEX_FILE="
  "GIT_DIR, set and empty|GIT_DIR="
  "GIT_NAMESPACE, set and empty|GIT_NAMESPACE="
  "GIT_DIR, relative: the git directory of the reporter's checkout|GIT_DIR=.git"
  "GIT_INDEX_FILE, relative: the default index of the reporter's checkout|GIT_INDEX_FILE=.git/index"
  "GIT_INDEX_FILE, absolute: the default index of the reporter's checkout|GIT_INDEX_FILE=$MAIN/.git/index"
  "GIT_WORK_TREE, relative: the reporter's checkout|GIT_WORK_TREE=."
)
for row in "${EV_ODD[@]}"; do
  sel="${row#*|}"
  env_closed "3 ${row%%|*}" 0 "${sel%%=*}" '' any "$sel"
done

# Env 4: two selectors at once. The one diagnostic names each blocking variable once and prints neither value; a variable that is not set (GIT_DIR, GIT_COMMON_DIR, GIT_WORK_TREE) is not named.
env_closed "4 (two selectors at once: GIT_INDEX_FILE and GIT_NAMESPACE; each named once, neither value printed)" 0 "GIT_INDEX_FILE GIT_NAMESPACE" "sdg-env-index-marker sdg-env-namespace-marker" once \
  "GIT_INDEX_FILE=$EVFX/sdg-env-index-marker" "GIT_NAMESPACE=sdg-env-namespace-marker"
env_unnamed "4 (two selectors at once)" GIT_DIR GIT_COMMON_DIR GIT_WORK_TREE

# Env 5: a valid shallow file, the second read premise. The file names HEAD of env-k: the account's own git, with the selector, traverses HEAD alone, and by default HEAD and its parent. Both rev-list calls exit 0. The reporter is given the same absolute selection.
ESH="$EVFX/shallow"; EHEAD="$("$G" -C "$EK" rev-parse HEAD 2>&1)"; EPAR="$("$G" -C "$EK" rev-parse HEAD^ 2>&1)"
printf '%s\n' "$EHEAD" > "$ESH"
own_git "$EK" -- rev-list HEAD; t_def="$own_out"; x_td=$own_rc
own_git "$EK" "GIT_SHALLOW_FILE=$ESH" -- rev-list HEAD; t_sh="$own_out"; x_ts=$own_rc
echo "S1135 premise (Env 5): git $GITV; selector GIT_SHALLOW_FILE=${ESH//"$W"/…} (the one line ${EHEAD:0:12}); the account's own git rev-list HEAD in env-k: default exit $x_td traverses $(ids "$t_def"), with the override exit $x_ts traverses $(ids "$t_sh"); the parent is ${EPAR:0:12}"
bad=''
{ [ "$x_td" = 0 ] && [ "$x_ts" = 0 ]; } || bad="$bad; rev-list exits $x_td by default and $x_ts with the override, not 0 and 0"
{ [ "$(printf '%s\n' "$t_def" | grep -c .)" = 2 ] && grep -qx -- "$EPAR" <<<"$t_def"; } || bad="$bad; the default traversal is '$(ids "$t_def")', not HEAD and its parent ${EPAR:0:12}"
[ "$t_sh" = "$EHEAD" ] || bad="$bad; the traversal with the override is '$(ids "$t_sh")', not HEAD alone"
if [ -n "$bad" ]; then
  fail "S1135 — premise broken (Env 5): ${bad#; }: the arm proves nothing about the reporter"
else
  env_closed "5 (a valid shallow file: the owner's git does not traverse the parent)" 0 GIT_SHALLOW_FILE '' any "GIT_SHALLOW_FILE=$ESH"
fi

# Env 6: git's own list of the names of its repository-local variables (J47 point 1, falsifier 73). The fake git (RR_GIT_MODE=inventory) adds one valid name that this git does not list, or makes the one call fail or return what is no list. The arms allow exactly that one call
# before closing; the control with no selector uses the real list and must read both clones, and must have asked for the list once, as the first call.
# The seam is checked first, at every head: the reporter of 22452d2 never makes the call, so only this check shows that the arms below are red for the reporter and not for the fake git. The calls here go to the fake git directly; the lines they add to its logs
# are of no consequence (the next run resets the log of contexts, and none of the calls is a write).
shim_inv() { # action git-args... -> $shim_out (standard output) and $shim_rc of the fake git in mode inventory with that action; standard error is dropped
  local sact="$1"; shift
  shim_out="$(env RR_GIT_MODE=inventory RR_INV_ACTION="$sact" "$W/bin/git" "$@" 2>/dev/null)"; shim_rc=$?
}
real_list="$("$G" rev-parse --local-env-vars 2>/dev/null)"; real_rc=$?
bad=''
{ [ "$real_rc" = 0 ] && [ -n "$real_list" ]; } || bad="$bad; this git's own list: exit $real_rc and ${#real_list} bytes"
shim_inv '' rev-parse --local-env-vars
{ [ "$shim_rc" = 0 ] && [ "$shim_out" = "$real_list" ]; } || bad="$bad; no action: exit $shim_rc, and the list is not git's own"
for sact in extra=GIT_SDG_FRESH_SELECTOR 'bad=GIT_BAD NAME' bad=9GIT_BAD bad=GIT_BAD=1; do
  shim_inv "$sact" rev-parse --local-env-vars
  { [ "$shim_rc" = 0 ] && [ "$shim_out" = "$real_list"$'\n'"${sact#*=}" ]; } || bad="$bad; $sact: exit $shim_rc, and the list is not git's own followed by '${sact#*=}'"
done
shim_inv fail rev-parse --local-env-vars
{ [ "$shim_rc" = 1 ] && [ -z "$shim_out" ]; } || bad="$bad; fail: exit $shim_rc and ${#shim_out} bytes, not 1 and none"
shim_inv failout rev-parse --local-env-vars
{ [ "$shim_rc" = 1 ] && [ "$shim_out" = "$real_list" ]; } || bad="$bad; failout: exit $shim_rc, and the list is not git's own"
shim_inv empty rev-parse --local-env-vars
{ [ "$shim_rc" = 0 ] && [ -z "$shim_out" ]; } || bad="$bad; empty: exit $shim_rc and ${#shim_out} bytes, not 0 and none"
shim_inv fail -C "$MAIN" rev-parse --show-toplevel
{ [ "$shim_rc" = 0 ] && [ "$shim_out" = "$MAIN" ]; } || bad="$bad; a call that is not the list, with the action fail: exit $shim_rc, '${shim_out:0:60}'"
shim_out="$(env RR_INV_ACTION=fail "$W/bin/git" rev-parse --local-env-vars 2>/dev/null)"; shim_rc=$?
{ [ "$shim_rc" = 0 ] && [ "$shim_out" = "$real_list" ]; } || bad="$bad; no mode, with an action set: exit $shim_rc, and the list is not git's own"
if [ -n "$bad" ]; then fail "S1135 — fixture: the fake git in mode inventory does not act as the Env 6 arms need: ${bad#; }"
else echo "S1135 information (Env 6 seam): the fake git in mode inventory acts as documented on the call that lists git's $(printf '%s\n' "$real_list" | grep -c .) names of repository-local variables (no action, extra, three malformed records, fail, failout, empty) and on no other call, and without the mode it acts on none"; fi
INV_FRESH=GIT_SDG_FRESH_SELECTOR
env_closed "6a (a valid name that git does not list, listed through the fake git, and set)" 1 "$INV_FRESH" '' any RR_GIT_MODE=inventory "RR_INV_ACTION=extra=$INV_FRESH" "$INV_FRESH=sdg-env-fresh-value"
env_carried "6b control (the same name listed, not set: its absence is green)" yes RR_GIT_MODE=inventory "RR_INV_ACTION=extra=$INV_FRESH"
env_closed "6c (the call of the list fails: exit 1, nothing printed)" 1 '' '' any RR_GIT_MODE=inventory RR_INV_ACTION=fail
env_closed "6d (the call prints git's own list and then ends with status 1)" 1 '' '' any RR_GIT_MODE=inventory RR_INV_ACTION=failout
env_closed "6e (the call prints nothing and ends with status 0)" 1 '' '' any RR_GIT_MODE=inventory RR_INV_ACTION=empty
env_closed "6f (a record that holds a space)" 1 '' '' any RR_GIT_MODE=inventory "RR_INV_ACTION=bad=GIT_BAD NAME"
env_closed "6g (a record that starts with a digit)" 1 '' '' any RR_GIT_MODE=inventory RR_INV_ACTION=bad=9GIT_BAD
env_closed "6h (a record that holds =)" 1 '' '' any RR_GIT_MODE=inventory RR_INV_ACTION=bad=GIT_BAD=1
env_carried "6i control (no selector, git's real list)" yes

# Env 7: the inputs that J48 carries (controls, green now: no arm may close). The names of the floor that J48 does not close are the first three, one run each: a preflight that closes on every name of the floor or of git's list fails them. The others are
# selectors of J48 outside the floor, and the spellings of GIT_ATTR_NOSYSTEM that J48 accepts (the case's own value 1 and the unset state are every other arm's). S1135's Tree, Place and command-scope arms carry GIT_ATTR_SOURCE, GIT_CONFIG_COUNT and its pairs
# and the legacy GIT_CONFIG; the linked-worktree arm Place 5 keeps the closure that touches a view only.
EV_CARRIED=(
  "GIT_CONFIG_PARAMETERS='sdg.envarm'='1'"
  "GIT_NO_REPLACE_OBJECTS=1"
  "GIT_PREFIX=sub/"
  "GIT_CEILING_DIRECTORIES=$EVFX/no-ceiling"
  "GIT_DISCOVERY_ACROSS_FILESYSTEM=1"
  "GIT_LITERAL_PATHSPECS=1"
  "GIT_GLOB_PATHSPECS=1"
  "GIT_NOGLOB_PATHSPECS=1"
  "GIT_ICASE_PATHSPECS=1"
  "GIT_INDEX_VERSION=2"
  "GIT_DEFAULT_HASH=sha1"
  "GIT_DEFAULT_REF_FORMAT=files"
  "GIT_TEMPLATE_DIR=$EVFX/no-templates"
  "GIT_REFLOG_ACTION=sdg-env-arm"
  "GIT_OPTIONAL_LOCKS=1"
)
for row in "${EV_CARRIED[@]}"; do
  env_carried "7 ${row%%=*} control, green now (carried by J48)" no "$row"
done
for v in '' 0 false true no yes off on TRUE Off; do
  env_carried "7 GIT_ATTR_NOSYSTEM='$v' control, green now (a spelling that J48 accepts)" no "GIT_ATTR_NOSYSTEM=$v"
done
env_leak_check "7 (after the last arm)"

[ -z "$(rr_git_write_calls "$FIX/git-calls.txt")" ] || fail "S1135 — the reporter ran a git write or fetch somewhere in the case"
expect_no_witness "S1135"
leak_dir_empty "$LEAK" "S1135"
echo "S1135: the case ran for $SECONDS seconds, $_test_failures assertions failed"
test_done

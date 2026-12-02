#!/usr/bin/env python3
"""Reads the PreToolUse input and produces an unambiguous token stream.

This is the only place that decides *how* a command is read. The guard itself
(`hooks/git-guardrails`) only ever compares tokens; it never sees raw text
again. Without that separation, bash itself had to emulate quoting, and that
went wrong: a `;` inside a commit message split the command into pieces, after
which an innocent sentence got judged as a command.

Output: NUL-separated records on stdout.

    c<path>   first record: the working directory from the input (empty if
              absent), unchanged
    t<token>  a token within the current segment
    e         end of a segment
    c<path>   between segments (right after an `e`, before the next `t`): the
              directory every following segment runs in, after a `cd` (A79)
    u<reason> between segments: the directory of every following segment is
              unknown; <reason> is one word from REASONS, never command text

A later `c` or `u` record is written only when a segment's directory differs
from the previous segment's. A command streams exactly as before #813 unless
it holds a `cd`/`pushd`/`popd`/`chdir` word (bare or glued), an operator run,
a backslash-newline outside single quotes, an unquoted `#`, an unquoted `<`,
`>` or `&>` (glued to a word or not), or a `<<` the heredoc pass reads
differently because of quotes, a comment or its class (A79 D2, "Lexing, guard
mode only" and R3): a redirection never reaches the stream, so no verdict can read
`2>/dev/null` or `main&>x` as an argument. Following `cd` is reading, not
policy: it lives here so the guard never re-reads shell text. The reader never
runs anything and never touches the filesystem; it reads the JSON, `HOME`,
`CDPATH` and its own working directory. Whether a directory exists is the
guard's question.

The leading type character is needed because a token may be empty
(`git commit -m ""`); without it, an empty token couldn't be distinguished
from a segment boundary. NUL is the only safe separator: after quotes are
stripped, a token itself may contain a newline, for example in a multi-line
commit message.

Exit status:
    0  stream follows
    3  input unreadable (not valid JSON, or unclosed quoting even after the
       quote-blind heredoc reading, A79 R3)
    4  not applicable (not a Bash call, or no command)
"""

import bisect
import json
import os
import posixpath
import re
from typing import NamedTuple
import sys

# `<<` or `<<-`, followed by an optionally quoted delimiter. A here-string
# (`<<<`) is not a heredoc, hence the two exclusions on either side.
HEREDOC = re.compile(r"""(?<!<)<<(?!<)(-?)\s*(['"]?)([A-Za-z_][A-Za-z0-9_]*)\2""")


def without_heredocs(text, guard=False):
    """Cuts away heredoc bodies. Separate pass, before tokenizing.

    The content of a heredoc is data, not shell syntax: a line that happens to
    start with `git` there isn't a command. This pass deliberately runs before
    the tokenizer and with no quote awareness at all. If it got entangled with
    tracking quote state, a stray apostrophe in the body (think "don't") would
    flip the quote state for everything that follows.

    The terminator must be the *entire* line (leading tabs aside for `<<-`). A
    substring match would end the body too early, letting data show up as
    judgeable syntax after all — exactly the bug this closes. An unrecognized
    terminator instead drops the rest, and that's the safe direction: at worst
    a missed case, never an extra block.

    With guard=True (the guard stream) the pass is `guard_heredocs` (A79 R2-b,
    R3). The completion hook, and the guard's read fallback, keep this
    quote-blind pass.
    """
    if guard:
        return guard_heredocs(text)
    lines = text.split("\n")
    kept = []
    i = 0
    while i < len(lines):
        line = lines[i]
        kept.append(line)
        i += 1

        match = HEREDOC.search(line)
        if not match:
            continue

        strip_tabs = match.group(1) == "-"
        delimiter = match.group(3)
        found = False
        while i < len(lines):
            candidate = lines[i]
            if strip_tabs:
                candidate = candidate.lstrip("\t")
            i += 1
            if candidate == delimiter:
                found = True
                break
        if not found:
            # No recognizable terminator: the rest is body, or the command is
            # truncated. Don't judge any further.
            break

    return "\n".join(kept)


class QuoteScan:
    """The guard lexer's quote, escape and comment state, fed piece by piece.

    The same rules as `read_lexically` in guard mode (L1, L2, L4's operator
    reading), kept as state that carries over from one piece to the next, so
    the heredoc pass reads its kept text in one forward scan (A79 R3). Only
    the state is kept, never tokens. A piece's lookahead ends with the piece,
    exactly as a prefix ended the text the R2-b pass gave the lexer.
    """

    def __init__(self):
        self.quote = None          # the open quote character, or None
        self.started = False       # a word has started (a `#` is then literal)
        self.comment = False       # inside a comment
        self.escaped = False       # the last character was an unconsumed backslash
        self.substitution = False  # a `$(` or backquote opened in the open double quotes

    def feed(self, text):
        i = 0
        while i < len(text):
            char = text[i]
            if self.escaped:
                self.escaped = False
                if char != "\n" and not self.quote:
                    self.started = True
            elif self.comment:
                if char == "\n":
                    self.comment = False
                    self.started = False
            elif self.quote:
                if char == self.quote:
                    self.quote = None
                elif self.quote == '"' and (char == "`" or text[i:i + 2] == "$("):
                    self.substitution = True
                elif char == "\\" and self.quote == '"':
                    self.escaped = True
            elif char in ("'", '"'):
                self.started = True
                self.quote = char
                self.substitution = False
            elif char == "\\":
                self.escaped = True
            elif char == "#" and not self.started:
                self.comment = True
            elif char in " \t\r":
                self.started = False
            elif (not self.started or char in "<>&") and (end := redirection_operator(text, i)):
                self.started = True
                i = end
                continue
            elif char in ";|&\n":
                self.started = False
            else:
                self.started = True
            i += 1


# A79 R3: the constructs the guard lexer does not model. A `<<` after one of
# them on its line is of the uncertain class, unless it is the plain idiom: the
# line's last opener is a `$(` and nothing after it can nest or end anything.
OPENER = re.compile(r"\$[({\[]|\(\(|`")
IDIOM_STOP = re.compile(r"""['"`$\[\]{}()\\#;|&<>]""")
OPERATOR, NOT_OPERATOR, UNCERTAIN = "operator", "not an operator", "uncertain"


def heredoc_class(scan, opener, idiom):
    """The class of a `<<` at the point `scan` has read up to (A79 R3).

    `opener`: an opener stands before it on its line; `idiom`: that line's
    last opener is a `$(` with nothing after it that IDIOM_STOP names.
    """
    if opener or (scan.quote == '"' and scan.substitution):
        if idiom and not scan.comment and not scan.escaped and scan.quote != "'":
            return OPERATOR
        return UNCERTAIN
    if scan.escaped or scan.comment or scan.quote:
        return NOT_OPERATOR
    return OPERATOR


def guard_heredocs(text):
    """The guard stream's heredoc pass (A79 R2-b, R3).

    It reads the text it keeps (never a cut body, so a `don't` in a body
    cannot flip quote state) with the guard lexer's rules, in one forward
    scan, and sorts each `<<` match into three classes. An operator is cut,
    terminated or not, as the quote-blind pass does. Not an operator (in
    single quotes, a comment or double quotes, with no opener) is never cut.
    An uncertain one is cut only if a later line equals its delimiter (the
    base's reading); unterminated, it is not cut and the rest is judged.
    Every match on a line is tried in order; a line has at most one cut.
    """
    lines = text.split("\n")
    # Terminator lookup without a re-scan per match: line numbers by text.
    exact, stripped = {}, {}
    for number, line in enumerate(lines):
        exact.setdefault(line, []).append(number)
        stripped.setdefault(line.lstrip("\t"), []).append(number)

    def terminator(match, after):
        numbers = (stripped if match.group(1) == "-" else exact).get(match.group(3), [])
        k = bisect.bisect_right(numbers, after)
        return numbers[k] if k < len(numbers) else None

    scan = QuoteScan()
    kept = []
    i = 0
    while i < len(lines):
        line = lines[i]
        if kept:
            scan.feed("\n")
        kept.append(line)
        done = 0
        opener = idiom = False
        cut = None
        for match in HEREDOC.finditer(line):
            piece = line[done:match.start()]
            scan.feed(piece)
            done = match.start()
            # A piece always ends before a `<`, so no opener spans two pieces.
            if OPENER.search(piece):
                opener = True
            last = piece.rfind("$(")
            if last != -1:
                idiom = not IDIOM_STOP.search(piece, last + 2)
            elif idiom:
                idiom = not IDIOM_STOP.search(piece)
            kind = heredoc_class(scan, opener, idiom)
            if kind == NOT_OPERATOR:
                continue
            end = terminator(match, i)
            if end is not None or kind == OPERATOR:
                # Unterminated: the rest is body, or the command is truncated.
                cut = len(lines) if end is None else end
                break
        scan.feed(line[done:])
        i = i + 1 if cut is None else cut + 1

    return "\n".join(kept)


class Token(NamedTuple):
    kind: str
    value: str


# Output redirections the completion reading can prove harmless: a file target
# (`>f`, `2> f`, `>>f`, `&>f`) or an fd duplication (`2>&1`). Anything else
# (input, here-strings, expansion in the target, `>&-`) is left to the generic
# word rules, which treat it as uncertain.
REDIRECT = re.compile(r"(?:\d*>>?|&>>?)[ \t]*[^\s;|&<>()$`'\"\\#]+(?=[\s;|&]|$)|\d*>&\d+(?=[\s;|&]|$)")

# The operator of a redirection word in the guard stream (A79 L4): an optional
# fd number and an operator, or a lone `&` before `>`/`>>` (L3). A `<`/`>`
# directly followed by `(` is process substitution, not a redirection.
REDIRECTION_OPERATOR = re.compile(r"\d*(?:<<<|<<-|<<|<>|<&|<|>>|>&|>\||>)|&>>?")


def redirection_operator(text, i):
    """The end of a redirection operator starting at i, or None (A79 L4)."""
    match = REDIRECTION_OPERATOR.match(text, i)
    if not match or text[match.end():match.end() + 1] == "(":
        return None
    return match.end()


class LexicalEnd(NamedTuple):
    tokens: list
    quote: object        # the open quote character at the end, or None


def lexical_tokens(text, completion=False):
    """Read decoded words and actual operators without losing their origin.

    Quotes, escapes and adjacent fragments all belong to a word. The legacy
    tokenizer below deliberately drops the type; completion keeps it so shell
    data can never establish a command position. This is a bounded lexical
    reader, not an evaluator of expansion or compound shell programs.

    With completion=True (the completion hook only), backslash-newline is a
    line continuation and supported output redirections become "redirect"
    tokens; that reading is unchanged by #813.

    The guard stream (completion=False) follows A79 "Lexing, guard mode
    only": a backslash-newline outside single quotes joins the lines (L1); a
    `#` starts a comment only where no word has started, and the newline that
    ends it is a separator (L2); a lone `&` before `>` starts a redirection
    (L3); and an unquoted `<`, `>` or `&>` ends the word read so far and
    starts a redirection, which is dropped together with its target (L4, R2-a).
    """
    end = read_lexically(text, completion)
    if end.quote:
        raise ValueError("No closing quotation")
    return end.tokens


def read_lexically(text, completion):
    """The lexer of lexical_tokens; also tells whether a quote is left open.

    A trailing backslash raises ValueError. The heredoc pass keeps the same
    quote, escape and comment rules in QuoteScan (A79 R3).
    """
    tokens = []
    punctuation = ";|&\n"
    word = []
    started = False
    quote = None
    i = 0
    guard = not completion
    redirect_end = None   # L4: where the operator of the current redirection word ends
    drop_next = False     # L4: the operator stood alone, so the next word is its target

    def end_word():
        nonlocal started, redirect_end, drop_next
        if started:
            if redirect_end is not None:
                # A bare operator takes the next word as its target, unless a
                # CR follows it: the shell reads CR as the target itself.
                drop_next = i == redirect_end and text[i:i + 1] in (" ", "\t")
                redirect_end = None
            elif drop_next:
                drop_next = False
            else:
                tokens.append(Token("word", "".join(word)))
            word.clear()
            started = False

    while i < len(text):
        char = text[i]
        if quote:
            if char == quote:
                quote = None
            elif char == "\\" and quote == '"':
                i += 1
                if i == len(text):
                    raise ValueError("No escaped character")
                if text[i] == "\n":
                    i += 1
                    continue
                # Match the reader's established POSIX shlex decoding.
                if text[i] not in ('"', "\\"):
                    word.append("\\")
                word.append(text[i])
            else:
                word.append(char)
        elif char in ("'", '"'):
            started = True
            quote = char
        elif char == "\\":
            if text[i + 1:i + 2] == "\n":
                i += 2
                continue
            started = True
            i += 1
            if i == len(text):
                raise ValueError("No escaped character")
            word.append(text[i])
        elif char == "#" and completion:
            # Preserve legacy shlex comment handling, including adjacent #.
            end_word()
            newline = text.find("\n", i)
            i = len(text) if newline == -1 else newline
        elif char == "#" and not started:
            # L2: a comment ends before its newline, which is then read as a
            # separator on the next pass.
            newline = text.find("\n", i)
            i = len(text) if newline == -1 else newline - 1
        elif char in " \t\r":
            end_word()
        elif completion and not started and (match := REDIRECT.match(text, i)):
            tokens.append(Token("redirect", match.group(0)))
            i = match.end() - 1
        elif guard and (not started or char in "<>&") and (end := redirection_operator(text, i)):
            # L4 (R2-a): a redirection starts here, wherever it stands. A word
            # read so far ends and is kept (`main&>x` is `main`); digits are an
            # fd number only where no word has started (`a2>x` keeps `a2`).
            # The redirection word is dropped by end_word.
            end_word()
            started = True
            word.append(text[i:end])
            redirect_end = end
            i = end - 1
        elif char in punctuation:
            end_word()
            end = i + 1
            while end < len(text) and text[end] in punctuation:
                end += 1
            tokens.append(Token("operator", text[i:end]))
            drop_next = False
            i = end - 1
        else:
            started = True
            word.append(char)
        i += 1
    if not quote:
        end_word()
    return LexicalEnd(tokens, quote)


def tokenize(text):
    """Compatible decoded tokens for the legacy guard stream."""
    return [token.value for token in lexical_tokens(text)]


# --- directory tracking (A79, #813) -----------------------------------------
# The segment separators of the stream. A word token with one of these values
# also ends a segment: the legacy stream compared values, not kinds, and the
# byte-identity promise above keeps that.
SEPARATORS = {";", "|", "||", "&", "&&", "\n", ";;", "|&"}
MALFORMED = "malformed"
LIST_END = {";", "\n", "&", ";;", MALFORMED, None}
PIPES = {"|", "|&"}

# The fixed reason words of a `u` record. The guard prints any other word as
# "unrecognized", so a reason can never carry command text into a message.
REASONS = (
    "expansion", "oldpwd", "home", "cdpath", "arguments", "subshell",
    "compound", "pipeline", "conditional", "operator", "unrecognized",
)

DIRECTORY_WORDS = {"cd", "pushd", "popd", "chdir"}
# A directory word glued to a character no command name holds (`cd>/dev/null`,
# `cd<<<x`, `cd${IFS}x`, a quoted "cd x"): the shell may still run it as that
# word, so it counts as one and is never followed (A79 rule 3).
GLUED_DIRECTORY_WORD = re.compile(r"(?:cd|pushd|popd|chdir)[^A-Za-z0-9_.-]")
# zsh's directory stack operands (A79 rule 4).
STACK_OPERAND = re.compile(r"[+-][0-9]+")
COMPOUND_PREFIX = {"!", "if", "then", "else", "elif", "do", "while", "until"}
OPENERS = {"if", "while", "until", "for", "case", "select"}
CLOSERS = {"fi", "done", "esac"}
ASSIGNMENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*\+?=")
# `{` too: brace expansion turns one operand into several.
EXPANSION_CHARACTERS = set("$`*?[{")
CD_OPTIONS = set("LPe@")


def directory_word(word):
    """`cd`, `pushd`, `popd` or `chdir`, bare or glued (A79 rule 3)."""
    return word in DIRECTORY_WORDS or bool(GLUED_DIRECTORY_WORD.match(word))


def touched_variables(words):
    """Which of HOME and CDPATH these words assign, export or unset (rule 4)."""
    touched = set()
    for word in words:
        if word == "HOME" or word.startswith(("HOME=", "HOME+=")):
            touched.add("home")
        if word in ("CDPATH", "cdpath") or word.startswith(
                ("CDPATH=", "cdpath=", "CDPATH+=", "cdpath+=")):
            touched.add("cdpath")
    return touched


def unknown(reason):
    assert reason in REASONS
    return ("u", reason)


def operator_run(value):
    """One operator followed only by line breaks is that operator (A79 rule 2).

    `&&` + newline is `&&`, and a blank line is one newline. Any other run (a
    newline then `&&`, `;&`, `||;`) is a syntax error or not modelled, and
    the caller marks the directory after it unknown.
    """
    base = value.rstrip("\n") or "\n"
    return base if base in SEPARATORS else MALFORMED


def split_segments(tokens):
    """[(words, operator after)], one item per `e` the stream will write."""
    items = []
    words = []
    for token in tokens:
        if token.kind == "operator":
            operator = operator_run(token.value)
        elif token.value in SEPARATORS:
            operator = token.value
        else:
            words.append(token.value)
            continue
        items.append((words, operator))
        words = []
    items.append((words, None))
    return items


def command_word(words):
    """Index and value of the command word, and what stood in front of it.

    Skips `NAME=value` and `NAME+=value` words, `{`, `!` and the compound
    keywords. A leading `(` (glued to a word, as the lexer delivers it) marks
    a subshell and is stripped from the command word.
    """
    flags = {"compound": False, "subshell": False, "braces": 0, "opens": 0}
    i = 0
    while i < len(words):
        word = words[i]
        if word.startswith("("):
            flags["subshell"] = True
            word = word.lstrip("(")
            if not word:
                i += 1
                continue
            return i, word, flags
        if ASSIGNMENT.match(word):
            i += 1
        elif word == "{":
            flags["braces"] += 1
            i += 1
        elif word in COMPOUND_PREFIX:
            flags["compound"] = True
            if word in OPENERS:
                flags["opens"] += 1
            i += 1
        else:
            return i, word, flags
    return i, None, flags


def resolve_cd(arguments, state, environment, touched=frozenset()):
    """The directory a plain `cd <arguments>` moves to, or an unknown state.

    `touched` names the variables ("home", "cdpath") the command itself set
    or cleared before this `cd`; the reader's own value would be a guess.
    """
    physical = False
    operands = []
    options = True
    for argument in arguments:
        if options and argument == "--":
            options = False
            continue
        if STACK_OPERAND.fullmatch(argument):
            return unknown("arguments")
        if options and argument.startswith("-") and len(argument) > 1:
            if not set(argument[1:]) <= CD_OPTIONS:
                return unknown("arguments")
            for letter in argument[1:]:
                if letter == "P":
                    physical = True
                elif letter == "L":
                    physical = False
            continue
        options = False
        operands.append(argument)

    if len(operands) > 1:
        return unknown("arguments")
    home = None if "home" in touched else environment.get("HOME")
    if not operands:
        if not home or not home.startswith("/"):
            return unknown("home")
        path = home
    else:
        operand = operands[0]
        if operand == "":
            return unknown("arguments")
        if any(character in EXPANSION_CHARACTERS for character in operand):
            return unknown("expansion")
        if operand == "-":
            return unknown("oldpwd")
        if operand.startswith("~"):
            if operand != "~" and not operand.startswith("~/"):
                return unknown("home")
            if not home or not home.startswith("/"):
                return unknown("home")
            path = home + operand[1:]
        else:
            path = operand
            if (not path.startswith("/")
                    and (environment.get("CDPATH") or "cdpath" in touched)
                    and path not in (".", "..")
                    and not path.startswith(("./", "../"))):
                return unknown("cdpath")

    if not path.startswith("/"):
        if state[0] == "u":
            return state
        if not state[1]:
            return unknown("unrecognized")
        path = posixpath.join(state[1], path)
    if not physical:
        path = posixpath.normpath(path)
    return ("c", path)


class AndOrList:
    """One and-or list: segments joined by `&&`, `||` and pipes."""

    def __init__(self):
        self.segments = []   # (moves directory, command word, words after it, operator before)
        self.cd_seen = False
        self.has_or = False
        self.before_or = None

    def end_state(self, state):
        """The directory after the list (A79 rule 6)."""
        if not self.cd_seen:
            return state
        if self.exit_idiom():
            return self.before_or
        if state[0] == "u":
            return state
        leading = True
        seen_other = False
        for moves, _, _, before in self.segments:
            if moves and (seen_other or before == "||"):
                leading = False
            if not moves:
                seen_other = True
        if leading and not self.has_or:
            return state
        return unknown("conditional")

    def exit_idiom(self):
        """`cd X || exit [n]` and `cd X || return [n]` leave X."""
        if len(self.segments) < 2:
            return False
        moves, word, rest, before = self.segments[-1]
        if before != "||" or word not in ("exit", "return") or len(rest) > 1:
            return False
        return all(m and b in (None, "&&") for m, _, _, b in self.segments[:-1])


def directory_states(items, base, environment):
    """The directory state each segment runs in, left to right (A79 rules 1-7).

    A small recognized subset: anything outside it that could change the
    directory yields an unknown state, never a guess.
    """
    state = ("c", base)
    states = []
    in_subshell = False   # sticky: parenthesis depth is not modelled
    in_function = False   # sticky: a function body's cd runs later, or never
    depth = 0             # if/while/until/for/case/select nesting
    groups = []           # open { } groups: [context reason or None, cd inside]
    current = AndOrList()
    before = None
    touched = set()       # HOME/CDPATH changed by an earlier word of the command

    for words, after in items:
        if before == "||":
            current.has_or = True
            if current.cd_seen:
                if current.before_or is None:
                    current.before_or = state
                state = unknown("conditional")
        states.append(state)

        moves = False
        word = None
        rest = []
        if words:
            index, word, flags = command_word(words)
            rest = words[index + 1:]
            in_subshell = in_subshell or flags["subshell"]
            compound = flags["compound"] or depth > 0
            depth += flags["opens"]
            if word in OPENERS:
                depth += 1
            elif word in CLOSERS:
                depth = max(depth - 1, 0)
            for _ in range(flags["braces"]):
                if before in PIPES:
                    groups.append(["pipeline", False])
                elif before in ("&&", "||"):
                    groups.append(["conditional", False])
                else:
                    groups.append([None, False])
            if word == "function" or (word or "").endswith("()") or rest[:1] == ["()"]:
                in_function = True

            if word is not None and directory_word(word):
                moves = True
                group_reason = next((g[0] for g in reversed(groups) if g[0]), None)
                if word != "cd":
                    state = unknown("unrecognized")
                elif in_subshell:
                    state = unknown("subshell")
                elif in_function:
                    state = unknown("unrecognized")
                elif compound:
                    state = unknown("compound")
                elif before in PIPES or after in PIPES or after == "&":
                    state = unknown("pipeline")
                elif group_reason:
                    state = unknown(group_reason)
                elif before == "||":
                    state = unknown("conditional")
                else:
                    state = resolve_cd(rest, state, environment,
                                       touched | touched_variables(words[:index]))
            elif word not in ("git", "gh") and any(
                    directory_word(w.lstrip("(")) for w in words):
                # `command cd x`, `builtin cd x`, `case ... a) cd y`.
                moves = True
                state = unknown("unrecognized")

            touched |= touched_variables(words)
            if moves:
                for group in groups:
                    group[1] = True
            if words[0] == "}" and groups:
                context, moved = groups.pop()
                if moved and (after in PIPES or after == "&"):
                    state = unknown("pipeline")

        current.segments.append((moves, word, rest, None if not current.segments else before))
        current.cd_seen = current.cd_seen or moves

        if after in LIST_END:
            state = current.end_state(state)
            if after == "&" and current.cd_seen:
                state = unknown("pipeline")
            if after == MALFORMED:
                state = unknown("operator")
            current = AndOrList()
        before = after

    return states


def main():
    try:
        input_data = json.load(sys.stdin)
    except Exception:
        return 3

    if not isinstance(input_data, dict) or input_data.get("tool_name") != "Bash":
        return 4

    tool_input = input_data.get("tool_input")
    command = tool_input.get("command") if isinstance(tool_input, dict) else None
    if not isinstance(command, str) or not command.strip():
        return 4

    cwd = input_data.get("cwd")
    if not isinstance(cwd, str):
        cwd = ""

    try:
        tokens = lexical_tokens(without_heredocs(command, guard=True))
    except ValueError:
        # A79 R3 read fallback: a heredoc misjudgement must never make a
        # command less readable than the base's quote-blind pass did.
        try:
            tokens = lexical_tokens(without_heredocs(command))
        except ValueError:
            # Unclosed quoting. Don't guess at a reading.
            return 3

    items = split_segments(tokens)
    # A79 rule 1: the base is the input cwd, or this process's own (the
    # guard's $PWD, same process tree) when the input has none.
    # Without either (the process's directory was removed) the base stays
    # empty and a relative `cd` is unknown: a crash here would let the guard
    # pass every command, `git push origin main` included.
    base = cwd
    if not base:
        try:
            base = os.getcwd()
        except OSError:
            base = ""
    states = directory_states(items, base, os.environ)

    def encode(text):
        return text.encode("utf-8", "surrogateescape")

    out = sys.stdout.buffer
    out.write(b"c" + encode(cwd) + b"\0")
    written = ("c", base)
    for (words, _), state in zip(items, states):
        if words and state != written:
            out.write(encode(state[0] + state[1]) + b"\0")
            written = state
        for word in words:
            out.write(b"t" + encode(word) + b"\0")
        out.write(b"e\0")
    out.flush()
    return 0


if __name__ == "__main__":
    sys.exit(main())

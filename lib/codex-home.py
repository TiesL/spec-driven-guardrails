"""The readers for Codex's own files (#1035; A107 addendum 6, amendment 2, D5).

Two callers load this file by path: codex-role-launch.sh and route-child.sh.
It holds readers only. Each caller keeps its own keys, rules, messages and exit
codes. It writes nothing and prints nothing.
"""

import re

# White space as Codex's .env reader (Rust char::is_whitespace) counts it: ASCII
# and Unicode (U+0085, U+00A0, U+3000, ...).
SPACE = r"[\t-\r \x85\xa0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000]"
ASSIGNMENT = re.compile(rf"{SPACE}*(?:export{SPACE}+)?([A-Za-z_][A-Za-z0-9_.]*){SPACE}*=")


def dotenv_names(path):
    """The name of every line of the .env file at path that assigns one, with
    any value, empty included. Lines are split on bytes and decoded with
    surrogateescape, so a file that is not UTF-8 cannot crash the reader. One
    leading byte-order mark is ignored. Raises OSError."""
    with open(path, "rb") as handle:
        content = handle.read()
    if content.startswith(b"\xef\xbb\xbf"):
        content = content[3:]
    for line in content.splitlines():
        match = ASSIGNMENT.match(line.decode("utf-8", "surrogateescape"))
        if match is not None:
            yield match.group(1)


class TomlError(ValueError):
    pass


class Inline(dict):
    """A table written as an inline table: closed to later keys and headers."""


BARE = set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
SCALAR = re.compile(r"^(true|false|[+-]?(inf|nan)|[+-]?[0-9][0-9_]*(\.[0-9_]+)?([eE][+-]?[0-9_]+)?"
                    r"|0x[0-9A-Fa-f_]+|0o[0-7_]+|0b[01_]+|[0-9]{4}-[0-9]{2}-[0-9]{2}([Tt ][0-9:.]+)?([Zz]|[+-][0-9:]+)?"
                    r"|[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?)$")


# A small TOML reader (Python 3.9 has no tomllib): table headers, arrays of
# tables, dotted and quoted keys, strings of all four kinds, arrays and inline
# tables at any depth. Key paths are resolved into nested dicts, so a key means
# the same whichever form wrote it.
class Reader:
    def __init__(self, text):
        self.s, self.i = text.replace("\r\n", "\n"), 0

    def peek(self, offset=0):
        j = self.i + offset
        return self.s[j] if j < len(self.s) else ""

    def expect(self, text):
        if not self.s.startswith(text, self.i):
            raise TomlError("expected %r" % text)
        self.i += len(text)

    def blanks(self):
        while self.peek() in (" ", "\t") and self.peek():
            self.i += 1

    def comment(self):
        if self.peek() == "#":
            while self.peek() not in ("\n", ""):
                self.i += 1

    def blank_lines(self):
        while True:
            self.blanks()
            self.comment()
            if self.peek() != "\n":
                return
            self.i += 1

    def line_end(self):
        self.blanks()
        self.comment()
        if self.peek() == "\n":
            self.i += 1
        elif self.peek():
            raise TomlError("unexpected text after a value")

    def string(self):
        quote = self.peek()
        if self.s.startswith(quote * 3, self.i):
            self.i += 3
            start = self.i
            while not self.s.startswith(quote * 3, self.i):
                if not self.peek():
                    raise TomlError("unterminated string")
                self.i += 2 if (quote == "\"" and self.peek() == "\\") else 1
            while self.peek(3) == quote:  # up to two quotes may end the content
                self.i += 1
            text = self.s[start:self.i]
            self.i += 3
            return text
        self.i += 1
        start = self.i
        while self.peek() != quote:
            if self.peek() in ("\n", ""):
                raise TomlError("unterminated string")
            self.i += 2 if (quote == "\"" and self.peek() == "\\") else 1
        text = self.s[start:self.i]
        self.i += 1
        return text.replace("\\\"", "\"").replace("\\\\", "\\") if quote == "\"" else text

    def key(self):
        parts = []
        while True:
            self.blanks()
            if self.peek() in ("\"", "\x27"):
                parts.append(self.string())
            else:
                start = self.i
                while self.peek() and self.peek() in BARE:
                    self.i += 1
                if start == self.i:
                    raise TomlError("a key is missing")
                parts.append(self.s[start:self.i])
            self.blanks()
            if self.peek() != ".":
                return parts
            self.i += 1

    def value(self):
        c = self.peek()
        if c in ("\"", "\x27"):
            return self.string()
        if c == "[":
            self.i += 1
            items = []
            while True:
                self.blank_lines()
                if self.peek() == "]":
                    self.i += 1
                    return items
                items.append(self.value())
                self.blank_lines()
                if self.peek() == ",":
                    self.i += 1
                elif self.peek() != "]":
                    raise TomlError("an array is not closed")
        if c == "{":
            self.i += 1
            table = Inline()
            self.blank_lines()
            if self.peek() == "}":
                self.i += 1
                return table
            while True:
                parts = self.key()
                self.expect("=")
                self.blanks()
                assign(table, parts, self.value())
                self.blank_lines()
                if self.peek() == ",":
                    self.i += 1
                    self.blank_lines()
                elif self.peek() == "}":
                    self.i += 1
                    return table
                else:
                    raise TomlError("an inline table is not closed")
        start = self.i
        while self.peek() and self.peek() not in " \t\n#,]}":
            self.i += 1
        token = self.s[start:self.i]
        if re.match(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}$", token) and self.peek() == " " and re.match(r"[0-9]{2}:", self.s[self.i + 1:self.i + 4]):
            self.i += 1
            while self.peek() and self.peek() not in " \t\n#,]}":
                self.i += 1
            token = self.s[start:self.i]
        if not SCALAR.match(token):
            raise TomlError("a value is missing or not TOML")
        return token


def descend(table, part):
    if part not in table:
        table[part] = {}
    node = table[part]
    if isinstance(node, list) and node and isinstance(node[-1], dict):
        node = node[-1]
    if not isinstance(node, dict) or isinstance(node, Inline):
        raise TomlError("the key %s is defined twice" % part)
    return node


def assign(table, parts, value):
    for part in parts[:-1]:
        table = descend(table, part)
    if parts[-1] in table:
        raise TomlError("the key %s is defined twice" % parts[-1])
    table[parts[-1]] = value


def parse(text):
    reader, root, headed = Reader(text), {}, set()
    current = root
    while True:
        reader.blank_lines()
        if not reader.peek():
            return root
        if reader.peek() == "[":
            many = reader.s.startswith("[[", reader.i)
            reader.i += 2 if many else 1
            parts = reader.key()
            reader.expect("]]" if many else "]")
            reader.line_end()
            table = root
            for part in parts[:-1]:
                table = descend(table, part)
            if many:
                rows = table.setdefault(parts[-1], [])
                if not isinstance(rows, list):
                    raise TomlError("the key %s is defined twice" % parts[-1])
                rows.append({})
                current = rows[-1]
            else:
                current = descend(table, parts[-1])
                if id(current) in headed:
                    raise TomlError("the table %s is defined twice" % ".".join(parts))
                headed.add(id(current))
            continue
        parts = reader.key()
        reader.expect("=")
        reader.blanks()
        assign(current, parts, reader.value())
        reader.line_end()


def get(node, *path):
    for part in path:
        if not isinstance(node, dict) or part not in node:
            return None
        node = node[part]
    return node

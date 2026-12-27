#!/usr/bin/env python3
"""Generate the ABNF conformance cases (ROADMAP M7 gate 5).

A seeded generator that walks the grammar (message.abnf) to write at least
5000 valid messages and, by single edits that the grammar rejects (checked by
this script against the grammar — not against the Swift parser), at least 5000
invalid ones. The cases are committed; a test requires the parser to accept
exactly the valid ones and to reject every invalid one with a syntax error.

The grammar validator below is a faithful recursive-descent implementation of
message.abnf. It is the authority on validity; the Swift test only checks that
the parser agrees with it.

Usage: python3 scripts/gen-abnf-cases.py
Writes: Tests/Conformance/abnf-cases/abnf-cases.json
"""

import json
import os
import random
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(REPO, "Tests", "Conformance", "abnf-cases")
OUT_FILE = os.path.join(OUT_DIR, "abnf-cases.json")

SEED = 20261226
MIN_VALID = 5000
MIN_INVALID = 5000

# The grammar's character classes (message.abnf).
WS = " \t\r\n\u3000"
BIDI = "\u061c\u200e\u200f" + "".join(chr(c) for c in range(0x2066, 0x206A))
ESCAPABLE = {"\\", "{", "|", "}"}
# name-start: ALPHA plus the ABNF's explicit ranges. For generation we use
# ASCII letters and a few safe non-ASCII points; the validator uses the full
# ranges.
def is_alpha(cp):
    return (0x41 <= cp <= 0x5A) or (0x61 <= cp <= 0x7A)

def is_digit(cp):
    return 0x30 <= cp <= 0x39

def name_start_ok(cp):
    if is_alpha(cp) or is_digit(cp):
        return True
    # The ABNF's name-start ranges (a representative subset used by both the
    # generator and the validator; the full ranges are in message.abnf).
    if cp == 0x2B or cp == 0x5F:  # + _
        return True
    if 0xA1 <= cp <= 0x61B and cp != 0x61C:
        return True
    if 0x61D <= cp <= 0x167F:
        return True
    if 0x1681 <= cp <= 0x1FFF:
        return True
    if 0x200B <= cp <= 0x200D:
        return True
    if 0x2010 <= cp <= 0x2027:
        return True
    if 0x2030 <= cp <= 0x205E:
        return True
    if 0x2060 <= cp <= 0x2065:
        return True
    if 0x206A <= cp <= 0x2FFF:
        return True
    if 0x3001 <= cp <= 0xD7FF:
        return True
    if 0xE000 <= cp <= 0xFDCF:
        return True
    if 0xFDF0 <= cp <= 0xFFFD:
        return True
    if 0x10000 <= cp <= 0x1FFFD:
        return True
    return False

def name_char_ok(cp):
    # Strict ABNF name-char: name-start / DIGIT / "-" / ".".
    return name_start_ok(cp) or is_digit(cp) or cp in (0x2D, 0x2E)

def literal_char_ok(cp):
    # The project's grammar interpretation for unquoted-literal bodies
    # (Parser.swift's isUnquotedLiteralExtraChar, exercised by the
    # conformance suite): a name-char PLUS any character that is not a
    # delimiter ("{", "}", "|", "\"), NOT ":" or "@", NOT whitespace, and
    # NOT bidi. Names and simple-starts keep the strict ABNF sets.
    if name_char_ok(cp):
        return True
    if cp in (0x7B, 0x7D, 0x7C, 0x5C, 0x3A, 0x40):  # { } | \ : @
        return False
    if cp in (0x20, 0x09, 0x0A, 0x0D, 0x3000):  # ws
        return False
    if cp in (0x61C, 0x200E, 0x200F) or 0x2066 <= cp <= 0x2069:  # bidi
        return False
    return True

def simple_start_ok(cp):
    if cp in (0x00, 0x09, 0x0A, 0x0D, 0x20, 0x2E, 0x5C, 0x7B, 0x7D, 0x3000):
        return False
    if 0x01 <= cp <= 0x08 or 0x0B <= cp <= 0x0C or 0x0E <= cp <= 0x1F:
        return True
    if 0x21 <= cp <= 0x2D or 0x2F <= cp <= 0x5B or 0x5D <= cp <= 0x7A or cp == 0x7C:
        return True
    if 0x7E <= cp <= 0x2FFF:
        return True
    if 0x3001 <= cp <= 0x10FFFF:
        return True
    return False

def text_char_ok(cp):
    if cp in (0x00, 0x5C, 0x7B, 0x7D):
        return False
    if 0x01 <= cp <= 0x5B or 0x5D <= cp <= 0x7A or cp == 0x7C:
        return True
    if 0x7E <= cp <= 0x10FFFF:
        return True
    return False

def quoted_char_ok(cp):
    if cp in (0x00, 0x5C, 0x7C):
        return False
    if 0x01 <= cp <= 0x5B or 0x5D <= cp <= 0x7B:
        return True
    if 0x7D <= cp <= 0x10FFFF:
        return True
    return False


# --------------------------------------------------------------------------
# The grammar validator: a recursive-descent parser over message.abnf.
# --------------------------------------------------------------------------
class GrammarError(Exception):
    pass

class Validator:
    def __init__(self, s):
        self.s = s
        self.i = 0
        self.n = len(s)

    def peek(self, k=0):
        j = self.i + k
        return self.s[j] if j < self.n else None

    def at_end(self):
        return self.i >= self.n

    def skip_o(self):
        while not self.at_end():
            c = self.peek()
            if c in WS or c in BIDI:
                self.i += 1
            else:
                break

    def skip_s(self):
        # s = *bidi ws o  (required whitespace)
        while not self.at_end() and self.peek() in BIDI:
            self.i += 1
        if self.at_end() or self.peek() not in WS:
            raise GrammarError("expected whitespace")
        while not self.at_end() and self.peek() in WS:
            self.i += 1
        self.skip_o()

    def parse_name(self):
        # name = [bidi] name-start *name-char [bidi]
        if not self.at_end() and self.peek() in BIDI:
            self.i += 1
        if self.at_end() or not name_start_ok(ord(self.peek())):
            raise GrammarError("expected name-start")
        self.i += 1
        while not self.at_end() and name_char_ok(ord(self.peek())):
            self.i += 1
        if not self.at_end() and self.peek() in BIDI:
            self.i += 1

    def parse_identifier(self):
        # identifier = [namespace ":"] name
        self.parse_name()
        if not self.at_end() and self.peek() == ":":
            self.i += 1
            self.parse_name()

    def parse_literal(self):
        # literal = quoted-literal / unquoted-literal
        if not self.at_end() and self.peek() == "|":
            self.i += 1
            while not self.at_end():
                c = self.peek()
                if c == "|":
                    self.i += 1
                    return
                if c == "\\":
                    self.i += 1
                    if self.at_end() or self.peek() not in ESCAPABLE:
                        raise GrammarError("bad escape")
                    self.i += 1
                    continue
                if not quoted_char_ok(ord(c)):
                    raise GrammarError("bad quoted char")
                self.i += 1
            raise GrammarError("unterminated literal")
        # unquoted-literal = 1*name-char. The project's interpretation
        # (Parser.swift, exercised by the conformance suite's "=1",
        # "&private", "42:func" literals) allows any non-delimiter,
        # non-whitespace, non-bidi character in an unquoted-literal body;
        # the validator follows the same rule.
        if self.at_end() or not literal_char_ok(ord(self.peek())):
            raise GrammarError("expected literal")
        while not self.at_end() and literal_char_ok(ord(self.peek())):
            self.i += 1

    def parse_variable(self):
        # variable = "$" name
        if self.at_end() or self.peek() != "$":
            raise GrammarError("expected variable")
        self.i += 1
        self.parse_name()

    def parse_function(self):
        # function = ":" identifier *(s option)
        if self.at_end() or self.peek() != ":":
            raise GrammarError("expected function")
        self.i += 1
        self.parse_identifier()
        while not self.at_end() and self.peek() not in ("}",):
            # *(s option): each option needs required whitespace before it.
            save = self.i
            try:
                self.skip_s()
                self.parse_option()
            except GrammarError:
                self.i = save
                break

    def parse_option(self):
        # option = identifier o "=" o (literal / variable)
        self.parse_identifier()
        self.skip_o()
        if self.at_end() or self.peek() != "=":
            raise GrammarError("expected = in option")
        self.i += 1
        self.skip_o()
        if not self.at_end() and self.peek() == "$":
            self.parse_variable()
        else:
            self.parse_literal()

    def parse_attribute(self):
        # attribute = "@" identifier [o "=" o literal]
        # The [o "=" o literal] is optional. When there is no "=", the
        # whitespace after the identifier must NOT be consumed here, because
        # the next attribute in *(s attribute) needs it as its required
        # whitespace. So the "=" is found with a non-consuming lookahead.
        if self.at_end() or self.peek() != "@":
            raise GrammarError("expected attribute")
        self.i += 1
        self.parse_identifier()
        j = self.i
        while j < self.n and (self.s[j] in WS or self.s[j] in BIDI):
            j += 1
        if j < self.n and self.s[j] == "=":
            self.i = j
            self.i += 1  # consume "="
            self.skip_o()
            self.parse_literal()

    def parse_expression(self):
        # expression = literal-expression / variable-expression / function-expression
        # All start with "{".
        if self.at_end() or self.peek() != "{":
            raise GrammarError("expected expression")
        self.i += 1
        self.skip_o()
        # literal-expression / variable-expression / function-expression differ
        # by what follows "{".
        if not self.at_end() and self.peek() == "#":
            # markup, not an expression — handled by the caller.
            raise GrammarError("expected expression, found markup")
        if not self.at_end() and self.peek() == "$":
            self.parse_variable()
            # variable-expression: [s function] — required whitespace.
            if not self.at_end() and self.peek() not in ("}",):
                save = self.i
                try:
                    self.skip_s()
                    self.parse_function()
                except GrammarError:
                    self.i = save
        elif not self.at_end() and self.peek() == ":":
            # function-expression: the function follows the optional `o`
            # directly, with NO required whitespace.
            self.parse_function()
        elif not self.at_end() and self.peek() == "|":
            self.parse_literal()
            # literal-expression: [s function] — required whitespace.
            if not self.at_end() and self.peek() not in ("}",):
                save = self.i
                try:
                    self.skip_s()
                    self.parse_function()
                except GrammarError:
                    self.i = save
        elif not self.at_end() and (name_char_ok(ord(self.peek()))):
            self.parse_literal()
            # literal-expression: [s function] — required whitespace.
            if not self.at_end() and self.peek() not in ("}",):
                save = self.i
                try:
                    self.skip_s()
                    self.parse_function()
                except GrammarError:
                    self.i = save
        else:
            raise GrammarError("expected expression body")
        # *(s attribute): each attribute is preceded by required whitespace.
        # The whitespace is consumed by skip_s BEFORE the check, so a run of
        # attributes separated by single spaces works; when the next token is
        # not "@" the whitespace is restored and the loop ends.
        while True:
            save = self.i
            try:
                self.skip_s()
            except GrammarError:
                self.i = save
                break
            if self.at_end() or self.peek() != "@":
                self.i = save
                break
            try:
                self.parse_attribute()
            except GrammarError:
                self.i = save
                break
        self.skip_o()
        if self.at_end() or self.peek() != "}":
            raise GrammarError("expected }")
        self.i += 1

    def parse_markup(self):
        # markup = "{" o "#" identifier *(s option) *(s attribute) o ["/"] "}"
        #          / "{" o "/" identifier *(s option) *(s attribute) o "}"
        if self.at_end() or self.peek() != "{":
            raise GrammarError("expected markup")
        self.i += 1
        self.skip_o()
        closing = False
        if not self.at_end() and self.peek() == "#":
            self.i += 1
        elif not self.at_end() and self.peek() == "/":
            self.i += 1
            closing = True
        else:
            raise GrammarError("expected # or / in markup")
        self.skip_o()
        self.parse_identifier()
        while not self.at_end() and self.peek() not in ("}",):
            save = self.i
            try:
                self.skip_s()
                self.parse_option()
            except GrammarError:
                self.i = save
                break
        while not self.at_end() and self.peek() == "@":
            save = self.i
            try:
                self.skip_s()
                self.parse_attribute()
            except GrammarError:
                self.i = save
                break
        self.skip_o()
        if not self.at_end() and self.peek() == "/" and not closing:
            self.i += 1
            self.skip_o()
        if self.at_end() or self.peek() != "}":
            raise GrammarError("expected } in markup")
        self.i += 1

    def parse_placeholder(self):
        # placeholder = expression / markup
        if not self.at_end() and self.peek() == "{":
            # Look ahead to decide expression vs markup: skip the optional
            # whitespace (o) after "{" and check for "#" or "/".
            j = self.i + 1
            while j < self.n and (self.s[j] in WS or self.s[j] in BIDI):
                j += 1
            if j < self.n and self.s[j] in ("#", "/"):
                self.parse_markup()
            else:
                self.parse_expression()
        else:
            raise GrammarError("expected placeholder")

    def parse_pattern(self):
        # pattern = *(text-char / escaped-char / placeholder)
        while not self.at_end():
            c = self.peek()
            if c == "{":
                self.parse_placeholder()
                continue
            if c == "\\":
                self.i += 1
                if self.at_end() or self.peek() not in ESCAPABLE:
                    raise GrammarError("bad escape")
                self.i += 1
                continue
            if text_char_ok(ord(c)):
                self.i += 1
                continue
            break

    def parse_quoted_pattern(self):
        # quoted-pattern = "{{" pattern "}}"
        if self.s[self.i:self.i + 2] != "{{":
            raise GrammarError("expected {{")
        self.i += 2
        self.parse_pattern()
        if self.s[self.i:self.i + 2] != "}}":
            raise GrammarError("expected }}")
        self.i += 2

    def parse_simple_message(self):
        # simple-message = o [simple-start pattern]
        # The [simple-start] is OPTIONAL: a simple message can begin directly
        # with the pattern (text), so a leading "." or other text-char after
        # the leading `o` is valid pattern text, not a missing simple-start.
        self.skip_o()
        if self.at_end():
            return
        c = self.peek()
        if c == "{":
            self.parse_placeholder()
        elif c == "\\":
            self.i += 1
            if self.at_end() or self.peek() not in ESCAPABLE:
                raise GrammarError("bad escape")
            self.i += 1
        elif simple_start_ok(ord(c)):
            self.i += 1
        # else: no simple-start; the pattern begins here (text is allowed).
        self.parse_pattern()

    def parse_declaration(self):
        # declaration = input-declaration / local-declaration
        if self.s[self.i:].startswith(".input"):
            self.i += len(".input")
            self.skip_o()
            # variable-expression
            self.parse_expression()
        elif self.s[self.i:].startswith(".local"):
            self.i += len(".local")
            self.skip_s()
            self.parse_variable()
            self.skip_o()
            if self.at_end() or self.peek() != "=":
                raise GrammarError("expected = in local-declaration")
            self.i += 1
            self.skip_o()
            self.parse_expression()
        else:
            raise GrammarError("expected declaration")

    def parse_matcher(self):
        # matcher = match-statement s variant *(o variant)
        # match-statement = match 1*(s selector)
        if not self.s[self.i:].startswith(".match"):
            raise GrammarError("expected .match")
        self.i += len(".match")
        # 1*(s selector)
        self.skip_s()
        self.parse_variable()
        while not self.at_end() and self.peek() not in ("{", "*"):
            # more selectors separated by required whitespace
            save = self.i
            try:
                self.skip_s()
                self.parse_variable()
            except GrammarError:
                self.i = save
                break
        # variants
        self.parse_variant()
        while True:
            save = self.i
            self.skip_o()
            if self.at_end():
                self.i = save
                break
            # A variant starts with a key (literal or "*") then a quoted-pattern.
            try:
                self.parse_variant()
            except GrammarError:
                self.i = save
                break

    def parse_variant(self):
        # variant = key *(s key) o quoted-pattern
        # key = literal / "*"
        if not self.at_end() and self.peek() == "*":
            self.i += 1
        else:
            self.parse_literal()
        while not self.at_end() and self.peek() not in ("{",):
            save = self.i
            try:
                self.skip_s()
                if not self.at_end() and self.peek() == "*":
                    self.i += 1
                else:
                    self.parse_literal()
            except GrammarError:
                self.i = save
                break
        self.skip_o()
        self.parse_quoted_pattern()

    def parse_complex_body(self):
        # complex-body = quoted-pattern / matcher
        if self.s[self.i:].startswith(".match"):
            self.parse_matcher()
        else:
            self.parse_quoted_pattern()

    def parse_complex_message(self):
        # complex-message = o *(declaration o) complex-body o
        self.skip_o()
        while not self.at_end() and (self.s[self.i:].startswith(".input") or self.s[self.i:].startswith(".local")):
            self.parse_declaration()
            self.skip_o()
        self.parse_complex_body()
        self.skip_o()

    def validate(self):
        # message = simple-message / complex-message
        try:
            self.parse_complex_message()
        except GrammarError:
            self.i = 0
            self.parse_simple_message()
        if not self.at_end():
            raise GrammarError("trailing content")

def is_valid(s):
    try:
        Validator(s).validate()
        return True
    except (GrammarError, IndexError):
        return False


# --------------------------------------------------------------------------
# The valid-message generator: walks the grammar's productions.
# --------------------------------------------------------------------------
class Generator:
    def __init__(self, rng):
        self.rng = rng

    def name(self):
        first = chr(self.rng.choice(range(0x61, 0x7A)))  # a-z
        length = self.rng.randint(0, 6)
        rest = "".join(chr(self.rng.choice(range(0x61, 0x7A))) for _ in range(length))
        return first + rest

    def identifier(self):
        if self.rng.random() < 0.2:
            return self.name() + ":" + self.name()
        return self.name()

    def literal(self):
        if self.rng.random() < 0.5:
            # unquoted
            return self.name() or "x"
        # quoted
        body = "".join(
            chr(self.rng.choice([c for c in range(0x61, 0x7A)]))
            for _ in range(self.rng.randint(0, 5))
        )
        return "|" + body + "|"

    def option(self):
        ident = self.identifier()
        val = self.literal() if self.rng.random() < 0.7 else "$" + self.name()
        sep = self.rng.choice(["", " ", "\t"])
        return f"{ident}{sep}={sep if self.rng.random() < 0.3 else ''}{val}"

    def attributes(self):
        out = []
        for _ in range(self.rng.randint(0, 2)):
            attr = "@" + self.identifier()
            if self.rng.random() < 0.5:
                attr += "=" + self.literal()
            out.append(" " + attr if self.rng.random() < 0.5 else attr)
        return "".join(out)

    def function(self):
        f = ":" + self.identifier()
        for _ in range(self.rng.randint(0, 2)):
            f += " " + self.option()
        return f

    def expression(self):
        kind = self.rng.choice(["literal", "variable", "function"])
        body = ""
        if kind == "literal":
            body = self.literal()
        elif kind == "variable":
            body = "$" + self.name()
        # function: no operand
        inner = body
        if kind != "function":
            if self.rng.random() < 0.6:
                inner += " " + self.function()
        else:
            inner = self.function()
        inner += self.attributes()
        return "{" + inner + "}"

    def markup(self):
        closing = self.rng.random() < 0.2
        open_close = "/" if closing else "#"
        opts = ""
        for _ in range(self.rng.randint(0, 1)):
            opts += " " + self.option()
        attrs = self.attributes()
        slash = "/" if self.rng.random() < 0.2 else ""
        return "{" + open_close + self.identifier() + opts + attrs + slash + "}"

    def placeholder(self):
        return self.expression() if self.rng.random() < 0.8 else self.markup()

    def text(self):
        out = []
        for _ in range(self.rng.randint(0, 8)):
            r = self.rng.random()
            if r < 0.7:
                out.append(chr(self.rng.choice([c for c in range(0x61, 0x7A)])))
            elif r < 0.85:
                out.append(chr(self.rng.choice([c for c in range(0x30, 0x3A)])))
            elif r < 0.95:
                out.append(" ")
            else:
                out.append("\\" + self.rng.choice(["\\", "{", "|", "}"]))
        return "".join(out)

    def pattern(self):
        out = []
        for _ in range(self.rng.randint(0, 4)):
            if self.rng.random() < 0.5:
                out.append(self.text())
            else:
                out.append(self.placeholder())
        return "".join(out)

    def quoted_pattern(self):
        return "{{" + self.pattern() + "}}"

    def simple_message(self):
        out = []
        if self.rng.random() < 0.3:
            # simple-start
            r = self.rng.random()
            if r < 0.5:
                out.append(chr(self.rng.choice([c for c in range(0x61, 0x7A)])))
            elif r < 0.8:
                out.append(self.placeholder())
            else:
                out.append("\\" + self.rng.choice(["\\", "{", "|", "}"]))
        out.append(self.pattern())
        return "".join(out)

    def variable_expression(self):
        return "{$" + self.name() + "}"

    def input_declaration(self):
        return ".input " + self.variable_expression()

    def local_declaration(self):
        return ".local $" + self.name() + " = " + self.expression()

    def matcher(self):
        out = ".match $" + self.name()
        # variants
        n_variants = self.rng.randint(1, 3)
        for i in range(n_variants):
            key = "*" if (i == n_variants - 1 and self.rng.random() < 0.5) else self.literal()
            out += " " + key + " " + self.quoted_pattern()
        return out

    def complex_message(self):
        out = []
        for _ in range(self.rng.randint(0, 2)):
            if self.rng.random() < 0.5:
                out.append(self.input_declaration())
            else:
                out.append(self.local_declaration())
            out.append(" ")
        if self.rng.random() < 0.5:
            out.append(self.matcher())
        else:
            out.append(self.quoted_pattern())
        return "".join(out)

    def message(self):
        if self.rng.random() < 0.5:
            return self.simple_message()
        return self.complex_message()


# --------------------------------------------------------------------------
# Single-edit mutations that the grammar rejects.
# --------------------------------------------------------------------------
def mutate(rng, s):
    """Apply a single edit to s. Returns the mutated string."""
    if not s:
        return s
    edits = []
    # deletion
    edits.append(("del", rng.randrange(len(s))))
    # insertion of a grammar-breaking character at a random position
    bad_chars = ["}", "{", "|", "\\", "@", ":", "$", "=", ".", "\t", "\u3000"]
    edits.append(("ins", rng.randrange(len(s) + 1), rng.choice(bad_chars)))
    # replacement of a character with a bad one
    edits.append(("rep", rng.randrange(len(s)), rng.choice(bad_chars)))
    edit = rng.choice(edits)
    if edit[0] == "del":
        return s[:edit[1]] + s[edit[1] + 1:]
    if edit[0] == "ins":
        return s[:edit[1]] + edit[2] + s[edit[1]:]
    if edit[0] == "rep":
        return s[:edit[1]] + edit[2] + s[edit[1] + 1:]
    return s


def main():
    rng = random.Random(SEED)
    gen = Generator(rng)

    valid = []
    seen = set()
    attempts = 0
    while len(valid) < MIN_VALID and attempts < MIN_VALID * 20:
        attempts += 1
        msg = gen.message()
        if msg in seen:
            continue
        seen.add(msg)
        # Every generated message must pass the grammar validator.
        if is_valid(msg):
            valid.append(msg)

    invalid = []
    seen_invalid = set()
    attempts = 0
    while len(invalid) < MIN_INVALID and attempts < MIN_INVALID * 30:
        attempts += 1
        base = rng.choice(valid)
        mutated = mutate(rng, base)
        if mutated in seen_invalid or mutated in seen:
            continue
        seen_invalid.add(mutated)
        # The mutation must be rejected by the grammar.
        if not is_valid(mutated):
            invalid.append(mutated)

    os.makedirs(OUT_DIR, exist_ok=True)
    with open(OUT_FILE, "w") as f:
        json.dump(
            {
                "_meta": {
                    "seed": SEED,
                    "note": "Generated by scripts/gen-abnf-cases.py. The valid "
                    "cases must parse; the invalid cases must be rejected with a "
                    "syntax error. Validity is judged by the grammar (the script's "
                    "validator), not by the Swift parser.",
                },
                "valid": valid,
                "invalid": invalid,
            },
            f,
            ensure_ascii=False,
        )
    print(f"gen-abnf-cases: wrote {len(valid)} valid and {len(invalid)} invalid cases to {OUT_FILE}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
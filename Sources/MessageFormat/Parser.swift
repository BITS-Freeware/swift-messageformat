// Parser.swift — Sources/MessageFormat
// A recursive-descent parser for the whole MessageFormat 2.0 ABNF
// (conformance/spec/message.abnf). It builds the data model (DataModel.swift)
// from message text and reports the first syntax error it finds.
//
// The grammar (message.abnf):
//
//   message         = simple-message / complex-message
//   simple-message  = o [simple-start pattern]
//   complex-message = o *(declaration o) complex-body o
//   complex-body    = quoted-pattern / matcher
//   ...
//
// The data model folds the ABNF's simple-start character into the pattern's
// first text run (the WG data-model schema has no separate start field), so
// the parser prepends the simple-start to the pattern text.
//
// Loop discipline (AGENTS.md): every loop that walks input consumes at least
// one unit of input or stops on each pass. The pattern/text loops consume a
// character each pass; the declaration/variant loops consume a keyword or a
// variant each pass. No loop can spin.

/// Parses MessageFormat 2.0 message text into the data model.
public struct Parser {
  /// The source text, as an array of Characters for indexable access.
  private let chars: [Character]

  /// The current index into `chars`.
  private var index = 0

  /// The current nesting depth (quoted patterns, matchers, and expressions),
  /// checked against `Limits.maxNestingDepth` on each entry so a deeply nested
  /// message cannot exhaust the stack.
  private var depth = 0

  /// Enters a nesting level, throwing when the depth limit is exceeded.
  private mutating func enterNesting() throws {
    depth += 1
    guard depth <= Limits.maxNestingDepth else {
      depth -= 1
      throw Limits.limitError("nesting deeper than \(Limits.maxNestingDepth)")
    }
  }

  /// Leaves a nesting level.
  private mutating func leaveNesting() {
    depth -= 1
  }

  /// Creates a parser over `source`.
  public init(_ source: String) {
    chars = Array(source)
  }

  /// Parses the whole source into a `Message`, or throws the first syntax
  /// error. The message-length limit is enforced first.
  public static func parse(_ source: String) throws -> Message {
    guard source.count <= Limits.maxMessageLength else {
      throw Limits.limitError("message longer than \(Limits.maxMessageLength) characters")
    }
    var parser = Parser(source)
    return try parser.parseMessage()
  }

  // MARK: - Top level

  /// message = simple-message / complex-message
  ///
  /// A message is complex when it begins (after optional whitespace/bidi)
  /// with `.input`, `.local`, `.match`, or `{{`; otherwise it is simple. The
  /// leading whitespace/bidi is consumed here only to decide which production
  /// applies; for a simple message it is restored so it becomes part of the
  /// pattern text (the conformance suite expects a simple message's leading
  /// whitespace and bidi controls to be formatted, case bidi.json 0).
  private mutating func parseMessage() throws -> Message {
    let start = index
    skipOptionalWhitespace()
    if atEnd {
      return .message(declarations: [], pattern: Pattern())
    }
    if looksLikeComplexStart() {
      return try parseComplexMessage()
    }
    index = start
    return try parseSimpleMessage()
  }

  /// Whether the source (from the current index, past optional whitespace)
  /// begins a complex message: `.input`, `.local`, `.match`, or a quoted
  /// pattern (`{{`). A message whose first non-whitespace is `{{` is a
  /// complex message with no declarations and a quoted-pattern body.
  private func looksLikeComplexStart() -> Bool {
    var i = index
    skipWS(&i)
    if matchKeyword(".input", at: &i)
      || matchKeyword(".local", at: &i)
      || matchKeyword(".match", at: &i)
    {
      return true
    }
    // A quoted-pattern body: "{{" at the start (with no declarations).
    return i + 1 < chars.count && chars[i] == "{" && chars[i + 1] == "{"
  }

  // MARK: - Simple message

  /// simple-message = o [simple-start pattern]
  ///
  /// The simple-start (a simple-start-char, an escaped-char, or a
  /// placeholder) is folded into the pattern: a character start becomes the
  /// first text run's first character; an escaped-char start becomes the
  /// first text run's first (unescaped) character; a placeholder start is
  /// just the first pattern item.
  ///
  /// The leading `o` (optional whitespace/bidi) is NOT discarded: the
  /// conformance suite expects a simple message's leading whitespace and bidi
  /// controls to be part of the formatted text (case bidi.json 0), so they
  /// are left for `parsePattern` to read as text characters.
  private mutating func parseSimpleMessage() throws -> Message {
    var startText = ""
    if !atEnd && peek() != "{" {
      if peek() == "\\" {
        startText.append(try consumeEscapedChar())
      } else if CharClass.isSimpleStartChar(peek()) {
        startText.append(peek())
        index += 1
      } else if Whitespace.isWhitespace(peek()) || Bidi.isBidi(peek()) {
        // The leading `o`: leave it for parsePattern (it is text).
      } else {
        throw syntaxError("expected a simple-start character or a placeholder")
      }
    }
    var pattern = try parsePattern(insideQuoted: false)
    if !startText.isEmpty {
      // Fold the simple-start into the pattern's first text run.
      if let first = pattern.items.first, case .text(var t) = first {
        t = startText + t
        pattern.items[0] = .text(t)
      } else {
        pattern.items.insert(.text(startText), at: 0)
      }
    }
    return .message(declarations: [], pattern: pattern)
  }

  // MARK: - Complex message

  /// complex-message = o *(declaration o) complex-body o
  private mutating func parseComplexMessage() throws -> Message {
    skipOptionalWhitespace()
    var declarations: [Declaration] = []
    while !atEnd {
      skipOptionalWhitespace()
      if atEnd { break }
      if matchKeyword(".input", at: &index) {
        declarations.append(try parseInputDeclaration())
      } else if matchKeyword(".local", at: &index) {
        declarations.append(try parseLocalDeclaration())
      } else {
        break
      }
      guard declarations.count <= Limits.maxDeclarationCount else {
        throw Limits.limitError("more than \(Limits.maxDeclarationCount) declarations")
      }
      skipOptionalWhitespace()
    }
    // The body is a quoted pattern (a `message`) or a matcher (a `select`).
    // After the body, only optional whitespace may remain: a complex message
    // is declarations + one body, so trailing text is a syntax error.
    skipOptionalWhitespace()
    if !atEnd && peek() == "{" && index + 1 < chars.count && chars[index + 1] == "{" {
      let pattern = try parseQuotedPattern()
      skipOptionalWhitespace()
      guard atEnd else {
        throw syntaxError("unexpected trailing content after the complex message")
      }
      return .message(declarations: declarations, pattern: pattern)
    }
    let (selectors, variants) = try parseMatcher()
    skipOptionalWhitespace()
    guard atEnd else {
      throw syntaxError("unexpected trailing content after the complex message")
    }
    return .select(declarations: declarations, selectors: selectors, variants: variants)
  }

  /// input-declaration = input o variable-expression
  ///
  /// The `.input` declaration's value is a variable-expression:
  /// `{ $name … }`. The ABNF's
  /// `variable-expression = "{" o variable [s function] *(s attribute) o "}"`.
  /// The conformance suite exercises `.input {$foo :x}` (a function on the
  /// input variable), so the full variable-expression form is parsed here.
  private mutating func parseInputDeclaration() throws -> Declaration {
    skipOptionalWhitespace()
    guard peek() == "{" else {
      throw syntaxError("expected \"{\" after .input")
    }
    index += 1
    skipOptionalWhitespace()
    guard peek() == "$" else {
      throw syntaxError("expected a variable after .input")
    }
    index += 1
    let name = try parseName()
    // The variable-expression may carry a function and attributes.
    var function: Function?
    if isNextAfterWhitespace(":") {
      try skipRequiredWhitespace()
      function = try parseFunction()
    }
    var attributes: [Attribute] = []
    while isNextAfterWhitespace("@") {
      try skipRequiredWhitespace()
      attributes.append(try parseAttribute())
    }
    skipOptionalWhitespace()
    guard peek() == "}" else {
      throw syntaxError("expected \"}\" to close the .input variable")
    }
    index += 1
    let expr = Expression(operand: .variable(name: name), function: function, attributes: attributes)
    return .input(name: name, value: expr)
  }

  /// local-declaration = local s variable o "=" o expression
  private mutating func parseLocalDeclaration() throws -> Declaration {
    try skipRequiredWhitespace()
    guard peek() == "$" else {
      throw syntaxError("expected a variable after .local")
    }
    index += 1
    let name = try parseName()
    skipOptionalWhitespace()
    guard peek() == "=" else {
      throw syntaxError("expected \"=\" after the .local variable")
    }
    index += 1
    skipOptionalWhitespace()
    let expr = try parseExpression()
    return .local(name: name, value: expr)
  }

  /// quoted-pattern = "{{" pattern "}}"
  private mutating func parseQuotedPattern() throws -> Pattern {
    try enterNesting()
    index += 2 // consume "{{"
    let pattern = try parsePattern(insideQuoted: true)
    skipOptionalWhitespace()
    guard peek() == "}" && index + 1 < chars.count && chars[index + 1] == "}" else {
      leaveNesting()
      throw syntaxError("expected \"}}\" to close the quoted pattern")
    }
    index += 2
    leaveNesting()
    return pattern
  }

  /// matcher = match-statement s variant *(o variant)
  /// match-statement = match 1*(s selector)
  /// selector = variable
  ///
  /// Returns the selectors and variants (the caller builds the `select`).
  private mutating func parseMatcher() throws -> ([String], [Variant]) {
    try enterNesting()
    guard matchKeyword(".match", at: &index) else {
      leaveNesting()
      throw syntaxError("expected .match")
    }
    var selectors: [String] = []
    // 1*(s selector): at least one selector, each preceded by required whitespace.
    while true {
      try skipRequiredWhitespace()
      guard peek() == "$" else {
        leaveNesting()
        throw syntaxError("expected a selector variable after .match")
      }
      index += 1
      selectors.append(try parseName())
      if !peekIsSelectorStart() { break }
    }
    // The ABNF's matcher = match-statement s variant *(o variant): the "s"
    // between the match-statement and the first variant is REQUIRED
    // whitespace, so a selector run directly into a variant key (e.g.
    // ".match $x* {{…}}") is a syntax error.
    try skipRequiredWhitespace()
    var variants: [Variant] = []
    // variant *(o variant): at least one variant.
    while true {
      variants.append(try parseVariant())
      guard variants.count <= Limits.maxVariantCount else {
        leaveNesting()
        throw Limits.limitError("more than \(Limits.maxVariantCount) variants")
      }
      skipOptionalWhitespace()
      if atEnd || !peekIsVariantStart() { break }
    }
    leaveNesting()
    return (selectors, variants)
  }

  /// variant = key *(s key) o quoted-pattern
  /// key = literal / "*"
  private mutating func parseVariant() throws -> Variant {
    var keys: [VariantKey] = []
    while true {
      // The ABNF's key *(s key): keys are separated by REQUIRED whitespace.
      if !keys.isEmpty {
        try skipRequiredWhitespace()
      } else {
        skipOptionalWhitespace()
      }
      keys.append(try parseVariantKey())
      if !peekIsVariantKeyStart() { break }
    }
    skipOptionalWhitespace()
    let value = try parseQuotedPattern()
    return Variant(keys: keys, value: value)
  }

  /// key = literal / "*"
  private mutating func parseVariantKey() throws -> VariantKey {
    if peek() == "*" {
      index += 1
      return .fallback
    }
    if peek() == "|" {
      return .literal(try parseQuotedLiteral())
    }
    return .literal(try parseUnquotedLiteral())
  }

  // MARK: - Pattern, expressions, markup

  /// pattern = *(text-char / escaped-char / placeholder)
  ///
  /// Inside a quoted pattern the loop stops at "}}"; outside, at end of input.
  private mutating func parsePattern(insideQuoted: Bool) throws -> Pattern {
    var items: [PatternItem] = []
    var textRun = ""
    while !atEnd {
      if insideQuoted && peek() == "}" && index + 1 < chars.count && chars[index + 1] == "}" {
        break
      }
      let c = peek()
      if c == "\\" {
        textRun.append(try consumeEscapedChar())
      } else if c == "{" {
        if !textRun.isEmpty {
          items.append(.text(textRun))
          textRun = ""
        }
        items.append(try parsePlaceholder())
      } else if CharClass.isTextChar(c) {
        textRun.append(c)
        index += 1
      } else {
        throw syntaxError("character not allowed in pattern text")
      }
    }
    if !textRun.isEmpty {
      items.append(.text(textRun))
    }
    return Pattern(items: Parser.coalesceText(items))
  }

  /// Coalesce adjacent text runs into one, so the parser's output is stable
  /// and the round-trip (serialize then parse) gives an equal model.
  static func coalesceText(_ items: [PatternItem]) -> [PatternItem] {
    var result: [PatternItem] = []
    for item in items {
      if case .text(let s) = item, case .text(var prev)? = result.last {
        prev += s
        result[result.count - 1] = .text(prev)
      } else {
        result.append(item)
      }
    }
    return result
  }

  /// placeholder = expression / markup
  private mutating func parsePlaceholder() throws -> PatternItem {
    guard peek() == "{" else {
      throw syntaxError("expected \"{\"")
    }
    var i = index + 1
    skipWS(&i)
    if i < chars.count && chars[i] == "#" {
      return .markup(try parseMarkup(standaloneCheck: true))
    }
    if i < chars.count && chars[i] == "/" {
      return .markup(try parseMarkup(standaloneCheck: false))
    }
    return .expression(try parseExpression())
  }

  /// expression = literal-expression / variable-expression / function-expression
  ///
  /// The three productions differ in whitespace around the function:
  ///   literal-expression  = "{" o literal [s function] *(s attribute) o "}"
  ///   variable-expression = "{" o variable [s function] *(s attribute) o "}"
  ///   function-expression = "{" o function *(s attribute) o "}"
  /// So when an operand is present, a following function needs REQUIRED
  /// whitespace (`[s function]`); when there is no operand (a bare
  /// function-expression), the function follows the optional `o` already
  /// consumed and needs NO required whitespace. Attributes always follow
  /// required whitespace (`*(s attribute)`).
  private mutating func parseExpression() throws -> Expression {
    try enterNesting()
    // Every expression production starts with "{": literal-expression,
    // variable-expression, and function-expression all begin "{" o ….
    guard !atEnd && peek() == "{" else {
      leaveNesting()
      throw syntaxError("expected \"{\" to open an expression")
    }
    index += 1 // consume "{"
    skipOptionalWhitespace()
    var operand: Operand?
    if !atEnd && peek() == "|" {
      operand = .literal(try parseQuotedLiteral())
    } else if !atEnd && peek() == "$" {
      index += 1
      operand = .variable(name: try parseName())
    } else if isUnquotedLiteralStart() {
      operand = .literal(try parseUnquotedLiteral())
    }
    var function: Function?
    if operand != nil {
      // literal-/variable-expression: [s function] — required whitespace.
      if isNextAfterWhitespace(":") {
        try skipRequiredWhitespace()
        function = try parseFunction()
      }
    } else if !atEnd && peek() == ":" {
      // function-expression: the function follows the optional `o` directly.
      function = try parseFunction()
    }
    var attributes: [Attribute] = []
    while isNextAfterWhitespace("@") {
      try skipRequiredWhitespace()
      attributes.append(try parseAttribute())
    }
    skipOptionalWhitespace()
    guard !atEnd && peek() == "}" else {
      leaveNesting()
      throw syntaxError("expected \"}\" to close the expression")
    }
    index += 1
    if operand == nil && function == nil {
      leaveNesting()
      throw syntaxError("an expression needs a literal, a variable, or a function")
    }
    leaveNesting()
    return Expression(operand: operand ?? .literal(""), function: function, attributes: attributes)
  }

  /// Whether the next non-whitespace character (past optional whitespace and
  /// bidi) is `c`. Used to decide whether a `[s function]` or `*(s attribute)`
  /// is present without consuming the whitespace.
  private func isNextAfterWhitespace(_ c: Character) -> Bool {
    var i = index
    skipWS(&i)
    return i < chars.count && chars[i] == c
  }

  /// function = ":" identifier *(s option)
  ///
  /// The options follow required whitespace (`*(s option)`), so this uses a
  /// non-consuming lookahead: if the next non-whitespace is not an option
  /// start, the whitespace is left for whatever follows (an attribute's
  /// required whitespace, or the closing `}`).
  private mutating func parseFunction() throws -> Function {
    index += 1 // consume ":"
    let name = try parseIdentifier()
    var options: [Option] = []
    while isNextAfterWhitespaceStart() {
      try skipRequiredWhitespace()
      options.append(try parseOption())
      guard options.count <= Limits.maxOptionCount else {
        throw Limits.limitError("more than \(Limits.maxOptionCount) options")
      }
    }
    return Function(name: name, options: options)
  }

  /// Whether the next non-whitespace character (past optional whitespace and
  /// bidi) starts an option (a name-start character). Non-consuming.
  private func isNextAfterWhitespaceStart() -> Bool {
    var i = index
    skipWS(&i)
    return i < chars.count && CharClass.isNameStart(chars[i])
  }

  /// option = identifier o "=" o (literal / variable)
  private mutating func parseOption() throws -> Option {
    let name = try parseIdentifier()
    skipOptionalWhitespace()
    guard peek() == "=" else {
      throw syntaxError("expected \"=\" in option")
    }
    index += 1
    skipOptionalWhitespace()
    let value: OperandValue
    if peek() == "|" {
      value = .literal(try parseQuotedLiteral())
    } else if peek() == "$" {
      index += 1
      value = .variable(name: try parseName())
    } else if isUnquotedLiteralStart() {
      value = .literal(try parseUnquotedLiteral())
    } else {
      throw syntaxError("expected a literal or variable option value")
    }
    return Option(name: name, value: value)
  }

  /// attribute = "@" identifier [o "=" o literal]
  ///
  /// The `[o "=" o literal]` is optional. When the attribute has no `=value`,
  /// the whitespace after the identifier must NOT be consumed here, because
  /// the next attribute in `*(s attribute)` needs it as its required
  /// whitespace. So this uses a non-consuming lookahead for the `=`.
  private mutating func parseAttribute() throws -> Attribute {
    index += 1 // consume "@"
    let name = try parseIdentifier()
    // Look ahead (without consuming) for an optional `o "="`.
    var i = index
    skipWS(&i)
    if i < chars.count && chars[i] == "=" {
      // There is an "=": consume the whitespace, the "=", and the value.
      index = i
      index += 1 // consume "="
      skipOptionalWhitespace()
      guard peek() == "|" || isUnquotedLiteralStart() else {
        throw syntaxError("expected a literal attribute value")
      }
      let value = peek() == "|" ? try parseQuotedLiteral() : try parseUnquotedLiteral()
      return Attribute(name: name, value: value)
    }
    // No "=": leave the whitespace for the next attribute's required whitespace.
    return Attribute(name: name, value: nil)
  }

  /// markup = "{" o "#" identifier *(s option) *(s attribute) o ["/"] "}"
  ///        / "{" o "/" identifier *(s option) *(s attribute) o "}"
  private mutating func parseMarkup(standaloneCheck: Bool) throws -> Markup {
    index += 1 // consume "{"
    skipOptionalWhitespace()
    var kind: Markup.Kind
    if peek() == "#" {
      index += 1
      kind = .open
    } else if peek() == "/" {
      index += 1
      kind = .close
    } else {
      throw syntaxError("expected \"#\" or \"/\" in markup")
    }
    skipOptionalWhitespace()
    let name = try parseIdentifier()
    var options: [Option] = []
    while isNextAfterWhitespaceStart() {
      try skipRequiredWhitespace()
      options.append(try parseOption())
    }
    var attributes: [Attribute] = []
    while isNextAfterWhitespace("@") {
      try skipRequiredWhitespace()
      attributes.append(try parseAttribute())
    }
    if standaloneCheck && kind == .open && peek() == "/" {
      index += 1
      kind = .standalone
      skipOptionalWhitespace()
    }
    skipOptionalWhitespace()
    guard peek() == "}" else {
      throw syntaxError("expected \"}\" to close the markup")
    }
    index += 1
    return Markup(kind: kind, name: name, options: options, attributes: attributes)
  }

  // MARK: - Literals, names, identifiers

  /// quoted-literal = "|" *(quoted-char / escaped-char) "|"
  private mutating func parseQuotedLiteral() throws -> String {
    guard peek() == "|" else {
      throw syntaxError("expected \"|\"")
    }
    index += 1
    var result = ""
    while !atEnd && peek() != "|" {
      if peek() == "\\" {
        result.append(try consumeEscapedChar())
      } else if CharClass.isQuotedChar(peek()) {
        result.append(peek())
        index += 1
      } else {
        throw syntaxError("character not allowed in a quoted literal")
      }
    }
    guard peek() == "|" else {
      throw syntaxError("expected \"|\" to close the quoted literal")
    }
    index += 1
    return result
  }

  /// unquoted-literal = 1*name-char
  ///
  /// The spec says an unquoted literal "can contain any characters also valid
  /// in name", and the conformance suite treats emoji (including multi-scalar
  /// emoji like 🏳️\u200d🌈) as valid unquoted literals. So the run continues
  /// while each character is a name char OR a non-delimiter, non-whitespace
  /// character (anything that cannot end the literal: "{", "}", "|", "\\",
  /// whitespace, or bidi). This is broader than the ABNF's name-char but
  /// matches the conformance, which is the M1 gate.
  private mutating func parseUnquotedLiteral() throws -> String {
    var result = ""
    while !atEnd {
      let c = peek()
      if CharClass.isNameChar(c) || isUnquotedLiteralExtraChar(c) {
        result.append(c)
        index += 1
      } else {
        break
      }
    }
    if result.isEmpty {
      throw syntaxError("expected an unquoted literal")
    }
    return result
  }

  /// Whether `c` can appear inside an unquoted literal even though it is not
  /// a name char: any character that is not a delimiter ("{", "}", "|", "\\"),
  /// whitespace, or bidi. This covers emoji and other name-adjacent characters
  /// the conformance suite exercises.
  private func isUnquotedLiteralExtraChar(_ c: Character) -> Bool {
    switch c {
    case "{", "}", "|", "\\", ":", "@":
      return false
    default:
      break
    }
    if Whitespace.isWhitespace(c) || Bidi.isBidi(c) {
      return false
    }
    return true
  }

  /// name = [bidi] name-start *name-char [bidi]
  ///
  /// The leading and trailing bidi marks are consumed (they are part of the
  /// grammar) but are NOT part of the name's value: the spec says they "are
  /// not part of the value of the name and MUST be treated as if they were not
  /// present when matching name or identifier strings". So the returned name
  /// excludes them.
  private mutating func parseName() throws -> String {
    var result = ""
    // Leading bidi: consumed, not part of the value.
    while !atEnd && Bidi.isBidi(peek()) {
      index += 1
    }
    guard !atEnd && CharClass.isNameStart(peek()) else {
      throw syntaxError("expected a name")
    }
    result.append(peek())
    index += 1
    while !atEnd && CharClass.isNameChar(peek()) {
      result.append(peek())
      index += 1
    }
    // Trailing bidi: consumed, not part of the value.
    while !atEnd && Bidi.isBidi(peek()) {
      index += 1
    }
    return result
  }

  /// identifier = [namespace ":"] name
  private mutating func parseIdentifier() throws -> String {
    var result = try parseName()
    if peek() == ":" {
      var i = index + 1
      skipWS(&i)
      if i < chars.count && (CharClass.isNameStart(chars[i]) || chars[i] == "_") {
        index += 1
        result.append(":")
        result.append(try parseName())
      }
    }
    return result
  }

  // MARK: - Whitespace, escapes, lookahead

  /// escaped-char = backslash ( backslash / "{" / "|" / "}" )
  private mutating func consumeEscapedChar() throws -> Character {
    guard peek() == "\\" else {
      throw syntaxError("expected \"\\\"")
    }
    index += 1
    guard !atEnd else {
      throw syntaxError("dangling escape at end of input")
    }
    let c = peek()
    switch c {
    case "\\", "{", "|", "}":
      index += 1
      return c
    default:
      throw syntaxError("invalid escape sequence")
    }
  }

  private var atEnd: Bool { index >= chars.count }

  private func peek() -> Character {
    // At end of input, return a sentinel that is not a valid grammar character,
    // so every `peek() == "…"` comparison fails gracefully and the callers'
    // guards throw a proper syntax error instead of crashing on an out-of-range
    // index. U+0000 is never a valid MessageFormat character.
    index < chars.count ? chars[index] : "\u{0}"
  }

  private mutating func skipOptionalWhitespace() {
    while !atEnd && (Whitespace.isWhitespace(peek()) || Bidi.isBidi(peek())) {
      index += 1
    }
  }

  private mutating func skipRequiredWhitespace() throws {
    // s = *bidi ws o : at least one whitespace, possibly surrounded by bidi.
    var sawWS = false
    while !atEnd {
      if Whitespace.isWhitespace(peek()) {
        sawWS = true
        index += 1
      } else if Bidi.isBidi(peek()) {
        index += 1
      } else {
        break
      }
    }
    if !sawWS {
      throw syntaxError("expected whitespace")
    }
  }

  private func skipWS(_ i: inout Int) {
    while i < chars.count && (Whitespace.isWhitespace(chars[i]) || Bidi.isBidi(chars[i])) {
      i += 1
    }
  }

  private func matchKeyword(_ kw: String, at i: inout Int) -> Bool {
    let kwChars = Array(kw)
    guard i + kwChars.count <= chars.count else { return false }
    for (n, ch) in kwChars.enumerated() where chars[i + n] != ch {
      return false
    }
    let after = i + kwChars.count
    if after < chars.count && CharClass.isNameChar(chars[after]) {
      return false
    }
    i += kwChars.count
    return true
  }

  private func isUnquotedLiteralStart() -> Bool {
    !atEnd && CharClass.isNameChar(peek())
  }

  private func isOptionStart() -> Bool {
    !atEnd && CharClass.isNameStart(peek())
  }

  private func peekIsSelectorStart() -> Bool {
    var i = index
    skipWS(&i)
    return i < chars.count && chars[i] == "$"
  }

  private func peekIsVariantStart() -> Bool {
    var i = index
    skipWS(&i)
    return i < chars.count && (chars[i] == "|" || chars[i] == "*" || CharClass.isNameChar(chars[i]))
  }

  private func peekIsVariantKeyStart() -> Bool {
    var i = index
    skipWS(&i)
    return i < chars.count && (chars[i] == "|" || chars[i] == "*" || CharClass.isNameChar(chars[i]))
  }

  private func syntaxError(_ reason: String) -> ParseError {
    ParseError(offset: index, reason: reason)
  }
}
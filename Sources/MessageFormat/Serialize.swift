// Serialize.swift — Sources/MessageFormat
// Serializes the data model (DataModel.swift) back to MessageFormat 2.0
// message text. The M1 round-trip requirement is that serializing a parsed
// model and parsing the result gives an equal model; this serializer is the
// other half of that.
//
// The serializer reproduces the source text's structure but normalizes
// whitespace to the grammar's minimal forms (it does not preserve the exact
// original whitespace, which the grammar treats as insignificant). Escapes
// are re-escaped where the target context requires them.

/// Serializes a `Message` back to MessageFormat 2.0 text.
public enum Serializer {
  /// Serialize `message` to message text.
  public static func serialize(_ message: Message) -> String {
    switch message {
    case .message(let declarations, let pattern):
      var out = ""
      for decl in declarations {
        out += serializeDeclaration(decl)
        out += " "
      }
      if declarations.isEmpty {
        // A simple message: the pattern is the whole message (no "{{ }}").
        out += serializePattern(pattern, insideQuoted: false)
      } else {
        // A complex message with a quoted-pattern body.
        out += "{{" + serializePattern(pattern, insideQuoted: true) + "}}"
      }
      return out
    case .select(let declarations, let selectors, let variants):
      var out = ""
      for decl in declarations {
        out += serializeDeclaration(decl)
        out += " "
      }
      out += serializeMatcher(selectors: selectors, variants: variants)
      return out
    }
  }

  // MARK: - Declarations

  private static func serializeDeclaration(_ decl: Declaration) -> String {
    switch decl {
    case .input(let name, let value):
      // The .input declaration's value is a variable-expression; serialize it
      // fully (it may carry a function and attributes).
      return ".input \(serializeExpression(value))"
    case .local(let name, let value):
      return ".local $\(name) = \(serializeExpression(value))"
    }
  }

  private static func serializeMatcher(selectors: [String], variants: [Variant]) -> String {
    var out = ".match"
    for sel in selectors {
      out += " $\(sel)"
    }
    for variant in variants {
      out += " " + serializeVariant(variant)
    }
    return out
  }

  private static func serializeVariant(_ variant: Variant) -> String {
    var out = ""
    for (i, key) in variant.keys.enumerated() {
      if i > 0 { out += " " }
      out += serializeVariantKey(key)
    }
    out += " {{\(serializePattern(variant.value, insideQuoted: true))}}"
    return out
  }

  private static func serializeVariantKey(_ key: VariantKey) -> String {
    switch key {
    case .literal(let s):
      return escapeUnquotedLiteral(s)
    case .fallback:
      return "*"
    }
  }

  // MARK: - Pattern

  private static func serializePattern(_ pattern: Pattern, insideQuoted: Bool) -> String {
    var out = ""
    for item in pattern.items {
      switch item {
      case .text(let s):
        out += escapeText(s, insideQuoted: insideQuoted)
      case .expression(let e):
        out += serializeExpression(e)
      case .markup(let m):
        out += serializeMarkup(m)
      }
    }
    return out
  }

  // MARK: - Expressions, functions, options, attributes, markup

  private static func serializeExpression(_ e: Expression) -> String {
    var out = "{"
    switch e.operand {
    case .literal(let s):
      out += escapeQuotedLiteral(s)
    case .variable(let name):
      out += "$" + name
    }
    if let f = e.function {
      out += " " + serializeFunction(f)
    }
    for attr in e.attributes {
      out += " " + serializeAttribute(attr)
    }
    out += "}"
    return out
  }

  private static func serializeFunction(_ f: Function) -> String {
    var out = ":\(f.name)"
    for opt in f.options {
      out += " " + serializeOption(opt)
    }
    return out
  }

  private static func serializeOption(_ o: Option) -> String {
    var out = "\(o.name)="
    switch o.value {
    case .literal(let s):
      out += escapeQuotedLiteral(s)
    case .variable(let name):
      out += "$" + name
    }
    return out
  }

  private static func serializeAttribute(_ a: Attribute) -> String {
    if let v = a.value {
      return "@\(a.name)=\(escapeQuotedLiteral(v))"
    }
    return "@\(a.name)"
  }

  private static func serializeMarkup(_ m: Markup) -> String {
    var out = "{"
    switch m.kind {
    case .open: out += "#"
    case .close: out += "/"
    case .standalone: out += "#"
    }
    out += m.name
    for opt in m.options {
      out += " " + serializeOption(opt)
    }
    for attr in m.attributes {
      out += " " + serializeAttribute(attr)
    }
    if m.kind == .standalone {
      out += "/"
    }
    out += "}"
    return out
  }

  // MARK: - Escaping

  /// Escape a run of pattern text. Backslash, "{", "}" are escaped.
  private static func escapeText(_ s: String, insideQuoted: Bool) -> String {
    var out = ""
    for c in s {
      switch c {
      case "\\", "{", "}":
        out.append("\\")
        out.append(c)
      default:
        out.append(c)
      }
    }
    return out
  }

  /// Escape a quoted-literal body: "|" and "\" are escaped.
  private static func escapeQuotedLiteral(_ s: String) -> String {
    var out = "|"
    for c in s {
      switch c {
      case "\\", "|":
        out.append("\\")
        out.append(c)
      default:
        out.append(c)
      }
    }
    out += "|"
    return out
  }

  /// An unquoted literal is a name-char run; if it is not a valid name-char
  /// run it must be quoted. The serializer quotes when necessary.
  private static func escapeUnquotedLiteral(_ s: String) -> String {
    let allNameChars = !s.isEmpty && s.allSatisfy { CharClass.isNameChar($0) }
    if allNameChars {
      return s
    }
    return escapeQuotedLiteral(s)
  }
}
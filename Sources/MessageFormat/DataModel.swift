// DataModel.swift — Sources/MessageFormat
// The MessageFormat 2.0 data model as Swift types, faithful to the working
// group's data-model JSON schema (conformance/spec/full/data-model/message.json).
//
// The schema has two message shapes:
//   - message:  { type: "message",  declarations: [...], pattern: [...] }
//   - select:   { type: "select",   declarations: [...], selectors: [...], variants: [...] }
//
// A simple message is a `message` with empty declarations and a pattern; a
// complex message with a quoted pattern is the same shape; a complex message
// with a matcher is a `select`. There is no separate "simple-start" in the
// data model: the ABNF's simple-start character folds into the pattern's
// first text run.
//
// The model is a value-type tree and serializes back to message text
// (Serialize.swift), so serializing then parsing gives an equal model (M1).
// It carries no resolution behavior: resolving variables, applying functions,
// and selecting variants is M2+.

/// A parsed MessageFormat 2.0 message: either a pattern message or a select.
public enum Message: Sendable, Equatable {
  /// A message with declarations and a pattern (a simple message, or a
  /// complex message whose body is a quoted pattern). `declarations` is empty
  /// for a simple message.
  case message(declarations: [Declaration], pattern: Pattern)

  /// A select: declarations, one or more selectors, and one or more variants.
  case select(declarations: [Declaration], selectors: [String], variants: [Variant])
}

/// A pattern: an ordered sequence of text runs, expressions, and markup.
/// Text is stored as a `String` run (consecutive text characters and escapes
/// are coalesced into one run at parse time); expressions and markup are
/// their own items.
public struct Pattern: Sendable, Equatable {
  public var items: [PatternItem]

  public init(items: [PatternItem] = []) {
    self.items = items
  }

  /// Whether the pattern has no items (an empty pattern).
  public var isEmpty: Bool { items.isEmpty }
}

/// One item in a pattern: a run of text, an expression placeholder, or a
/// markup tag.
public enum PatternItem: Sendable, Equatable {
  /// A run of literal text (escapes already resolved to their characters).
  case text(String)

  /// An expression placeholder: `{ literal|variable [:function] [@attr…] }`.
  case expression(Expression)

  /// A markup tag: `{#name …}`, `{/name …}`, or a standalone `{#name …/}`.
  case markup(Markup)
}

/// An expression: a literal or variable operand, an optional function, and
/// optional attributes.
public struct Expression: Sendable, Equatable {
  /// The operand: a literal value or a variable reference.
  public var operand: Operand

  /// The function (`:name`), or `nil` for a bare literal/variable.
  public var function: Function?

  /// The `@attribute` list, in source order. An attribute with no `=value`
  /// carries a `nil` value (the spec's "attribute with no value" form).
  public var attributes: [Attribute]

  public init(
    operand: Operand,
    function: Function? = nil,
    attributes: [Attribute] = []
  ) {
    self.operand = operand
    self.function = function
    self.attributes = attributes
  }
}

/// The operand of an expression: a literal or a variable.
public enum Operand: Sendable, Equatable {
  /// A literal value (`{|…|}` quoted or an unquoted name-char run).
  case literal(String)

  /// A variable reference (`$name`).
  case variable(name: String)
}

/// A function reference: `:name` with its options.
public struct Function: Sendable, Equatable {
  /// The function name, including any `namespace:` prefix (e.g. `test:select`).
  public var name: String

  /// The options (`name=value` or `name=$variable`), in source order.
  public var options: [Option]

  public init(name: String, options: [Option] = []) {
    self.name = name
    self.options = options
  }
}

/// A function or markup option: `identifier = (literal | variable)`.
public struct Option: Sendable, Equatable {
  /// The option name, including any `namespace:` prefix.
  public var name: String

  /// The option value: a literal or a variable reference.
  public var value: OperandValue

  public init(name: String, value: OperandValue) {
    self.name = name
    self.value = value
  }
}

/// The value side of an option: a literal string or a variable reference.
public enum OperandValue: Sendable, Equatable {
  case literal(String)
  case variable(name: String)
}

/// An `@attribute` on an expression or markup: `@name` or `@name=value`.
public struct Attribute: Sendable, Equatable {
  public var name: String

  /// The attribute value, or `nil` for the value-less `@name` form.
  public var value: String?

  public init(name: String, value: String? = nil) {
    self.name = name
    self.value = value
  }
}

/// A markup tag: open (`{#name …}`), close (`{/name …}`), or standalone
/// (`{#name …/}`).
public struct Markup: Sendable, Equatable {
  /// The kind of markup.
  public enum Kind: Sendable, Equatable {
    case open
    case standalone
    case close
  }

  public var kind: Kind

  /// The tag name, including any `namespace:` prefix.
  public var name: String

  /// The options, in source order.
  public var options: [Option]

  /// The attributes, in source order.
  public var attributes: [Attribute]

  public init(
    kind: Kind, name: String, options: [Option] = [], attributes: [Attribute] = []
  ) {
    self.kind = kind
    self.name = name
    self.options = options
    self.attributes = attributes
  }
}

/// A declaration in a message: `.input` or `.local`.
public enum Declaration: Sendable, Equatable {
  /// `.input { $name }` — the spec restricts `.input` to a variable operand.
  case input(name: String, value: Expression)

  /// `.local $name = expression`.
  case local(name: String, value: Expression)
}

/// One variant of a select: its keys and its quoted-pattern body.
public struct Variant: Sendable, Equatable {
  /// The variant keys. A key is a literal or the `*` fallback (represented
  /// as `.fallback`). Multiple keys (`1.0 1`) are allowed.
  public var keys: [VariantKey]

  /// The variant's body pattern (the `{{ … }}` content).
  public var value: Pattern

  public init(keys: [VariantKey], value: Pattern) {
    self.keys = keys
    self.value = value
  }
}

/// A variant key: a literal string or the `*` fallback.
public enum VariantKey: Sendable, Equatable {
  case literal(String)
  case fallback
}
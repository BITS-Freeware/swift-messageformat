// DataModelError.swift — Sources/MessageFormat
// The data-model errors the specification names (syntax.md "A message can only
// be considered valid if..."), produced during validation of a parsed model.
// At M1 the validator checks the structural rules that do not need resolution:
// duplicate declarations, variant-key mismatch, missing fallback variant,
// duplicate variant, and missing selector annotation. The resolution errors
// (unresolved-variable, bad-operand, …) land at M2 with the formatter.

/// A data-model error: the message parsed but violates a structural rule.
public struct DataModelError: Error, Equatable, CustomStringConvertible {
  /// The error type, as the conformance suite names it.
  public let type: String

  /// A short description of the violation.
  public let reason: String

  public init(type: String, reason: String) {
    self.type = type
    self.reason = reason
  }

  public var description: String {
    "\(type): \(reason)"
  }
}

/// Validates a parsed `Message` against the data-model rules that do not
/// require resolution. Throws the first violation found.
public enum DataModelValidator {
  /// Validate `message`, throwing a `DataModelError` for the first violation.
  public static func validate(_ message: Message) throws {
    switch message {
    case .message(let declarations, let pattern):
      try validateDeclarations(declarations)
      try validatePatternExpressions(pattern, declarations: declarations)
    case .select(let declarations, let selectors, let variants):
      try validateDeclarations(declarations)
      try validateMatcher(selectors: selectors, variants: variants, declarations: declarations)
      for variant in variants {
        try validatePatternExpressions(variant.value, declarations: declarations)
      }
    }
  }

  // MARK: - Pattern expressions

  /// Every expression in a pattern must not repeat an option name within one
  /// function (the conformance's duplicate-option-name rule).
  private static func validatePatternExpressions(
    _ pattern: Pattern,
    declarations: [Declaration]
  ) throws {
    for item in pattern.items {
      switch item {
      case .expression(let expression):
        if let function = expression.function {
          try validateOptionNames(function)
        }
      case .markup(let markup):
        for option in markup.options {
          _ = option
        }
        // Markup options are checked per markup tag below.
        try validateOptionNamesInOptions(markup.options)
      case .text:
        break
      }
    }
  }

  /// Check a function's option names for duplicates.
  private static func validateOptionNames(_ function: Function) throws {
    var seen = Set<String>()
    for option in function.options {
      if seen.contains(option.name) {
        throw DataModelError(
          type: "duplicate-option-name",
          reason: "function :\(function.name) repeats option \(option.name)")
      }
      seen.insert(option.name)
    }
  }

  /// Check a list of options (as on a markup tag) for duplicate names.
  private static func validateOptionNamesInOptions(_ options: [Option]) throws {
    var seen = Set<String>()
    for option in options {
      if seen.contains(option.name) {
        throw DataModelError(
          type: "duplicate-option-name",
          reason: "markup repeats option \(option.name)")
      }
      seen.insert(option.name)
    }
  }

  // MARK: - Declarations

  /// The declaration rules:
  /// - A declaration MUST NOT bind a variable that appears as a variable
  ///   anywhere within a previous declaration.
  /// - An input-declaration MUST NOT bind a variable that appears anywhere
  ///   within the function of its variable-expression.
  /// - A local-declaration MUST NOT bind a variable that appears in its
  ///   expression.
  /// (Together these make a duplicate or self-referential binding an error.)
  private static func validateDeclarations(_ declarations: [Declaration]) throws {
    var bound = Set<String>()
    // The variables referenced (as operands or option values) by each
    // declaration so far, in order. A later declaration MUST NOT bind a
    // variable that appears in an earlier declaration's expression.
    var referencedBefore: [String] = []
    for decl in declarations {
      switch decl {
      case .input(let name, let value):
        // The bound variable must not appear in the value's function.
        if let f = value.function, referencesVariable(named: name, in: f) {
          throw DataModelError(
            type: "duplicate-declaration",
            reason: ".input \\(name) binds a variable that appears in its own function")
        }
        if bound.contains(name) {
          throw DataModelError(
            type: "duplicate-declaration",
            reason: ".input \\(name) is declared twice")
        }
        if referencedBefore.contains(name) {
          throw DataModelError(
            type: "duplicate-declaration",
            reason: ".input \\(name) appears as a variable in a previous declaration")
        }
        bound.insert(name)
        referencedBefore.append(contentsOf: variablesReferenced(by: value))
      case .local(let name, let value):
        // The bound variable must not appear anywhere in its own expression.
        if referencesVariable(named: name, in: value) {
          throw DataModelError(
            type: "duplicate-declaration",
            reason: ".local \\(name) references itself in its own expression")
        }
        if bound.contains(name) {
          throw DataModelError(
            type: "duplicate-declaration",
            reason: ".local \\(name) is declared twice")
        }
        if referencedBefore.contains(name) {
          throw DataModelError(
            type: "duplicate-declaration",
            reason: ".local \\(name) appears as a variable in a previous declaration")
        }
        bound.insert(name)
        referencedBefore.append(contentsOf: variablesReferenced(by: value))
      }
    }
  }

  /// The variable names referenced (as operands or option values) by
  /// `expression`, in source order.
  private static func variablesReferenced(by expression: Expression) -> [String] {
    var result: [String] = []
    if case .variable(let n) = expression.operand {
      result.append(n)
    }
    if let f = expression.function {
      for option in f.options {
        if case .variable(let n) = option.value {
          result.append(n)
        }
      }
    }
    return result
  }

  /// Whether `name` appears as a variable anywhere in `expression` (operand,
  /// function options, or attributes).
  private static func referencesVariable(named name: String, in expression: Expression) -> Bool {
    if case .variable(let n) = expression.operand, n == name {
      return true
    }
    if let f = expression.function, referencesVariable(named: name, in: f) {
      return true
    }
    return false
  }

  /// Whether `name` appears as a variable anywhere in `function` (its options).
  private static func referencesVariable(named name: String, in function: Function) -> Bool {
    for option in function.options {
      if case .variable(let n) = option.value, n == name {
        return true
      }
    }
    return false
  }

  // MARK: - Matcher

  /// The matcher rules:
  /// - Variant Key Mismatch: the number of keys on each variant MUST equal the
  ///   number of selectors.
  /// - Missing Fallback Variant: at least one variant's keys must all be `*`.
  /// - Missing Selector Annotation: each selector MUST be a variable that
  ///   directly or indirectly references a declaration with a function.
  /// - Duplicate Variant: each variant's keys must be unique (literals compared
  ///   by string value).
  private static func validateMatcher(
    selectors: [String],
    variants: [Variant],
    declarations: [Declaration]
  ) throws {
    // Variant Key Mismatch.
    for (i, variant) in variants.enumerated() {
      if variant.keys.count != selectors.count {
        throw DataModelError(
          type: "variant-key-mismatch",
          reason: "variant \(i) has \(variant.keys.count) keys but there are \(selectors.count) selectors")
      }
    }
    // Missing Fallback Variant: at least one variant whose keys are all `*`.
    let hasFallback = variants.contains { variant in
      variant.keys.allSatisfy { key in
        if case .fallback = key { return true }
        return false
      }
    }
    if !hasFallback {
      throw DataModelError(
        type: "missing-fallback-variant",
        reason: "no variant has all keys equal to the catch-all `*`")
    }
    // Duplicate Variant: keys unique by string value. A literal key and the
    // catch-all `*` key are different kinds of key, so they never collide even
    // when the literal's value is "*"; only literal keys compare by their
    // string value (the spec: "Literal keys are compared by their string
    // values, not their syntactical appearance"). Literal keys are compared
    // NFC-normalized: the conformance's functions/string cases 5 and 6 expect
    // NFC-equivalent keys (e.g. Ḍ̇ and Ḍ̇) to be duplicates.
    var seen = Set<String>()
    for variant in variants {
      let keyString = variant.keys.map { key -> String in
        switch key {
        case .literal(let s): return "l\u{1F}" + nfcNormalize(s)
        case .fallback: return "f"
        }
      }.joined(separator: "\u{1E}")
      if seen.contains(keyString) {
        throw DataModelError(
          type: "duplicate-variant",
          reason: "duplicate variant keys: \(keyString)")
      }
      seen.insert(keyString)
    }
    // Missing Selector Annotation: each selector must directly or indirectly
    // reference a declaration with a function.
    for selector in selectors {
      if !referencesFunctionDeclaration(named: selector, declarations: declarations) {
        throw DataModelError(
          type: "missing-selector-annotation",
          reason: "selector \\(selector) does not reference a declaration with a function")
      }
    }
  }

  /// Whether `name` (directly or through a chain of declarations) reaches a
  /// declaration whose value has a function. `visited` breaks the cycle when a
  /// declaration references itself (e.g. `.local $foo = {$foo}`), which would
  /// otherwise recurse forever.
  private static func referencesFunctionDeclaration(
    named name: String,
    declarations: [Declaration],
    visited: Set<String> = []
  ) -> Bool {
    // A direct declaration with a function.
    for decl in declarations {
      switch decl {
      case .input(let declName, let value):
        if declName == name, value.function != nil {
          return true
        }
      case .local(let declName, let value):
        if declName == name, value.function != nil {
          return true
        }
      }
    }
    // Indirect: a declaration whose value references `name` as a variable and
    // whose own binding reaches a function. Guard against re-entering a
    // declaration already on the chain (self-reference cycles).
    if visited.contains(name) {
      return false
    }
    var nextVisited = visited
    nextVisited.insert(name)
    for decl in declarations {
      let declName = declName(of: decl) ?? ""
      if nextVisited.contains(declName) {
        continue
      }
      switch decl {
      case .input(_, let value):
        if referencesVariableChain(named: name, in: value),
          referencesFunctionDeclaration(named: declName, declarations: declarations, visited: nextVisited)
        {
          return true
        }
      case .local(_, let value):
        if referencesVariableChain(named: name, in: value),
          referencesFunctionDeclaration(named: declName, declarations: declarations, visited: nextVisited)
        {
          return true
        }
      }
    }
    return false
  }

  private static func declName(of decl: Declaration) -> String? {
    switch decl {
    case .input(let name, _): return name
    case .local(let name, _): return name
    }
  }

  /// Whether `name` appears as a variable anywhere in `expression`, including
  /// inside a function's options.
  private static func referencesVariableChain(named name: String, in expression: Expression) -> Bool {
    if case .variable(let n) = expression.operand, n == name {
      return true
    }
    if let f = expression.function {
      for option in f.options {
        if case .variable(let n) = option.value, n == name {
          return true
        }
      }
    }
    return false
  }
}
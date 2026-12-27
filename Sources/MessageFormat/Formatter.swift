// Formatter.swift — Sources/MessageFormat
// The M2 formatter: resolves a parsed message and formats it to a string.
//
// The resolution follows formatting.md:
//   - Declarations bind variables (`.input` from the input mapping, `.local`
//     from their expression's resolved value).
//   - Expressions resolve by literal / variable / function resolution.
//   - A function with no handler emits an `unknown-function` error and
//     resolves to a fallback value.
//   - `:string` is the one built-in function at M2: its resolved value is the
//     operand's string (NFC-normalized for selection), with selection support.
//   - Pattern selection (`.match`) uses Match / BetterThan on the resolved
//     selector values, with the variant-comparison algorithm from the spec.
//   - Formatting applies the Default Bidi Strategy (isolation controls around
//     placeholders) unless the case's bidi strategy is "none".
//
// Errors are collected (non-fatal where the spec says so) and reported
// alongside the formatted string, so the harness can check both.

import Foundation

/// The result of formatting a message: the string plus any errors emitted.
public struct FormatResult: Sendable, Equatable {
  /// The formatted string.
  public var string: String

  /// The errors emitted during resolution and formatting, in order.
  public var errors: [FormatError]

  public init(string: String, errors: [FormatError] = []) {
    self.string = string
    self.errors = errors
  }
}

/// An error emitted during formatting. The `type` matches the conformance
/// suite's error types (`unresolved-variable`, `unknown-function`,
/// `bad-operand`, `bad-option`, `bad-selector`).
public struct FormatError: Sendable, Equatable {
  public var type: String
  public var reason: String

  public init(type: String, reason: String) {
    self.type = type
    self.reason = reason
  }
}

/// Formats a parsed message to a string.
public struct Formatter {
  /// The input mapping: variable name -> string value.
  private let inputs: [String: String]

  /// The bidi isolation strategy: "default" (isolation controls) or "none".
  private let bidiStrategy: String

  /// The locale the number functions format with (resolved to locale data).
  private let locale: String

  /// The resolved locale data for the number functions.
  private let localeData: LocaleData?

  /// Whether the test-only registry functions (`:test:function`,
  /// `:test:select`, `:test:format`) resolve. They are opt-in (ROADMAP M7
  /// gate 6): the conformance harness turns them on; a default formatter
  /// treats them as unknown functions.
  private let testFunctionsEnabled: Bool

  /// The errors collected so far.
  private var errors: [FormatError] = []

  /// Creates a formatter.
  /// - Parameters:
  ///   - inputs: the external input values, keyed by variable name.
  ///   - bidiStrategy: "default" or "none" (default "default").
  ///   - locale: the BCP 47 language tag the number functions format with
  ///     (default "en", the conformance default).
  ///   - testFunctions: whether the test-only registry functions resolve
  ///     (default false; the conformance harness sets true).
  public init(
    inputs: [String: String] = [:],
    bidiStrategy: String = "default",
    locale: String = "en",
    testFunctions: Bool = false
  ) {
    self.inputs = inputs
    self.bidiStrategy = bidiStrategy
    self.locale = locale
    self.localeData = LocaleResolver.resolve(locale)
    self.testFunctionsEnabled = testFunctions
  }

  /// Formats `message` to a string, collecting errors.
  public mutating func format(_ message: Message) -> FormatResult {
    errors = []
    switch message {
    case .message(let declarations, let pattern):
      let bindings = try? resolveDeclarations(declarations)
      let all = mergeBindings(declarations, into: bindings ?? [:])
      let selected = pattern
      let string = formatPattern(selected, bindings: all)
      return FormatResult(string: string, errors: errors)
    case .select(let declarations, let selectors, let variants):
      let bindings = resolveDeclarationsChecked(declarations)
      let all = mergeBindings(declarations, into: bindings)
      let selected = selectVariant(selectors: selectors, variants: variants, bindings: all)
      let string = formatPattern(selected, bindings: all)
      return FormatResult(string: string, errors: errors)
    }
  }

  // MARK: - Declarations

  /// Resolve the declarations, binding variables. Throws on a fatal error
  /// (a duplicate declaration is a data-model error caught earlier).
  private mutating func resolveDeclarations(_ declarations: [Declaration]) throws -> [String: ResolvedValue] {
    var bindings: [String: ResolvedValue] = [:]
    for decl in declarations {
      switch decl {
      case .input(let name, let value):
        // The input value comes from the input mapping; the declaration's
        // function (if any) applies to it.
        let raw = inputs[name]
        let resolved: ResolvedValue
        if let raw {
          resolved = ResolvedValue(string: raw)
        } else {
          resolved = .fallback("$\(name)")
          errors.append(FormatError(type: "unresolved-variable", reason: "input \\(name) has no value"))
        }
        bindings[name] = applyFunction(value, to: resolved, bindings: bindings)
      case .local(let name, let value):
        let resolved = resolveExpression(value, bindings: bindings)
        // A local declaration whose expression resolved to a fallback binds
        // the fallback, so a later use of the variable reports the variable
        // (the conformance's currency case 7 re-uses $n after a bad :currency).
        bindings[name] = resolved
      }
    }
    return bindings
  }

  /// Like resolveDeclarations but never throws (the data-model validator has
  /// already run for the conformance cases).
  private mutating func resolveDeclarationsChecked(_ declarations: [Declaration]) -> [String: ResolvedValue] {
    (try? resolveDeclarations(declarations)) ?? [:]
  }

  /// Merge the declaration bindings into the input mapping. An `.input`
  /// declaration's binding shadows the input value of the same name (the
  /// declaration's resolved value, with its function applied, is what later
  /// expressions see).
  private func mergeBindings(
    _ declarations: [Declaration],
    into bindings: [String: ResolvedValue]
  ) -> [String: ResolvedValue] {
    var all = inputs.mapValues { ResolvedValue(string: $0) }
    for (name, value) in bindings {
      all[name] = value
    }
    return all
  }

  // MARK: - Expression resolution

  /// Resolve an expression to a resolved value.
  private mutating func resolveExpression(_ expression: Expression, bindings: [String: ResolvedValue]) -> ResolvedValue {
    // 1. Resolve the operand (if any).
    var operandValue: ResolvedValue?
    if let operand = optionalOperand(expression) {
      operandValue = resolveOperand(operand, bindings: bindings)
    }
    // 2. If there is a function, resolve it. The function is resolved even
    //    when the operand is a fallback: the conformance's test functions
    //    emit their own errors (bad-operand) for a non-number operand rather
    //    than short-circuiting (pattern-selection case 11). Only a
    //    function-less expression with a fallback operand is a fallback.
    if let function = expression.function {
      return resolveFunction(function, operand: operandValue, expression: expression, bindings: bindings)
    }
    // 3. No function: an expression whose operand resolves to a fallback is a
    //    fallback; otherwise the resolved value is the operand's.
    if let operandValue, operandValue.isFallback {
      return fallbackFor(expression, operandValue: operandValue)
    }
    return operandValue ?? .fallback(replacementCharacter)
  }

  /// The expression's operand, if it has one. A bare function expression
  /// (`{:func}`) has no operand.
  private func optionalOperand(_ expression: Expression) -> Operand? {
    switch expression.operand {
    case .literal:
      return expression.operand
    case .variable:
      return expression.operand
    }
  }

  /// Resolve an operand (literal or variable) to a resolved value.
  private mutating func resolveOperand(_ operand: Operand, bindings: [String: ResolvedValue]) -> ResolvedValue {
    switch operand {
    case .literal(let s):
      return .literal(s)
    case .variable(let name):
      if let bound = bindings[name] {
        return bound
      }
      // An implicit reference to an input value.
      if let input = inputs[name] {
        return ResolvedValue(string: input)
      }
      errors.append(FormatError(type: "unresolved-variable", reason: "variable \\(name) has no value"))
      return .fallback("$\(name)")
    }
  }

  /// Resolve a function expression: find the handler, resolve options, call.
  private mutating func resolveFunction(
    _ function: Function,
    operand: ResolvedValue?,
    expression: Expression,
    bindings: [String: ResolvedValue]
  ) -> ResolvedValue {
    // Resolve the options (non-fatal errors only). Track which options were
    // set by a literal (the `select` option of the number functions must be a
    // literal; a variable select emits bad-option).
    var options: [String: ResolvedValue] = [:]
    var literalOptionNames = Set<String>()
    for option in function.options {
      let value: ResolvedValue
      switch option.value {
      case .literal(let s):
        value = ResolvedValue(string: s)
        literalOptionNames.insert(option.name)
      case .variable(let name):
        if let bound = bindings[name] {
          value = bound
        } else if let input = inputs[name] {
          value = ResolvedValue(string: input)
        } else {
          errors.append(FormatError(type: "unresolved-variable", reason: "option variable \(name) has no value"))
          value = .fallback("$\(name)")
        }
      }
      if value.isFallback {
        errors.append(FormatError(type: "bad-option", reason: "option \(option.name) resolved to a fallback"))
        continue
      }
      options[option.name] = value
    }

    // Process u: options (u:dir, u:id) before the handler. A number function's
    // resolved value has a known LTR directionality (numbers are neutral LTR)
    // and does not require isolation, so the Default Bidi Strategy leaves it
    // unwrapped (the conformance's bidi cases 16, 19, 20 expect a bare "1").
    var directionality: Directionality = function.name == "number" || function.name == "integer"
      || function.name == "percent" || function.name == "offset" || function.name == "currency"
      ? .ltr : .unknown
    var requiresIsolation = false
    if let dir = options["u:dir"] {
      switch dir.string {
      case "ltr":
        directionality = .ltr
        requiresIsolation = true
      case "rtl":
        directionality = .rtl
        requiresIsolation = true
      case "auto":
        directionality = .unknown
        requiresIsolation = true
      case "inherit":
        directionality = .unknown
        requiresIsolation = false
      default:
        errors.append(FormatError(type: "bad-option", reason: "u:dir value \\(dir.string) is not valid"))
      }
      options.removeValue(forKey: "u:dir")
    }

    // Find the function handler.
    switch function.name {
    case "string":
      // :string — the resolved value is the operand's string, NFC-normalized
      // for selection. Per the conformance (functions/string case 3), :string
      // on a fallback operand still produces a selectable :string value (whose
      // string is the operand's representation), NOT a fallback: the
      // unresolved-variable error was already emitted, and the selector then
      // supports selection (its Match just compares strings), so no
      // bad-selector is emitted.
      let base = operand?.string ?? ""
      let nfc = normalizeNFC(base)
      // The matcher/comparator closures must not capture the mutating self,
      // so they use a free NFC function.
      let result = ResolvedValue(
        string: nfc,
        directionality: directionality,
        requiresIsolation: requiresIsolation,
        supportsSelection: true,
        matcher: { key in nfcNormalize(key) == nfc },
        comparator: { _, _ in false }
      )
      return result
    case "test:function", "test:select", "test:format":
      // The test-only registry functions (conformance/README.md). They are
      // opt-in (ROADMAP M7 gate 6): the conformance harness turns them on;
      // a default formatter treats them as unknown functions.
      if testFunctionsEnabled {
        // When enabled, the test-function registry handles the expression.
        // A nil return means resolution failed and the registry already
        // appended its error (bad-operand / bad-option); the fallback is
        // returned without an additional unknown-function error.
        if let resolved = TestFunctions.resolve(
          name: function.name, operand: operand, options: options, errors: &errors
        ) {
          return resolved
        }
        return fallbackFor(expression, operandValue: operand)
      }
      // Not enabled: the test functions are unknown functions.
      errors.append(FormatError(type: "unknown-function", reason: "function :\(function.name) has no handler"))
      return fallbackFor(expression, operandValue: operand)
    case "number":
      // :number — M4. The operand must be a numeric operand (a number-literal
      // string); otherwise a bad-operand error and a fallback. The `select`
      // option must be a literal (plural/ordinal/exact); a variable select
      // emits bad-option and the value does not support selection.
      return resolveNumber(
        operand: operand, options: options, function: function,
        literalOptionNames: literalOptionNames,
        directionality: directionality, requiresIsolation: requiresIsolation,
        expression: expression
      )
    case "integer":
      return resolveInteger(
        operand: operand, options: options, function: function,
        literalOptionNames: literalOptionNames,
        directionality: directionality, requiresIsolation: requiresIsolation,
        expression: expression
      )
    case "percent":
      return resolvePercent(
        operand: operand, options: options, function: function,
        literalOptionNames: literalOptionNames,
        directionality: directionality, requiresIsolation: requiresIsolation,
        expression: expression
      )
    case "offset":
      return resolveOffset(
        operand: operand, options: options, function: function,
        literalOptionNames: literalOptionNames,
        directionality: directionality, requiresIsolation: requiresIsolation,
        expression: expression
      )
    case "currency":
      return resolveCurrency(
        operand: operand, options: options, function: function,
        literalOptionNames: literalOptionNames,
        directionality: directionality, requiresIsolation: requiresIsolation,
        expression: expression
      )
    default:
      errors.append(FormatError(type: "unknown-function", reason: "function :\(function.name) has no handler"))
      return fallbackFor(expression, operandValue: operand)
    }
  }

  /// Resolve a :number expression.
  private mutating func resolveNumber(
    operand: ResolvedValue?,
    options: [String: ResolvedValue],
    function: Function,
    literalOptionNames: Set<String>,
    directionality: Directionality,
    requiresIsolation: Bool,
    expression: Expression
  ) -> ResolvedValue {
    // The operand must resolve to a number-literal.
    guard let operand else {
      errors.append(FormatError(type: "bad-operand", reason: ":number has no operand"))
      return fallbackFor(expression, operandValue: nil)
    }
    if operand.isFallback {
      // The operand is a fallback (e.g. an unresolved variable). The
      // unresolved-variable error was already emitted; :number on a fallback
      // operand also emits bad-operand because the fallback is not a
      // number-literal (the conformance's fallback case 3).
      errors.append(FormatError(type: "bad-operand", reason: ":number operand is not a number-literal"))
      return fallbackFor(expression, operandValue: operand)
    }
    // A number-function value used as another number function's operand is not
    // allowed when its `select` option was a literal (the conformance's integer
    // case 11 / number case 38): the operand's select=literal makes it an
    // invalid selector operand, so emit bad-option. The formatting of the
    // resolved value is NOT affected by the select option (the spec), so the
    // value still formats; it just does not support selection.
    var operandHasLiteralSelect = false
    if let payload = operand.numberPayload, operand.selectIsLiteral == true {
      errors.append(FormatError(type: "bad-option", reason: ":number operand has a literal select"))
      operandHasLiteralSelect = true
    }
    // The operand may be a number-function resolved value whose formatted string
    // is not a number-literal; read its numeric payload.
    let literal: NumberLiteral
    if let payload = operand.numberPayload {
      literal = payload.literal
    } else {
      guard let parsed = NumberFormatting.parseNumberLiteral(operand.string) else {
        errors.append(FormatError(type: "bad-operand", reason: ":number operand is not a number-literal"))
        return fallbackFor(expression, operandValue: operand)
      }
      literal = parsed
    }
    // The `select` option must be a literal.
    var selectMode = "plural"
    var selectIsLiteral = true
    if let select = options["select"] {
      // Determine whether the select option was set by a literal or a variable.
      // The options mapping lost that distinction, so check the function's
      // options directly.
      selectIsLiteral = literalOptionNames.contains("select")
      if !selectIsLiteral {
        errors.append(FormatError(type: "bad-option", reason: ":number select must be a literal"))
        selectMode = select.string
      } else {
        selectMode = select.string
      }
    }
    // Validate the digit-size options: their values must match the
    // digit-size-option production ("0" / ("1"-"9") [DIGIT]); an invalid value
    // emits a bad-option error and is ignored (the conformance's
    // functions/number cases 28 and 32 use minimumFractionDigits=foo).
    let digitSizeOptions = [
      "minimumFractionDigits", "maximumFractionDigits", "minimumIntegerDigits",
      "minimumSignificantDigits", "maximumSignificantDigits", "roundingIncrement",
    ]
    var stringOptions = options.mapValues { $0.string }
    for name in digitSizeOptions {
      guard let value = stringOptions[name] else { continue }
      if !NumberFormatting.isValidDigitSizeOption(value) {
        errors.append(FormatError(type: "bad-option", reason: ":number \(name) value \(value) is not a digit size"))
        stringOptions.removeValue(forKey: name)
      }
    }
    // Format the number.
    let formatted = NumberFormatting.format(literal, options: stringOptions, locale: localeData)
    // Build the resolved value with selection support unless select is a
    // variable (bad-option) — then it does not support selection. The numeric
    // payload carries the literal, options, and sign display so a later number
    // function (e.g. :offset over this :number) inherits them.
    let exact = NumberFormatting.exactSerialization(literal, options: stringOptions)
    let locale = self.locale
    // Selection is supported when the select option is a literal AND the operand
    // is not itself a number-function value with a literal select (which emits
    // bad-option and disables selection without affecting the formatting).
    let supportsSelection = selectIsLiteral && !operandHasLiteralSelect
    let payload = NumberPayload(
      literal: literal, options: stringOptions,
      signDisplay: stringOptions["signDisplay"] ?? "auto"
    )
    var result = ResolvedValue(
      string: formatted,
      directionality: directionality,
      requiresIsolation: requiresIsolation,
      supportsSelection: supportsSelection,
      selectIsLiteral: options["select"] != nil ? selectIsLiteral : nil,
      numberPayload: payload
    )
    if supportsSelection {
      let exactStr = exact
      let mode = selectMode
      result.matcher = { key in
        numberMatch(key: key, exact: exactStr, mode: mode, literal: literal, locale: locale)
      }
      result.comparator = { key1, key2 in
        numberBetterThan(key1: key1, key2: key2)
      }
    }
    return result
  }

  /// Resolve an :integer expression: like :number but the value is truncated
  /// to an integer (the fraction is dropped), and the fraction digit options
  /// are discarded.
  private mutating func resolveInteger(
    operand: ResolvedValue?,
    options: [String: ResolvedValue],
    function: Function,
    literalOptionNames: Set<String>,
    directionality: Directionality,
    requiresIsolation: Bool,
    expression: Expression
  ) -> ResolvedValue {
    guard let operand else {
      errors.append(FormatError(type: "bad-operand", reason: ":integer has no operand"))
      return fallbackFor(expression, operandValue: nil)
    }
    if operand.isFallback {
      return fallbackFor(expression, operandValue: operand)
    }
    // A number-function value used as another number function's operand is not
    // allowed when its `select` option was a literal (the conformance's integer
    // case 11): emit bad-option. The formatting is not affected (the spec), so
    // the value still formats; it just does not support selection.
    var operandHasLiteralSelect = false
    if let payload = operand.numberPayload, operand.selectIsLiteral == true {
      errors.append(FormatError(type: "bad-option", reason: ":integer operand has a literal select"))
      operandHasLiteralSelect = true
    }
    // The operand may be a number-function resolved value whose formatted string
    // is not a number-literal; read its numeric payload.
    let literal: NumberLiteral
    if let payload = operand.numberPayload {
      literal = payload.literal
    } else {
      guard let parsed = NumberFormatting.parseNumberLiteral(operand.string) else {
        errors.append(FormatError(type: "bad-operand", reason: ":integer operand is not a number-literal"))
        return fallbackFor(expression, operandValue: operand)
      }
      literal = parsed
    }
    // Truncate to an integer: drop the fraction digits and apply any exponent.
    var allDigits = literal.intDigits + literal.fracDigits
    var pointFromRight = literal.fracDigits.count - literal.exponent
    if pointFromRight < 0 {
      allDigits += String(repeating: "0", count: -pointFromRight)
      pointFromRight = 0
    }
    if pointFromRight > allDigits.count {
      allDigits = String(repeating: "0", count: pointFromRight - allDigits.count) + allDigits
    }
    let intPartDigits = String(allDigits.prefix(allDigits.count - pointFromRight))
    var intLiteral = NumberLiteral(
      negative: literal.negative, intDigits: intPartDigits, fracDigits: "", exponent: 0
    )
    // The `select` option must be a literal.
    var selectMode = "plural"
    var selectIsLiteral = true
    if let select = options["select"] {
      selectIsLiteral = literalOptionNames.contains("select")
      if !selectIsLiteral {
        errors.append(FormatError(type: "bad-option", reason: ":integer select must be a literal"))
      }
      selectMode = select.string
    }
    var stringOptions = options.mapValues { $0.string }
    // Discard the fraction digit options for :integer.
    stringOptions.removeValue(forKey: "minimumFractionDigits")
    stringOptions.removeValue(forKey: "maximumFractionDigits")
    stringOptions.removeValue(forKey: "minimumSignificantDigits")
    for name in ["minimumIntegerDigits", "maximumSignificantDigits"] {
      guard let value = stringOptions[name] else { continue }
      if !NumberFormatting.isValidDigitSizeOption(value) {
        errors.append(FormatError(type: "bad-option", reason: ":integer \(name) value \(value) is not a digit size"))
        stringOptions.removeValue(forKey: name)
      }
    }
    let formatted = NumberFormatting.format(intLiteral, options: stringOptions, locale: localeData)
    let exact = NumberFormatting.exactSerialization(intLiteral, options: stringOptions)
    let locale = self.locale
    let supportsSelection = selectIsLiteral && !operandHasLiteralSelect
    let payload = NumberPayload(
      literal: intLiteral, options: stringOptions,
      signDisplay: stringOptions["signDisplay"] ?? "auto"
    )
    var result = ResolvedValue(
      string: formatted, directionality: directionality,
      requiresIsolation: requiresIsolation, supportsSelection: supportsSelection,
      selectIsLiteral: options["select"] != nil ? selectIsLiteral : nil,
      numberPayload: payload
    )
    if supportsSelection {
      let exactStr = exact
      let mode = selectMode
      result.matcher = { key in
        numberMatch(key: key, exact: exactStr, mode: mode, literal: intLiteral, locale: locale)
      }
      result.comparator = { key1, key2 in numberBetterThan(key1: key1, key2: key2) }
    }
    return result
  }

  /// Resolve a :percent expression: the operand's value is multiplied by 100.
  private mutating func resolvePercent(
    operand: ResolvedValue?,
    options: [String: ResolvedValue],
    function: Function,
    literalOptionNames: Set<String>,
    directionality: Directionality,
    requiresIsolation: Bool,
    expression: Expression
  ) -> ResolvedValue {
    guard let operand else {
      errors.append(FormatError(type: "bad-operand", reason: ":percent has no operand"))
      return fallbackFor(expression, operandValue: nil)
    }
    if operand.isFallback {
      return fallbackFor(expression, operandValue: operand)
    }
    // The operand may be a number-function resolved value whose formatted
    // string carries a percent sign; read its numeric payload instead of
    // re-parsing the string.
    let literal: NumberLiteral
    if let payload = operand.numberPayload {
      literal = payload.literal
    } else {
      guard let parsed = NumberFormatting.parseNumberLiteral(operand.string) else {
        errors.append(FormatError(type: "bad-operand", reason: ":percent operand is not a number-literal"))
        return fallbackFor(expression, operandValue: operand)
      }
      literal = parsed
    }
    let percentLiteral = NumberFormatting.multiplyBy100(literal)
    var selectMode = "plural"
    var selectIsLiteral = true
    if let select = options["select"] {
      selectIsLiteral = literalOptionNames.contains("select")
      if !selectIsLiteral {
        errors.append(FormatError(type: "bad-option", reason: ":percent select must be a literal"))
      }
      selectMode = select.string
    }
    var stringOptions = options.mapValues { $0.string }
    for name in ["minimumFractionDigits", "maximumFractionDigits", "minimumIntegerDigits", "minimumSignificantDigits", "maximumSignificantDigits"] {
      guard let value = stringOptions[name] else { continue }
      if !NumberFormatting.isValidDigitSizeOption(value) {
        errors.append(FormatError(type: "bad-option", reason: ":percent \(name) value \(value) is not a digit size"))
        stringOptions.removeValue(forKey: name)
      }
    }
    // The percent pattern (e.g. en "#,##0%", de "#,##0 %") carries the
    // locale's default fraction-digit counts for a percent. When the case does
    // not set an explicit fraction-digit option, the pattern's counts apply
    // (LDML Part 3: the percent format's pattern decides the digit layout).
    let percentPattern = localeData?.percentPattern ?? "#,##0%"
    var percentOptions = stringOptions
    if percentOptions["minimumFractionDigits"] == nil && percentOptions["maximumFractionDigits"] == nil {
      let (minF, maxF) = patternFractionDigits(percentPattern)
      if let minF { percentOptions["minimumFractionDigits"] = String(minF) }
      if let maxF { percentOptions["maximumFractionDigits"] = String(maxF) }
    }
    let formatted = NumberFormatting.format(percentLiteral, options: percentOptions, locale: localeData)
    // The percent sign follows the number, with the locale's spacing from the
    // percent pattern (e.g. de "#,##0 %" has a space before the sign).
    let percentSign = localeData?.percentSign ?? "%"
    let spacing = percentSpacing(percentPattern)
    let withSign = formatted + spacing + percentSign
    let exact = NumberFormatting.exactSerialization(percentLiteral, options: percentOptions)
    let locale = self.locale
    let supportsSelection = selectIsLiteral
    // The numeric payload carries the percent literal so a later number
    // function (e.g. :offset over this :percent) reads the value instead of
    // re-parsing the percent-signed string.
    let payload = NumberPayload(
      literal: percentLiteral, options: stringOptions,
      signDisplay: stringOptions["signDisplay"] ?? "auto"
    )
    var result = ResolvedValue(
      string: withSign, directionality: directionality,
      requiresIsolation: requiresIsolation, supportsSelection: supportsSelection,
      numberPayload: payload
    )
    if supportsSelection {
      let exactStr = exact
      let mode = selectMode
      result.matcher = { key in
        numberMatch(key: key, exact: exactStr, mode: mode, literal: percentLiteral, locale: locale)
      }
      result.comparator = { key1, key2 in numberBetterThan(key1: key1, key2: key2) }
    }
    return result
  }

  /// Resolve an :offset expression: exactly one of add/subtract (digit size
  /// options) is required; the operand's value is adjusted by it.
  private mutating func resolveOffset(
    operand: ResolvedValue?,
    options: [String: ResolvedValue],
    function: Function,
    literalOptionNames: Set<String>,
    directionality: Directionality,
    requiresIsolation: Bool,
    expression: Expression
  ) -> ResolvedValue {
    guard let operand else {
      errors.append(FormatError(type: "bad-operand", reason: ":offset has no operand"))
      return fallbackFor(expression, operandValue: nil)
    }
    if operand.isFallback {
      return fallbackFor(expression, operandValue: operand)
    }
    // The operand may be a number-function resolved value (e.g. a :integer or
    // :number with signDisplay), whose formatted string is not a number-literal
    // ("+41"). Read its numeric payload instead, inheriting the sign display
    // and options (the conformance's offset cases 10, 11).
    let literal: NumberLiteral
    var inheritedSignDisplay = "auto"
    var inheritedOptions: [String: String] = [:]
    if let payload = operand.numberPayload {
      literal = payload.literal
      inheritedSignDisplay = payload.signDisplay
      inheritedOptions = payload.options
    } else {
      guard let parsed = NumberFormatting.parseNumberLiteral(operand.string) else {
        errors.append(FormatError(type: "bad-operand", reason: ":offset operand is not a number-literal"))
        return fallbackFor(expression, operandValue: operand)
      }
      literal = parsed
    }
    // Exactly one of add/subtract, each a digit size option. Unknown options
    // are ignored (the conformance's offset case 9 has add=1 foo=13 and expects
    // the offset applied with no error); only the add/subtract requirement and
    // the digit-size validity emit bad-option.
    let hasAdd = options["add"] != nil
    let hasSubtract = options["subtract"] != nil
    var addValue = 0
    var subtractValue = 0
    var badOption = false
    if hasAdd == hasSubtract {
      // Neither or both: bad-option.
      errors.append(FormatError(type: "bad-option", reason: ":offset requires exactly one of add/subtract"))
      badOption = true
    } else if hasAdd, let v = options["add"] {
      if NumberFormatting.isValidDigitSizeOption(v.string), let n = Int(v.string) {
        addValue = n
      } else {
        errors.append(FormatError(type: "bad-option", reason: ":offset add value is not a digit size"))
        badOption = true
      }
    } else if hasSubtract, let v = options["subtract"] {
      if NumberFormatting.isValidDigitSizeOption(v.string), let n = Int(v.string) {
        subtractValue = n
      } else {
        errors.append(FormatError(type: "bad-option", reason: ":offset subtract value is not a digit size"))
        badOption = true
      }
    }
    if badOption {
      return fallbackFor(expression, operandValue: operand)
    }
    let offsetLiteral = NumberFormatting.applyOffset(literal, add: addValue, subtract: subtractValue)
    var stringOptions = options.mapValues { $0.string }
    stringOptions.removeValue(forKey: "add")
    stringOptions.removeValue(forKey: "subtract")
    // Inherit the operand's sign display and options (the conformance's offset
    // cases 10, 11: a :integer/:number with signDisplay=always keeps the "+").
    if stringOptions["signDisplay"] == nil {
      stringOptions["signDisplay"] = inheritedSignDisplay
    }
    for (k, v) in inheritedOptions where stringOptions[k] == nil {
      stringOptions[k] = v
    }
    let formatted = NumberFormatting.format(offsetLiteral, options: stringOptions, locale: localeData)
    let exact = NumberFormatting.exactSerialization(offsetLiteral, options: stringOptions)
    let locale = self.locale
    let payload = NumberPayload(
      literal: offsetLiteral, options: stringOptions,
      signDisplay: stringOptions["signDisplay"] ?? "auto"
    )
    var result = ResolvedValue(
      string: formatted, directionality: directionality,
      requiresIsolation: requiresIsolation, supportsSelection: true,
      numberPayload: payload
    )
    let exactStr = exact
    result.matcher = { key in
      numberMatch(key: key, exact: exactStr, mode: "plural", literal: offsetLiteral, locale: locale)
    }
    result.comparator = { key1, key2 in numberBetterThan(key1: key1, key2: key2) }
    return result
  }

  /// Resolve a :currency expression: a numeric operand with a `currency`
  /// option (a 3-letter code), formatted with the currency's fraction digits.
  private mutating func resolveCurrency(
    operand: ResolvedValue?,
    options: [String: ResolvedValue],
    function: Function,
    literalOptionNames: Set<String>,
    directionality: Directionality,
    requiresIsolation: Bool,
    expression: Expression
  ) -> ResolvedValue {
    guard let operand else {
      errors.append(FormatError(type: "bad-operand", reason: ":currency has no operand"))
      return fallbackFor(expression, operandValue: nil)
    }
    if operand.isFallback {
      return fallbackFor(expression, operandValue: operand)
    }
    // The operand may be a :currency resolved value (e.g. {$n :currency} over
    // a $n bound to {42 :currency currency=EUR}), whose formatted string is
    // not a number-literal ("€42.00"). Read its numeric payload and inherit
    // its currency (the conformance's currency case 7).
    let literal: NumberLiteral
    var inheritedCurrency: String?
    if let payload = operand.numberPayload {
      literal = payload.literal
      inheritedCurrency = payload.currency
    } else {
      guard let parsed = NumberFormatting.parseNumberLiteral(operand.string) else {
        errors.append(FormatError(type: "bad-operand", reason: ":currency operand is not a number-literal"))
        return fallbackFor(expression, operandValue: operand)
      }
      literal = parsed
    }
    // The currency option is required for a numeric operand; a :currency
    // operand supplies it through its payload.
    let code: String
    if let currencyOption = options["currency"] {
      code = currencyOption.string
    } else if let inherited = inheritedCurrency {
      code = inherited
    } else {
      errors.append(FormatError(type: "bad-operand", reason: ":currency numeric operand has no currency option"))
      return fallbackFor(expression, operandValue: operand)
    }
    // The currency code must be 3 letters.
    guard code.count == 3, code.allSatisfy({ $0.isLetter }) else {
      errors.append(FormatError(type: "bad-option", reason: ":currency code \(code) is not a 3-letter code"))
      return fallbackFor(expression, operandValue: operand)
    }
    var stringOptions = options.mapValues { $0.string }
    stringOptions.removeValue(forKey: "currency")
    // The fraction digits come from the currency unless fractionDigits is set.
    let currencyDigits = localeData?.currencyFractionDigits(code) ?? NumberFormatting.currencyFractionDigits(code)
    if let fd = stringOptions["fractionDigits"] {
      if fd == "auto" {
        stringOptions["minimumFractionDigits"] = String(currencyDigits)
        stringOptions["maximumFractionDigits"] = String(currencyDigits)
      } else if NumberFormatting.isValidDigitSizeOption(fd), let n = Int(fd) {
        stringOptions["minimumFractionDigits"] = String(n)
        stringOptions["maximumFractionDigits"] = String(n)
      } else {
        errors.append(FormatError(type: "bad-option", reason: ":currency fractionDigits \(fd) is not valid"))
      }
      stringOptions.removeValue(forKey: "fractionDigits")
    } else {
      stringOptions["minimumFractionDigits"] = String(currencyDigits)
      stringOptions["maximumFractionDigits"] = String(currencyDigits)
    }
    for name in ["minimumIntegerDigits"] {
      guard let value = stringOptions[name] else { continue }
      if !NumberFormatting.isValidDigitSizeOption(value) {
        errors.append(FormatError(type: "bad-option", reason: ":currency \(name) value \(value) is not a digit size"))
        stringOptions.removeValue(forKey: name)
      }
    }
    // Format with the locale's currency pattern: the symbol (¤) is replaced
    // by the locale's symbol for the code, and the pattern decides whether
    // the symbol precedes or follows the number, where the sign goes, and any
    // spacing (LDML Part 3, ROADMAP M9 step 2). The number is formatted as an
    // absolute value; the pattern places the sign.
    let symbol = currencySymbol(code)
    let numberPart = NumberFormatting.formatAbsolute(literal, options: stringOptions, locale: localeData)
    let pattern = localeData?.currencyPatterns["standard"] ?? "¤#,##0.00"
    let formatted = applyCurrencyPattern(pattern, symbol: symbol, absoluteNumber: numberPart, negative: literal.negative)
    let payload = NumberPayload(
      literal: literal, options: stringOptions,
      signDisplay: stringOptions["signDisplay"] ?? "auto", currency: code
    )
    var result = ResolvedValue(
      string: formatted, directionality: directionality,
      requiresIsolation: requiresIsolation, supportsSelection: false,
      numberPayload: payload
    )
    return result
  }

  /// The currency symbol for a code in the formatter's locale (the locale's
  /// symbol table; the code itself when the locale has no symbol for it).
  private func currencySymbol(_ code: String) -> String {
    localeData?.currencySymbol(code) ?? code.uppercased()
  }

  /// The literal characters between the number and the percent sign in a
  /// percent pattern (e.g. de "#,##0 %" has a space; en "#,##0%" has none).
  private func percentSpacing(_ pattern: String) -> String {
    guard let signIdx = pattern.firstIndex(of: "%") else { return "" }
    var spacing = ""
    var idx = pattern.index(before: signIdx)
    while idx >= pattern.startIndex {
      let ch = pattern[idx]
      if ch == "#" || ch == "0" || ch == "," { break }
      spacing.insert(ch, at: spacing.startIndex)
      idx = pattern.index(before: idx)
    }
    return spacing
  }

  /// The minimum and maximum fraction-digit counts a number pattern implies,
  /// read from the digits after the decimal point: one `0` means a minimum of
  /// one and a maximum of one; one `#` means a minimum of zero and a maximum
  /// of one; a run of `0`/`#` gives the maximum, with the minimum the count of
  /// leading `0`s. A pattern with NO decimal point implies zero fraction
  /// digits (maximum 0), so 0.999 with the pattern "#,##0%" is 1 (rounded).
  private func patternFractionDigits(_ pattern: String) -> (Int?, Int?) {
    guard let dotIdx = pattern.firstIndex(of: ".") else { return (0, 0) }
    let fraction = pattern[pattern.index(after: dotIdx)...]
    // Stop at the first character that is not a digit placeholder (the percent
    // sign, a space, the currency symbol, etc.).
    var zeros = 0
    var hashes = 0
    var seenZero = false
    for ch in fraction {
      if ch == "0" {
        zeros += 1
        hashes += 1
        seenZero = true
      } else if ch == "#" {
        hashes += 1
      } else {
        break
      }
    }
    guard zeros + hashes > 0 else { return (0, 0) }
    let min = seenZero ? zeros : 0
    return (min, zeros + hashes)
  }

  /// Apply a CLDR currency pattern to the absolute value of a formatted
  /// number, per LDML Part 3 (ROADMAP M9 step 2):
  /// - A pattern with a negative subpattern (a `;`-separated second section)
  ///   uses that subpattern for negative values; every literal character in
  ///   the subpattern — including bidi controls and the minus sign — is kept.
  /// - A pattern with no negative subpattern uses the positive subpattern with
  ///   the locale's minus sign put in front for negative values.
  /// - `¤` is replaced by the locale's currency symbol. The CLDR
  ///   `currencySpacing` rule inserts `insertBetween` between the symbol and
  ///   the number when the pattern has no literal separator adjacent to the
  ///   symbol and the symbol is not a Unicode symbol or separator.
  /// The number passed in is the absolute value (no sign); this function adds
  /// the sign per the pattern.
  private func applyCurrencyPattern(_ pattern: String, symbol: String, absoluteNumber: String, negative: Bool) -> String {
    // Split the positive/negative subpatterns.
    let sections = pattern.split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false)
    let positive = String(sections[0])
    let hasNegativeSubpattern = sections.count > 1 && !String(sections[1]).isEmpty
    let subpattern: String
    if negative {
      if hasNegativeSubpattern {
        subpattern = String(sections[1])
      } else {
        // LDML Part 3: no negative subpattern — the minus sign goes in front
        // of the positive pattern.
        subpattern = (localeData?.minusSign ?? "-") + positive
      }
    } else {
      subpattern = positive
    }
    // Replace the symbol placeholder and keep every other literal character.
    // The symbol decides where the number goes: everything before the first
    // digit placeholder is a prefix, everything after the last digit
    // placeholder is a suffix.
    var result = ""
    var i = subpattern.startIndex
    let end = subpattern.endIndex
    // Emit the prefix (up to the first digit placeholder), substituting ¤.
    var prefix = ""
    while i < end {
      let ch = subpattern[i]
      if ch == "#" || ch == "0" { break }
      if ch == "¤" {
        prefix += symbol
      } else {
        prefix.append(ch)
      }
      i = subpattern.index(after: i)
    }
    result += prefix
    // The number itself, with the currencySpacing insert when the pattern has
    // no literal separator between the symbol and the digits.
    let spacingNeeded = needsCurrencySpacing(prefix: prefix, symbol: symbol, number: absoluteNumber)
    result += spacingNeeded ? (currencySpacingInsert(symbol: symbol, number: absoluteNumber) + absoluteNumber) : absoluteNumber
    // Emit the suffix (from the last digit placeholder to the end). The
    // number is already fully formatted (grouping and decimal included), so
    // the suffix keeps only the pattern's true literals — the symbol, any
    // spacing, bidi controls, and other literal text — and drops the digit
    // placeholders, the grouping separator, and the decimal point (those are
    // part of the number, not the suffix).
    var suffix = ""
    while i < end {
      let ch = subpattern[i]
      if ch == "#" || ch == "0" || ch == "," || ch == "." {
        // A digit placeholder, the grouping separator, or the decimal point:
        // part of the number, not the suffix.
      } else if ch == "¤" {
        suffix += symbol
      } else {
        suffix.append(ch)
      }
      i = subpattern.index(after: i)
    }
    result += suffix
    return result
  }

  /// Whether the currencySpacing insert is needed: the pattern's prefix must
  /// end with the symbol (no literal separator between the symbol and the
  /// digits) and the symbol must not be a Unicode symbol or separator.
  private func needsCurrencySpacing(prefix: String, symbol: String, number: String) -> Bool {
    guard !prefix.isEmpty else { return false }
    // The prefix must end with the currency symbol (the pattern put the symbol
    // immediately before the digits, with no separator).
    guard prefix.hasSuffix(symbol) else { return false }
    // The number must be adjacent to a digit.
    let adjacentToDigit = number.first.map { $0.isNumber } == true
      || number.last.map { $0.isNumber } == true
    return adjacentToDigit
  }

  /// The string to insert between a currency symbol and the number, per the
  /// CLDR `currencySpacing` rule for the side the symbol is on (ROADMAP M8
  /// gate 3). The rule's `currencyMatch` is `[[:^S:]&[:^Z:]]`: the symbol
  /// must NOT be a Unicode symbol (category S*) and NOT a separator (Z*).
  /// The library's currency symbols are either currency symbols ($ € £ ¥,
  /// category Sc) or alphabetic aliases (BHD, category Lu); the rule inserts
  /// `insertBetween` only for the latter, which is exactly what ICU does.
  /// The rule's `surroundingMatch` is `[:digit:]`, satisfied whenever the
  /// number's first or last character is a digit.
  private func currencySpacingInsert(symbol: String, number: String) -> String {
    guard let spacing = localeData?.currencySpacing else { return "" }
    // The symbol is adjacent to a digit when the number's first or last
    // character is a digit.
    let adjacentToDigit = number.first.map { $0.isNumber } == true
      || number.last.map { $0.isNumber } == true
    guard adjacentToDigit else { return "" }
    // currencyMatch: the symbol must not be a Unicode symbol or separator.
    // Character.isSymbol is true for the Unicode S* general categories
    // ($ € £ ¥ are Sc); an alphabetic alias (BHD) is not a symbol, so the
    // rule inserts the spacing for it. Currency symbols are never Unicode
    // separators (Z*), so the symbol check is sufficient.
    let symbolIsSymbol = symbol.contains { $0.isSymbol }
    if symbolIsSymbol { return "" }
    // Prefer beforeCurrency (the symbol precedes the number in most locales);
    // fall back to afterCurrency.
    for side in ["beforeCurrency", "afterCurrency"] {
      if let rule = spacing[side], let insert = rule["insertBetween"], !insert.isEmpty {
        return insert
      }
    }
    return ""
  }

  /// The fallback value for an expression that failed to resolve, per the
  /// spec's fallback-resolution rules:
  /// - a literal operand: `|literal|` with `\` and `|` escaped,
  /// - a variable operand: `$name`,
  /// - a function expression with no operand: `:functionName`.
  private func fallbackFor(_ expression: Expression, operandValue: ResolvedValue?) -> ResolvedValue {
    // A bare function expression (no operand) falls back to ":functionName".
    // The parser stores a bare function expression's operand as .literal(""),
    // so distinguish it by checking whether the function is present and the
    // operand is the empty default.
    if let function = expression.function {
      if case .literal(let s) = expression.operand, s.isEmpty {
        return .fallback(":\(function.name)")
      }
    }
    switch expression.operand {
    case .literal(let s):
      // |literal| with escaping applied to \ and |.
      return .fallback("|" + escapeFallback(s) + "|")
    case .variable(let name):
      return .fallback("$\(name)")
    }
  }

  /// Escape a fallback literal value: `\` and `|` are escaped.
  private func escapeFallback(_ s: String) -> String {
    var out = ""
    for c in s {
      if c == "\\" || c == "|" {
        out.append("\\")
      }
      out.append(c)
    }
    return out
  }

  /// Apply a declaration's function to a resolved value (used by `.input`).
  private mutating func applyFunction(
    _ expression: Expression,
    to value: ResolvedValue,
    bindings: [String: ResolvedValue]
  ) -> ResolvedValue {
    if expression.function == nil {
      return value
    }
    return resolveFunction(expression.function!, operand: value, expression: expression, bindings: bindings)
  }

  // MARK: - Pattern selection

  /// Select the variant whose keys best match the resolved selectors.
  private mutating func selectVariant(
    selectors: [String],
    variants: [Variant],
    bindings: [String: ResolvedValue]
  ) -> Pattern {
    // Resolve the selectors.
    var resolvedSelectors: [ResolvedValue] = []
    for name in selectors {
      if let bound = bindings[name] {
        if bound.supportsSelection {
          resolvedSelectors.append(bound)
        } else {
          // The selector's resolved value does not support selection (a
          // fallback or a value without a selection-capable function), so a
          // Bad Selector error is emitted per the spec.
          errors.append(FormatError(type: "bad-selector", reason: "selector \(name) does not support selection"))
          resolvedSelectors.append(.fallback("$\(name)"))
        }
      } else if let input = inputs[name] {
        // An input variable without a function does not support selection.
        errors.append(FormatError(type: "bad-selector", reason: "selector \(name) does not support selection"))
        resolvedSelectors.append(.fallback("$\(name)"))
      } else {
        errors.append(FormatError(type: "unresolved-variable", reason: "selector \(name) has no value"))
        resolvedSelectors.append(.fallback("$\(name)"))
      }
    }

    // Compare variants, maintaining the best.
    var best: Variant?
    for variant in variants {
      if !selectorsMatch(resolvedSelectors, keys: variant.keys) {
        continue
      }
      if best == nil {
        best = variant
      } else if let bestKeys = best?.keys, selectorsCompare(resolvedSelectors, keys: variant.keys, bestKeys: bestKeys) {
        best = variant
      }
    }
    return best?.value ?? Pattern(items: [.text(replacementCharacter)])
  }

  /// SelectorsMatch: every non-catch-all key must match its selector.
  private func selectorsMatch(_ selectors: [ResolvedValue], keys: [VariantKey]) -> Bool {
    var i = 0
    for key in keys {
      if case .fallback = key {
        i += 1
        continue
      }
      if i >= selectors.count { return false }
      let k = normalizeKey(key)
      if !selectors[i].match(k) {
        return false
      }
      i += 1
    }
    return true
  }

  /// SelectorsCompare: is `keys` a better match than `bestKeys`?
  private func selectorsCompare(
    _ selectors: [ResolvedValue],
    keys: [VariantKey],
    bestKeys: [VariantKey]
  ) -> Bool {
    var i = 0
    for key1 in keys {
      guard i < bestKeys.count else { return false }
      let key2 = bestKeys[i]
      switch (key1, key2) {
      case (.fallback, _):
        // key1 is catch-all, key2 is not -> false. (If both catch-all, continue.)
        if case .fallback = key2 {
          i += 1
          continue
        }
        return false
      case (_, .fallback):
        // key1 is not catch-all, key2 is -> true.
        return true
      case (.literal(let k1), .literal(let k2)):
        let n1 = normalizeNFC(k1)
        let n2 = normalizeNFC(k2)
        if n1 == n2 {
          i += 1
          continue
        }
        if i >= selectors.count { return false }
        return selectors[i].betterThan(n1, n2)
      }
    }
    return false
  }

  /// NormalizeKey: the key's literal value, NFC-normalized.
  private func normalizeKey(_ key: VariantKey) -> String {
    switch key {
    case .literal(let s):
      return normalizeNFC(s)
    case .fallback:
      return "*"
    }
  }

  // MARK: - Pattern formatting

  /// Format a pattern to a string, applying the bidi strategy.
  private mutating func formatPattern(_ pattern: Pattern, bindings: [String: ResolvedValue]) -> String {
    var out = ""
    for item in pattern.items {
      switch item {
      case .text(let s):
        out += s
      case .expression(let expression):
        let resolved = resolveExpression(expression, bindings: bindings)
        out += formatResolved(resolved, expression: expression)
      case .markup(let markup):
        // Markup formats to the empty string by default. A u:dir option on
        // markup is a bad option (the spec: "If this option is set on markup,
        // a Bad Option error is emitted and the u:dir option and its option
        // value are ignored").
        if markup.options.contains(where: { $0.name == "u:dir" }) {
          errors.append(FormatError(type: "bad-option", reason: "u:dir is not valid on markup"))
        }
        break
      }
    }
    return out
  }

  /// Format one resolved value, applying the Default Bidi Strategy.
  private mutating func formatResolved(_ resolved: ResolvedValue, expression: Expression) -> String {
    // A test-function value with failsFormat set emits a bad-option error when
    // formatted and formats with a fallback (conformance/README.md). The
    // fallback source is the expression's own fallback representation.
    var resolved = resolved
    if let state = resolved.testState, state.failsFormat {
      errors.append(FormatError(type: "bad-option", reason: "test function fails=format"))
      resolved = fallbackFor(expression, operandValue: resolved)
    }
    let formatted: String
    if resolved.isFallback {
      // A fallback value formats as {source}.
      formatted = "{\(resolved.fallbackSource ?? replacementCharacter)}"
    } else {
      formatted = resolved.string
    }
    // The Default Bidi Strategy wraps placeholders in isolation controls.
    if bidiStrategy == "none" {
      return formatted
    }
    let dir = resolved.directionality
    let isolate = resolved.requiresIsolation
    switch dir {
    case .ltr:
      if isolate {
        return "\u{2066}\(formatted)\u{2069}"
      }
      return formatted
    case .rtl:
      return "\u{2067}\(formatted)\u{2069}"
    case .unknown:
      return "\u{2068}\(formatted)\u{2069}"
    }
  }

  // MARK: - Helpers

  /// The replacement character used when a value cannot be represented.
  private let replacementCharacter = "\u{FFFD}"

  /// NFC-normalize a string. `NSString.precomposedStringWithCanonicalMapping`
  /// exists in swift-corelibs-foundation too, so this works on Linux.
  private func normalizeNFC(_ s: String) -> String {
    NSString(string: s).precomposedStringWithCanonicalMapping as String
  }
}

/// A free NFC-normalization function (the matcher closures cannot capture the
/// mutating formatter).
@usableFromInline
func nfcNormalize(_ s: String) -> String {
  NSString(string: s).precomposedStringWithCanonicalMapping as String
}
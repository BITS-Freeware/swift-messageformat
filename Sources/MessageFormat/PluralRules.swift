// PluralRules.swift — Sources/MessageFormat
// M3: the CLDR plural-rule evaluator and the locale-fallback tables.
//
// The CLDR plural rules (cldr-data/supplemental/plurals.json) are expressions
// over the variables n, i, v, e, f, t, w with the operators =, !=, %, .. (range),
// and, or, not, and parentheses. An empty rule is the `other` category (the
// fallback). The evaluator parses the rule once and evaluates it for a number.
//
// The locale-fallback tables (parentLocales.json, likelySubtags.json) resolve a
// locale to the first one that has plural rules, per the spec's locale fallback.

import Foundation

/// The CLDR plural-rule variables for a number.
public struct PluralInput {
  /// n: the absolute value of the source number.
  public var n: Double
  /// i: the integer digits of n (the digits of the integer part).
  public var i: Int
  /// v: the number of visible fraction digits in the source (trailing zeros
  /// in the fraction part of the written form).
  public var v: Int
  /// e: the exponent of the source number in scientific notation.
  public var e: Int
  /// f: the minimum fraction digits of the source (the written form's minimum).
  public var f: Int
  /// t: the maximum fraction digits of the source (the written form's maximum).
  public var t: Int
  /// w: the full number of fraction digits (including trailing zeros).
  public var w: Int

  /// Creates a PluralInput from a written number string and its value.
  /// - Parameters:
  ///   - source: the written number (e.g. "1.0", "00", "1e3"). The visible
  ///     fraction digits (v) and full fraction digits (w) come from this.
  ///   - value: the numerical value of the source.
  public init(source: String, value: Double) {
    self.n = Swift.abs(value)
    // Split the source into integer and fraction parts (ignoring exponent).
    var intPart = source
    var fracPart = ""
    var exponent = 0
    if let eIndex = source.firstIndex(of: "e") {
      intPart = String(source[source.startIndex..<eIndex])
      let expStr = String(source[source.index(after: eIndex)...])
      exponent = Int(expStr) ?? 0
    }
    if let dotIndex = intPart.firstIndex(of: ".") {
      fracPart = String(intPart[source.index(after: dotIndex)...])
      intPart = String(intPart[intPart.startIndex..<dotIndex])
    }
    // i: the integer digits of n.
    self.i = Int(Swift.abs(value))
    // v: the number of visible fraction digits (the fraction part, trailing
    // zeros included, as written). Per CLDR, v is the number of fraction digits
    // in the source's visible (written) form.
    self.v = fracPart.count
    // w: the full number of fraction digits (same as v for the written form).
    self.w = fracPart.count
    // f: the integer value of the fraction digits (the digits after the decimal
    // point, as a number). The CLDR plural rules use f this way (e.g. hsb's
    // "f % 100 = 3..4" matches the decimal sample 0.3 with f=3).
    self.f = fracPart.isEmpty ? 0 : (Int(fracPart) ?? 0)
    // t: the maximum fraction digits (the written form's fraction digit count).
    self.t = fracPart.count
    // e: the exponent.
    self.e = exponent
  }
}

/// A parsed CLDR plural rule: a tree of comparisons, ranges, and logic.
public indirect enum PluralRuleNode {
  /// A comparison: variable op value (op is = or !=).
  case comparison(Variable, ComparisonOp, Int)
  /// A range: variable in [low, high].
  case range(Variable, Int, Int)
  /// A modulo comparison: (variable % mod) op value.
  case modulo(Variable, Int, ComparisonOp, Int)
  /// A modulo range: (variable % mod) in [low, high].
  case moduloRange(Variable, Int, Int, Int)
  /// A modulo value list: (variable % mod) = (or !=) a comma-separated list
  /// of numbers and ranges ("i % 10 != 4,6,9").
  case moduloValueList(Variable, Int, [ValueListItem], equal: Bool)
  /// A value list: variable = (or !=) a comma-separated list of numbers and
  /// ranges ("n = 1,11", "n = 3..10,13..19"). Matches when the variable's
  /// value equals any item (or, for `equal: false`, none of them).
  case valueList(Variable, [ValueListItem], equal: Bool)
  /// Logical and.
  case and([PluralRuleNode])
  /// Logical or.
  case or([PluralRuleNode])
  /// Logical not.
  case not(PluralRuleNode)
}

/// One item of a CLDR value list: a single number or an inclusive range.
public enum ValueListItem {
  case number(Int)
  case range(Int, Int)
}

/// The plural-rule variables.
public enum Variable: String {
  case n = "n"
  case i = "i"
  case v = "v"
  case e = "e"
  case f = "f"
  case t = "t"
  case w = "w"
}

/// The comparison operators.
public enum ComparisonOp {
  case equal
  case notEqual
}

/// Parses and evaluates CLDR plural rules.
public enum PluralRules {
  /// The parsed rule for a locale and category, or `other` (the empty rule).
  /// Returns nil when the locale has no rules at all.
  public static func rule(for locale: String, category: String, type: PluralType) -> PluralRuleNode? {
    guard let rules = rulesFor(locale: locale, type: type) else { return nil }
    let key = "pluralRule-count-\(category)"
    guard let raw = rules[key] else {
      // The category is not defined for this locale; the `other` rule applies.
      return rules["pluralRule-count-other"].flatMap { parseRule($0.split(separator: " @").first.map(String.init) ?? "") }
    }
    let expr = raw.split(separator: " @").first.map(String.init) ?? ""
    return parseRule(expr)
  }

  /// Whether the locale defines a rule for the given category (the
  /// "pluralRule-count-<category>" key exists). The `other` category is always
  /// defined (it is the fallback). Numeric selection uses this to avoid
  /// treating an undefined category as the always-true `other` rule.
  public static func isCategoryDefined(locale: String, category: String, type: PluralType) -> Bool {
    guard let rules = rulesFor(locale: locale, type: type) else { return false }
    if category == "other" { return true }
    return rules["pluralRule-count-\(category)"] != nil
  }

  /// The plural type.
  public enum PluralType: String {
    case cardinal
    case ordinal
  }

  /// The raw rules for a locale (after locale fallback), or nil.
  static func rulesFor(locale: String, type: PluralType) -> [String: String]? {
    let table = loadTable(type)
    // Try the locale, then the fallback chain.
    for candidate in fallbackChain(for: locale) {
      if let rules = table[candidate] {
        return rules
      }
    }
    return nil
  }

  /// The locale fallback chain: the locale, its parents, likely subtags, and
  /// progressive subtag stripping (en-US -> en -> und), per the CLDR locale
  /// fallback algorithm.
  static func fallbackChain(for locale: String) -> [String] {
    var chain: [String] = []
    var current = locale
    var visited = Set<String>()
    while !visited.contains(current) {
      visited.insert(current)
      chain.append(current)
      // Parent locale.
      if let parent = parentLocale(current) {
        current = parent
        continue
      }
      // Likely subtags.
      if let likely = likelySubtag(current) {
        current = likely
        continue
      }
      // Progressive subtag stripping: en-US -> en -> und. The parentLocales
      // table does not list every locale, so strip the last subtag when there
      // is no parent or likely-subtag entry.
      if let stripped = stripLastSubtag(current) {
        current = stripped
        continue
      }
      break
    }
    return chain
  }

  /// Strip the last subtag of a locale (en-US -> en, en -> und). Returns nil
  /// when the locale is already a single subtag or empty.
  static func stripLastSubtag(_ locale: String) -> String? {
    guard let dash = locale.lastIndex(of: "-") else { return nil }
    let base = String(locale[locale.startIndex..<dash])
    return base.isEmpty ? nil : base
  }

  // MARK: - Rule parsing

  /// Parse a CLDR plural rule expression into a node tree. An empty expression
  /// is the `other` rule (always true).
  static func parseRule(_ expr: String) -> PluralRuleNode? {
    let trimmed = expr.trimmingCharacters(in: .whitespaces)
    if trimmed.isEmpty {
      // The `other` rule: always matches.
      return .and([])  // empty and = true
    }
    var parser = RuleParser(trimmed)
    return parser.parseExpression()
  }

  /// Evaluate a parsed rule for a plural input.
  public static func evaluate(_ node: PluralRuleNode?, input: PluralInput) -> Bool {
    guard let node else { return false }
    return node.evaluate(input: input)
  }

  // MARK: - Table loading

  // The library reads its tables from the generated string literals (no file
  // I/O at run time). `cldrDataURL` is an override used only by the test
  // suites to point at a different copy of the CLDR data; when it is nil the
  // generated tables are the source of truth.
  private static var cachedTableURL: URL?
  private static var cardinalTable: [String: [String: String]]?
  private static var ordinalTable: [String: [String: String]]?

  static func loadTable(_ type: PluralType) -> [String: [String: String]] {
    let currentURL = cldrDataURL
    if currentURL != cachedTableURL {
      // The data directory changed; drop the stale caches.
      cachedTableURL = currentURL
      cardinalTable = nil
      ordinalTable = nil
    }
    switch type {
    case .cardinal:
      if let t = cardinalTable { return t }
    case .ordinal:
      if let t = ordinalTable { return t }
    }
    let table = loadPluralTable(type)
    switch type {
    case .cardinal: cardinalTable = table
    case .ordinal: ordinalTable = table
    }
    return table
  }

  /// Load the plural table. With no `cldrDataURL` override the generated
  /// string-literal tables are used (no file I/O). With an override the files
  /// are read from the given directory (test suites only).
  static func loadPluralTable(_ type: PluralType) -> [String: [String: String]] {
    if cldrDataURL == nil {
      // Use the generated tables baked into the library.
      let generated: [String: Any]
      switch type {
      case .cardinal: generated = GeneratedPluralRules.cardinal
      case .ordinal: generated = GeneratedPluralRules.ordinal
      }
      if let table = generated as? [String: [String: String]] {
        return table
      }
      return [:]
    }
    let fileName = type == .cardinal ? "plurals.json" : "ordinals.json"
    let key = type == .cardinal ? "plurals-type-cardinal" : "plurals-type-ordinal"
    guard let url = pluralDataURL(fileName),
      let data = try? Data(contentsOf: url),
      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let sup = root["supplemental"] as? [String: Any],
      let table = sup[key] as? [String: [String: String]]
    else {
      return [:]
    }
    return table
  }

  /// The URL of a supplemental CLDR data file. The conformance harness sets
  /// `MessageFormat.cldrDataURL` to the directory containing the files; the
  /// library falls back to the main bundle's resources.
  nonisolated(unsafe) public static var cldrDataURL: URL?

  static func pluralDataURL(_ fileName: String) -> URL? {
    if let dir = cldrDataURL {
      return dir.appendingPathComponent(fileName)
    }
    return Bundle.main.url(forResource: fileName, withExtension: nil)
  }

  // MARK: - Locale fallback tables

  // When `cldrDataURL` is nil (the normal library path) the generated
  // string-literal tables are used; with an override the files are read from
  // the directory (test suites only).
  private static var cachedFallbackURL: URL?
  private static var parentLocales: [String: String]?
  private static var likelySubtags: [String: String]?

  private static func refreshFallbackCacheIfNeeded() {
    let currentURL = cldrDataURL
    if currentURL != cachedFallbackURL {
      cachedFallbackURL = currentURL
      parentLocales = nil
      likelySubtags = nil
    }
  }

  static func parentLocale(_ locale: String) -> String? {
    refreshFallbackCacheIfNeeded()
    if let p = parentLocales { return p[locale] }
    let table = cldrDataURL == nil
      ? (GeneratedLocaleTables.parentLocales as? [String: String] ?? [:])
      : loadStringTable("parentLocales.json")
    parentLocales = table
    return table[locale]
  }

  static func likelySubtag(_ locale: String) -> String? {
    refreshFallbackCacheIfNeeded()
    if let l = likelySubtags { return l[locale] }
    let table = cldrDataURL == nil
      ? (GeneratedLocaleTables.likelySubtags as? [String: String] ?? [:])
      : loadLikelySubtags()
    likelySubtags = table
    return table[locale]
  }

  static func loadStringTable(_ fileName: String) -> [String: String] {
    let key = fileName.replacingOccurrences(of: ".json", with: "")
    guard let url = pluralDataURL(fileName),
      let data = try? Data(contentsOf: url),
      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let sup = root["supplemental"] as? [String: Any],
      let section = sup[key] as? [String: Any],
      // The parentLocales table nests its entries under "parentLocale".
      let table = (section["parentLocale"] as? [String: String]) ?? (section as? [String: String])
    else {
      return [:]
    }
    return table
  }

  static func loadLikelySubtags() -> [String: String] {
    guard let url = pluralDataURL("likelySubtags.json"),
      let data = try? Data(contentsOf: url),
      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let sup = root["supplemental"] as? [String: Any],
      let table = sup["likelySubtags"] as? [String: String]
    else {
      return [:]
    }
    return table
  }
}

// MARK: - Rule node evaluation

extension PluralRuleNode {
  /// Evaluate this node for a plural input.
  func evaluate(input: PluralInput) -> Bool {
    switch self {
    case .and(let nodes):
      // An empty and is true (the `other` rule).
      return nodes.allSatisfy { $0.evaluate(input: input) }
    case .or(let nodes):
      return nodes.contains { $0.evaluate(input: input) }
    case .not(let node):
      return !node.evaluate(input: input)
    case .comparison(let variable, let op, let value):
      let lv = variableValue(variable, input: input)
      switch op {
      case .equal: return lv == value
      case .notEqual: return lv != value
      }
    case .range(let variable, let low, let high):
      let lv = variableValue(variable, input: input)
      return lv >= low && lv <= high
    case .modulo(let variable, let mod, let op, let value):
      let lv = variableValue(variable, input: input) % mod
      switch op {
      case .equal: return lv == value
      case .notEqual: return lv != value
      }
    case .moduloRange(let variable, let mod, let low, let high):
      let lv = variableValue(variable, input: input) % mod
      return lv >= low && lv <= high
    case .moduloValueList(let variable, let mod, let items, let equal):
      let lv = variableValue(variable, input: input) % mod
      let matches = items.contains { item in
        switch item {
        case .number(let n): return lv == n
        case .range(let lo, let hi): return lv >= lo && lv <= hi
        }
      }
      return equal ? matches : !matches
    case .valueList(let variable, let items, let equal):
      let lv = variableValue(variable, input: input)
      let matches = items.contains { item in
        switch item {
        case .number(let n): return lv == n
        case .range(let lo, let hi): return lv >= lo && lv <= hi
        }
      }
      return equal ? matches : !matches
    }
  }

  private func variableValue(_ variable: Variable, input: PluralInput) -> Int {
    switch variable {
    case .n: return Int(input.n)
    case .i: return input.i
    case .v: return input.v
    case .e: return input.e
    case .f: return input.f
    case .t: return input.t
    case .w: return input.w
    }
  }
}

// MARK: - Rule parser

/// A recursive-descent parser for CLDR plural rule expressions.
///
/// Grammar (precedence low to high): or > and > not > comparison/range/primary.
///   expression := orExpr
///   orExpr     := andExpr ("or" andExpr)*
///   andExpr    := notExpr ("and" notExpr)*
///   notExpr    := "not" notExpr | primary
///   primary    := comparison | range | "(" expression ")"
///   comparison := variable ("=" | "!=") number
///   range      := variable number ".." number
struct RuleParser {
  let chars: [Character]
  var index = 0

  init(_ s: String) {
    chars = Array(s)
  }

  mutating func parseExpression() -> PluralRuleNode? {
    parseOr()
  }

  mutating func parseOr() -> PluralRuleNode? {
    var nodes: [PluralRuleNode] = []
    if let first = parseAnd() {
      nodes.append(first)
    }
    while matchKeyword("or") {
      if let next = parseAnd() {
        nodes.append(next)
      }
    }
    if nodes.count == 1 { return nodes[0] }
    return .or(nodes)
  }

  mutating func parseAnd() -> PluralRuleNode? {
    var nodes: [PluralRuleNode] = []
    if let first = parseNot() {
      nodes.append(first)
    }
    while matchKeyword("and") {
      if let next = parseNot() {
        nodes.append(next)
      }
    }
    if nodes.count == 1 { return nodes[0] }
    return .and(nodes)
  }

  mutating func parseNot() -> PluralRuleNode? {
    skipWhitespace()
    if matchKeyword("not") {
      if let inner = parseNot() {
        return .not(inner)
      }
      return nil
    }
    return parsePrimary()
  }

  mutating func parsePrimary() -> PluralRuleNode? {
    skipWhitespace()
    if index < chars.count && chars[index] == "(" {
      index += 1
      let inner = parseExpression()
      skipWhitespace()
      if index < chars.count && chars[index] == ")" {
        index += 1
      }
      return inner
    }
    return parseComparisonOrRange()
  }

  mutating func parseComparisonOrRange() -> PluralRuleNode? {
    skipWhitespace()
    guard index < chars.count, let variable = parseVariable() else { return nil }
    skipWhitespace()
    // Range: variable number ".." number
    if index < chars.count && chars[index].isNumber {
      // Could be a range or a comparison. Look ahead for "..".
      let saved = index
      if let num = parseNumber(), index < chars.count && chars[index] == "." && index + 1 < chars.count && chars[index + 1] == "." {
        index += 2
        skipWhitespace()
        if let high = parseNumber() {
          return .range(variable, num, high)
        }
        index = saved
      } else {
        index = saved
      }
    }
    // Comparison: variable (= | !=) value-list
    // The right side is a comma-separated list of numbers and ranges
    // ("n = 1,11", "n = 3..10,13..19"). It matches when n equals any item.
    if index < chars.count && chars[index] == "=" {
      index += 1
      skipWhitespace()
      if let items = parseValueList() {
        return .valueList(variable, items, equal: true)
      }
      return nil
    }
    if index < chars.count && chars[index] == "!" && index + 1 < chars.count && chars[index + 1] == "=" {
      index += 2
      skipWhitespace()
      if let items = parseValueList() {
        return .valueList(variable, items, equal: false)
      }
      return nil
    }
    // Modulo comparison: variable % number (= | !=) value-list
    // The CLDR rules use forms like "i % 10 = 1", "i % 10 = 2..4",
    // "i % 10 != 4,6,9". The right side is a comma-separated list of numbers
    // and ranges.
    if index < chars.count && chars[index] == "%" {
      index += 1
      skipWhitespace()
      if let mod = parseNumber() {
        skipWhitespace()
        if index < chars.count && chars[index] == "!" && index + 1 < chars.count && chars[index + 1] == "=" {
          index += 2
          skipWhitespace()
          if let items = parseValueList() {
            return .moduloValueList(variable, mod, items, equal: false)
          }
          return nil
        }
        if index < chars.count && chars[index] == "=" {
          index += 1
          skipWhitespace()
          if let items = parseValueList() {
            return .moduloValueList(variable, mod, items, equal: true)
          }
          return nil
        }
      }
      return nil
    }
    return nil
  }

  mutating func parseVariable() -> Variable? {
    skipWhitespace()
    guard index < chars.count else { return nil }
    let c = chars[index]
    guard let v = Variable(rawValue: String(c)) else { return nil }
    index += 1
    return v
  }

  mutating func parseNumber() -> Int? {
    skipWhitespace()
    var s = ""
    while index < chars.count && chars[index].isNumber {
      s.append(chars[index])
      index += 1
    }
    return Int(s)
  }

  /// Parse a comma-separated list of numbers and ranges ("1,11", "3..10,13..19").
  mutating func parseValueList() -> [ValueListItem]? {
    var items: [ValueListItem] = []
    while true {
      skipWhitespace()
      guard let num = parseNumber() else { break }
      skipWhitespace()
      if index < chars.count && chars[index] == "." && index + 1 < chars.count && chars[index + 1] == "." {
        index += 2
        skipWhitespace()
        if let high = parseNumber() {
          items.append(.range(num, high))
        } else {
          break
        }
      } else {
        items.append(.number(num))
      }
      skipWhitespace()
      if index < chars.count && chars[index] == "," {
        index += 1
        continue
      }
      break
    }
    return items.isEmpty ? nil : items
  }

  mutating func matchKeyword(_ kw: String) -> Bool {
    skipWhitespace()
    let kwChars = Array(kw)
    guard index + kwChars.count <= chars.count else { return false }
    for (n, ch) in kwChars.enumerated() where chars[index + n] != ch {
      return false
    }
    let after = index + kwChars.count
    if after < chars.count && (chars[after].isLetter || chars[after].isNumber) {
      return false
    }
    index += kwChars.count
    return true
  }

  mutating func skipWhitespace() {
    while index < chars.count && chars[index] == " " {
      index += 1
    }
  }
}
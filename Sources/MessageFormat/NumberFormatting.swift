// NumberFormatting.swift — Sources/MessageFormat
// M4: the :number function — numeric-operand validation, formatting with the
// digit-size options, and numeric selection (exact / plural / ordinal).
//
// The numeric operand must match the number-literal production:
//   number-literal = ["-"] (%x30 / (%x31-39 *DIGIT)) ["." 1*DIGIT] [%i"e" ["-" / "+"] 1*DIGIT]
// All other values produce a Bad Operand error.
//
// Formatting uses exact decimal arithmetic on the input's decimal digits (no
// Double rounding): the operand's digits are kept as a sign, an integer digit
// string, a fraction digit string, and an exponent, and the options
// (minimumFractionDigits, maximumFractionDigits, minimumIntegerDigits,
// useGrouping, signDisplay, trailingZeroDisplay) shape the output. At M4 the
// locale is the conformance default (en-US style: "." decimal, "," grouping),
// and the full CLDR symbol tables land with the locale work.

import Foundation

/// A parsed number-literal: sign, integer digits, fraction digits, exponent.
public struct NumberLiteral {
  public var negative: Bool
  /// The integer digits without a leading zero (or "0").
  public var intDigits: String
  /// The fraction digits (possibly empty).
  public var fracDigits: String
  /// The exponent (0 when absent).
  public var exponent: Int

  /// The numerical value (for selection and arithmetic). At M4 this is a Double
  /// for selection comparisons; exact formatting uses the digit strings.
  public var value: Double {
    var v = Double(intDigits) ?? 0
    if !fracDigits.isEmpty {
      var scale = 1.0
      for d in fracDigits {
        scale *= 10
        v += (Double(String(d)) ?? 0) / scale
      }
    }
    if exponent != 0 {
      v *= pow(10, Double(exponent))
    }
    return negative ? -v : v
  }
}

/// The :number function handler.
enum NumberFormatting {
  /// The number-literal keywords used by numeric selection.
  static let selectionKeywords: Set<String> = ["zero", "one", "two", "few", "many", "other"]

  /// The CLDR fraction digits for a currency code (the common ones the
  /// conformance suite exercises). At M4 the currency data is a small table;
  /// the full CLDR currencyData table lands with the locale work.
  static func currencyFractionDigits(_ code: String) -> Int {
    switch code.uppercased() {
    case "JPY", "KRW", "VND": return 0
    case "BHD", "IQD", "JOD", "KWD", "LYD", "ODR", "TND": return 3
    case "ISK", "CLP": return 0
    default: return 2
    }
  }

  /// Multiply a number literal by 10 (for :percent) and return the new literal.
  static func multiplyBy100(_ literal: NumberLiteral) -> NumberLiteral {
    // Shifting the decimal point right by 2: move the exponent by +2 and
    // re-derive the digit layout. The simplest exact approach: rebuild the
    // digit string and re-parse.
    var allDigits = literal.intDigits + literal.fracDigits
    // The value is allDigits (with the point after intDigits.count) * 100.
    // Multiplying by 100 shifts the point right by 2.
    var pointFromRight = literal.fracDigits.count - 2
    if pointFromRight < 0 {
      allDigits += String(repeating: "0", count: -pointFromRight)
      pointFromRight = 0
    }
    if pointFromRight > allDigits.count {
      allDigits = String(repeating: "0", count: pointFromRight - allDigits.count) + allDigits
    }
    let intPart = String(allDigits.prefix(allDigits.count - pointFromRight))
    let fracPart = String(allDigits.suffix(pointFromRight))
    return NumberLiteral(
      negative: literal.negative, intDigits: intPart, fracDigits: fracPart, exponent: 0
    )
  }

  /// Add or subtract an integer offset from a number literal, returning the
  /// new literal. The offset is a small integer; the arithmetic is done on the
  /// literal's value (exact for the integer offsets the conformance uses).
  static func applyOffset(_ literal: NumberLiteral, add: Int, subtract: Int) -> NumberLiteral {
    let delta = Double(add) - Double(subtract)
    let newValue = literal.value + delta
    // Re-serialize the new value as a number-literal string and re-parse it so
    // the digit layout is consistent.
    let s = formatPlain(newValue)
    return parseNumberLiteral(s) ?? literal
  }

  /// Format a Double as a plain decimal string (no grouping, no exponent) for
  /// re-parsing. Used by :offset.
  static func formatPlain(_ value: Double) -> String {
    if value == value.rounded() && abs(value) < 1e15 {
      return String(Int64(value))
    }
    return String(value)
  }

  /// Parse a number-literal string, or nil when it does not match the
  /// production. The production:
  ///   number-literal = ["-"] (%x30 / (%x31-39 *DIGIT)) ["." 1*DIGIT] [%i"e" ["-" / "+"] 1*DIGIT]
  static func parseNumberLiteral(_ s: String) -> NumberLiteral? {
    var chars = Array(s)
    var i = 0
    var negative = false
    if i < chars.count && chars[i] == "-" {
      negative = true
      i += 1
    }
    // Integer part: "0" or ([1-9] *DIGIT).
    guard i < chars.count else { return nil }
    var intDigits = ""
    if chars[i] == "0" {
      intDigits = "0"
      i += 1
      // A leading zero cannot be followed by more digits ("00", "042" invalid).
      if i < chars.count && chars[i].isNumber {
        return nil
      }
    } else if chars[i] >= "1" && chars[i] <= "9" {
      while i < chars.count && chars[i].isNumber {
        intDigits.append(chars[i])
        i += 1
      }
    } else {
      return nil
    }
    // Fraction part: ["." 1*DIGIT].
    var fracDigits = ""
    if i < chars.count && chars[i] == "." {
      i += 1
      guard i < chars.count && chars[i].isNumber else { return nil }
      while i < chars.count && chars[i].isNumber {
        fracDigits.append(chars[i])
        i += 1
      }
    }
    // Exponent part: [%i"e" ["-" / "+"] 1*DIGIT].
    var exponent = 0
    if i < chars.count && (chars[i] == "e" || chars[i] == "E") {
      i += 1
      var expNegative = false
      if i < chars.count && (chars[i] == "-" || chars[i] == "+") {
        expNegative = chars[i] == "-"
        i += 1
      }
      guard i < chars.count && chars[i].isNumber else { return nil }
      var expStr = ""
      while i < chars.count && chars[i].isNumber {
        expStr.append(chars[i])
        i += 1
      }
      exponent = Int(expStr) ?? 0
      if expNegative { exponent = -exponent }
    }
    // Nothing may remain.
    guard i == chars.count else { return nil }
    return NumberLiteral(negative: negative, intDigits: intDigits, fracDigits: fracDigits, exponent: exponent)
  }

  /// Format a number literal with the given options, producing the formatted
  /// string. `locale` supplies the decimal, group, and sign symbols and the
  /// grouping sizes; when nil the en-US style ("." decimal, "," grouping,
  /// three-digit groups) is used, which is what the conformance default
  /// produces.
  static func format(_ literal: NumberLiteral, options: [String: String], locale: LocaleData? = nil) -> String {
    formatInternal(literal, options: options, locale: locale, forceAbsolute: false, groupingOverride: nil)
  }

  /// Format the absolute value of a number literal (no sign), with the locale's
  /// symbols and grouping. Used by the currency formatter, which places the
  /// sign itself per LDML Part 3 (the pattern's negative subpattern, or the
  /// locale's minus sign in front of the positive pattern).
  static func formatAbsolute(_ literal: NumberLiteral, options: [String: String], locale: LocaleData? = nil) -> String {
    formatInternal(literal, options: options, locale: locale, forceAbsolute: true, groupingOverride: nil)
  }

  /// Format the absolute value with an explicit grouping (primary, secondary)
  /// taken from the format's own pattern (the percent pattern can group
  /// differently from the decimal pattern, e.g. blo's "%\xa0#,#0").
  static func formatAbsolute(_ literal: NumberLiteral, options: [String: String], locale: LocaleData?, grouping: (primary: Int, secondary: Int)) -> String {
    formatInternal(literal, options: options, locale: locale, forceAbsolute: true, groupingOverride: grouping)
  }

  private static func formatInternal(_ literal: NumberLiteral, options: [String: String], locale: LocaleData?, forceAbsolute: Bool, groupingOverride: (primary: Int, secondary: Int)?) -> String {
    let minFrac = intValue(options["minimumFractionDigits"])
    let maxFrac = options["maximumFractionDigits"].flatMap { intValue($0) }
    let minInt = intValue(options["minimumIntegerDigits"]) ?? 1
    let useGrouping = options["useGrouping"] != "never"
    let signDisplay = options["signDisplay"] ?? "auto"
    let trailingZeroDisplay = options["trailingZeroDisplay"] ?? "auto"

    // Apply the exponent: shift the decimal point. The digit string is
    // intDigits + fracDigits with the decimal point after intDigits.count; the
    // exponent moves the point right (positive) or left (negative).
    var allDigits = literal.intDigits + literal.fracDigits
    var pointFromRight = literal.fracDigits.count - literal.exponent
    if pointFromRight < 0 {
      // The value is >= the digit string; pad zeros on the right.
      allDigits += String(repeating: "0", count: -pointFromRight)
      pointFromRight = 0
    }
    if pointFromRight > allDigits.count {
      // The value is < 1; pad zeros on the left.
      allDigits = String(repeating: "0", count: pointFromRight - allDigits.count) + allDigits
    }
    let intPartDigits = String(allDigits.prefix(allDigits.count - pointFromRight))
    var fracPartDigits = String(allDigits.suffix(pointFromRight))

    // Determine the fraction digit count to display.
    var fracCount = fracPartDigits.count
    if let mf = minFrac, mf > fracCount {
      fracCount = mf
    }
    if let xf = maxFrac, fracCount > xf {
      fracCount = xf
    }
    // Round to fracCount fraction digits. The default mode is half-even
    // (banker's rounding), as LDML Part 3 defines and ICU uses: a value exactly
    // halfway rounds to the nearest even digit, so 0.5 is 0 and 1.5 is 2. A
    // value above or below the halfway point rounds to the nearest. The
    // round-up can carry into the integer part.
    var intPartForRound = intPartDigits
    var frac = fracPartDigits
    if frac.count > fracCount {
      let kept = frac.prefix(fracCount)
      let dropped = frac.suffix(frac.count - fracCount)
      // Decide whether to increment the kept fraction.
      var increment = false
      if let first = dropped.first, let digit = first.wholeNumberValue {
        if digit > 5 {
          increment = true
        } else if digit == 5 {
          // Exactly halfway (or the start of a halfway tail): round to even.
          // If any dropped digit after the first 5 is nonzero, it is above the
          // halfway point, so round up. Otherwise round to the nearest even
          // kept digit.
          let tailNonZero = dropped.dropFirst().contains { $0.wholeNumberValue.map { $0 != 0 } ?? false }
          if tailNonZero {
            increment = true
          } else {
            // Round half to even: increment when the last kept digit is odd.
            if let lastKept = kept.last, let lastDigit = lastKept.wholeNumberValue, lastDigit % 2 == 1 {
              increment = true
            }
          }
        }
      }
      if increment {
        // Increment the kept fraction (as a digit string with carry).
        var digits = Array(kept)
        var carry = true
        var idx = digits.count - 1
        while idx >= 0 && carry {
          let d = Int(String(digits[idx]))! + 1
          if d >= 10 {
            digits[idx] = Character("0")
            idx -= 1
          } else {
            digits[idx] = Character(String(d))
            carry = false
          }
        }
        frac = String(digits)
        if carry {
          // The fraction overflowed into the integer part.
          var intDigits = Array(intPartForRound)
          var iCarry = true
          var iIdx = intDigits.count - 1
          while iIdx >= 0 && iCarry {
            let d = Int(String(intDigits[iIdx]))! + 1
            if d >= 10 {
              intDigits[iIdx] = Character("0")
              iIdx -= 1
            } else {
              intDigits[iIdx] = Character(String(d))
              iCarry = false
            }
          }
          intPartForRound = iCarry ? "1" + String(intDigits) : String(intDigits)
        }
      }
      frac = String(frac.prefix(fracCount))
    }
    var fracForDisplay = frac
    while fracForDisplay.count < fracCount {
      fracForDisplay.append("0")
    }
    // Strip trailing zeros. The default (auto) strips trailing zeros beyond the
    // value's significant digits, so {-4.20 :number} formats as -4.2 (the
    // conformance's functions/number case 1). stripIfInteger strips them only
    // when the value is an integer.
    switch trailingZeroDisplay {
    case "stripIfInteger":
      if fracForDisplay.allSatisfy({ $0 == "0" }) {
        fracForDisplay = ""
      }
    default: // auto
      while fracForDisplay.hasSuffix("0") && fracForDisplay.count > (minFrac ?? 0) {
        fracForDisplay = String(fracForDisplay.dropLast())
      }
    }

    // Integer part with minimumIntegerDigits. Strip leading zeros (but keep at
    // least one digit, and respect minimumIntegerDigits).
    var intPart = intPartForRound
    while intPart.hasPrefix("0") && intPart.count > 1 {
      intPart = String(intPart.dropFirst(1))
    }
    while intPart.count < minInt {
      intPart = "0" + intPart
    }
    // Grouping. The threshold is the primary group size (3 for the en-US
    // style, 2 for a pattern like blo's "#,#0"), not a fixed 3.
    let groupThreshold = groupingOverride?.primary ?? locale?.primaryGroupSize ?? 3
    if useGrouping && intPart.count > groupThreshold {
      intPart = groupDigits(intPart, locale: locale, groupingOverride: groupingOverride)
    }

    var out = ""
    // Sign. When forceAbsolute is set (the currency formatter), no sign is
    // emitted here; the caller places it per LDML Part 3.
    let isZero = literal.value == 0
    if !forceAbsolute {
      switch signDisplay {
      case "always":
        out += literal.negative ? (locale?.minusSign ?? "-") : (locale?.plusSign ?? "+")
      case "exceptZero":
        if !isZero { out += literal.negative ? (locale?.minusSign ?? "-") : (locale?.plusSign ?? "+") }
      case "never":
        break
      default: // auto
        if literal.negative { out += locale?.minusSign ?? "-" }
      }
    }
    out += intPart
    if !fracForDisplay.isEmpty {
      out += locale?.decimal ?? "."
      out += fracForDisplay
    }
    // Map the ASCII digits to the numbering system's digits (e.g. Arabic-Indic
    // for arab). The decimal, group, and sign symbols are already the locale's.
    if let locale, locale.digits != "0123456789" {
      out = mapDigits(out, to: locale.digits)
    }
    return out
  }

  /// Replace each ASCII digit in `s` with the corresponding digit from
  /// `digits` (whose first character is 0). Non-digit characters are kept.
  static func mapDigits(_ s: String, to digits: String) -> String {
    guard digits.count >= 10 else { return s }
    var result = ""
    result.reserveCapacity(s.count)
    for ch in s {
      if ch >= "0" && ch <= "9" {
        let idx = Int(String(ch))!
        result.append(digits[digits.index(digits.startIndex, offsetBy: idx)])
      } else {
        result.append(ch)
      }
    }
    return result
  }

  /// Group the integer digits with the locale's grouping separator. The
  /// grouping sizes come from the locale's decimal pattern (primary, then
  /// secondary); with no locale the en-US style (three-digit groups) is used.
  static func groupDigits(_ digits: String, locale: LocaleData? = nil, groupingOverride: (primary: Int, secondary: Int)? = nil) -> String {
    let separator = locale?.group ?? ","
    let primary = groupingOverride?.primary ?? locale?.primaryGroupSize ?? 3
    let secondary = groupingOverride?.secondary ?? locale?.secondaryGroupSize ?? 0
    var groups: [String] = []
    var remaining = digits
    // The rightmost group has the primary size; the next ones (when a
    // secondary size is set) use it; the rest use the primary size again.
    if secondary > 0 {
      if remaining.count > primary {
        groups.append(String(remaining.suffix(primary)))
        remaining = String(remaining.dropLast(primary))
      }
      while remaining.count > secondary {
        groups.append(String(remaining.suffix(secondary)))
        remaining = String(remaining.dropLast(secondary))
      }
    }
    while remaining.count > primary {
      groups.append(String(remaining.suffix(primary)))
      remaining = String(remaining.dropLast(primary))
    }
    groups.append(remaining)
    return groups.reversed().joined(separator: separator)
  }

  private static func intValue(_ s: String?) -> Int? {
    guard let s else { return nil }
    return Int(s)
  }

  /// Whether a string matches the digit-size-option production:
  ///   digit-size-option = "0" / (("1"-"9") [DIGIT])
  static func isValidDigitSizeOption(_ s: String) -> Bool {
    guard let first = s.first else { return false }
    if first == "0" {
      return s.count == 1
    }
    guard first >= "1" && first <= "9" else { return false }
    return s.count <= 2 && s.allSatisfy { $0.isNumber }
  }

  /// The exact-literal-match serialization of a numeric value: for an integer
  /// without the fraction/integer/significant-digit options set, the decimal
  /// integer ("0" or ["-"] ("1"-"9") *DIGIT); otherwise implementation-defined
  /// (the formatted string).
  static func exactSerialization(_ literal: NumberLiteral, options: [String: String]) -> String {
    let hasDigitOptions = options["minimumFractionDigits"] != nil
      || options["minimumIntegerDigits"] != nil
      || options["minimumSignificantDigits"] != nil
      || options["maximumSignificantDigits"] != nil
    if literal.fracDigits.allSatisfy({ $0 == "0" }) && !hasDigitOptions && literal.exponent == 0 {
      // An integer: the decimal integer serialization.
      var s = literal.negative ? "-" : ""
      s += literal.intDigits
      // Strip leading zeros (but keep "0").
      while s.hasPrefix("-0") && s.count > 2 {
        s = "-" + s.dropFirst(2)
      }
      while s.hasPrefix("0") && s.count > 1 {
        s = String(s.dropFirst(1))
      }
      return s
    }
    return format(literal, options: options)
  }
}

/// Match a numeric-selection key against a :number resolved value.
/// - Parameters:
///   - key: the variant key.
///   - exact: the exact-literal serialization of the numeric value.
///   - mode: "exact", "plural", or "ordinal".
///   - literal: the parsed number literal.
///   - locale: the locale for rule selection.
func numberMatch(key: String, exact: String, mode: String, literal: NumberLiteral, locale: String) -> Bool {
  // If the key matches the number-literal production, compare to `exact`.
  if NumberFormatting.parseNumberLiteral(key) != nil {
    return key == exact
  }
  // If the key is a selection keyword, compare to the rule-selected keyword.
  if NumberFormatting.selectionKeywords.contains(key) {
    if mode == "exact" {
      return false
    }
    let keyword = ruleSelectionKeyword(literal: literal, locale: locale, ordinal: mode == "ordinal")
    return key == keyword
  }
  // A bad variant key: no match (the error is emitted elsewhere).
  return false
}

/// BetterThan for numeric selectors: an exact (number-literal) key beats a
/// keyword key.
func numberBetterThan(key1: String, key2: String) -> Bool {
  let k1IsNumber = NumberFormatting.parseNumberLiteral(key1) != nil
  let k2IsNumber = NumberFormatting.parseNumberLiteral(key2) != nil
  if k1IsNumber && !k2IsNumber {
    return true
  }
  return false
}

/// The rule-selection keyword for a number literal in a locale: the CLDR
/// plural (cardinal) or ordinal category, or "other" when no rule matches.
func ruleSelectionKeyword(literal: NumberLiteral, locale: String, ordinal: Bool) -> String {
  let type: PluralRules.PluralType = ordinal ? .ordinal : .cardinal
  guard let rule = pluralRuleCategory(for: literal, locale: locale, type: type) else {
    return "other"
  }
  return rule
}

/// Evaluate the CLDR plural rules for a number literal in a locale and return
/// the matching category, or nil when no category matches (the caller defaults
/// to "other").
func pluralRuleCategory(for literal: NumberLiteral, locale: String, type: PluralRules.PluralType) -> String? {
  // Build the PluralInput from the literal's written form.
  var source = literal.negative ? "-" : ""
  source += literal.intDigits
  if !literal.fracDigits.isEmpty {
    source += "." + literal.fracDigits
  }
  if literal.exponent != 0 {
    source += "e\(literal.exponent)"
  }
  let input = PluralInput(source: source, value: literal.value)
  // The categories to try, in the CLDR order. Only categories the locale
  // DEFINES are tried (an undefined category would otherwise fall through to
  // the always-true `other` rule and match everything).
  let categories = ["zero", "one", "two", "few", "many", "other"]
  for category in categories {
    guard PluralRules.isCategoryDefined(locale: locale, category: category, type: type) else {
      continue
    }
    if let rule = PluralRules.rule(for: locale, category: category, type: type) {
      if PluralRules.evaluate(rule, input: input) {
        return category
      }
    }
  }
  return nil
}
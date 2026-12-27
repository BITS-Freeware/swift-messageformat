// NumberPattern.swift — Sources/MessageFormat
//
// One LDML Part 3 pattern reader for decimal, percent, and currency patterns
// (ROADMAP M10 step 1). A pattern is read once and applied to a formatted
// number: the special characters `-`, `+`, `%`, `‰`, and `¤` are replaced by
// the locale's symbols, text in single quotes is kept literal (with `''` for
// an apostrophe), and every other literal character is kept. The positive and
// negative subpatterns (split on `;`) are both read; a negative value uses the
// negative subpattern when there is one, else the positive subpattern with the
// locale's minus sign in front.

import Foundation

/// The result of reading one LDML Part 3 subpattern: the prefix and suffix
/// around the digits, with every special character replaced by the locale's
/// symbol and every literal kept.
struct NumberPatternSubpattern {
  /// The literal text before the digit run (special characters replaced).
  let prefix: String
  /// The literal text after the digit run (special characters replaced).
  let suffix: String
}

/// Reads one LDML Part 3 number pattern (decimal, percent, or currency) and
/// applies it to a formatted number.
struct NumberPattern {
  /// The symbols the pattern's special characters are replaced with.
  struct Symbols {
    var minusSign = "-"
    var plusSign = "+"
    var percentSign = "%"
    var perMilleSign = "\u{2030}"
    var decimal = "."
    var group = ","
    /// The currency symbol for `¤`; nil for a decimal or percent pattern.
    var currencySymbol: String? = nil
  }

  let symbols: Symbols
  /// The positive subpattern (prefix, suffix).
  let positive: NumberPatternSubpattern
  /// The negative subpattern, when the pattern has one (a `;`-separated second
  /// section that is not empty).
  let negative: NumberPatternSubpattern?

  /// Read a pattern. `pattern` is a whole LDML pattern (positive and optional
  /// negative subpatterns separated by `;`). Quoted text (`'…'`, with `''` for
  /// an apostrophe) is kept literal; the digit run (`0`, `#`, `,`, `.`) is
  /// consumed as the number's place and does not appear in the prefix or
  /// suffix; every other literal character is kept.
  init(pattern: String, symbols: Symbols) {
    self.symbols = symbols
    let sections = pattern.split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false)
    self.positive = NumberPattern.readSubpattern(String(sections[0]), symbols: symbols)
    if sections.count > 1 {
      let neg = String(sections[1])
      self.negative = neg.isEmpty ? nil : NumberPattern.readSubpattern(neg, symbols: symbols)
    } else {
      self.negative = nil
    }
  }

  /// Read one subpattern into its prefix and suffix.
  private static func readSubpattern(_ subpattern: String, symbols: Symbols) -> NumberPatternSubpattern {
    var prefix = ""
    var suffix = ""
    var inNumber = false // inside the digit run (between the first and last placeholder)
    var seenPlaceholder = false
    let chars = Array(subpattern)
    var i = 0
    while i < chars.count {
      let ch = chars[i]
      // Quoted text: kept literal, with '' for an apostrophe.
      if ch == "'" {
        var quoted = ""
        i += 1
        while i < chars.count {
          if chars[i] == "'" {
            // '' is an escaped apostrophe; a single ' ends the quote.
            if i + 1 < chars.count && chars[i + 1] == "'" {
              quoted.append("'")
              i += 2
              continue
            }
            i += 1 // closing quote
            break
          }
          quoted.append(chars[i])
          i += 1
        }
        // The quoted text is literal: it belongs to whichever side the reader
        // is on (prefix before the digit run, suffix after).
        if seenPlaceholder {
          suffix += quoted
        } else {
          prefix += quoted
        }
        continue
      }
      // Special characters: replaced by the locale's symbol and consumed.
      switch ch {
      case "-":
        emitSymbol(symbols.minusSign, seenPlaceholder: seenPlaceholder, prefix: &prefix, suffix: &suffix)
        i += 1
        continue
      case "+":
        emitSymbol(symbols.plusSign, seenPlaceholder: seenPlaceholder, prefix: &prefix, suffix: &suffix)
        i += 1
        continue
      case "%":
        emitSymbol(symbols.percentSign, seenPlaceholder: seenPlaceholder, prefix: &prefix, suffix: &suffix)
        i += 1
        continue
      case "\u{2030}": // ‰
        emitSymbol(symbols.perMilleSign, seenPlaceholder: seenPlaceholder, prefix: &prefix, suffix: &suffix)
        i += 1
        continue
      case "¤":
        emitSymbol(symbols.currencySymbol ?? "¤", seenPlaceholder: seenPlaceholder, prefix: &prefix, suffix: &suffix)
        i += 1
        continue
      default:
        break
      }
      // Digit-run characters: 0, #, and the pattern's group separator (,) and
      // decimal separator (.). In an LDML pattern these are always the ASCII
      // "," and "." regardless of the locale's symbols (the locale's symbols
      // are substituted into the formatted number, not read from the pattern).
      // They mark the number's place; they are not emitted.
      if ch == "0" || ch == "#" || ch == "," || ch == "." {
        seenPlaceholder = true
        inNumber = true
        i += 1
        continue
      }
      // A regular literal character.
      if seenPlaceholder {
        suffix.append(ch)
      } else {
        prefix.append(ch)
      }
      i += 1
    }
    _ = inNumber
    return NumberPatternSubpattern(prefix: prefix, suffix: suffix)
  }

  /// Emit a replaced symbol to the prefix or suffix, depending on whether the
  /// reader is before or after the digit run.
  private static func emitSymbol(_ symbol: String, seenPlaceholder: Bool, prefix: inout String, suffix: inout String) {
    if seenPlaceholder {
      suffix += symbol
    } else {
      prefix += symbol
    }
  }

  /// Apply the pattern to an already-formatted absolute number (no sign),
  /// returning the formatted string with the sign placed per the pattern.
  /// - Parameters:
  ///   - absoluteNumber: the number formatted with the locale's symbols and
  ///     grouping, without a sign.
  ///   - negative: whether the value is negative.
  ///   - useNegativeSubpattern: when the value is negative and the pattern has
  ///     a negative subpattern, use it; otherwise the minus sign goes in front
  ///     of the positive subpattern (LDML Part 3).
  func apply(absoluteNumber: String, negative: Bool) -> String {
    let sub: NumberPatternSubpattern
    if negative {
      if let neg = self.negative {
        sub = neg
      } else {
        // No negative subpattern: the locale's minus sign in front of the
        // positive pattern.
        sub = NumberPatternSubpattern(prefix: symbols.minusSign + positive.prefix, suffix: positive.suffix)
      }
    } else {
      sub = positive
    }
    return sub.prefix + absoluteNumber + sub.suffix
  }
}
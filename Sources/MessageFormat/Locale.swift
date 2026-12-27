// Locale.swift — Sources/MessageFormat
//
// BCP 47 locale resolution and the per-locale number-format data the number
// functions use (ROADMAP M7 gate 2).
//
// Resolution follows CLDR: the requested tag is matched against the
// likely-subtags table, then the parent-locale table, falling back to "root".
// The `-u-nu-` keyword overrides the locale's default numbering system. The
// formatting data (decimal/group symbols, patterns, grouping, currency
// fractions, digits) comes from the generated tables; the library reads no
// file at run time.

import Foundation

/// The resolved locale and its number-format data.
struct LocaleData {
  /// The resolved locale identifier (e.g. "en-US", "ar-Arab-NU-arab").
  let id: String
  /// The numbering system to format with (e.g. "latn", "arab").
  let numberingSystem: String
  /// The digit string for the numbering system (e.g. "0123456789").
  let digits: String
  /// The decimal separator symbol.
  let decimal: String
  /// The grouping separator symbol.
  let group: String
  /// The percent sign symbol.
  let percentSign: String
  /// The plus sign symbol.
  let plusSign: String
  /// The minus sign symbol.
  let minusSign: String
  /// The per-mille sign symbol (‰).
  let perMilleSign: String
  /// The minimum grouping digits (the smallest integer part before grouping).
  let minimumGroupingDigits: Int
  /// The primary grouping size for the decimal format (from the pattern).
  let primaryGroupSize: Int
  /// The secondary grouping size (0 when the pattern has only one group).
  let secondaryGroupSize: Int
  /// The decimal pattern (e.g. "#,##0.###").
  let decimalPattern: String
  /// The percent pattern (e.g. "#,##0%").
  let percentPattern: String
  /// The currency patterns keyed by variant ("standard", "accounting").
  let currencyPatterns: [String: String]
  /// The CLDR currencySpacing rules (beforeCurrency / afterCurrency), each
  /// with currencyMatch, surroundingMatch, and insertBetween. Applied when a
  /// currency symbol sits next to a digit (ROADMAP M8 gate 3).
  let currencySpacing: [String: [String: String]]
  /// The default number of fraction digits for a currency code.
  func currencyFractionDigits(_ code: String) -> Int {
    let fractions = GeneratedLocaleTables.currencyFractions
    if let entry = fractions[code.uppercased()] {
      // CLDR stores each currency's data as an object with a "_digits" field
      // (a string). Older or simpler shapes may be a plain number.
      if let dict = entry as? [String: Any], let d = dict["_digits"] {
        if let n = d as? Int { return n }
        if let s = d as? String, let n = Int(s) { return n }
      }
      if let n = entry as? Int { return n }
      if let s = entry as? String, let n = Int(s) { return n }
    }
    // Currencies not in the table use the default 2 fraction digits.
    return 2
  }

  /// The currency symbol for a code in this locale, or the code itself when
  /// the locale has no symbol for it.
  func currencySymbol(_ code: String) -> String {
    let symbols = GeneratedCurrencyData.currencySymbols
    if let localeSymbols = symbols[id] as? [String: String],
      let symbol = localeSymbols[code.uppercased()] {
      return symbol
    }
    // The -u-nu- keyword locales (e.g. ar-u-nu-arab) resolve to their base
    // locale's symbols.
    let base = id.split(separator: "-").prefix { $0 != "u" }.joined(separator: "-")
    if base != id, let localeSymbols = symbols[base] as? [String: String],
      let symbol = localeSymbols[code.uppercased()] {
      return symbol
    }
    return code.uppercased()
  }
}

/// Resolve a BCP 47 language tag to locale data, or nil when the tag is empty.
enum LocaleResolver {
  /// Resolve `tag` (a BCP 47 language tag, possibly with `-u-nu-…` keywords)
  /// to its number-format data. Falls back to "root" when the tag does not
  /// resolve to a known locale.
  static func resolve(_ tag: String) -> LocaleData? {
    let (baseTag, nuSystem) = splitKeywords(tag)
    guard !baseTag.isEmpty else { return nil }

    // Resolve the base tag through likely subtags and parent locales.
    let resolved = resolveBaseTag(baseTag)

    // Determine the numbering system: the -u-nu- keyword wins, otherwise the
    // locale's default numbering system.
    var numberingSystem = nuSystem
    if numberingSystem == nil {
      numberingSystem = defaultNumberingSystem(resolved)
    }
    let system = numberingSystem ?? "latn"

    // The locale's number data lives under symbols-/decimalFormats-… with the
    // numbering system suffix. Fall back to latn when the system has no data.
    let numbers = numberData(for: resolved, system: system) ?? numberData(for: resolved, system: "latn") ?? [:]
    let symbols = symbols(for: numbers, system: system) ?? symbols(for: numbers, system: "latn") ?? [:]

    let decimalPattern = pattern(in: numbers, kind: "decimalFormats", system: system)
      ?? pattern(in: numbers, kind: "decimalFormats", system: "latn")
      ?? "#,##0.###"
    let percentPattern = pattern(in: numbers, kind: "percentFormats", system: system)
      ?? pattern(in: numbers, kind: "percentFormats", system: "latn")
      ?? "#,##0%"
    var currencyPatterns: [String: String] = [:]
    if let cf = numbers["currencyFormats-numberSystem-\(system)"] as? [String: Any] {
      for (variant, value) in cf {
        if let p = value as? String { currencyPatterns[variant] = p }
      }
    }
    if currencyPatterns.isEmpty,
      let cf = numbers["currencyFormats-numberSystem-latn"] as? [String: Any] {
      for (variant, value) in cf {
        if let p = value as? String { currencyPatterns[variant] = p }
      }
    }

    // Grouping sizes from the decimal pattern.
    let (primary, secondary) = groupingSizes(decimalPattern)

    let digits = digitString(for: system)

    // The CLDR currencySpacing rules (beforeCurrency / afterCurrency), read
    // from the currencyFormats entry for the numbering system.
    var currencySpacing: [String: [String: String]] = [:]
    if let cf = numbers["currencyFormats-numberSystem-\(system)"] as? [String: Any],
      let cs = cf["currencySpacing"] as? [String: Any] {
      for (side, value) in cs {
        if let dict = value as? [String: Any] {
          var entry: [String: String] = [:]
          for (k, v) in dict {
            if let s = v as? String { entry[k] = s }
          }
          currencySpacing[side] = entry
        }
      }
    }
    if currencySpacing.isEmpty,
      let cf = numbers["currencyFormats-numberSystem-latn"] as? [String: Any],
      let cs = cf["currencySpacing"] as? [String: Any] {
      for (side, value) in cs {
        if let dict = value as? [String: Any] {
          var entry: [String: String] = [:]
          for (k, v) in dict {
            if let s = v as? String { entry[k] = s }
          }
          currencySpacing[side] = entry
        }
      }
    }

    return LocaleData(
      id: resolved,
      numberingSystem: system,
      digits: digits,
      decimal: symbols["decimal"] as? String ?? ".",
      group: symbols["group"] as? String ?? ",",
      percentSign: symbols["percentSign"] as? String ?? "%",
      plusSign: symbols["plusSign"] as? String ?? "+",
      minusSign: symbols["minusSign"] as? String ?? "-",
      perMilleSign: symbols["perMille"] as? String ?? "\u{2030}",
      minimumGroupingDigits: numbers["minimumGroupingDigits"] as? Int ?? 1,
      primaryGroupSize: primary,
      secondaryGroupSize: secondary,
      decimalPattern: decimalPattern,
      percentPattern: percentPattern,
      currencyPatterns: currencyPatterns,
      currencySpacing: currencySpacing
    )
  }

  // MARK: - Tag resolution

  /// Split a tag into its base (before the first `-u-` keyword section) and
  /// the `-u-nu-` numbering-system value, if present.
  static func splitKeywords(_ tag: String) -> (String, String?) {
    // The -u- extension is a single sequence of subtags starting with "u".
    // Find it; everything before it is the base tag.
    let parts = tag.split(separator: "-", omittingEmptySubsequences: false)
    var baseParts: [String] = []
    var nuSystem: String?
    var i = 0
    var inUExtension = false
    while i < parts.count {
      let part = String(parts[i])
      if part == "u" {
        inUExtension = true
        i += 1
        // Within the -u- extension, look for "nu".
        while i < parts.count {
          let sub = String(parts[i])
          if sub == "nu" && i + 1 < parts.count {
            nuSystem = String(parts[i + 1])
            i += 2
            continue
          }
          // Any other -u- subtag ends the nu search but stays in the
          // extension; skip it.
          i += 1
        }
        break
      }
      baseParts.append(part)
      i += 1
    }
    _ = inUExtension
    return (baseParts.joined(separator: "-"), nuSystem)
  }

  /// Resolve a base tag through likely subtags and parent locales to the most
  /// specific known locale.
  static func resolveBaseTag(_ tag: String) -> String {
    let likely = GeneratedLocaleTables.likelySubtags as? [String: String] ?? [:]
    let parents = GeneratedLocaleTables.parentLocales as? [String: String] ?? [:]
    // The most specific locale with number data wins. The tag itself is the
    // most specific, so it is checked first: "en-IN" has its own number data
    // (the lakh/crore grouping) and must not fall back to its parent "en-001".
    if numberDataExists(tag) { return tag }
    if likely[tag] != nil { return tag }
    // Try the likely-subtag expansion (e.g. "en" -> "en-Latn").
    if let expansion = likely[tag] {
      // The likely subtag may itself need resolution; but for locale data
      // lookup the base language is what matters.
      if numberDataExists(expansion) { return expansion }
    }
    // Walk up the parent-locale chain.
    var current = tag
    while let parent = parents[current] {
      current = parent
      if numberDataExists(current) { return current }
    }
    return "root"
  }

  /// Whether number data exists for a locale.
  static func numberDataExists(_ locale: String) -> Bool {
    let table = GeneratedNumberFormats.allLocales
    return table[locale] != nil
  }

  /// The number-format data for a locale (the merged batch table).
  static func numberData(for locale: String, system: String) -> [String: Any]? {
    GeneratedNumberFormats.allLocales[locale]
  }

  /// The symbols table for a locale and numbering system.
  static func symbols(for numbers: [String: Any]?, system: String) -> [String: Any]? {
    numbers?["symbols-numberSystem-\(system)"] as? [String: Any]
  }

  /// A pattern (e.g. the standard decimal pattern) for a locale, format kind,
  /// and numbering system.
  static func pattern(in numbers: [String: Any], kind: String, system: String) -> String? {
    guard let formats = numbers["\(kind)-numberSystem-\(system)"] as? [String: Any],
      let standard = formats["standard"]
    else { return nil }
    if let s = standard as? String { return s }
    if let dict = standard as? [String: Any], let p = dict["pattern"] as? String { return p }
    return nil
  }

  /// The default numbering system for a locale.
  static func defaultNumberingSystem(_ locale: String) -> String? {
    numberData(for: locale, system: "latn")?["defaultNumberingSystem"] as? String
  }

  /// The digit string for a numbering system (e.g. "0123456789").
  static func digitString(for system: String) -> String {
    // The generated table maps a numbering-system id to its digit string.
    if let digits = GeneratedLocaleTables.numberingDigits[system] as? String {
      return digits
    }
    return "0123456789"
  }

  /// The primary and secondary grouping sizes from a number pattern. The
  /// pattern is a subset of the ICU pattern syntax: `#` digits, `0` zero,
  /// `,` grouping, `.` decimal, and the special characters `-`, `+`, `%`, `‰`,
  /// `¤` plus any quoted or literal text. Only the positive subpattern (before
  /// any `;`) is read. Grouping is read from the integer digit run: the sizes
  /// between the grouping separators, counted from the right. The digit run is
  /// the `#`/`0`/`,`/`.` characters; prefix and suffix literals (the `%`, a
  /// currency symbol, spaces) are ignored.
  static func groupingSizes(_ pattern: String) -> (primary: Int, secondary: Int) {
    // Only the positive subpattern (before any ";").
    let positive = pattern.split(separator: ";", maxSplits: 1).first.map(String.init) ?? pattern
    // Take the integer part (before the decimal point).
    let intPart = positive.split(separator: ".", maxSplits: 1).first.map(String.init) ?? positive
    // Find the digit run: the trailing run of #, 0, and , characters (the
    // integer digit run ends at the first character that is not one of these
    // and not a digit-run member). Prefix literals (%, ¤, spaces) are skipped.
    let allowed: Set<Character> = ["#", "0", ","]
    // Find the first and last index of the integer digit run.
    var runStart: String.Index? = nil
    var runEnd: String.Index? = nil
    var idx = positive.startIndex
    while idx < positive.endIndex {
      let ch = positive[idx]
      if allowed.contains(ch) {
        if runStart == nil { runStart = idx }
        runEnd = idx
      } else if ch == "." {
        break // the fraction part starts; the integer run ends here
      }
      // Prefix/suffix literals do not extend the run, but they also do not
      // end it if it has not started; once started, a non-allowed character
      // (other than ".") ends it.
      if runStart != nil && !allowed.contains(ch) && ch != "." {
        break
      }
      idx = positive.index(after: idx)
    }
    guard let start = runStart, let end = runEnd else { return (3, 0) }
    let run = positive[start...end]
    // Find grouping separators within the run.
    let groupIndices = run.indices.filter { run[$0] == "," }
    guard !groupIndices.isEmpty else { return (3, 0) }
    // The primary group size is the number of digit placeholders after the
    // rightmost grouping separator.
    let lastGroup = groupIndices.last!
    var primary = 0
    var j = run.index(after: lastGroup)
    while j <= end {
      if run[j] == "#" || run[j] == "0" { primary += 1 }
      j = run.index(after: j)
    }
    if primary == 0 { primary = 3 }
    // The secondary group size is the number of digit placeholders between the
    // two rightmost grouping separators, when there are at least two.
    var secondary = 0
    if groupIndices.count >= 2 {
      let secondLast = groupIndices[groupIndices.count - 2]
      var count = 0
      var k = run.index(after: secondLast)
      while k < lastGroup {
        if run[k] == "#" || run[k] == "0" { count += 1 }
        k = run.index(after: k)
      }
      secondary = count
    }
    return (primary, secondary)
  }
}

// The generated batch tables expose a merged lookup. This extension builds it
// once, lazily, from the per-batch generated enums. The cache is guarded by a
// lock: swift-testing runs the locale tests in parallel, and an unsynchronised
// static var mutated from several threads corrupts the heap (seen on Linux).
enum GeneratedNumberFormats {
  /// All locales' number-format data, merged from the batch tables.
  static var allLocales: [String: [String: Any]] {
    lock.lock()
    defer { lock.unlock() }
    if let cached = _allLocalesCache { return cached }
    var merged: [String: [String: Any]] = [:]
    for batch in batchTables {
      for (locale, data) in batch {
        if let dict = data as? [String: Any] {
          merged[locale] = dict
        }
      }
    }
    _allLocalesCache = merged
    return merged
  }

  private static let lock = NSLock()
  private static var _allLocalesCache: [String: [String: Any]]?

  /// The per-batch tables, in order.
  private static var batchTables: [[String: Any]] {
    [
      GeneratedNumberFormats00.locales000000,
      GeneratedNumberFormats01.locales000050,
      GeneratedNumberFormats02.locales000100,
      GeneratedNumberFormats03.locales000150,
      GeneratedNumberFormats04.locales000200,
      GeneratedNumberFormats05.locales000250,
      GeneratedNumberFormats06.locales000300,
      GeneratedNumberFormats07.locales000350,
      GeneratedNumberFormats08.locales000400,
      GeneratedNumberFormats09.locales000450,
      GeneratedNumberFormats10.locales000500,
      GeneratedNumberFormats11.locales000550,
      GeneratedNumberFormats12.locales000600,
      GeneratedNumberFormats13.locales000650,
    ]
  }
}
// LocaleTests.swift — Tests/MessageFormatTests
//
// ROADMAP M7 gate 2: locale resolution and per-locale number formatting.

import Testing
@testable import MessageFormat

@Suite("Locale resolution and number formatting")
struct LocaleTests {
  // MARK: - Tag resolution

  @Test("resolve: en resolves to a locale with latn data")
  func resolveEn() {
    let data = LocaleResolver.resolve("en")
    #expect(data != nil)
    #expect(data?.numberingSystem == "latn")
    #expect(data?.decimal == ".")
    #expect(data?.group == ",")
    #expect(data?.primaryGroupSize == 3)
  }

  @Test("resolve: de uses comma decimal and dot grouping")
  func resolveDe() {
    let data = LocaleResolver.resolve("de")
    #expect(data != nil)
    #expect(data?.decimal == ",")
    #expect(data?.group == ".")
  }

  @Test("resolve: fr uses comma decimal and space grouping")
  func resolveFr() {
    let data = LocaleResolver.resolve("fr")
    #expect(data != nil)
    #expect(data?.decimal == ",")
    #expect(data?.group == "\u{202f}")
  }

  @Test("resolve: unknown tag falls back to root")
  func resolveUnknown() {
    let data = LocaleResolver.resolve("qq-ZZ")
    #expect(data != nil)
    // root has no number data; the resolver falls back to latn defaults.
    #expect(data?.numberingSystem == "latn")
  }

  @Test("resolve: empty tag returns nil")
  func resolveEmpty() {
    #expect(LocaleResolver.resolve("") == nil)
  }

  @Test("splitKeywords: -u-nu- extracts the numbering system")
  func splitNu() {
    let (base, nu) = LocaleResolver.splitKeywords("hi-u-nu-deva")
    #expect(base == "hi")
    #expect(nu == "deva")
  }

  @Test("splitKeywords: no keyword returns the whole tag")
  func splitNoKeyword() {
    let (base, nu) = LocaleResolver.splitKeywords("en-US")
    #expect(base == "en-US")
    #expect(nu == nil)
  }

  @Test("groupingSizes: en pattern is 3-digit groups")
  func groupingEn() {
    let (primary, secondary) = LocaleResolver.groupingSizes("#,##0.###")
    #expect(primary == 3)
    #expect(secondary == 0)
  }

  @Test("groupingSizes: hi pattern has a 3/2 split")
  func groupingHi() {
    // hi's decimal pattern is "#,##,###.###" (lakh/crore grouping).
    let data = LocaleResolver.resolve("hi")
    #expect(data != nil)
    #expect(data?.primaryGroupSize == 3)
    #expect(data?.secondaryGroupSize == 2)
  }

  // MARK: - Number formatting with a locale

  @Test("format: de formats 1234.5 as 1.234,5")
  func formatDe() {
    var f = Formatter(inputs: ["foo": "1234.5"], locale: "de")
    let msg = try! Parser.parse(".input {$foo :number} {{val {$foo}}}")
    let result = f.format(msg)
    #expect(result.string == "val 1.234,5")
  }

  @Test("format: fr formats 1234.5 as 1\u{a0}234,5")
  func formatFr() {
    var f = Formatter(inputs: ["foo": "1234.5"], locale: "fr")
    let msg = try! Parser.parse(".input {$foo :number} {{val {$foo}}}")
    let result = f.format(msg)
    #expect(result.string == "val 1\u{202f}234,5")
  }

  @Test("format: en (default) is unchanged: 1,234.5")
  func formatEn() {
    var f = Formatter(inputs: ["foo": "1234.5"])
    let msg = try! Parser.parse(".input {$foo :number} {{val {$foo}}}")
    let result = f.format(msg)
    #expect(result.string == "val 1,234.5")
  }

  @Test("format: hi groups 1234567 as 12,34,567")
  func formatHi() {
    var f = Formatter(inputs: ["foo": "1234567"], locale: "hi")
    let msg = try! Parser.parse(".input {$foo :number} {{val {$foo}}}")
    let result = f.format(msg)
    #expect(result.string == "val 12,34,567")
  }

  @Test("format: de percent uses the locale's percent sign and decimal")
  func formatDePercent() {
    var f = Formatter(inputs: ["foo": "0.5"], locale: "de")
    let msg = try! Parser.parse(".input {$foo :percent} {{val {$foo}}}")
    let result = f.format(msg)
    // 0.5 * 100 = 50; de's percent pattern "#,##0 %" has a space before the
    // sign and de's decimal is ",".
    #expect(result.string == "val 50\u{a0}%")
  }

  @Test("format: ar-u-nu-arab uses Arabic-Indic digits")
  func formatArabicDigits() {
    var f = Formatter(inputs: ["foo": "1234"], locale: "ar-u-nu-arab")
    let msg = try! Parser.parse(".input {$foo :number} {{val {$foo}}}")
    let result = f.format(msg)
    // -u-nu-arab selects the arab numbering system; its digits are ٠١٢٣٤٥٦٧٨٩
    // and its group separator is ٬.
    #expect(result.string == "val ١٬٢٣٤")
  }

  @Test("format: ar defaults to latn per CLDR data")
  func formatArDefault() {
    // CLDR 49 records ar's defaultNumberingSystem as latn; arab is only the
    // "native" system. The default therefore formats with latn digits.
    var f = Formatter(inputs: ["foo": "1234"], locale: "ar")
    let msg = try! Parser.parse(".input {$foo :number} {{val {$foo}}}")
    let result = f.format(msg)
    #expect(result.string == "val 1,234")
  }

  @Test("format: currency fraction digits come from the locale data")
  func currencyDigits() {
    // JPY has 0 fraction digits in CLDR currencyData.
    let data = LocaleResolver.resolve("ja")
    #expect(data?.currencyFractionDigits("JPY") == 0)
    // USD is not in the fractions table; the default is 2.
    #expect(data?.currencyFractionDigits("USD") == 2)
    // BHD has 3 fraction digits.
    #expect(data?.currencyFractionDigits("BHD") == 3)
  }

  @Test("format: de currency uses the locale's decimal and group")
  func formatDeCurrency() {
    var f = Formatter(inputs: ["foo": "1234.5"], locale: "de")
    let msg = try! Parser.parse(".input {$foo :currency currency=EUR} {{val {$foo}}}")
    let result = f.format(msg)
    // EUR with de: symbol + grouped number with comma decimal.
    #expect(result.string.contains("1.234,50"))
  }
}
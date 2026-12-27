// NumberPatternTests.swift — Tests/MessageFormatTests
//
// ROADMAP M10 step 1: unit tests for the LDML Part 3 pattern reader — each
// special character, a quote, a prefix sign, and a negative subpattern.

import XCTest
@testable import MessageFormat

final class NumberPatternTests: XCTestCase {
  private var symbols = NumberPattern.Symbols()

  func testMinusSignReplaced() {
    // "-" is replaced by the locale's minus sign.
    let p = NumberPattern(pattern: "-#,##0", symbols: symbols)
    XCTAssertEqual(p.apply(absoluteNumber: "1", negative: false), "-1")
    // With a custom minus sign.
    var s = symbols
    s.minusSign = "\u{2212}" // U+2212 MINUS SIGN
    let p2 = NumberPattern(pattern: "-#,##0", symbols: s)
    XCTAssertEqual(p2.apply(absoluteNumber: "1", negative: false), "\u{2212}1")
  }

  func testPlusSignReplaced() {
    let p = NumberPattern(pattern: "+#,##0", symbols: symbols)
    XCTAssertEqual(p.apply(absoluteNumber: "1", negative: false), "+1")
  }

  func testPercentSignReplaced() {
    let p = NumberPattern(pattern: "#,##0%", symbols: symbols)
    XCTAssertEqual(p.apply(absoluteNumber: "50", negative: false), "50%")
    // The percent sign can come first (tr's "%#,##0").
    let p2 = NumberPattern(pattern: "%#,##0", symbols: symbols)
    XCTAssertEqual(p2.apply(absoluteNumber: "50", negative: false), "%50")
  }

  func testPerMilleSignReplaced() {
    let p = NumberPattern(pattern: "#,##0\u{2030}", symbols: symbols)
    XCTAssertEqual(p.apply(absoluteNumber: "50", negative: false), "50\u{2030}")
  }

  func testCurrencySymbolReplaced() {
    var s = symbols
    s.currencySymbol = "$"
    let p = NumberPattern(pattern: "¤#,##0.00", symbols: s)
    XCTAssertEqual(p.apply(absoluteNumber: "1.00", negative: false), "$1.00")
    // The symbol can follow the number (de's "#,##0.00 ¤").
    var s2 = symbols
    s2.currencySymbol = "€"
    let p2 = NumberPattern(pattern: "#,##0.00\u{00a0}¤", symbols: s2)
    XCTAssertEqual(p2.apply(absoluteNumber: "1.00", negative: false), "1.00\u{00a0}€")
  }

  func testQuotedTextKeptLiteral() {
    // Text in single quotes is kept literal; '' is an escaped apostrophe.
    let p = NumberPattern(pattern: "#,##0 'units'", symbols: symbols)
    XCTAssertEqual(p.apply(absoluteNumber: "5", negative: false), "5 units")
    let p2 = NumberPattern(pattern: "#,##0 'it''s'", symbols: symbols)
    XCTAssertEqual(p2.apply(absoluteNumber: "5", negative: false), "5 it's")
  }

  func testNegativeSubpattern() {
    // A pattern with a negative subpattern uses it for negative values.
    let p = NumberPattern(pattern: "¤#,##0.00;(¤#,##0.00)", symbols: NumberPattern.Symbols(currencySymbol: "$"))
    XCTAssertEqual(p.apply(absoluteNumber: "1.00", negative: false), "$1.00")
    XCTAssertEqual(p.apply(absoluteNumber: "1.00", negative: true), "($1.00)")
  }

  func testNoNegativeSubpatternUsesMinusInFront() {
    // LDML Part 3: no negative subpattern — the locale's minus sign goes in
    // front of the positive pattern.
    let p = NumberPattern(pattern: "¤#,##0.00", symbols: NumberPattern.Symbols(currencySymbol: "$"))
    XCTAssertNil(p.negative)
    XCTAssertEqual(p.apply(absoluteNumber: "1.00", negative: true), "-$1.00")
  }

  func testArabicMinusSignInNegativeSubpattern() {
    // ar's negative subpattern "\u{200f}-#,##0.00\u{00a0}¤": the "-" is replaced by
    // ar's minus sign "\u{200e}-", so the result starts with "\u{200f}\u{200e}-".
    var s = symbols
    s.minusSign = "\u{200e}-"
    s.currencySymbol = "US$"
    let p = NumberPattern(pattern: "\u{200f}#,##0.00\u{00a0}¤;\u{200f}-#,##0.00\u{00a0}¤", symbols: s)
    XCTAssertEqual(
      p.apply(absoluteNumber: "1.00", negative: true),
      "\u{200f}\u{200e}-1.00\u{00a0}US$"
    )
  }
}
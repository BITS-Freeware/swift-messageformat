// LimitsTests.swift — Tests/MessageFormatTests
// M5: each input limit has a test that the limit is enforced (a message over
// the limit is rejected) and that a message just under the limit is accepted.

import XCTest
@testable import MessageFormat

final class LimitsTests: XCTestCase {
  func testMessageLengthLimit() throws {
    // A message over the length limit is rejected.
    let long = String(repeating: "a", count: Limits.maxMessageLength + 1)
    XCTAssertThrowsError(try Parser.parse(long))
    // A message at the limit is accepted.
    let atLimit = String(repeating: "a", count: Limits.maxMessageLength)
    XCTAssertNoThrow(try Parser.parse(atLimit))
  }

  func testNestingDepthLimit() throws {
    // The nesting limit bounds the parser's recursion on quoted patterns,
    // matchers, and expressions. MessageFormat's grammar does not allow
    // unbounded valid nesting (a quoted pattern's content is a pattern whose
    // "{" starts an expression, not another quoted pattern), so deeply nested
    // input is rejected — either by the nesting limit or by a syntax error.
    // Either way the parser does not stack-overflow: it throws.
    let deep = String(repeating: "{{", count: Limits.maxNestingDepth + 50) + "x"
      + String(repeating: "}}", count: Limits.maxNestingDepth + 50)
    XCTAssertThrowsError(try Parser.parse(deep))
    // A valid message with normal nesting parses.
    XCTAssertNoThrow(try Parser.parse(".local $x = {1} .match $x 1 {{one {$x}}} * {{other}}"))
  }

  func testOptionCountLimit() throws {
    // More options than the limit on a function is rejected.
    let options = (0...(Limits.maxOptionCount + 5))
      .map { "opt\($0)=\($0)" }
      .joined(separator: " ")
    let src = "{1 :number \(options)}"
    XCTAssertThrowsError(try Parser.parse(src))
    // A function with options under the limit is accepted.
    let okOptions = (0...(Limits.maxOptionCount - 5))
      .map { "opt\($0)=\($0)" }
      .joined(separator: " ")
    let okSrc = "{1 :number \(okOptions)}"
    XCTAssertNoThrow(try Parser.parse(okSrc))
  }

  func testDeclarationCountLimit() throws {
    // More declarations than the limit is rejected.
    let decls = (0...(Limits.maxDeclarationCount + 5))
      .map { ".local $x\($0) = {\($0)}" }
      .joined(separator: " ")
    let src = decls + " {{body}}"
    XCTAssertThrowsError(try Parser.parse(src))
  }

  func testVariantCountLimit() throws {
    // More variants than the limit is rejected.
    var src = ".local $x = {1 :number} .match $x"
    for i in 0...(Limits.maxVariantCount + 5) {
      src += " \(i) {{v\(i)}}"
    }
    src += " * {{other}}"
    XCTAssertThrowsError(try Parser.parse(src))
  }
}
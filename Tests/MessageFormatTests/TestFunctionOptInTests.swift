// TestFunctionOptInTests.swift — Tests/MessageFormatTests
//
// ROADMAP M7 gate 6: the test functions (`:test:function`, `:test:select`,
// `:test:format`) resolve only when the caller turns them on. A default
// formatter treats them as unknown functions.

import XCTest
@testable import MessageFormat

final class TestFunctionOptInTests: XCTestCase {
  func testDefaultFormatterTreatsTestFunctionsAsUnknown() throws {
    // A default formatter (testFunctions off) emits unknown-function for each
    // of the three test functions and resolves to a fallback. The fallback is
    // wrapped in bidi isolation controls by the Default Bidi Strategy (the
    // resolved value's directionality is unknown), so compare the inner text.
    for name in ["test:function", "test:select", "test:format"] {
      var formatter = Formatter(inputs: ["n": "1"])
      let message = try Parser.parse("{1 :\(name)}")
      let result = formatter.format(message)
      let types = Set(result.errors.map { $0.type })
      XCTAssertEqual(types, ["unknown-function"],
        ":\(name) must be an unknown function in a default formatter")
      // The fallback for a literal operand is |literal| (inside isolation).
      XCTAssertTrue(result.string.contains("|1|"),
        ":\(name) must fall back to the literal, got \(result.string.debugDescription)")
    }
  }

  func testEnabledFormatterResolvesTestFunctions() throws {
    // With testFunctions on, :test:function resolves to its formatted number.
    var formatter = Formatter(inputs: [:], testFunctions: true)
    let message = try Parser.parse("{1 :test:function}")
    let result = formatter.format(message)
    XCTAssertTrue(result.errors.isEmpty, "an enabled :test:function must not error")
    XCTAssertEqual(result.string, "1")
  }

  func testEnabledFormatterSelectAndFormat() throws {
    // :test:select and :test:format resolve when enabled.
    var formatter = Formatter(inputs: [:], testFunctions: true)
    let select = try Parser.parse("{1 :test:select}")
    let selectResult = formatter.format(select)
    XCTAssertTrue(selectResult.errors.isEmpty)
    XCTAssertEqual(selectResult.string, "1")

    var formatter2 = Formatter(inputs: [:], testFunctions: true)
    let format = try Parser.parse("{1 :test:format}")
    let formatResult = formatter2.format(format)
    XCTAssertTrue(formatResult.errors.isEmpty)
    XCTAssertEqual(formatResult.string, "1")
  }

  func testDefaultFormatterUnknownForBareTestFunction() throws {
    // A bare function expression (no operand) is also unknown by default.
    var formatter = Formatter(inputs: [:])
    let message = try Parser.parse("{:test:function}")
    let result = formatter.format(message)
    let types = Set(result.errors.map { $0.type })
    XCTAssertEqual(types, ["unknown-function"])
    // The fallback for a bare function expression is ":functionName" (inside
    // the Default Bidi Strategy's isolation controls).
    XCTAssertTrue(result.string.contains(":test:function"),
      "the bare fallback must name the function, got \(result.string.debugDescription)")
  }
}
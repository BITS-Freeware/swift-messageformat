// ReadmeExamplesTests.swift — Tests/MessageFormatTests
// M6: the README's API examples, verified against the real API. Each example
// in README.md is reproduced here and asserted, so the documentation cannot
// drift from the library.

import XCTest
@testable import MessageFormat

final class ReadmeExamplesTests: XCTestCase {
  override func setUp() {
    // Point the plural-rule loader at the vendored CLDR data so the usage
    // example's plural selection works.
    let thisFile = URL(fileURLWithPath: #filePath)
    let root = thisFile.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appendingPathComponent("Tests/ConformanceTests/Conformance")
    PluralRules.cldrDataURL = root.appendingPathComponent("cldr-data/supplemental")
  }

  /// The README's main usage example.
  func testReadmeUsageExample() throws {
    let message = try Parser.parse(
      ".input {$count :number} .match $count one {{1 item}} * {{{$count} items}}"
    )
    var formatter = Formatter(inputs: ["count": "1"], bidiStrategy: "default")
    let result = formatter.format(message)
    // The en plural rule for 1 is "one" (i = 1 and v = 0), so the "one" variant
    // is selected.
    XCTAssertEqual(result.string, "1 item")
  }

  /// The data model: a simple message is `.message` with empty declarations.
  func testReadmeDataModelSimple() throws {
    let message = try Parser.parse("hello")
    guard case .message(let declarations, let pattern) = message else {
      return XCTFail("expected a simple message")
    }
    XCTAssertTrue(declarations.isEmpty)
    XCTAssertEqual(pattern.items.count, 1)
  }

  /// The data model: a matcher message is `.select`.
  func testReadmeDataModelSelect() throws {
    let message = try Parser.parse(
      ".local $x = {1 :number} .match $x 1 {{one}} * {{other}}"
    )
    guard case .select(_, let selectors, let variants) = message else {
      return XCTFail("expected a select message")
    }
    XCTAssertEqual(selectors, ["x"])
    XCTAssertEqual(variants.count, 2)
  }

  /// Serializer round-trip.
  func testReadmeSerializerRoundTrip() throws {
    let src = ".input {$foo :string} .match $foo 1 {{one}} * {{other}}"
    let message = try Parser.parse(src)
    let out = Serializer.serialize(message)
    let reparsed = try Parser.parse(out)
    XCTAssertEqual(message, reparsed)
  }

  /// A function with no handler emits unknown-function and formats as a fallback.
  func testReadmeUnknownFunction() throws {
    let message = try Parser.parse("{|val| :test:undefined}")
    var formatter = Formatter(inputs: [:], bidiStrategy: "none")
    let result = formatter.format(message)
    XCTAssertEqual(result.string, "{|val|}")
    XCTAssertTrue(result.errors.contains { $0.type == "unknown-function" })
  }

  /// The input limits reject an over-long message.
  func testReadmeLimits() {
    let long = String(repeating: "a", count: Limits.maxMessageLength + 1)
    XCTAssertThrowsError(try Parser.parse(long))
  }
}
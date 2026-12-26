// ParserTests.swift — Tests/MessageFormatTests
// M1 parser and data-model tests: the parser builds the data model from
// message text, rejects the syntax errors the conformance suite names, and
// serializing then parsing gives an equal model (the M1 round-trip).

import XCTest
@testable import MessageFormat

final class ParserTests: XCTestCase {
  // MARK: - Simple messages

  func testEmptyMessage() throws {
    let m = try Parser.parse("")
    XCTAssertEqual(m, .message(declarations: [], pattern: Pattern()))
  }

  func testPlainText() throws {
    let m = try Parser.parse("hello")
    XCTAssertEqual(m, .message(declarations: [], pattern: Pattern(items: [.text("hello")])))
  }

  func testEscapesInText() throws {
    // A leading escaped-char is the simple-start (ABNF simple-start includes
    // escaped-char); the rest is the pattern.
    let m = try Parser.parse("\\\\")
    XCTAssertEqual(m, .message(declarations: [], pattern: Pattern(items: [.text("\\")])))
    let m2 = try Parser.parse("\\{\\|\\}")
    XCTAssertEqual(m2, .message(declarations: [], pattern: Pattern(items: [.text("{|}")])))
    // An escape inside the pattern (not at the start) resolves in place.
    let m3 = try Parser.parse("a\\\\b")
    XCTAssertEqual(m3, .message(declarations: [], pattern: Pattern(items: [.text("a\\b")])))
  }

  func testSimpleStartCharacter() throws {
    // A leading character that is not a placeholder becomes the simple-start.
    let m = try Parser.parse("aHello")
    XCTAssertEqual(m, .message(declarations: [], pattern: Pattern(items: [.text("aHello")])))
  }

  // MARK: - Expressions

  func testVariableExpression() throws {
    let m = try Parser.parse("{$x}")
    XCTAssertEqual(m, .message(declarations: [], pattern: Pattern(items: [
      .expression(Expression(operand: .variable(name: "x"))),
    ])))
  }

  func testLiteralExpression() throws {
    let m = try Parser.parse("{|world|}")
    XCTAssertEqual(m, .message(declarations: [], pattern: Pattern(items: [
      .expression(Expression(operand: .literal("world"))),
    ])))
  }

  func testUnquotedLiteralExpression() throws {
    let m = try Parser.parse("{world}")
    XCTAssertEqual(m, .message(declarations: [], pattern: Pattern(items: [
      .expression(Expression(operand: .literal("world"))),
    ])))
  }

  func testFunctionExpression() throws {
    let m = try Parser.parse("{$x :number}")
    XCTAssertEqual(m, .message(declarations: [], pattern: Pattern(items: [
      .expression(Expression(
        operand: .variable(name: "x"),
        function: Function(name: "number"))),
    ])))
  }

  func testNamespacedFunction() throws {
    let m = try Parser.parse("{1 :test:select}")
    guard case .message(_, let p) = m, case .expression(let e) = p.items[0] else {
      return XCTFail("not an expression")
    }
    XCTAssertEqual(e.function?.name, "test:select")
  }

  func testFunctionWithOptions() throws {
    let m = try Parser.parse("{4.2 :number minimumFractionDigits=2}")
    guard case .message(_, let p) = m, case .expression(let e) = p.items[0] else {
      return XCTFail("not an expression")
    }
    XCTAssertEqual(e.function?.name, "number")
    XCTAssertEqual(e.function?.options, [Option(name: "minimumFractionDigits", value: .literal("2"))])
  }

  func testAttribute() throws {
    let m = try Parser.parse("{42 :number @foo @bar=13}")
    guard case .message(_, let p) = m, case .expression(let e) = p.items[0] else {
      return XCTFail("not an expression")
    }
    XCTAssertEqual(e.attributes, [Attribute(name: "foo"), Attribute(name: "bar", value: "13")])
  }

  // MARK: - Markup

  func testMarkupOpen() throws {
    let m = try Parser.parse("{#tag}")
    XCTAssertEqual(m, .message(declarations: [], pattern: Pattern(items: [
      .markup(Markup(kind: .open, name: "tag")),
    ])))
  }

  func testMarkupClose() throws {
    let m = try Parser.parse("{/tag}")
    XCTAssertEqual(m, .message(declarations: [], pattern: Pattern(items: [
      .markup(Markup(kind: .close, name: "tag")),
    ])))
  }

  func testMarkupStandalone() throws {
    let m = try Parser.parse("{#tag/}")
    XCTAssertEqual(m, .message(declarations: [], pattern: Pattern(items: [
      .markup(Markup(kind: .standalone, name: "tag")),
    ])))
  }

  func testMarkupWithOptionsAndAttributes() throws {
    let m = try Parser.parse("{#tag foo=bar @a}")
    guard case .message(_, let p) = m, case .markup(let mk) = p.items[0] else {
      return XCTFail("not markup")
    }
    XCTAssertEqual(mk.kind, .open)
    XCTAssertEqual(mk.options, [Option(name: "foo", value: .literal("bar"))])
    XCTAssertEqual(mk.attributes, [Attribute(name: "a")])
  }

  // MARK: - Complex messages

  func testLocalDeclarationAndQuotedPattern() throws {
    let m = try Parser.parse(".local $x = {1} {{ {$x} }}")
    guard case .message(let decls, let body) = m else {
      return XCTFail("not complex")
    }
    XCTAssertEqual(decls.count, 1)
    guard case .local(let name, let value) = decls[0] else {
      return XCTFail("not a local declaration")
    }
    XCTAssertEqual(name, "x")
    // The quoted pattern body "{{ {$x} }}" is: text " ", expression {$x}, text " ".
    XCTAssertEqual(body.items.count, 3)
  }

  func testInputDeclaration() throws {
    let m = try Parser.parse(".input {$foo} {{bar {$foo}}}")
    guard case .message(let decls, let body) = m else {
      return XCTFail("not complex")
    }
    guard case .input(let name, _) = decls[0] else {
      return XCTFail("not an input declaration")
    }
    XCTAssertEqual(name, "foo")
  }

  func testMatcher() throws {
    let m = try Parser.parse(".local $x = {1} .match $x 1 {{one}} * {{other}}")
    guard case .select(let decls, let selectors, let variants) = m else {
      return XCTFail("not a matcher")
    }
    XCTAssertEqual(selectors, ["x"])
    XCTAssertEqual(variants.count, 2)
    XCTAssertEqual(variants[0].keys, [.literal("1")])
    XCTAssertEqual(variants[1].keys, [.fallback])
  }

  func testMultipleSelectors() throws {
    let m = try Parser.parse(".local $x = {1} .local $y = {2} .match $x $y 1 1 {{1,1}} * {{*,*}}")
    guard case .select(_, let selectors, let variants) = m else {
      return XCTFail("not a matcher")
    }
    XCTAssertEqual(selectors, ["x", "y"])
    XCTAssertEqual(variants[0].keys, [.literal("1"), .literal("1")])
  }

  // MARK: - Syntax errors

  func testUnclosedExpression() {
    XCTAssertThrowsError(try Parser.parse("{x"))
  }

  func testUnclosedQuotedPattern() {
    XCTAssertThrowsError(try Parser.parse("{{ hello "))
  }

  func testUnclosedQuotedLiteral() {
    XCTAssertThrowsError(try Parser.parse("{|abc"))
  }

  func testInvalidEscape() {
    XCTAssertThrowsError(try Parser.parse("\\q"))
  }

  func testDanglingEscape() {
    XCTAssertThrowsError(try Parser.parse("abc\\"))
  }

  func testMissingMatchSelector() {
    XCTAssertThrowsError(try Parser.parse(".match"))
  }

  func testLoneBraceInText() {
    // A "}" not part of "}}" outside a quoted pattern is invalid.
    XCTAssertThrowsError(try Parser.parse("a}b"))
  }

  // MARK: - Round-trip (serialize then parse gives an equal model)

  func testRoundTripSimpleAndComplex() throws {
    let sources = [
      "",
      "hello",
      "\\\\",
      "hello {world}",
      "hello {|world|}",
      "{$x}",
      "{$x :f}",
      "{#tag}",
      "{#tag foo=bar}",
      "{/tag}",
      "{#tag/}",
      ".local $x = {1} {{ {$x} }}",
      ".input {$foo} .match $foo 1 {{one}} * {{other}}",
      ".local $x = {1 :number} .match $x 1.0 {{1.0}} 1 {{1}} * {{other}}",
      ".local $x = {1} .local $y = {2} .match $x $y 1 1 {{1,1}} * {{*,*}}",
    ]
    for src in sources {
      let m = try Parser.parse(src)
      let out = Serializer.serialize(m)
      let m2 = try Parser.parse(out)
      XCTAssertEqual(m, m2, "round-trip failed for \(src): serialized to \(out)")
    }
  }
}
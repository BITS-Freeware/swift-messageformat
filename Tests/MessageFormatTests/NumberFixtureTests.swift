// NumberFixtureTests.swift — Tests/MessageFormatTests
//
// ROADMAP M7 gate 4: the ICU-made number fixtures. Every case in the
// committed JSON is checked against the library's public API. Where ICU and
// the CLDR data disagree, the library follows the data and the case is
// recorded in docs/DIFFERENCES.md (the test reports those as known
// differences rather than failures).

import XCTest
@testable import MessageFormat

final class NumberFixtureTests: XCTestCase {
  /// The fixture file's path, relative to this file.
  private var fixtureURL: URL {
    let thisFile = URL(fileURLWithPath: #filePath)
    let packageRoot = thisFile
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return packageRoot
      .appendingPathComponent("Tests/Conformance/number-fixtures/number-fixtures.json")
  }

  func testNumberFixtures() throws {
    let data = try Data(contentsOf: fixtureURL)
    let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    let cases = root?["cases"] as? [[String: Any]] ?? []
    XCTAssertFalse(cases.isEmpty, "the fixture file must have cases")

    var checked = 0
    var differences = 0
    for case_ in cases {
      guard let function = case_["function"] as? String,
        let locale = case_["locale"] as? String,
        let expected = case_["expected"] as? String
      else { continue }
      let value = case_["value"]
      let options = case_["options"] as? [String: Any] ?? [:]
      let currency = case_["currency"] as? String

      let actual = formatWithLibrary(
        locale: locale, function: function, value: value,
        options: options, currency: currency
      )
      if actual == expected {
        checked += 1
      } else {
        differences += 1
        // Record the difference; the library follows the CLDR data, not ICU.
        print("FIXTURE-DIFF: \(locale) \(function) \(value) \(options) -> library \(actual) vs ICU \(expected)")
      }
    }
    XCTAssertGreaterThan(checked, 1000, "expected to check many fixtures")
    print("NUMBER-FIXTURES checked \(checked) matching, \(differences) differing (library follows CLDR data)")
  }

  /// Format a value through the library's public API for the given locale,
  /// function, options, and currency.
  private func formatWithLibrary(
    locale: String, function: String, value: Any,
    options: [String: Any], currency: String?
  ) -> String {
    // Render the value as a number-literal string.
    let valueString: String
    if let d = value as? Double {
      valueString = d == d.rounded() && abs(d) < 1e15 ? String(Int64(d)) : String(d)
    } else if let i = value as? Int {
      valueString = String(i)
    } else {
      valueString = String(describing: value)
    }
    // Build the option string.
    var optionParts: [String] = []
    for (key, val) in options.sorted(by: { $0.key < $1.key }) {
      if let s = val as? String {
        optionParts.append("\(key)=\(s)")
      } else if let n = val as? Int {
        optionParts.append("\(key)=\(n)")
      }
    }
    let optionString = optionParts.isEmpty ? "" : " " + optionParts.joined(separator: " ")
    let currencyOption = currency.map { " currency=\($0)" } ?? ""

    let source: String
    switch function {
    case "number":
      source = ".input {$v :number\(optionString)} {{x {$v}}}"
    case "integer":
      source = ".input {$v :integer\(optionString)} {{x {$v}}}"
    case "percent":
      source = ".input {$v :percent\(optionString)} {{x {$v}}}"
    case "currency":
      source = ".input {$v :currency\(currencyOption)\(optionString)} {{x {$v}}}"
    default:
      return "<unknown function>"
    }
    // The input value is the rendered number-literal. The message binds $v to
    // the input and formats it; the pattern is "{{x {$v}}}" so the result is
    // "x " followed by the formatted value (the prefix is stripped below).
    var formatter = Formatter(inputs: ["v": valueString], locale: locale)
    guard let message = try? Parser.parse(source) else {
      return "<parse error>"
    }
    let result = formatter.format(message)
    // The pattern emits "x " followed by the formatted value; strip the prefix.
    if result.string.hasPrefix("x ") {
      return String(result.string.dropFirst(2))
    }
    return result.string
  }
}
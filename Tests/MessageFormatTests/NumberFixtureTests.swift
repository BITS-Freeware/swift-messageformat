// NumberFixtureTests.swift — Tests/MessageFormatTests
//
// ROADMAP M7 gate 4 / M8 gate 2: the ICU-made number fixtures. Every case in
// the committed JSON is checked against the library's public API. Where the
// library and ICU disagree, the case is listed in
// Tests/Conformance/number-fixtures/differences.txt (one line per case, with
// the section of docs/DIFFERENCES.md that explains it). The test FAILS on any
// mismatch the list doesn't name and on any listed case that now matches (the
// list only shrinks).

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

  /// The differences list's path, relative to this file.
  private var differencesURL: URL {
    let thisFile = URL(fileURLWithPath: #filePath)
    let packageRoot = thisFile
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return packageRoot
      .appendingPathComponent("Tests/Conformance/number-fixtures/differences.txt")
  }

  func testNumberFixtures() throws {
    let data = try Data(contentsOf: fixtureURL)
    let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    let cases = root?["cases"] as? [[String: Any]] ?? []
    XCTAssertFalse(cases.isEmpty, "the fixture file must have cases")

    // The listed differences, keyed by case id.
    let listed = try loadDifferences()

    var checked = 0
    var unlistedMismatches: [String] = []
    var listedButMatching: [String] = []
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
      let id = caseID(locale: locale, function: function, value: value, options: options, currency: currency)
      if actual == expected {
        checked += 1
        // A listed case that now matches: the list only shrinks.
        if listed.contains(id) {
          listedButMatching.append(id)
        }
      } else {
        // A mismatch. It must be listed.
        if !listed.contains(id) {
          unlistedMismatches.append("\(id): library \(actual.debugDescription) vs ICU \(expected.debugDescription)")
        }
      }
    }
    XCTAssertGreaterThan(checked, 1000, "expected to check many fixtures")
    XCTAssertTrue(unlistedMismatches.isEmpty,
      "unlisted mismatches (add them to differences.txt or fix the library): \(unlistedMismatches.prefix(10).joined(separator: "; "))")
    XCTAssertTrue(listedButMatching.isEmpty,
      "listed differences that now match (remove them from differences.txt): \(listedButMatching.prefix(10).joined(separator: "; "))")
    print("NUMBER-FIXTURES checked \(checked) matching, \(listed.count - listedButMatching.count) listed differences")
  }

  /// Load the differences list into a set of case ids.
  private func loadDifferences() throws -> Set<String> {
    let content = try String(contentsOf: differencesURL, encoding: .utf8)
    var ids = Set<String>()
    for line in content.split(separator: "\n") {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
      // The case id is the first tab-separated field.
      let id = trimmed.split(separator: "\t", maxSplits: 1).first.map(String.init) ?? trimmed
      ids.insert(id)
    }
    return ids
  }

  /// The stable case id used by the differences list. The value is rendered
  /// canonically (an integer with no decimal point, otherwise the shortest
  /// round-trip decimal) so the id matches the list exactly regardless of
  /// whether JSONSerialization yields an Int or a Double.
  private func caseID(locale: String, function: String, value: Any, options: [String: Any], currency: String?) -> String {
    let optStr = options.keys.sorted().map { key -> String in
      if let s = options[key] as? String { return "\(key)=\(s)" }
      if let n = options[key] as? Int { return "\(key)=\(n)" }
      return "\(key)=?"
    }.joined(separator: ",")
    return "\(locale)|\(function)|\(canonicalNumber(value))|\(currency ?? "")|\(optStr)"
  }

  /// Render a JSON number canonically: an integral value as an integer string
  /// (no ".0"), otherwise the shortest decimal that round-trips.
  private func canonicalNumber(_ value: Any) -> String {
    if let d = value as? Double {
      if d == d.rounded() && abs(d) < 1e15 {
        return String(Int64(d))
      }
      return String(d)
    }
    if let i = value as? Int {
      return String(i)
    }
    return String(describing: value)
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
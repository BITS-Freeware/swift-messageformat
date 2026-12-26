// PluralRulesTests.swift — Tests/MessageFormatTests
// M3 tests: the CLDR plural-rule evaluator against the vendored CLDR data's
// own samples, and the locale-fallback chain.

import XCTest
@testable import MessageFormat

final class PluralRulesTests: XCTestCase {
  override func setUp() {
    // Point the plural-rule loader at the vendored CLDR data. The tests run
    // from the package checkout, so the data is found relative to this file.
    let thisFile = URL(fileURLWithPath: #filePath)
    let packageRoot = thisFile.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let supplemental = packageRoot
      .appendingPathComponent("Tests/ConformanceTests/Conformance/cldr-data/supplemental")
    if FileManager.default.fileExists(atPath: supplemental.path) {
      PluralRules.cldrDataURL = supplemental
    }
  }

  func testEnglishCardinalRules() throws {
    // en: one = "i = 1 and v = 0", other = "". The CLDR en one samples are
    // only the integer 1; "1.0" has v=1 so it is `other`, not `one`.
    let one = PluralRules.rule(for: "en", category: "one", type: .cardinal)
    XCTAssertNotNil(one)
    XCTAssertTrue(PluralRules.evaluate(one, input: PluralInput(source: "1", value: 1)))
    XCTAssertFalse(PluralRules.evaluate(one, input: PluralInput(source: "1.0", value: 1)))
    XCTAssertFalse(PluralRules.evaluate(one, input: PluralInput(source: "2", value: 2)))
    XCTAssertFalse(PluralRules.evaluate(one, input: PluralInput(source: "1.5", value: 1.5)))
    // other is always true.
    let other = PluralRules.rule(for: "en", category: "other", type: .cardinal)
    XCTAssertTrue(PluralRules.evaluate(other, input: PluralInput(source: "0", value: 0)))
  }

  func testPolishCardinalRules() throws {
    // pl: one = "i = 1 and v = 0", few = "v = 0 and i % 10 = 2..4 and i % 100 != 12..14",
    //     many = "v = 0 and i != 1 and i % 10 = 0..1 or v = 0 and i % 10 = 5..9 or v = 0 and i % 100 = 12..14"
    let one = PluralRules.rule(for: "pl", category: "one", type: .cardinal)
    XCTAssertTrue(PluralRules.evaluate(one, input: PluralInput(source: "1", value: 1)))
    XCTAssertFalse(PluralRules.evaluate(one, input: PluralInput(source: "2", value: 2)))
    let few = PluralRules.rule(for: "pl", category: "few", type: .cardinal)
    XCTAssertTrue(PluralRules.evaluate(few, input: PluralInput(source: "2", value: 2)))
    XCTAssertTrue(PluralRules.evaluate(few, input: PluralInput(source: "3", value: 3)))
    XCTAssertTrue(PluralRules.evaluate(few, input: PluralInput(source: "22", value: 22)))
    XCTAssertFalse(PluralRules.evaluate(few, input: PluralInput(source: "12", value: 12)))
    let many = PluralRules.rule(for: "pl", category: "many", type: .cardinal)
    XCTAssertTrue(PluralRules.evaluate(many, input: PluralInput(source: "0", value: 0)))
    XCTAssertTrue(PluralRules.evaluate(many, input: PluralInput(source: "5", value: 5)))
    XCTAssertTrue(PluralRules.evaluate(many, input: PluralInput(source: "12", value: 12)))
  }

  func testArabicCardinalRules() throws {
    // ar: zero = "n = 0", one = "n = 1", two = "n = 2", few = "n % 100 = 3..10",
    //     many = "n % 100 = 11..99"
    let zero = PluralRules.rule(for: "ar", category: "zero", type: .cardinal)
    XCTAssertTrue(PluralRules.evaluate(zero, input: PluralInput(source: "0", value: 0)))
    let two = PluralRules.rule(for: "ar", category: "two", type: .cardinal)
    XCTAssertTrue(PluralRules.evaluate(two, input: PluralInput(source: "2", value: 2)))
    let few = PluralRules.rule(for: "ar", category: "few", type: .cardinal)
    XCTAssertTrue(PluralRules.evaluate(few, input: PluralInput(source: "3", value: 3)))
    XCTAssertTrue(PluralRules.evaluate(few, input: PluralInput(source: "10", value: 10)))
    let many = PluralRules.rule(for: "ar", category: "many", type: .cardinal)
    XCTAssertTrue(PluralRules.evaluate(many, input: PluralInput(source: "11", value: 11)))
    XCTAssertTrue(PluralRules.evaluate(many, input: PluralInput(source: "99", value: 99)))
  }

  func testLocaleFallback() throws {
    // en-US falls back to en-001 then en (which has rules).
    let chain = PluralRules.fallbackChain(for: "en-US")
    XCTAssertTrue(chain.contains("en"))
    // A locale with no rules at all falls through the chain.
    let rules = PluralRules.rulesFor(locale: "en-US", type: .cardinal)
    XCTAssertNotNil(rules)
  }

  func testCLDRSamplesPass() throws {
    // Run every CLDR cardinal sample for every locale against the rule and
    // check the category matches. The samples are in the rule's "@integer" and
    // "@decimal" annotations: "<category> @integer <samples>".
    let table = PluralRules.loadTable(.cardinal)
    var checked = 0
    for (locale, rules) in table {
      // Build a category -> rule map.
      var categoryRules: [String: PluralRuleNode] = [:]
      for (key, raw) in rules {
        guard key.hasPrefix("pluralRule-count-") else { continue }
        let category = String(key.dropFirst("pluralRule-count-".count))
        let expr = raw.split(separator: " @").first.map(String.init) ?? ""
        if let node = PluralRules.parseRule(expr) {
          categoryRules[category] = node
        }
      }
      // Parse the samples for each category. The samples belong to the
      // category named in the key ("pluralRule-count-<category>"), not to the
      // rule's raw text.
      for (key, raw) in rules {
        guard key.hasPrefix("pluralRule-count-") else { continue }
        let category = String(key.dropFirst("pluralRule-count-".count))
        // samples after "@integer" and "@decimal"
        for annotation in raw.split(separator: " @").dropFirst() {
          let parts = annotation.split(separator: " ", maxSplits: 1)
          guard parts.count == 2 else { continue }
          let samples = String(parts[1])
          for sample in expandSamples(samples) {
            guard let value = Double(sample) else { continue }
            let input = PluralInput(source: sample, value: value)
            // The expected category is the one whose rule matches. The `other`
            // rule is the empty rule (always true), so it always matches; the
            // check is that the sample's OWN category matches (or the sample
            // is in `other`).
            let matched = categoryRules.filter { PluralRules.evaluate($0.value, input: input) }.keys
            XCTAssertTrue(matched.contains(category),
              "locale \(locale) sample \(sample) expected \(category), matched \(matched)")
            checked += 1
          }
        }
      }
    }
    XCTAssertGreaterThan(checked, 1000, "expected to check many CLDR samples")
    print("PLURAL-SAMPLES checked \(checked) samples")
  }

  /// Expand a CLDR sample list: "0, 2~16, 100" -> ["0", "2", "3", ..., "16", "100"].
  private func expandSamples(_ s: String) -> [String] {
    var result: [String] = []
    for part in s.split(separator: ",") {
      let token = part.trimmingCharacters(in: .whitespaces)
      if token.contains("~") {
        let bounds = token.split(separator: "~")
        if bounds.count == 2, let lo = Int(bounds[0]), let hi = Int(bounds[1]) {
          if lo <= hi {
            for v in lo...hi { result.append(String(v)) }
          } else {
            for v in stride(from: lo, through: hi, by: -1) { result.append(String(v)) }
          }
        }
      } else if !token.isEmpty {
        result.append(token)
      }
    }
    return result
  }
}

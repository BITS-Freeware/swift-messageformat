// AbnfCaseTests.swift — Tests/MessageFormatTests
//
// ROADMAP M7 gate 5: the ABNF case generator's output. The parser must accept
// exactly the valid cases and reject every invalid case with a syntax error.
// Validity is judged by the grammar (the generator's validator), not by this
// parser; the test only checks that the parser agrees.

import XCTest
@testable import MessageFormat

final class AbnfCaseTests: XCTestCase {
  private var casesURL: URL {
    let thisFile = URL(fileURLWithPath: #filePath)
    let packageRoot = thisFile
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    return packageRoot.appendingPathComponent("Tests/Conformance/abnf-cases/abnf-cases.json")
  }

  func testValidCasesAreAccepted() throws {
    let (valid, _) = try loadCases()
    XCTAssertGreaterThanOrEqual(valid.count, 5000, "expected at least 5000 valid cases")
    var rejected = 0
    for source in valid {
      do {
        _ = try Parser.parse(source)
      } catch {
        rejected += 1
        if rejected <= 5 {
          print("ABNF-UNEXPECTED-REJECT: \(source.debugDescription) -> \(error)")
        }
      }
    }
    XCTAssertEqual(rejected, 0, "every valid case must parse")
  }

  func testInvalidCasesAreRejected() throws {
    let (_, invalid) = try loadCases()
    XCTAssertGreaterThanOrEqual(invalid.count, 5000, "expected at least 5000 invalid cases")
    var accepted = 0
    for source in invalid {
      do {
        _ = try Parser.parse(source)
        accepted += 1
        print("ABNF-UNEXPECTED-ACCEPT: \(source.debugDescription)")
      } catch is ParseError {
        // Rejected with a syntax error, as required.
      } catch {
        accepted += 1
        print("ABNF-WRONG-ERROR: \(source.debugDescription) -> \(error)")
      }
    }
    XCTAssertEqual(accepted, 0, "every invalid case must be rejected with a syntax error")
  }

  private func loadCases() throws -> ([String], [String]) {
    let data = try Data(contentsOf: casesURL)
    let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    let valid = root?["valid"] as? [String] ?? []
    let invalid = root?["invalid"] as? [String] ?? []
    return (valid, invalid)
  }
}
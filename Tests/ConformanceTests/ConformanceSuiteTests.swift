// ConformanceSuiteTests.swift — Tests/ConformanceTests
// The XCTest entry point for the conformance harness. It locates the
// vendored conformance data (a bundled resource), runs the harness, and
// fails only on a harness error — an unlisted failure or a listed case that
// passes — never on a plain expected failure. At M0 every case is an
// expected failure, so this test passes while printing the starting pass
// counts that STATUS.md records.

import XCTest
@testable import MessageFormat

final class ConformanceSuiteTests: XCTestCase {
  /// The bundled Conformance directory (declared as a resource in Package.swift).
  private func conformanceRoot() throws -> URL {
    // Bundle.module is generated for targets with resources.
    let url = Bundle.module.url(forResource: "Conformance", withExtension: nil)
      ?? Bundle.module.resourceURL!.appendingPathComponent("Conformance")
    return url
  }

  func testConformanceSuiteRunsAndReports() throws {
    let root = try conformanceRoot()
    // The library reads its plural rules from the generated tables (ROADMAP
    // M8 gate 1); there is no data-directory override to set.
    let expectedURL = root.appendingPathComponent("harness/expected-failures.json")
    let expected = try ConformanceHarness.loadExpectedFailures(from: expectedURL)
    let harness = ConformanceHarness(conformanceRoot: root, expectedFailures: expected)
    let result = harness.runAll()
    // At M0 the suite is all expected failures; the harness must report no
    // errors. If a case unexpectedly passes or fails unlisted, fail here.
    if !result.errors.isEmpty {
      for e in result.errors { print("HARNESS-ERROR: \(e)") }
    }
    XCTAssertEqual(result.errors.count, 0, "conformance harness errors (\(result.errors.count) total)")
    // Record the counts so a human reading the test output sees them.
    print("M1 conformance: \(result.passes)/\(result.total) cases pass (the rest are expected failures)")
  }
}

private func XCTAssertEmpty<T>(_ value: [T], _ message: String, file: StaticString = #filePath, line: UInt = #line) {
  XCTAssertTrue(value.isEmpty, message, file: file, line: line)
}
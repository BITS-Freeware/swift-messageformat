// PackageTests.swift — Tests/MessageFormatTests
// M0 skeleton test: the library module builds and exposes its version.
// Later milestones replace this with real parser, data-model, resolution,
// selection, and formatting tests.

import XCTest
@testable import MessageFormat

final class PackageTests: XCTestCase {
  func testVersionIsExposed() {
    XCTAssertFalse(MessageFormatVersion.current.isEmpty)
    XCTAssertTrue(MessageFormatVersion.current.hasPrefix("0."))
  }
}
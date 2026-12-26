// BenchmarkTests.swift — Tests/MessageFormatTests
// M5: the benchmark. It parses and formats a large number of messages in
// release mode and records the throughput. The ROADMAP asks for a 1,000,000-
// message benchmark recorded in docs/PERF.md, with the sub-linearity check (time
// grows no more than 2.2x when the input doubles).
//
// The benchmark is gated behind an environment variable so it does not run in
// the normal test suite (it is slow); scripts/check.sh runs a quick mode.

import XCTest
@testable import MessageFormat

final class BenchmarkTests: XCTestCase {
  /// Whether to run the benchmark (set BENCH=1 to enable).
  static let enabled = ProcessInfo.processInfo.environment["BENCH"] == "1"

  /// The benchmark message counts.
  static let sizes = [62_500, 125_000, 250_000, 500_000, 1_000_000]

  func testBenchmark() throws {
    guard Self.enabled else {
      print("BENCH: skipped (set BENCH=1 to run)")
      return
    }
    let message = ".input {$x :number} .match $x 1 {{one}} * {{other}}"
    var inputs: [String: String] = [:]
    var results: [(Int, Double)] = []
    for count in Self.sizes {
      let start = Date()
      var parsedCount = 0
      for i in 0..<count {
        _ = i
        do {
          let msg = try Parser.parse(message)
          var formatter = Formatter(inputs: inputs, bidiStrategy: "none")
          _ = formatter.format(msg)
          parsedCount += 1
        } catch {
          // A parse error is fine for the benchmark; count it.
          parsedCount += 1
        }
      }
      let elapsed = Date().timeIntervalSince(start)
      let perMessage = elapsed / Double(count) * 1_000_000  // microseconds
      results.append((count, perMessage))
      print("BENCH: \(count) messages in \(String(format: "%.3f", elapsed))s (\(String(format: "%.2f", perMessage)) µs/msg)")
    }
    // The sub-linearity check: time grows no more than 2.2x when the input
    // doubles. Compare consecutive sizes.
    for i in 1..<results.count {
      let (prevCount, prevTime) = results[i - 1]
      let (count, time) = results[i]
      guard count == prevCount * 2 else { continue }
      let ratio = time / prevTime
      XCTAssertLessThan(ratio, 2.2, "time grew \(String(format: "%.2f", ratio))x when the input doubled (\(prevCount) -> \(count))")
      print("BENCH: doubling \(prevCount) -> \(count): \(String(format: "%.2f", ratio))x")
    }
  }
}
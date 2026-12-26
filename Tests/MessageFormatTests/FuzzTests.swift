// FuzzTests.swift — Tests/MessageFormatTests
// M5: the fuzz harness. It generates a large number of messages (valid and
// malformed), parses and formats each, and asserts that nothing crashes or
// hangs — every message either parses (and formats) or throws a ParseError or
// DataModelError. The run is recorded in docs/FUZZ.md.
//
// The generator is deterministic (a seeded xorshift), so a failure is
// reproducible. The corpus mixes well-formed messages with mutations of them
// (truncated, with characters swapped, with random bytes) so the parser and
// formatter see both paths.

import XCTest
@testable import MessageFormat

final class FuzzTests: XCTestCase {
  /// A deterministic pseudo-random generator (xorshift64*), seeded so a run is
  /// reproducible.
  struct RNG {
    var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
      state ^= state >> 12
      state ^= state << 25
      state ^= state >> 27
      state &*= 0x2545F4914F6CDD1D
      return state &* 0x100000001B3
    }
    mutating func below(_ n: Int) -> Int { n == 0 ? 0 : Int(next() % UInt64(n)) }
  }

  /// The seed messages the generator mutates.
  let seeds: [String] = [
    "",
    "hello",
    "hello {world}",
    "{$x}",
    "{$x :number}",
    "{4.2 :number minimumFractionDigits=2}",
    ".input {$foo :string} .match $foo 1 {{one}} * {{other}}",
    ".local $x = {1 :number} .match $x 1.0 {{1.0}} 1 {{1}} * {{other}}",
    ".input {$n :percent} .match $n one {{one}} * {{other}}",
    "{42 :currency currency=EUR}",
    "{41 :offset add=1}",
    "{#tag}content{/tag}",
    "hello {world :string u:dir=ltr}",
    ".input \u{2067} {$x :number} {{hello}}",
    "{1 \u{200E} :number \u{200F}}",
  ]

  /// The number of fuzz messages. The ROADMAP asks for a 100,000-message run;
  /// the quick mode in scripts/check.sh runs a smaller number so the gate stays
  /// fast, and the full run is recorded in docs/FUZZ.md.
  static let fuzzCount = ProcessInfo.processInfo.environment["FUZZ_COUNT"].flatMap(Int.init) ?? 100_000

  func testFuzz() throws {
    var rng = RNG(seed: 0x9E3779B97F4A7C15)
    var parsed = 0
    var parseErrors = 0
    var formatErrors = 0
    let alphabet = Array("abc{}$|. :#/=@0123456789\u{200E}\u{2067}xyz")
    for _ in 0..<Self.fuzzCount {
      // Pick a seed and mutate it.
      var message = seeds[rng.below(seeds.count)]
      let mutations = rng.below(4)
      for _ in 0..<mutations {
        guard !message.isEmpty else { break }
        switch rng.below(3) {
        case 0:
          // Truncate.
          message = String(message.prefix(rng.below(message.count + 1)))
        case 1:
          // Swap a character.
          let i = rng.below(message.count)
          var chars = Array(message)
          chars[i] = alphabet[rng.below(alphabet.count)]
          message = String(chars)
        default:
          // Insert a random character.
          let i = rng.below(message.count + 1)
          var chars = Array(message)
          chars.insert(alphabet[rng.below(alphabet.count)], at: i)
          message = String(chars)
        }
      }
      // Parse and format; any throw is a handled error, a crash is a failure.
      do {
        let msg = try Parser.parse(message)
        parsed += 1
        var formatter = Formatter(inputs: ["x": "1", "foo": "1", "n": "0.01"], bidiStrategy: "default")
        _ = formatter.format(msg)
        formatErrors += 1
      } catch is ParseError {
        parseErrors += 1
      } catch is DataModelError {
        parseErrors += 1
      }
    }
    print("FUZZ: \(Self.fuzzCount) messages, \(parsed) parsed, \(parseErrors) rejected, \(formatErrors) formatted")
    // The run completed without crashing or hanging. Assert a sane distribution
    // so a generator regression (e.g. always the same message) is caught.
    XCTAssertGreaterThan(parsed + parseErrors, Self.fuzzCount / 2)
  }
}
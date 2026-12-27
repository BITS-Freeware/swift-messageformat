// ConformanceHarness.swift — Tests/ConformanceTests
// The M0 conformance harness. It loads every vendored MessageFormat 2.0
// conformance case, runs each through the library's format entry point, and
// reports the pass count per file. At M0 the library has no implementation,
// so every case fails; the harness compares each result against
// `expected-failures.txt` (mirrored as `harness/expected-failures.json`):
//
//   - a case that fails AND is listed  -> expected failure, not a harness error
//   - a case that fails AND is NOT listed -> harness error (an unexpected failure)
//   - a case that passes AND IS listed -> harness error (the list only shrinks)
//   - a case that passes AND is NOT listed -> a real pass
//
// The harness prints "PASS <file> <passed>/<total>" per file and a TOTAL line,
// which is what STATUS.md records as the starting pass counts. It exits
// non-zero only on a harness error (an unlisted failure or a listed pass),
// never on a plain expected failure, so M0's check.sh is green while every
// case is still expected to fail.
//
// The harness is deliberately dependency-free: it reads the JSON case files
// with Foundation's JSONSerialization (available on Linux) and never touches
// the library's (nonexistent) formatting yet. M1 wires `formatMessage(src:)`
// in and the expected-failures list shrinks as milestones land.

import Foundation
@testable import MessageFormat

/// One conformance case, decoded from the vendored JSON.
struct ConformanceCase {
  let file: String
  let index: Int
  let src: String
  let locale: String?
  let exp: String?
  let expErrors: [[String: Any]]?
  let hasExpParts: Bool

  /// The input parameters (`params`): name -> value. The value is a string,
  /// number, or bool in the JSON; it is normalized to a string here (the
  /// resolver treats every input value as a string at M2).
  let params: [String: String]

  /// The bidi isolation strategy from `defaultTestProperties` or the case:
  /// "none" or "default". `nil` means the suite default applies.
  let bidiIsolation: String?

  /// The tags from `defaultTestProperties` or the case (e.g. `[":string"]`).
  let tags: [String]
}

/// The result of running one case through the library.
enum CaseOutcome {
  case passed
  case failed(String)
  case notImplemented
}

/// The harness: loads cases, runs them, compares against the expected list.
struct ConformanceHarness {
  let conformanceRoot: URL
  let expectedFailures: Set<String>

  /// The key for the expected-failures set: "<file> <index>".
  static func key(file: String, index: Int) -> String { "\(file) \(index)" }

  /// Loads the expected-failures JSON into a set of "<file> <index>" keys.
  static func loadExpectedFailures(from url: URL) throws -> Set<String> {
    let data = try Data(contentsOf: url)
    let arr = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] ?? []
    var set = Set<String>()
    for entry in arr {
      if let file = entry["file"] as? String, let index = entry["index"] as? Int {
        set.insert(key(file: file, index: index))
      }
    }
    return set
  }

  /// Discovers every conformance case file under `conformanceRoot`, in a
  /// stable order.
  func caseFiles() -> [URL] {
    let testsDir = conformanceRoot.appendingPathComponent("conformance/tests")
    var urls: [URL] = []
    let fm = FileManager.default
    if let en = fm.enumerator(at: testsDir, includingPropertiesForKeys: nil) {
      for case let url as URL in en where url.pathExtension == "json" {
        urls.append(url)
      }
    }
    return urls.sorted { $0.path < $1.path }
  }

  /// The file's name relative to `conformance/tests/`, e.g. "syntax.json" or
  /// "functions/number.json".
  func relativeName(for url: URL) -> String {
    let testsDir = conformanceRoot.appendingPathComponent("conformance/tests")
    let full = url.path
    let prefix = testsDir.path + "/"
    return full.hasPrefix(prefix) ? String(full.dropFirst(prefix.count)) : url.lastPathComponent
  }

  /// Loads and decodes one case file.
  func loadCases(file url: URL) throws -> [ConformanceCase] {
    let data = try Data(contentsOf: url)
    guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let tests = root["tests"] as? [[String: Any]]
    else {
      throw NSError(domain: "ConformanceHarness", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "no tests array in \(url.lastPathComponent)"])
    }
    let defaults = root["defaultTestProperties"] as? [String: Any]
    let defaultLocale = defaults?["locale"] as? String
    let defaultBidi = defaults?["bidiIsolation"] as? String
    let defaultTags = defaults?["tags"] as? [String] ?? []
    let rel = relativeName(for: url)
    var cases: [ConformanceCase] = []
    cases.reserveCapacity(tests.count)
    for (i, t) in tests.enumerated() {
      var params: [String: String] = [:]
      if let paramList = t["params"] as? [[String: Any]] {
        for p in paramList {
          if let name = p["name"] as? String, let value = p["value"] {
            if let s = value as? String {
              params[name] = s
            } else if let n = value as? NSNumber {
              // Format numbers without a trailing ".0" for integral values.
              let d = n.doubleValue
              if d == d.rounded(), abs(d) < 1e15 {
                params[name] = String(Int64(d))
              } else {
                params[name] = n.stringValue
              }
            } else if let b = value as? Bool {
              params[name] = b ? "true" : "false"
            }
          }
        }
      }
      cases.append(ConformanceCase(
        file: rel,
        index: i,
        src: t["src"] as? String ?? "",
        locale: (t["locale"] as? String) ?? defaultLocale,
        exp: t["exp"] as? String,
        expErrors: t["expErrors"] as? [[String: Any]],
        hasExpParts: t["expParts"] != nil,
        params: params,
        bidiIsolation: (t["bidiIsolation"] as? String) ?? defaultBidi,
        tags: (t["tags"] as? [String]) ?? defaultTags
      ))
    }
    return cases
  }

  /// Runs one case through the library. At M1 the parser is wired in: the
  /// syntax cases are checked at the parse level (a syntax-errors case passes
  /// when the parser rejects it, a syntax case passes when the parser accepts
  /// it). The formatted-output check (`exp`) lands at M2 with the formatter;
  /// the data-model-error, resolution, and function cases stay expected
  /// failures until their milestones.
  func run(_ c: ConformanceCase) -> CaseOutcome {
    switch c.file {
    case "syntax-errors.json":
      // These sources must be REJECTED by the parser.
      do {
        _ = try Parser.parse(c.src)
        if ProcessInfo.processInfo.environment["M1_DEBUG"] != nil {
          print("M1-DEBUG accepted (should reject): \(c.src.debugDescription)")
        }
        return .failed("expected a parse error but the parser accepted it")
      } catch {
        return .passed
      }
    case "syntax.json":
      // These sources must PARSE. The `exp` (formatted output) is verified at
      // M2; at M1 the parse-level check is what this milestone delivers.
      do {
        _ = try Parser.parse(c.src)
        return .passed
      } catch {
        return .failed("parse error: \(error)")
      }
    case "data-model-errors.json":
      // These sources must PARSE and then FAIL data-model validation with the
      // expected error type(s). A case with no expErrors (case 22) needs the
      // formatter (:string), which lands at M2, so it stays an expected
      // failure for now.
      do {
        let message = try Parser.parse(c.src)
        if let expErrors = c.expErrors, !expErrors.isEmpty {
          // The message must fail validation with one of the expected types.
          do {
            try DataModelValidator.validate(message)
            return .failed("expected a data-model error but validation passed")
          } catch let e as DataModelError {
            let expectedTypes = Set(expErrors.compactMap { $0["type"] as? String })
            if expectedTypes.contains(e.type) {
              return .passed
            }
            return .failed("data-model error type \(e.type), expected one of \(expectedTypes)")
          } catch {
            return .failed("unexpected error: \(error)")
          }
        }
        // No expected errors: the message must validate cleanly. (The `exp`
        // formatted output is verified at M2; at M1 the clean-validation check
        // is what this milestone delivers.)
        do {
          try DataModelValidator.validate(message)
          return .passed
        } catch {
          return .failed("unexpected data-model error: \(error)")
        }
      } catch {
        return .failed("parse error: \(error)")
      }
    case "functions/string.json", "fallback.json", "pattern-selection.json",
         "bidi.json", "u-options.json", "functions/number.json",
         "functions/integer.json", "functions/currency.json",
         "functions/percent.json", "functions/offset.json":
      // M2/M4 files: parse, validate, format, and compare the formatted string
      // and the emitted error types against the case's expectations.
      return runFormatCase(c)
    default:
      return .notImplemented
    }
  }

  /// Run one M2 format case: parse, validate, format, and compare.
  private func runFormatCase(_ c: ConformanceCase) -> CaseOutcome {
    let expectedErrorTypes = Set((c.expErrors ?? []).compactMap { $0["type"] as? String })
    let message: Message
    do {
      message = try Parser.parse(c.src)
    } catch {
      // A case that expects a syntax error passes when the parser rejects it.
      if expectedErrorTypes.contains("syntax-error") {
        return .passed
      }
      return .failed("parse error: \(error)")
    }
    // Data-model validation: a case with expErrors that are data-model types
    // must fail validation; otherwise validation must pass.
    let dataModelTypes: Set<String> = [
      "variant-key-mismatch", "missing-fallback-variant", "missing-selector-annotation",
      "duplicate-variant", "duplicate-declaration", "duplicate-option-name",
    ]
    let expectedDataModelTypes = Set(
      (c.expErrors ?? []).compactMap { $0["type"] as? String }.filter { dataModelTypes.contains($0) }
    )
    do {
      try DataModelValidator.validate(message)
      if !expectedDataModelTypes.isEmpty {
        return .failed("expected a data-model error \(expectedDataModelTypes) but validation passed")
      }
    } catch let e as DataModelError {
      if expectedDataModelTypes.contains(e.type) {
        return .passed
      }
      return .failed("data-model error \(e.type), expected \(expectedDataModelTypes)")
    } catch {
      return .failed("unexpected validation error: \(error)")
    }
    // Format. The test-only registry functions are opt-in (ROADMAP M7 gate
    // 6); the conformance harness turns them on.
    var formatter = Formatter(
      inputs: c.params,
      bidiStrategy: c.bidiIsolation ?? "default",
      testFunctions: true
    )
    let result = formatter.format(message)
    // Compare the formatted string.
    if let exp = c.exp, result.string != exp {
      return .failed("formatted \(result.string.debugDescription), expected \(exp.debugDescription)")
    }
    // Compare the error types.
    let actualErrorTypes = Set(result.errors.map { $0.type })
    if actualErrorTypes != expectedErrorTypes {
      return .failed(
        "error types \(actualErrorTypes.sorted()), expected \(expectedErrorTypes.sorted())")
    }
    return .passed
  }

  /// The outcome of comparing a run result against the expected-failures list.
  enum Comparison {
    case realPass
    case expectedFailure
    case harnessError(String)
  }

  func compare(_ c: ConformanceCase, outcome: CaseOutcome) -> Comparison {
    let key = Self.key(file: c.file, index: c.index)
    let listed = expectedFailures.contains(key)
    switch outcome {
    case .passed:
      return listed ? .harnessError("listed case \(key) passed (the list only shrinks)") : .realPass
    case .failed(let reason):
      return listed ? .expectedFailure : .harnessError("unlisted failure \(key): \(reason)")
    case .notImplemented:
      // Treat "not implemented" as a failure for comparison purposes.
      return listed ? .expectedFailure : .harnessError("unlisted failure \(key): not implemented")
    }
  }

  /// Runs the whole suite and prints the per-file pass counts. Returns the
  /// total passes, total cases, and any harness errors.
  func runAll() -> (passes: Int, total: Int, errors: [String]) {
    var passes = 0
    var total = 0
    var errors: [String] = []
    for url in caseFiles() {
      let rel = relativeName(for: url)
      var filePasses = 0
      var fileTotal = 0
      do {
        let cases = try loadCases(file: url)
        for c in cases {
          fileTotal += 1
          total += 1
          switch compare(c, outcome: run(c)) {
          case .realPass:
            filePasses += 1
            passes += 1
          case .expectedFailure:
            break
          case .harnessError(let e):
            errors.append(e)
          }
        }
      } catch {
        errors.append("could not load \(rel): \(error.localizedDescription)")
      }
      print("PASS \(rel) \(filePasses)/\(fileTotal)")
    }
    print("TOTAL \(passes)/\(total)")
    return (passes, total, errors)
  }
}
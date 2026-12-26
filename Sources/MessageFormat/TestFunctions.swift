// TestFunctions.swift — Sources/MessageFormat
// The three test-only registry functions the conformance suite defines
// (conformance/README.md): `:test:function`, `:test:select`, and
// `:test:format`. They are NOT part of the library's default registry; the
// conformance harness registers them. Their behavior is specified exactly by
// the README:
//
//   :test:function — valid as selector and formatter. Requires a Number
//     Operand. Options: `decimalPlaces` (0 or 1), `fails`
//     (never/select/format/always).
//   :test:select — same as :test:function but cannot be used for formatting
//     (a "not-formattable" error; the placeholder formats with a fallback).
//   :test:format — same as :test:function but cannot be used for selection
//     (the selector steps for a non-selectable value are followed).
//
// The resolved value carries the test function's `Input`, `DecimalPlaces`,
// `FailsFormat`, and `FailsSelect` state so that a later `:test:function`
// applied to it inherits them (README step 2.i).

/// The state a test-function resolved value carries.
struct TestFunctionState {
  /// The numerical input value.
  var input: Double
  /// 0 or 1 decimal places.
  var decimalPlaces: Int
  /// Whether formatting this value fails (emits bad-option).
  var failsFormat: Bool
  /// Whether selection on this value fails (emits bad-option).
  var failsSelect: Bool
  /// Which test function produced this value (for the "cannot be used as"
  /// rules): "function", "select", or "format".
  var kind: String
}

/// The test-function registry: resolves `:test:function`, `:test:select`, and
/// `:test:format` expressions.
enum TestFunctions {
  /// The names of the test functions.
  static let names: Set<String> = ["test:function", "test:select", "test:format"]

  /// Resolve a test-function expression. Returns the resolved value plus the
  /// state (so a later application inherits it), or `nil` with an error
  /// appended when resolution fails.
  ///
  /// - Parameters:
  ///   - name: the function name (`test:function`, `test:select`, `test:format`).
  ///   - operand: the resolved operand value, or `nil` for a bare function.
  ///   - options: the resolved options (after u: processing).
  ///   - errors: the error list to append to.
  static func resolve(
    name: String,
    operand: ResolvedValue?,
    options: [String: ResolvedValue],
    errors: inout [FormatError]
  ) -> ResolvedValue? {
    var state = TestFunctionState(input: 0, decimalPlaces: 0, failsFormat: false, failsSelect: false, kind: kindOf(name))

    // 1. Determine Input / DecimalPlaces / FailsFormat / FailsSelect.
    if let operand {
      if let inherited = operand.testState {
        // The operand is itself a test-function value: inherit its state.
        state = inherited
      } else if let numeric = numberOperand(operand) {
        state.input = numeric
      } else {
        errors.append(FormatError(type: "bad-operand", reason: ":\\(name) operand is not a number"))
        return nil
      }
    }

    // 2. The `decimalPlaces` option.
    if let dp = options["decimalPlaces"] {
      if let n = Int(dp.string), n == 0 || n == 1 {
        state.decimalPlaces = n
      } else if let d = Double(dp.string), d == 0 || d == 1 {
        state.decimalPlaces = Int(d)
      } else {
        errors.append(FormatError(type: "bad-option", reason: "decimalPlaces value \\(dp.string) is not 0 or 1"))
        return nil
      }
    }

    // 3. The `fails` option.
    if let fails = options["fails"] {
      switch fails.string {
      case "never":
        break
      case "always":
        state.failsFormat = true
        state.failsSelect = true
      case "format":
        state.failsFormat = true
      case "select":
        state.failsSelect = true
      default:
        errors.append(FormatError(type: "bad-option", reason: "fails value \\(fails.string) is not never/select/format/always"))
      }
    }

    // Build the resolved value. The test functions produce a known LTR
    // directionality (like the number functions) so the Default Bidi Strategy
    // leaves them unwrapped (the conformance's pattern-selection cases expect a
    // bare "1", not an isolated one).
    let stringValue = formatTestNumber(state.input, decimalPlaces: state.decimalPlaces)
    var result = ResolvedValue(string: stringValue, directionality: .ltr)
    result.testState = state
    // Selection support: :test:format cannot be used for selection, and a
    // value whose `fails=select` is set does not support selection either (the
    // conformance's pattern-selection cases 12 and 20 expect a bad-selector
    // error for a `fails=select` selector).
    if name != "test:format" && !state.failsSelect {
      result.supportsSelection = true
      let input = state.input
      let dp = state.decimalPlaces
      result.matcher = { key in
        if input == 1 && dp == 1 {
          return key == "1.0" || key == "1"
        }
        if input == 1 && dp == 0 {
          return key == "1"
        }
        return false
      }
      result.comparator = { key1, _ in
        return key1 == "1.0"
      }
    }
    return result
  }

  /// Format a test-function number per the README: an optional `-`, the
  /// truncated absolute integer part, and optionally `.digit`.
  static func formatTestNumber(_ input: Double, decimalPlaces: Int) -> String {
    var out = ""
    if input < 0 {
      out += "-"
    }
    let abs = Swift.abs(input)
    let intPart = Int(abs)  // truncation (floor for positives)
    out += String(intPart)
    if decimalPlaces == 1 {
      out += "."
      let digit = Int((abs - Double(intPart)) * 10)
      out += String(digit)
    }
    return out
  }

  /// The kind of a test-function name.
  static func kindOf(_ name: String) -> String {
    switch name {
    case "test:function": return "function"
    case "test:select": return "select"
    case "test:format": return "format"
    default: return "function"
    }
  }

  /// Whether `operand` is a numerical value or a string matching the
  /// number-literal production, and its numerical value if so.
  static func numberOperand(_ operand: ResolvedValue) -> Double? {
    // The operand's string is the number (literals and variables resolve to
    // their string representation).
    Double(operand.string)
  }
}

extension ResolvedValue {
  /// The test-function state carried by a resolved value, or `nil` when the
  /// value was not produced by a test function.
  var testState: TestFunctionState? {
    get { storage[ObjectIdentifier(TestStateKey.self)] as? TestFunctionState }
    set {
      if let newValue {
        storage[ObjectIdentifier(TestStateKey.self)] = newValue
      } else {
        storage[ObjectIdentifier(TestStateKey.self)] = nil
      }
    }
  }
}

/// The storage key for the test-function state. `ResolvedValue` carries an
/// opaque storage dictionary so the test functions can attach state without
/// changing the public type.
struct TestStateKey: StorageKey {
  typealias Value = TestFunctionState
}

/// A storage key: a type whose instance identifies a slot in a
/// `ResolvedValue`'s opaque storage.
protocol StorageKey {
  associatedtype Value
}
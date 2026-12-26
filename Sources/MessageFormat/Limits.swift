// Limits.swift — Sources/MessageFormat
// M5: the input limits the library enforces, each with a conformance-style
// test. The limits guard the parser and formatter against pathological input
// (a message that is too long, nested too deeply, or carries too many options)
// so a malformed or adversarial message cannot exhaust memory or stack.
//
// The limits are deliberately generous — they exist to bound the work, not to
// reject legitimate messages. Each limit throws a ParseError (parse-time
// limits) or is checked by the formatter (format-time limits), and each has a
// test that the limit is enforced and that a message just under the limit is
// accepted.

/// The input limits the library enforces.
public enum Limits {
  /// The maximum number of characters in a message source. A message longer
  /// than this is rejected as too long.
  public static let maxMessageLength = 1_000_000

  /// The maximum nesting depth of quoted patterns, matchers, and expressions.
  /// A message nested deeper than this is rejected as too deeply nested.
  public static let maxNestingDepth = 200

  /// The maximum number of options on a single function or markup. More options
  /// than this is rejected as too many options.
  public static let maxOptionCount = 100

  /// The maximum number of declarations in a message.
  public static let maxDeclarationCount = 10_000

  /// The maximum number of variants in a matcher.
  public static let maxVariantCount = 10_000

  /// The error thrown when a limit is exceeded.
  public static func limitError(_ reason: String) -> ParseError {
    ParseError(offset: 0, reason: "limit exceeded: \(reason)")
  }
}
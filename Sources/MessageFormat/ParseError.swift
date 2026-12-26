// ParseError.swift — Sources/MessageFormat
// The error the parser reports when a message does not conform to the ABNF.
// At M1 the parser reports a single syntax error with the source offset; M2
// adds the resolution errors (unresolved-variable, bad-operand, …) the
// conformance suite expects alongside formatting results.

/// A message that does not parse. The parser reports the first syntax error
/// it finds, with its offset into the source, so a caller can point at it.
public struct ParseError: Error, Equatable, CustomStringConvertible {
  /// The byte offset into the source where the error was detected.
  public let offset: Int

  /// A short description of what the parser expected or rejected.
  public let reason: String

  public init(offset: Int, reason: String) {
    self.offset = offset
    self.reason = reason
  }

  public var description: String {
    "syntax error at offset \(offset): \(reason)"
  }
}
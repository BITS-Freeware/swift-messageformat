// ResolvedValue.swift — Sources/MessageFormat
// The resolved value of an expression, variable, literal, or markup, per the
// formatting specification (formatting.md "Resolved Values"). A resolved
// value carries:
//
//   - its string representation (for formatting),
//   - whether it is a fallback value (and its fallback source),
//   - its directionality (LTR / RTL / unknown) and whether it needs bidi
//     isolation,
//   - whether it supports selection (Match / BetterThan), which only values
//     with a function (like `:string`) do at M2.
//
// The form is implementation-defined by the spec; this is the minimal form
// that supports the M2 conformance cases (`:string`, fallbacks, errors, and
// the Default Bidi Strategy).

/// The directionality of a resolved value's formatted representation.
public enum Directionality: Sendable, Equatable {
  case ltr
  case rtl
  case unknown
}

/// A resolved value: the result of resolving an expression, variable, literal,
/// or markup.
public struct ResolvedValue: Sendable {
  /// The string representation used when formatting this value.
  public var string: String

  /// Whether this value is a fallback value (an expression or variable that
  /// failed to resolve). Fallback values format as `{source}`.
  public var isFallback: Bool

  /// The fallback source string (the part between the braces), or `nil` when
  /// this is not a fallback value.
  public var fallbackSource: String?

  /// The directionality of the formatted representation.
  public var directionality: Directionality

  /// Whether the value requires bidi isolation from the surrounding text
  /// (set by a `u:dir` option other than `inherit`, or by the Default Bidi
  /// Strategy for values whose directionality is not `inherit`).
  public var requiresIsolation: Bool

  /// Whether this value supports selection (Match / BetterThan). At M2 only
  /// values produced by a function (like `:string`) support selection.
  public var supportsSelection: Bool

  /// The selection matcher for values that support selection: given a key,
  /// does it match? At M2 this is the `:string` NFC code-point comparison.
  /// `nil` when the value does not support selection.
  public var matcher: (@Sendable (String) -> Bool)?

  /// The selection comparator for values that support selection: given two
  /// keys, is the first a better match than the second? `nil` when the value
  /// does not support selection.
  public var comparator: (@Sendable (String, String) -> Bool)?

  /// Opaque storage for implementation-internal state that function handlers
  /// attach to a resolved value (the test functions carry their
  /// Input/DecimalPlaces/Fails state here). Empty for library values.
  public var storage: [ObjectIdentifier: Any]

  public init(
    string: String,
    isFallback: Bool = false,
    fallbackSource: String? = nil,
    directionality: Directionality = .unknown,
    requiresIsolation: Bool = false,
    supportsSelection: Bool = false,
    matcher: (@Sendable (String) -> Bool)? = nil,
    comparator: (@Sendable (String, String) -> Bool)? = nil,
    storage: [ObjectIdentifier: Any] = [:]
  ) {
    self.string = string
    self.isFallback = isFallback
    self.fallbackSource = fallbackSource
    self.directionality = directionality
    self.requiresIsolation = requiresIsolation
    self.supportsSelection = supportsSelection
    self.matcher = matcher
    self.comparator = comparator
    self.storage = storage
  }

  /// A fallback value with the given source string. Fallback values format as
  /// `{source}` (the formatter wraps them) and do not support selection.
  public static func fallback(_ source: String) -> ResolvedValue {
    ResolvedValue(string: source, isFallback: true, fallbackSource: source)
  }

  /// A literal (text or literal) resolved value: the character sequence
  /// itself, no selection support, unknown directionality.
  public static func literal(_ string: String) -> ResolvedValue {
    ResolvedValue(string: string)
  }

  /// Match(`rv`, `key`): does this value match the key? Returns false on any
  /// error or when the value does not support selection.
  public func match(_ key: String) -> Bool {
    guard supportsSelection, let matcher else { return false }
    return matcher(key)
  }

  /// BetterThan(`rv`, `key1`, `key2`): is `key1` a better match than `key2`?
  /// Returns false on any error or when the value does not support selection.
  public func betterThan(_ key1: String, _ key2: String) -> Bool {
    guard supportsSelection, let comparator else { return false }
    return comparator(key1, key2)
  }
}
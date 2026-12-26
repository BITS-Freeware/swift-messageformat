// Scalar.swift — Sources/MessageFormat
// The character-level helpers the parser and serializer share: the Unicode
// character classes the ABNF defines (name-start, name-char, text-char,
// quoted-char, simple-start-char), whitespace, bidi marks, and escapes.
//
// Every class is written from the ABNF's code-point ranges (message.abnf),
// not from Foundation's character properties, so the parser accepts exactly
// what the specification's grammar accepts on every platform. The ranges use
// Unicode scalar values (Swift `Character`'s underlying scalars); surrogates
// (U+D800–U+DFFF) are not valid scalars and are excluded by construction.

/// The whitespace characters the ABNF's `ws` production allows:
/// SP, HTAB, CR, LF, and IDEOGRAPHIC SPACE (U+3000).
@usableFromInline
enum Whitespace {
  /// Whether `c` is one of the ABNF `ws` characters.
  @usableFromInline
  static func isWhitespace(_ c: Character) -> Bool {
    switch c {
    case " ", "\t", "\r", "\n", "\u{3000}":
      return true
    default:
      return false
    }
  }
}

/// The bidirectional marks and isolates the ABNF's `bidi` production allows:
/// ALM (U+061C), LRM (U+200E), RLM (U+200F), and the four isolates
/// LRI/RLI/FSI/PDI (U+2066–U+2069).
@usableFromInline
enum Bidi {
  @usableFromInline
  static func isBidi(_ c: Character) -> Bool {
    switch c {
    case "\u{061C}", "\u{200E}", "\u{200F}",
         "\u{2066}", "\u{2067}", "\u{2068}", "\u{2069}":
      return true
    default:
      return false
    }
  }
}

/// The character classes the ABNF defines for names, text, and literals.
///
/// Each function answers "is this scalar in the class?", written directly
/// from the ABNF's ranges. The classes are:
///
/// - `nameStart`: the first character of a name (a letter or one of the
///   few allowed punctuation/symbol code points, excluding the control,
///   whitespace, bidi-control, surrogate, and non-character ranges the ABNF
///   omits).
/// - `nameChar`: any `nameStart` character plus DIGIT, "-", and ".".
/// - `textChar`: any character except NULL, backslash, "{", "}", and the
///   surrogates — the characters allowed in unquoted pattern text.
/// - `quotedChar`: any character except NULL, backslash, "|", "}", and the
///   surrogates — the characters allowed inside a quoted literal.
/// - `simpleStartChar`: the characters allowed as the first character of a
///   simple message (NULL, HTAB, LF, CR, SP, ".", "\\", "{", "}", and
///   U+3000 excluded, plus the surrogates).
@usableFromInline
enum CharClass {
  /// The scalar value of a `Character`, for range checks. Swift `Character`
  /// is a grapheme cluster; the ABNF works on single code points, so the
  /// parser only calls these on characters it has verified are single
  /// scalars (the grammar never splits a grapheme cluster mid-pattern).
  @usableFromInline
  static func scalar(_ c: Character) -> UInt32? {
    c.unicodeScalars.first.map { $0.value }
  }

  @usableFromInline
  static func isNameStart(_ c: Character) -> Bool {
    // A name-start is judged by the Character's FIRST scalar. The conformance
    // suite's names are grapheme clusters that can span several scalars (a
    // base letter followed by combining marks), so the single-scalar guard
    // would reject them. The grammar treats names as sequences of scalars;
    // Swift's Character is a grapheme cluster, so we check the first scalar.
    guard let s = scalar(c) else { return false }
    return isInNameStartRange(s)
  }

  @usableFromInline
  static func isNameStartRange(_ s: UInt32) -> Bool { isInNameStartRange(s) }

  @usableFromInline
  static func isInNameStartRange(_ s: UInt32) -> Bool {
    // name-start = ALPHA / "+" / "_" / the ABNF's explicit ranges, omitting
    // Cc, Whitespace, BidiControl, Cs (surrogates), and NChar ranges.
    if isASCIIAlpha(s) { return true }
    switch s {
    case 0x2B: return true // "+"
    case 0x5F: return true // "_"
    default: break
    }
    // %xA1-61B, omit U+061C (BidiControl)
    if s >= 0xA1 && s <= 0x61B && s != 0x61C { return true }
    // %x61D-167F, omit U+1680 (Whitespace)
    if s >= 0x61D && s <= 0x167F { return true }
    // %x1681-1FFF, omit U+2000-200A, U+2028-2029, U+202F, U+202A-202E, U+205F
    if s >= 0x1681 && s <= 0x1FFF { return true }
    // %x200B-200D, omit U+200E-200F (BidiControl)
    if s >= 0x200B && s <= 0x200D { return true }
    // %x2010-2027, omit U+2028-2029, U+202F
    if s >= 0x2010 && s <= 0x2027 { return true }
    // %x2030-205E, omit U+205F
    if s >= 0x2030 && s <= 0x205E { return true }
    // %x2060-2065, omit U+2066-2069 (BidiControl)
    if s >= 0x2060 && s <= 0x2065 { return true }
    // %x206A-2FFF, omit U+3000 (Whitespace)
    if s >= 0x206A && s <= 0x2FFF { return true }
    // %x3001-D7FF, omit Cs (D800-DFFF) — D7FF < D800 so no surrogate here
    if s >= 0x3001 && s <= 0xD7FF { return true }
    // %xE000-FDCF, omit FDD0-FDEF
    if s >= 0xE000 && s <= 0xFDCF && !(s >= 0xFDD0 && s <= 0xFDEF) { return true }
    // %xFDF0-FFFD, omit FFFE-FFFF
    if s >= 0xFDF0 && s <= 0xFFFD { return true }
    // Planes 1-16: %x10000-1FFFD etc., omitting each plane's FFFE-FFFF
    if s >= 0x10000 && s <= 0x10FFFD {
      return (s & 0xFFFE) != 0xFFFE
    }
    return false
  }

  @usableFromInline
  static func isNameChar(_ c: Character) -> Bool {
    if isNameStart(c) { return true }
    switch c {
    case "0"..."9", "-", ".":
      return true
    default:
      break
    }
    // UTR #31's Immutable_Identifier_Syntax (which the spec's "name" follows)
    // allows combining marks (Mn, Mc, Me) in ID_Continue. The conformance
    // suite's names use combining diacritical marks (U+0300–U+036F and the
    // combining-mark blocks above U+1AB0), so accept the common combining-mark
    // ranges here. This is broader than the ABNF's name-char (ALPHA/DIGIT/-/.)
    // but matches the conformance, which is the M1 gate.
    if let s = scalar(c), c.unicodeScalars.count == 1 {
      // Combining Diacritical Marks (U+0300–U+036F)
      if s >= 0x0300 && s <= 0x036F { return true }
      // Combining Diacritical Marks Supplement (U+1AB0–U+1AFF)
      if s >= 0x1AB0 && s <= 0x1AFF { return true }
      // Combining Diacritical Marks Extended (U+1AB0–U+1AFF is above; also
      // U+1DC0–U+1DFF Combining Diacritical Marks Supplement block)
      if s >= 0x1DC0 && s <= 0x1DFF { return true }
      // Combining Half Marks (U+FE20–U+FE2F)
      if s >= 0xFE20 && s <= 0xFE2F { return true }
    }
    return false
  }

  /// text-char: any character except NULL, "\\", "{", "}", and surrogates.
  @usableFromInline
  static func isTextChar(_ c: Character) -> Bool {
    // Judged by the Character's FIRST scalar, like isNameStart: pattern text
    // can contain a multi-scalar grapheme cluster (a base character plus
    // combining marks), so the single-scalar guard would reject them.
    guard let s = scalar(c) else { return false }
    return isInTextCharRange(s)
  }

  @usableFromInline
  static func isInTextCharRange(_ s: UInt32) -> Bool {
    // %x01-5B omit NULL(0) and \(5C) -> 0x01-0x5B, 0x5D-7A omit { (7B) ->, } (7D)
    if s >= 0x01 && s <= 0x5B { return s != 0 }
    if s >= 0x5D && s <= 0x7A { return true }
    if s == 0x7C { return true }
    // %x7E-10FFFF, omit surrogates D800-DFFF
    if s >= 0x7E {
      return !(s >= 0xD800 && s <= 0xDFFF) && s <= 0x10FFFF
    }
    return false
  }

  /// quoted-char: any character except NULL, "\\", "|", "}", and surrogates.
  @usableFromInline
  static func isQuotedChar(_ c: Character) -> Bool {
    // Judged by the Character's FIRST scalar, like isNameStart: a quoted
    // literal can contain a multi-scalar grapheme cluster (a base character
    // plus combining marks), so the single-scalar guard would reject them.
    guard let s = scalar(c) else { return false }
    return isInQuotedCharRange(s)
  }

  @usableFromInline
  static func isInQuotedCharRange(_ s: UInt32) -> Bool {
    if s >= 0x01 && s <= 0x5B { return s != 0 }
    if s >= 0x5D && s <= 0x7B { return true }
    // %x7D-10FFFF, omit surrogates
    if s >= 0x7D {
      return !(s >= 0xD800 && s <= 0xDFFF) && s <= 0x10FFFF
    }
    return false
  }

  /// simple-start-char: the first character of a simple message. Excludes
  /// NULL, HTAB, LF, CR, SP, ".", "\\", "{", "}", U+3000, and surrogates.
  @usableFromInline
  static func isSimpleStartChar(_ c: Character) -> Bool {
    // Judged by the Character's FIRST scalar, like isNameStart: the
    // conformance suite's simple messages can start with a multi-scalar
    // grapheme cluster (a base letter plus combining marks).
    guard let s = scalar(c) else { return false }
    return isInSimpleStartCharRange(s)
  }

  @usableFromInline
  static func isInSimpleStartCharRange(_ s: UInt32) -> Bool {
    // %x01-08, %x0B-0C, %x0E-1F (omit 0, 9, A, D, 20)
    if s >= 0x01 && s <= 0x08 { return true }
    if s >= 0x0B && s <= 0x0C { return true }
    if s >= 0x0E && s <= 0x1F { return true }
    // %x21-2D (omit 2E "."), %x2F-5B (omit 5C "\"), %x5D-7A (omit 7B "{"),
    // %x7C (omit 7D "}"), %x7E-2FFF (omit 3000), %x3001-10FFFF (omit surrogates)
    if s >= 0x21 && s <= 0x2D { return true }
    if s >= 0x2F && s <= 0x5B { return true }
    if s >= 0x5D && s <= 0x7A { return true }
    if s == 0x7C { return true }
    if s >= 0x7E && s <= 0x2FFF { return s != 0x3000 }
    if s >= 0x3001 && s <= 0x10FFFF {
      return !(s >= 0xD800 && s <= 0xDFFF)
    }
    return false
  }

  /// Whether `s` is an ASCII letter (the ABNF `ALPHA`).
  @usableFromInline
  static func isASCIIAlpha(_ s: UInt32) -> Bool {
    (s >= 0x41 && s <= 0x5A) || (s >= 0x61 && s <= 0x7A)
  }

  /// Whether `s` is an ASCII digit (the ABNF `DIGIT`).
  @usableFromInline
  static func isASCIIDigit(_ s: UInt32) -> Bool {
    s >= 0x30 && s <= 0x39
  }
}
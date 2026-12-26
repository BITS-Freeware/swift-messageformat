# Changelog

All notable changes to swift-messageformat are documented here. The format
follows [Keep a Changelog](https://keepachangelog.com/), and the project adheres
to [Semantic Versioning](https://semver.org/).

## [0.1.0] - 2026-12-26

The first release: a dependency-free Unicode MessageFormat 2.0 implementation
for Swift (macOS, iOS, and Linux), passing the full MessageFormat working group
conformance suite (441/441 cases).

### Added

- **Parser** (`Parser`): a recursive-descent parser for the whole MessageFormat
  2.0 ABNF — simple and complex messages, expressions (literal, variable,
  function with options and attributes), markup (open, close, standalone),
  declarations (`.input`, `.local`), and matchers (`.match` with selectors and
  variants with fallback). Enforces input limits (message length, nesting depth,
  option/declaration/variant counts).
- **Data model** (`Message`, `Pattern`, `Expression`, `Markup`, `Declaration`,
  `Variant`): the working group's data-model schema as Swift types.
- **Serializer** (`Serializer`): serializes a `Message` back to message text;
  serializing then parsing gives an equal model.
- **Formatter** (`Formatter`, `FormatResult`): resolves and formats a message to
  a string, with the Default Bidi Strategy (isolation controls around
  placeholders) and a "none" override.
- **Functions**: `:string`, `:number`, `:integer`, `:currency`, `:percent`, and
  `:offset`, with their options and error reporting (bad-operand, bad-option,
  bad-selector, unknown-function, unresolved-variable).
- **Plural rules** (`PluralRules`): the CLDR plural-rule evaluator for every CLDR
  locale, with locale fallback through the parent and likely-subtags tables.
- **Data-model validation** (`DataModelValidator`): the structural data-model
  rules (duplicate declarations, variant-key mismatch, missing fallback,
  duplicate variant, missing selector annotation, duplicate option names).
- **Conformance harness**: the vendored MessageFormat 2.0 conformance suite
  (441 cases) and CLDR 49.1 data, with `SOURCE.md`, the table generator, and a
  harness that prints the pass count per file.
- **Fuzz and benchmark**: a deterministic 100,000-message fuzz (`docs/FUZZ.md`)
  and a release-mode benchmark with the sub-linearity check (`docs/PERF.md`).

### Notes

- No dependencies outside the Swift standard library and Foundation. Never
  Foundation's NumberFormatter, Locale data, or ICU.
- The conformance suite passes 441/441; the expected-failures list is empty.
# Changelog

All notable changes to swift-messageformat are documented here. The format
follows [Keep a Changelog](https://keepachangelog.com/), and the project adheres
to [Semantic Versioning](https://semver.org/).

## [0.2.3] - 2026-12-27

Reads the pattern characters the way LDML Part 3 defines them. The library now
matches ICU on every fixture case (15456 across twenty locales); the differences
list is empty.

### Added

- **One LDML Part 3 pattern reader** (`NumberPattern.swift`): decimal, percent,
  and currency patterns are read once — the positive and negative subpatterns
  (split on `;`), the prefix and suffix around the digits, and the special
  characters `-`, `+`, `%`, `‰`, and `¤` replaced by the locale's symbols.
  Quoted text (`'…'`, with `''` for an apostrophe) is kept literal; every other
  literal is kept. The currency and percent formatters use it. 9 unit tests
  cover each special character, a quote, a prefix sign, and a negative
  subpattern.
- **Eight more fixture locales** (`scripts/make-number-fixtures.py`): tr, eu,
  blo, nb, nl, fa, he, and de-CH — the pattern shapes the oracle must cover.
  5888 cases added (15456 total).

### Fixed

- **The ar currency negative-sign bidi control** (the one remaining 0.2.2
  difference) was a library bug, not a data difference: the library copied the
  `-` in ar's negative subpattern as it is instead of replacing it with the
  locale's minus sign. LDML Part 3 "Special Pattern Characters" replaces `-`
  with the locale's minus sign (ar's `minusSign` is `\u200e-`). The pattern
  reader fixes it; the library matches ICU exactly.
- **Percent grouping**: the percent formatter groups with the percent pattern's
  own sizes (blo's `%\xa0#,#0` groups every 2 digits), and the grouping
  threshold is the primary group size, not a fixed 3.
- **groupingSizes** reads only the positive subpattern and the integer digit
  run, ignoring prefix/suffix literals and the negative subpattern's commas.

### Notes

- `differences.txt` is empty: the library matches ICU on all 15456 fixture
  cases. `docs/DIFFERENCES.md` records the resolution of every former category
  with its source.
- No dependencies outside the Swift standard library and Foundation. Never
  Foundation's NumberFormatter, Locale data, or ICU.
- The conformance suite passes 441/441; the expected-failures list is empty.

## [0.2.2] - 2026-12-27

Follows the CLDR data where 0.2.1 followed ICU's output instead. The ICU
fixture differences drop from 2,485 cases to 90, and every remaining difference
is one the vendored data really supports.

### Changed

- **Currency patterns per LDML Part 3** (M9 step 2): the currency formatter
  formats the absolute value and lets the pattern place the sign. A negative
  subpattern (a `;`-separated second section) is used for negative values with
  every literal kept — including bidi controls (ar's U+200F) and the minus
  sign; with no negative subpattern the locale's minus sign goes in front of
  the positive pattern. The suffix keeps only the pattern's true literals.
- **Half-even rounding by default** (M9 step 3): the default rounding mode is
  half-even (banker's rounding), as LDML Part 3 defines and ICU uses: 0.5 is 0,
  1.5 is 2, 0.999 with 2 digits is 1.00.
- **Percent pattern digits** (M9 step 3): the percent formatter applies the
  percent pattern's fraction-digit counts when the case sets no explicit
  fraction-digit option (en's `#,##0%` means zero fraction digits, so 0.999 is
  100%).
- **Fixture oracle** (M9 step 1): `scripts/make-number-fixtures.py` passes
  every option to ICU, `signDisplay` included (always via the locale's
  plus-sign prefix; exceptZero via a zero-value special case). 780 fixture
  cases changed.
- **Locale resolution** (M9 step 1): `resolveBaseTag` checks the tag's own
  number data before walking the parent chain, so en-IN keeps its lakh/crore
  grouping instead of falling back to en-001.
- `docs/DIFFERENCES.md` is rewritten: one remaining difference section (the ar
  currency negative-sign bidi control), each quoting the vendored data or the
  specification it follows; the resolved categories are listed with their
  sources. `differences.txt` is 90 lines (under the 100-line target).

### Notes

- No dependencies outside the Swift standard library and Foundation. Never
  Foundation's NumberFormatter, Locale data, or ICU.
- The conformance suite passes 441/441; the expected-failures list is empty.

## [0.2.1] - 2026-12-27

Closes the gaps a review of 0.2.0 found: the tests that matter most now run
against what the library ships, the ICU fixture test can actually fail, and the
currency spacing follows the CLDR data.

### Changed

- **One data path** (M8 gate 1): `PluralRules.cldrDataURL` and the whole
  file-reading path are removed. The library reads only the generated
  string-literal tables; the plural and fallback caches are static lets
  initialized once and never mutated, so they are safe without a lock. The
  conformance suite, the README examples, and the plural tests no longer point
  the loader at a test copy of the data — they check what the library ships.
  Verified with ten green Linux CI runs in a row.
- **Currency spacing** (M8 gate 3): the CLDR `currencySpacing` rules
  (`beforeCurrency` / `afterCurrency`) are generated and applied. The symbol /
  number spacing now follows the data: `$ € £ ¥` are Unicode symbols (no
  space), `BHD` is an alphabetic alias (space inserted) — matching ICU.

### Fixed

- **Half-up rounding** (M8 gate 3): `0.999` with 2 fraction digits formats as
  `1.00`, not `0.99` (the library truncated before).
- **Double spacing** (M8 gate 3): a currency pattern that already carries a
  separator (de's `#,##0.00 ¤`) no longer gets a second one inserted.

### Added

- **Differences list** (M8 gate 2): every ICU difference is listed in
  `Tests/Conformance/number-fixtures/differences.txt`, one line per case with
  the `docs/DIFFERENCES.md` section that explains it. `NumberFixtureTests`
  fails on any mismatch the list doesn't name and on any listed case that now
  matches (the list only shrinks). 6925 cases match; 2485 are listed
  differences.
- `docs/DIFFERENCES.md` is rewritten: each category is backed by the vendored
  CLDR data with its path, and the currency-spacing category is marked resolved.

### Notes

- No dependencies outside the Swift standard library and Foundation. Never
  Foundation's NumberFormatter, Locale data, or ICU.
- The conformance suite passes 441/441; the expected-failures list is empty.

## [0.2.0] - 2026-12-26

Closes the gaps a review of 0.1.0 found: the library now works outside its own
tests, formats numbers per locale, and carries its CLDR data as generated
string literals instead of reading files at run time.

### Added

- **Generated tables** (`Sources/MessageFormat/Generated/`): `scripts/gen-tables.py`
  turns the vendored CLDR 49.1 data (`data/cldr/`: cldr-core supplemental tables
  and cldr-numbers-full for all 657 locales) into Swift string literals decoded
  at first use. The library reads no file at run time. `scripts/check.sh`
  regenerates them and fails on any drift.
- **Locale resolution** (`Locale`, `LocaleResolver`): a BCP 47 tag is resolved
  through the likely-subtags and parent-locale tables (falling back to `root`),
  with the `-u-nu-` keyword, the locale's default numbering system, and its
  digits. `:number`, `:integer`, `:percent`, `:currency`, and `:offset` format
  with that locale's symbols, patterns, primary and secondary grouping,
  minimum grouping digits, currency digits, and currency display.
- **Plural samples for every locale**: `testCLDRSamplesPass` walks every locale
  in the pinned `plurals.json` and `ordinals.json` through the public API and
  the generated tables (225 cardinal locales, 109 ordinal locales), asserting
  the locale counts match each file.
- **ICU-made number fixtures**: `scripts/make-number-fixtures.py` (local only,
  PyICU) writes the expected `:number`, `:integer`, `:percent`, and `:currency`
  output for the locales the roadmap names; `NumberFixtureTests` checks every
  case. `docs/DIFFERENCES.md` records where ICU and the CLDR data disagree (the
  data wins).
- **ABNF case generator**: `scripts/gen-abnf-cases.py` walks the grammar to
  write 5000 valid and 5000 invalid messages; `AbnfCaseTests` requires the
  parser to accept exactly the valid ones and reject every invalid one.
- **Opt-in test functions**: `:test:function`, `:test:select`, and
  `:test:format` resolve only when the caller turns them on
  (`Formatter(testFunctions:)`); a default formatter treats them as unknown
  functions.

### Changed

- `:percent` appends the locale's percent sign (with the locale's spacing).
- `:currency` applies the locale's currency pattern (symbol placement and
  spacing) and the locale's currency symbol.
- `Formatter` takes a `locale` parameter (default `"en"`, the conformance
  default) and a `testFunctions` parameter (default false).

### Notes

- No dependencies outside the Swift standard library and Foundation. Never
  Foundation's NumberFormatter, Locale data, or ICU.
- The conformance suite passes 441/441; the expected-failures list is empty.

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
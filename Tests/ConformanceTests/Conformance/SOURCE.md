# Conformance and data sources

Everything under this directory is vendored from upstream. Nothing here is
edited by this repository; the only change allowed is updating a file from
the same upstream source, and the commit says so.

## The MessageFormat 2.0 conformance tests

Source: the Unicode MessageFormat working group's test suite, taken from the
CLDR `release-49-1` tag, which is the copy that matches the pinned CLDR
version (see below). The working-group copy and the CLDR copy are identical
except `tests/functions/string.json`, where CLDR `release-49-1` is newer (9
cases including the NFC-normalization cases; the working-group copy has 10
older cases). The CLDR copy is the one vendored, because the pinned CLDR
version is the reference for this library.

- Upstream repository: https://github.com/unicode-org/message-format-wg
  (test suite at `test/`, last changed 2026-08-31, commit `5c4ddb2`).
- Vendored from: https://github.com/unicode-org/cldr tree `release-49-1`
  (tag published 2026-12-23), path `common/testData/messageFormat/`.
- License: Unicode License v3 (the test README records that the cases were
  originally from the `messageformat` project by Eemeli Aro and are "here
  relicensed by their original author ... under the Unicode License").
  The license text is in `cldr-data/LICENSE` and applies to the test data
  as well. Vendoring is allowed by that license with the license noted.
- Files: `conformance/tests/*.json`, `conformance/tests/functions/*.json`,
  `conformance/schemas/v0/tests.schema.json`, `conformance/README.md`.

The suite has 441 cases in 13 files:

| File | Cases |
| --- | --- |
| `tests/syntax.json` | 114 |
| `tests/syntax-errors.json` | 133 |
| `tests/bidi.json` | 27 |
| `tests/data-model-errors.json` | 23 |
| `tests/fallback.json` | 8 |
| `tests/pattern-selection.json` | 22 |
| `tests/u-options.json` | 10 |
| `tests/functions/currency.json` | 12 |
| `tests/functions/integer.json` | 13 |
| `tests/functions/number.json` | 41 |
| `tests/functions/offset.json` | 16 |
| `tests/functions/percent.json` | 13 |
| `tests/functions/string.json` | 9 |

Case shape (from `conformance/schemas/v0/tests.schema.json`): each case has
`src` (the message), optional `locale`, `params` (external variables),
`bidiIsolation` (`default` or `none`), `tags`, and one or more of `exp`
(expected formatted string), `expParts` (expected parts), `expErrors`
(expected errors; absent or empty means "must format without errors").
`defaultTestProperties` supplies per-file defaults.

The suite uses three test-only registry functions defined in
`conformance/README.md` — `:test:function`, `:test:select`, `:test:format` —
with a `decimalPlaces` option (0 or 1) and a `fails` option
(`never`/`select`/`format`/`always`). The harness must register them with
exactly the behavior that README describes; they are not part of the
library's default registry.

Error types the suite expects: `syntax-error`, `variant-key-mismatch`,
`missing-fallback-variant`, `missing-selector-annotation`,
`duplicate-declaration`, `duplicate-option-name`, `duplicate-variant`,
`unresolved-variable`, `unknown-function`, `bad-operand`, `bad-option`,
`bad-selector`. (`conformance/spec/errors.md` is the normative list.)

## The specification text

Source: the Unicode MessageFormat working group's `spec/` directory at
commit `f7de92a0593b2700e57bddc28233f17ea0876549` (2026-12-07). This is the
editor's copy; the ROADMAP pins the specification to the LDML release that
matches the pinned CLDR version, and CLDR `release-49-1` carries the
MessageFormat 2.0 text (LDML Part 9, Unicode Technical Standard #35).

- Upstream: https://github.com/unicode-org/message-format-wg `spec/`.
- License: the spec text is protected by Unicode copyright
  (see `cldr-data/LICENSE`); it is vendored here as a reference for writing
  the implementation and the tests, cited by section, not reproduced in
  this library's source. `docs/SPEC.md` names the pinned version and
  summarizes the rules in this repository's own words.
- Files: `conformance/spec/message.abnf` (the ABNF oracle, used verbatim by
  the ABNF generator), `conformance/spec/errors.md`, and
  `conformance/spec/full/` (the full spec text: `intro.md`, `syntax.md`,
  `formatting.md`, `u-namespace.md`, `appendices.md`,
  `functions/number.md`, `functions/string.md`, `data-model/message.json`).

The ABNF (`conformance/spec/message.abnf`) is the parser oracle: a
committed generator writes valid and invalid messages from it and the
parser must accept exactly the valid ones.

## CLDR data

Source: the `cldr-core` and `cldr-numbers-full` npm packages, version
`49.1.0`, which carry CLDR `release-49-1` data (Unicode 16.0.0). These are
the `cldr-json` packages the ROADMAP names.

- Upstream: https://github.com/unicode-org/cldr tree `release-49-1`
  (published 2026-12-23); npm packages `cldr-core@49.1.0` and
  `cldr-numbers-full@49.1.0`.
- License: Unicode License v3 (`cldr-data/LICENSE`, `cldr-data/LICENSE.numbers`).
  Vendoring is allowed with the license noted.
- Files:
  - `cldr-data/supplemental/plurals.json` — cardinal plural rules and the
    `@integer`/`@decimal` sample numbers, for all 225 locales with rules.
  - `cldr-data/supplemental/ordinals.json` — ordinal plural rules and
    samples, for 109 locales.
  - `cldr-data/supplemental/likelySubtags.json` — 7868 likely-subtag maps.
  - `cldr-data/supplemental/parentLocales.json` — the parent-locale table.
  - `cldr-data/supplemental/numberingSystems.json` — numbering-system data.
  - `cldr-data/supplemental/currencyData.json` — currency fraction digits
    and region-to-currency maps.
  - `cldr-data/main/<locale>.numbers.json` and
    `cldr-data/main/<locale>.currencies.json` — number symbols, grouping,
    decimal/percent/currency patterns, and currency data for the committed
    locales: `en`, `de`, `fr`, `ar`, `hi`, `ja`, `pl`, `ru`, `sw`, `zh`.

The table generator (`scripts/generate-tables.swift`) reads these files and
writes Swift string-literal tables; `scripts/check.sh` regenerates them and
fails on any difference, so the committed tables always match this data.

## ICU-made number fixtures (run locally only)

For the committed locales, expected `:number`, `:percent`, and `:currency`
outputs are produced with ICU at the matching CLDR version (Unicode 16.0.0 /
CLDR 49) by a committed script run locally only (PyICU or the `icu`
command-line tool). The ICU version used is recorded in `SOURCE.md` at the
time the fixtures are generated and in `docs/DIFFERENCES.md` for any case
where ICU's output and the CLDR data disagree (the data wins, and the case
is recorded). These fixtures live under `Tests/Conformance/number-fixtures/`
once generated; they are not part of M0.

## Out-of-scope cases

The date and time functions (`:datetime`, `:date`, `:time`) come after
0.1.0. Their conformance cases (`tests/functions/date.json`,
`tests/functions/datetime.json`, `tests/functions/time.json`) are NOT
vendored; they are listed in `Tests/Conformance/out-of-scope.txt` with that
reason, one per line, so they are never skipped silently.
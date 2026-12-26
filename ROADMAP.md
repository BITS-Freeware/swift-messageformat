# Roadmap

Goal: `swift-messageformat` 0.1.0 is a dependency-free Swift library (5.10+, macOS 13+, iOS 16+, and Linux) that parses, formats, and selects messages exactly as Unicode MessageFormat 2.0 (Unicode Technical Standard #35, Part 9, "Message Format") defines them, with the plural rules and number formats of every CLDR locale, and identical results on every platform.

Fixed choices:
- Swift Package Manager only, with one library product, `MessageFormat`, and an MIT license.
- No dependencies outside the Swift standard library and Foundation, and never Foundation's `NumberFormatter`, `Locale` data, or ICU through Foundation: they follow each platform's own CLDR version and differ on Linux.
- The specification is the MessageFormat 2.0 text in the LDML release that matches the pinned CLDR version, which is the latest CLDR release when M0 starts. Pin it in one place and name it in `docs/SPEC.md`. Unicode's documents are under Unicode's Terms of Use, so write the rules in your own words and cite them by section. Unicode data and test files are under the Unicode License v3, which allows vendoring them with the license noted.
- CLDR data (`plurals.json`, `ordinals.json`, number symbols, decimal, percent, and currency patterns, currency data, and the parent-locale and likely-subtags tables, from the `cldr-json` packages of the pinned release) is turned into tables by a generator script. The tables are string literals decoded at first use, never large typed array or dictionary literals, so the compiler doesn't run out of memory. `scripts/check.sh` regenerates them and fails on any difference.
- 0.1.0 covers the syntax, the data model, the default function set's `:string` and every numeric function the pinned specification lists (`:number`, `:integer`, `:currency`, and the others it names, such as `:percent` or `:math`/`:offset` where that version has them), with every option it gives them, selection, bidi isolation, errors, and fallbacks. The date and time functions come after 0.1.0. Their conformance cases go in `Tests/Conformance/out-of-scope.txt` with that reason, one per line, never skipped silently.
- Formatting returns a string, or a list of parts with their source spans and directions, and always the list of errors, as the specification says, without throwing.
- `scripts/check.sh` runs exactly what CI runs (`ubuntu-latest` and `macos-latest`, free on public repositories). It runs `swift test` through `scripts/run-bounded.py`.

Oracles:
- **The MessageFormat 2.0 conformance tests.** The JSON test files published for the pinned version: the working group's `test/` directory (https://github.com/unicode-org/message-format-wg) or CLDR's `common/testData/messageFormat`. Check each one's license before vendoring, take the copy with a clearly permissive one, and record the source, the commit or release, and the license in `Tests/Conformance/SOURCE.md` and a decision. Every in-scope case must pass: the formatted string or parts, and the exact errors.
- **CLDR's plural samples.** Every `@integer` and `@decimal` sample in the pinned `plurals.json` and `ordinals.json` must select its own category, for every locale.
- **CLDR number formatting.** For a committed set of locales (at least `en`, `de`, `fr`, `ar`, `hi`, `ja`, `pl`, `ru`, `sw`, and `zh`, chosen for their symbols, grouping, and numbering systems), a committed script writes expected `:number`, `:percent`, and `:currency` outputs with ICU at the matching CLDR version (for example through PyICU), run locally only. Record the ICU version in `SOURCE.md`. Where ICU's output and the CLDR data disagree, follow the data and record the case in `docs/DIFFERENCES.md`.
- **The ABNF.** The specification's `message.abnf` as a test oracle: a committed generator writes valid and invalid messages from it, and the parser must accept exactly the valid ones.
- **Fuzzing.** 100,000 seeded random messages never crash or hang, and parsing then serializing the data model gives an equal model; record the run in `docs/FUZZ.md`.

Cases expected to fail for now are listed in `Tests/Conformance/expected-failures.txt`, one file, case, and reason per line, and are never skipped silently. The harness fails on any failing case the list doesn't name, and on any listed case that passes, so the list only ever shrinks.

## M0: Skeleton, data, and CI
Package `MessageFormat`, `scripts/check.sh`, `.github/workflows/ci.yml` (actions pinned to SHAs, `contents: read`), the vendored tests and CLDR data with `SOURCE.md`, the table generator, and a harness that prints the pass count per file. Every case fails at first, so list them all.
Done when: `scripts/check.sh` passes locally and on CI, and `STATUS.md` records the starting pass counts.

## M1: Syntax and the data model
A parser for the whole ABNF, with every syntax and data-model error the specification names, and the data model as Swift types, with a serializer back to message text.
Done when: every syntax and data-model case passes, the ABNF tests pass, and serializing then parsing gives an equal model.

## M2: Resolution and `:string`
Variables, declarations (`.input` and `.local`), literals, the function registry with `:string`, markup, attributes, `u:` options, fallback values, and error reporting, with bidi isolation of placeholders (`u:dir` and the default strategy).
Done when: every core and `:string` case passes.

## M3: Plural rules and selection
Plural and ordinal rules for every CLDR locale, evaluated from the rule syntax, with locale fallback through the parent and likely-subtags tables. `.match`, key matching, variant sorting, and the selection algorithm as the specification gives it.
Done when: every plural sample passes for every locale, and every selection case passes.

## M4: Numbers
Every numeric function the pinned specification lists, with every option (`minimumFractionDigits`, `signDisplay`, `useGrouping`, `notation` as the specification allows, `currencyDisplay`, and the rest), number symbols, grouping sizes, numbering systems, and exact decimal arithmetic on the input (no `Double` rounding errors).
Done when: every in-scope number case passes, the ICU-made number fixtures pass for every committed locale, and `expected-failures.txt` is empty.

## M5: Limits, fuzzing, and performance
Limits on message length, nesting, and option count, each with a test. Run and record the 100,000-message fuzz. A benchmark parses and formats 1 million messages, records release-mode throughput in `docs/PERF.md`, and runs in quick mode in `scripts/check.sh`.
Done when: the fuzz run is recorded with zero crashes and hangs, each limit has a test, and time grows no more than 2.2 times when the input doubles.

## M6: Documentation and 0.1.0
README API guide with examples verified against the real API by a test, `CHANGELOG.md`, and tag `v0.1.0`.
Done when: the tag is pushed on a commit whose CI is green on both platforms, and `expected-failures.txt` is still empty. Then list "Move to BITS-Freeware" under Needs the Maintainer.

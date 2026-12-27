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

## M7: Close the gaps, 0.2.0
A review of 0.1.0 found that the library only works inside its own tests and only formats numbers the en-US way. Six gates are open:
1. **Tables in the library (Fixed choices).** There is no generator script. `PluralRules.swift` reads `plurals.json` and `ordinals.json` at run time from the test target, so the library on its own has no plural rules, and the CLDR number data exists only for ten locales under `Tests/`. Vendor the pinned `cldr-json` packages the Fixed choices name (`cldr-core` for plurals, ordinals, currency data, parent locales, likely subtags, and numbering systems, and `cldr-numbers-full` for every locale's symbols and patterns) under `data/cldr/` with the license, write `scripts/gen-tables.py` (run locally; it needs only the standard library) to turn them into `Sources/MessageFormat/Generated/*.swift` as string literals decoded at first use, and have `scripts/check.sh` regenerate them into a scratch folder and fail on any difference. The library reads no file at run time, and `Tests/` keeps only test data. Keep each generated file under the line limit by splitting it.
2. **Locales.** Parse the `locale` the caller gives as a BCP 47 tag, resolve it with the likely-subtags and parent-locale tables (falling back to `root`), and use the `-u-nu-` keyword, the locale's default numbering system, and its digits. Format `:number`, `:integer`, `:percent`, and `:currency` (and the other numeric functions 0.1.0 has) with that locale's symbols, decimal, percent, and currency patterns, primary and secondary grouping, minimum grouping digits, currency digits and rounding, and each currency display option the specification gives. Selection uses the same locale resolution.
3. **Plural samples for every locale (M3).** `testCLDRSamplesPass` must walk every locale in the pinned `plurals.json` and `ordinals.json`, through the library's public API and its generated tables, and assert that the number of locales checked equals the number in each file.
4. **ICU-made number fixtures (M4).** Write `scripts/make-number-fixtures.py` (local only, PyICU at the ICU version whose CLDR matches the pin; record both in `SOURCE.md`). For `en`, `de`, `fr`, `ar`, `hi`, `ja`, `pl`, `ru`, `sw`, and `zh`, plus `ar-u-nu-arab`, `hi-u-nu-deva`, and `en-IN`, it writes the expected output of `:number`, `:integer`, `:percent`, and `:currency` for a fixed list of values (zero, negatives, fractions, large numbers that need grouping, values that round) with each option combination it can express. Commit the JSON; a test checks every case. Where ICU and the CLDR data disagree, follow the data and record the case in `docs/DIFFERENCES.md`.
5. **ABNF (M1).** Vendor the pinned `message.abnf` and write `scripts/gen-abnf-cases.py`, a seeded generator that walks the grammar to write at least 5,000 valid messages and, by single edits that the grammar rejects (checked by the script against the grammar, not against this parser), at least 5,000 invalid ones. Commit the cases; a test requires the parser to accept exactly the valid ones and to reject every invalid one with a syntax error.
6. **Test functions.** `:test:function`, `:test:select`, and `:test:format` resolve in every formatter today, though their file says only the harness registers them. Make them available only when the caller turns them on (an option the conformance harness sets), and test that a default formatter treats them as unknown functions.
Done when: all six hold, every conformance case still passes, `expected-failures.txt` is still empty, CI is green on both platforms, `CHANGELOG.md` has a 0.2.0 entry, and tag `v0.2.0` is pushed on a green commit. Then list "Move to BITS-Freeware" under Needs the Maintainer again.

## M8: Close the 0.2.0 gaps, 0.2.1
A review of 0.2.0 found that the tests that matter most don't run against what the library ships:
1. **One data path.** `PluralRules.cldrDataURL` is a public, `nonisolated(unsafe)` static that switches the library to reading JSON files. The conformance suite, the README examples, and most plural tests set it, so they check the test copy of the data, not the generated tables, and several test classes change it while others run. That shared mutable state is the likely cause of the Linux heap corruption that `8458459` covered with a lock. Remove the override and the file-reading code, so the library has one data path (the generated tables), make every test use it, and keep the caches safe without a lock where a `let` initialized once will do. Then run the whole suite on Linux CI ten times in a row (a temporary workflow job is fine; remove it after) to show the crash is gone, and record the runs in `STATUS.md`.
2. **ICU fixtures that can fail.** `NumberFixtureTests` counts mismatches with ICU and passes whatever the count, so M7's "a test checks every case" doesn't hold. List every case where the library and ICU disagree in `Tests/Conformance/number-fixtures/differences.txt`, one case per line with the section of `docs/DIFFERENCES.md` that explains it, and make the test fail on any mismatch the list doesn't name and on any listed case that matches. The list only shrinks.
3. **Currency spacing.** `docs/DIFFERENCES.md` says the library follows the CLDR data where ICU puts a space between a currency symbol and the number, but that space comes from CLDR's own `currencySpacing` data (`beforeCurrency` and `afterCurrency`, with `currencyMatch`, `surroundingMatch`, and `insertBetween`), which the generator doesn't read. Generate it and apply it, and check every other section of `docs/DIFFERENCES.md` the same way: a difference stays only when the vendored CLDR data really says what the library does, quoted with its path in the data.
4. **A clean tag.** `v0.2.0` sits on a commit whose next commit was red on Linux. Tag `v0.2.1` only on a green commit that includes the fixes above.
Done when: all four hold, every conformance case still passes, `expected-failures.txt` is still empty, CI is green on both platforms, `CHANGELOG.md` has a 0.2.1 entry, and tag `v0.2.1` is pushed on a green commit. Then list "Move to BITS-Freeware" under Needs the Maintainer again.

## M9: Follow the CLDR data, 0.2.2
M8 made the ICU fixture test strict, but `differences.txt` lists 2,485 of the 9,568 cases, and `docs/DIFFERENCES.md` explains them with claims the vendored data doesn't support:
- **Currency negative sign (838 cases).** It says CLDR puts the sign "with the number", so en formats `$-1.00`. LDML Part 3 says that when a pattern has no negative subpattern, the negative form is the positive one with the locale's minus sign put in front, so en is `-$1.00`, as ICU gives.
- **Currency bidi controls (480 cases).** It says `data/cldr/main/ar/numbers.json` has no control characters in the currency pattern. That pattern is `\u200f#,##0.00\u00a0¤;\u200f-#,##0.00\u00a0¤`: it starts with U+200F, which the library drops.
- **Rounding (335 + 86 + 62 cases).** It says CLDR doesn't pin a rounding mode, so the library rounds half up. LDML Part 3 makes half-even the default rounding mode.
- **Sign display (684 cases).** `scripts/make-number-fixtures.py` skips `signDisplay` when it calls ICU, so these "differences" compare the library with ICU output made without the option. That's a fault in the oracle, not a difference.

Steps, one commit each with `scripts/check.sh` green:
1. Fix the fixture script so ICU gets every option the case names (`signDisplay` through the number skeleton's sign settings, and any other option it drops), regenerate, and say in the commit how many cases each fix changed.
2. Apply the patterns as LDML Part 3 defines them: the negative subpattern when there is one, the minus sign in front of the positive pattern when there isn't, and every literal character in the pattern, including bidi controls, kept as it is.
3. Round half-even by default, as LDML Part 3 says, and add the `roundingMode` option only if the pinned MessageFormat specification names it.
4. Rewrite `docs/DIFFERENCES.md` so that each section quotes the vendored data (path and key) or the specification (part and section) that the library follows and ICU doesn't. Remove every section that can't, fix the library for those cases, and shrink `differences.txt` to match.
Done when: every remaining line in `differences.txt` falls under a section that quotes its source, the list is under 100 lines, every conformance case still passes, CI is green on both platforms, `CHANGELOG.md` has a 0.2.2 entry, and tag `v0.2.2` is pushed on a green commit. Then list "Move to BITS-Freeware" under Needs the Maintainer again.

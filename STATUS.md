# Status

- **Current milestone:** M7 (Close the gaps, 0.2.0), added after a review of 0.1.0. Working directly on `main`.
- **Last done:** M7 gate 2 (`bf7ece6`): locale resolution and per-locale number formatting. `Locale.swift` resolves a BCP 47 tag through likely subtags and parent locales (root fallback), honours `-u-nu-` numbering systems, and reads each locale's symbols, patterns, grouping sizes, currency fractions, and digits from the generated tables. `Formatter` takes a `locale` parameter (default "en") and formats `:number`, `:integer`, `:percent`, `:currency`, and `:offset` with that locale's data; `:percent` appends the locale's percent sign and carries a numeric payload. `NumberFormatting.format` maps ASCII digits to the numbering system's digits. `gen-tables.py` keeps symbols whole and adds numberingDigits/currencyFractions. 18 LocaleTests prove resolution, grouping, digits, and currency fractions. Conformance 441/441, check.sh green.
- **Next step:** M7 gate 3 (Plural samples for every locale): `testCLDRSamplesPass` must walk every locale in the pinned plurals.json and ordinals.json through the public API and the generated tables, asserting the locale count equals each file's.
- **Blocked on:** nothing.

## Needs the Maintainer

- **Move to BITS-Freeware** (after M7 and `v0.2.0`).

## Log

- 2026-12-26: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-26: M0 skeleton — package, check.sh, CI, vendored conformance suite (441 cases) and CLDR 49.1 data with SOURCE.md + decision 0001, spec text + ABNF, docs/SPEC.md, conformance harness with expected-failures list (0/441 starting pass counts). check.sh green locally.
- 2026-12-26: M0 merged into main (81ee7a9, PR #2).
- 2026-12-26: M1 — parser, data model, serializer, 27 parser tests; harness wired to the parser; syntax + syntax-errors cases all pass; expected-failures 441 → 194; check.sh green.
- 2026-12-26: M2 — formatter, resolved values, :string, test-function registry; M3 — CLDR plural-rule evaluator (3681 cardinal samples) + locale fallback; M4 — :number/:integer/:currency/:percent/:offset + numeric selection; full conformance 441/441, expected-failures empty.
- 2026-12-26: M5 — input limits (each tested), 100,000-message fuzz (zero crashes, docs/FUZZ.md), release-mode benchmark (docs/PERF.md); M6 — README API guide + verified examples, CHANGELOG, tag v0.1.0 on a CI-green commit. All milestones M0–M6 complete.
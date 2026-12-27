# Status

- **Current milestone:** M8 (Close the 0.2.0 gaps, 0.2.1). Working directly on `main`.
- **Last done:** M8 gate 1 (`a121d9b`): one data path — `PluralRules.cldrDataURL` and the file-reading path are gone; the library reads only the generated tables, and the caches are static lets set once (safe without a lock). The temporary ten-run Linux stability job (run 52058618277) passed **ten green runs in a row** (runs 1–10, all "check.sh: all green"); the job is removed. M8 gate 3 (in progress): CLDR `currencySpacing` is generated and applied — the symbol/number spacing now follows the data (`$ € £ ¥` are symbols, no space; `BHD` is an alias, space inserted), matching ICU.
- **Next step:** M8 gate 2: list every ICU difference in `number-fixtures/differences.txt` and make `NumberFixtureTests` fail on any unlisted mismatch.
- **Blocked on:** nothing.

## Needs the Maintainer

- **Move to BITS-Freeware** (after M8 and `v0.2.1`).

## Log

- 2026-12-26: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-26: M0 skeleton — package, check.sh, CI, vendored conformance suite (441 cases) and CLDR 49.1 data with SOURCE.md + decision 0001, spec text + ABNF, docs/SPEC.md, conformance harness with expected-failures list (0/441 starting pass counts). check.sh green locally.
- 2026-12-26: M0 merged into main (81ee7a9, PR #2).
- 2026-12-26: M1 — parser, data model, serializer, 27 parser tests; harness wired to the parser; syntax + syntax-errors cases all pass; expected-failures 441 → 194; check.sh green.
- 2026-12-26: M2 — formatter, resolved values, :string, test-function registry; M3 — CLDR plural-rule evaluator (3681 cardinal samples) + locale fallback; M4 — :number/:integer/:currency/:percent/:offset + numeric selection; full conformance 441/441, expected-failures empty.
- 2026-12-26: M5 — input limits (each tested), 100,000-message fuzz (zero crashes, docs/FUZZ.md), release-mode benchmark (docs/PERF.md); M6 — README API guide + verified examples, CHANGELOG, tag v0.1.0 on a CI-green commit. All milestones M0–M6 complete.
# Status

- **Current milestone:** M9 (Follow the CLDR data, 0.2.2), added after a review of 0.2.1. Working directly on `main`.
- **Last done:** all four M8 gates. Gate 1 (`a121d9b`): one data path — `PluralRules.cldrDataURL` and the file-reading path are gone; the caches are static lets set once; verified with ten green Linux CI runs in a row (run 52058618277). Gates 2 and 3 (`797f1c9`, `0a3efdb`): every ICU difference is listed in `Tests/Conformance/number-fixtures/differences.txt` (2485 cases) and `NumberFixtureTests` fails on any unlisted mismatch or stale entry; CLDR `currencySpacing` is generated and applied; two real bugs fixed (half-up rounding, double spacing). CHANGELOG 0.2.1 entry added. Conformance 441/441, expected-failures empty, check.sh green.
- **Next step:** M9 step 1: pass every option, `signDisplay` included, to ICU in `scripts/make-number-fixtures.py` and regenerate.
- **Blocked on:** nothing.

## Needs the Maintainer

- **Move to BITS-Freeware** (after M9 and `v0.2.2`).

## Log

- 2026-12-26: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-26: M0 skeleton — package, check.sh, CI, vendored conformance suite (441 cases) and CLDR 49.1 data with SOURCE.md + decision 0001, spec text + ABNF, docs/SPEC.md, conformance harness with expected-failures list (0/441 starting pass counts). check.sh green locally.
- 2026-12-26: M0 merged into main (81ee7a9, PR #2).
- 2026-12-26: M1 — parser, data model, serializer, 27 parser tests; harness wired to the parser; syntax + syntax-errors cases all pass; expected-failures 441 → 194; check.sh green.
- 2026-12-26: M2 — formatter, resolved values, :string, test-function registry; M3 — CLDR plural-rule evaluator (3681 cardinal samples) + locale fallback; M4 — :number/:integer/:currency/:percent/:offset + numeric selection; full conformance 441/441, expected-failures empty.
- 2026-12-26: M5 — input limits (each tested), 100,000-message fuzz (zero crashes, docs/FUZZ.md), release-mode benchmark (docs/PERF.md); M6 — README API guide + verified examples, CHANGELOG, tag v0.1.0 on a CI-green commit. All milestones M0–M6 complete.
# Status

- **Current milestone:** M8 (Close the 0.2.0 gaps, 0.2.1) — all four gates done. Awaiting the green CI run to tag `v0.2.1`.
- **Last done:** M8 gate 1 (`a121d9b`): one data path — `PluralRules.cldrDataURL` and the file-reading path are gone; the caches are static lets set once. The temporary ten-run Linux stability job (run 52058618277) passed **ten green runs in a row**; the job is removed. M8 gates 2 and 3 (`797f1c9`): every ICU difference is listed in `Tests/Conformance/number-fixtures/differences.txt` (2485 cases) and `NumberFixtureTests` fails on any unlisted mismatch or stale entry; CLDR `currencySpacing` is generated and applied; two real bugs fixed (half-up rounding, double spacing). CHANGELOG 0.2.1 entry added. Conformance 441/441, check.sh green.
- **Next step:** confirm CI green on `797f1c9`, then tag `v0.2.1` on that green commit.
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
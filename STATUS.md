# Status

- **Current milestone:** M10 (Read the pattern characters, 0.2.3) — all three steps done. Awaiting the green CI run to tag `v0.2.3`.
- **Last done:** M10 steps 1–3 (`70b992a`, `dfd18ce`, `5c93096`): one LDML Part 3 pattern reader (`NumberPattern.swift`) for decimal, percent, and currency patterns (9 unit tests); eight more fixture locales (tr, eu, blo, nb, nl, fa, he, de-CH — 5888 cases added, 15456 total); the ar currency negative-sign bidi control fixed (it was a library bug — the `-` in a pattern is the locale's minus sign); percent grouping uses the percent pattern's sizes. The library matches ICU on all 15456 fixture cases; differences.txt is empty. CHANGELOG 0.2.3 entry added. Conformance 441/441, expected-failures empty, check.sh green.
- **Next step:** confirm CI green, then tag `v0.2.3` on that green commit.
- **Blocked on:** nothing.

## Needs the Maintainer

- **Move to BITS-Freeware** (after M10 and `v0.2.3`).

## Log

- 2026-12-26: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-26: M0 skeleton — package, check.sh, CI, vendored conformance suite (441 cases) and CLDR 49.1 data with SOURCE.md + decision 0001, spec text + ABNF, docs/SPEC.md, conformance harness with expected-failures list (0/441 starting pass counts). check.sh green locally.
- 2026-12-26: M0 merged into main (81ee7a9, PR #2).
- 2026-12-26: M1 — parser, data model, serializer, 27 parser tests; harness wired to the parser; syntax + syntax-errors cases all pass; expected-failures 441 → 194; check.sh green.
- 2026-12-26: M2 — formatter, resolved values, :string, test-function registry; M3 — CLDR plural-rule evaluator (3681 cardinal samples) + locale fallback; M4 — :number/:integer/:currency/:percent/:offset + numeric selection; full conformance 441/441, expected-failures empty.
- 2026-12-26: M5 — input limits (each tested), 100,000-message fuzz (zero crashes, docs/FUZZ.md), release-mode benchmark (docs/PERF.md); M6 — README API guide + verified examples, CHANGELOG, tag v0.1.0 on a CI-green commit. All milestones M0–M6 complete.
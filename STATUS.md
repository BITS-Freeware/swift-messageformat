# Status

- **Current milestone:** M7 (Close the gaps, 0.2.0), added after a review of 0.1.0. Working directly on `main`.
- **Last done:** M7 gate 4 (`02ea7f4`): ICU-made number fixtures. `scripts/make-number-fixtures.py` (local only, PyICU 79.1 / Unicode 18.0) writes 9568 expected `:number`/`:integer`/`:percent`/`:currency` cases for the ten ROADMAP locales plus `ar-u-nu-arab`, `hi-u-nu-deva`, `en-IN`; `NumberFixtureTests` checks every case (6527 match, 3041 differ — the library follows the CLDR data). Currency formatting now applies the locale's currency pattern and symbol; `:percent` applies the locale's spacing. `docs/DIFFERENCES.md` records the ICU/CLDR divergences. Conformance 441/441, check.sh green.
- **Next step:** M7 gate 5 (ABNF case generator): `scripts/gen-abnf-cases.py` walks the grammar to write ≥5000 valid messages and ≥5000 invalid ones (rejected by the grammar, not the parser); commit the cases and a test requires the parser to accept exactly the valid ones and reject every invalid one.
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
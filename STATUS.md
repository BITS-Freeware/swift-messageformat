# Status

- **Current milestone:** M7 (Close the gaps, 0.2.0), added after a review of 0.1.0. Working directly on `main`.
- **Last done:** M6 on `main` (`c7a2b5b`, tag `v0.1.0`): the README is an API guide (install, usage, data model, functions, input limits, fuzzing/benchmarking, development); `ReadmeExamplesTests` reproduces and asserts every README example against the real API; the `.input` serializer emits the full variable-expression (fixing the round-trip for `.input` with a function); `CHANGELOG.md` records 0.1.0. The `v0.1.0` tag is pushed on a commit whose CI is green on both platforms (run 52027097118, both jobs success), and `expected-failures.txt` is empty. **All six milestones (M0–M6) are complete.**
- **Next step:** M7 step 1: vendor the pinned `cldr-json` packages under `data/cldr/` and write `scripts/gen-tables.py`.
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
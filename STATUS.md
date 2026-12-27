# Status

- **Current milestone:** M7 (Close the gaps, 0.2.0) — **complete**. `v0.2.0` is tagged on `12d2feb`, a commit whose CI is green on both platforms.
- **Last done:** all six M7 gates. Gate 6 (`974035e`): the test functions are opt-in (`Formatter(testFunctions:)`, default false); a default formatter treats `:test:function`/`:test:select`/`:test:format` as unknown functions; the conformance harness turns them on. 4 TestFunctionOptInTests prove both paths. CHANGELOG 0.2.0 entry added (`12d2feb`). Conformance 441/441, expected-failures empty, check.sh green.
- **Next step:** none in the roadmap. The only open item is the maintainer action below.
- **Blocked on:** nothing.

## Needs the Maintainer

- **Move to BITS-Freeware** (the M7 done-when's last item). Requires the organization's settings; the bot's token reaches only this repository.

## Log

- 2026-12-26: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-26: M0 skeleton — package, check.sh, CI, vendored conformance suite (441 cases) and CLDR 49.1 data with SOURCE.md + decision 0001, spec text + ABNF, docs/SPEC.md, conformance harness with expected-failures list (0/441 starting pass counts). check.sh green locally.
- 2026-12-26: M0 merged into main (81ee7a9, PR #2).
- 2026-12-26: M1 — parser, data model, serializer, 27 parser tests; harness wired to the parser; syntax + syntax-errors cases all pass; expected-failures 441 → 194; check.sh green.
- 2026-12-26: M2 — formatter, resolved values, :string, test-function registry; M3 — CLDR plural-rule evaluator (3681 cardinal samples) + locale fallback; M4 — :number/:integer/:currency/:percent/:offset + numeric selection; full conformance 441/441, expected-failures empty.
- 2026-12-26: M5 — input limits (each tested), 100,000-message fuzz (zero crashes, docs/FUZZ.md), release-mode benchmark (docs/PERF.md); M6 — README API guide + verified examples, CHANGELOG, tag v0.1.0 on a CI-green commit. All milestones M0–M6 complete.
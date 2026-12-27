# Status

- **Current milestone:** M10 (Read the pattern characters, 0.2.3). M9 (Follow the CLDR data, 0.2.2) is complete: `v0.2.2` is tagged on `35b30b2`, a commit whose CI is green on both platforms.
- **Last done:** all four M9 steps. Step 1 (`8a9e848`): the fixture oracle passes every option to ICU (780 cases changed); locale resolution checks the tag's own data first (en-IN keeps lakh/crore grouping). Step 2 (`30a966b`): currency patterns applied per LDML Part 3 (negative subpattern, minus sign in front otherwise, every literal kept). Step 3 (`b8d1858`): half-even rounding by default; the percent pattern's fraction digits apply. Step 4 (`1aa4b12`): docs/DIFFERENCES.md rewritten with sourced sections; differences.txt is 90 lines (under 100). CHANGELOG 0.2.2 entry added. Conformance 441/441, expected-failures empty, check.sh green.
- **Next step:** M10 step 1, one pattern reader for decimal, percent, and currency patterns (ROADMAP M10).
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
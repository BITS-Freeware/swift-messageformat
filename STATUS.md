# Status

- **Current milestone:** M5 (Limits, fuzzing, and performance) — COMPLETE: the input limits, the 100,000-message fuzz run, and the release-mode benchmark are landed; `scripts/check.sh` green. Working directly on `main` (per the maintainer's instruction: no branches, no PRs).
- **Last done:** M5 on `main` (`00e02ac`): `Limits` (message length, nesting depth, option/declaration/variant counts) enforced by the parser with a test each; `FuzzTests` (100,000 mutated messages, zero crashes — `docs/FUZZ.md`); `BenchmarkTests` (release-mode, ~4–6 µs/message, doubling ratios under 1.6x — `docs/PERF.md`); the plural/fallback caches keyed by the CLDR data directory. M1–M5 are complete; the conformance suite is 441/441.
- **Next step:** M6 (Documentation and 0.1.0): the README API guide with examples verified against the real API by a test, `CHANGELOG.md`, and the `v0.1.0` tag; then list "Move to BITS-Freeware" under Needs the Maintainer.
- **Blocked on:** nothing.

## Needs the Maintainer

- **CI visibility is blocked by the token.** The GitHub token in
  `~/.hermes/profiles/geist5/gh-token` is a fine-grained PAT that lacks
  Actions read access (the runs list returns 0 and the workflow file is
  invisible to the token on `main`), so the bot cannot watch CI runs. The
  token also lacks pull-request write access, but per the maintainer's
  instruction (2026-12-26) the bot now commits directly to `main` and never
  opens PRs, so only the Actions read grant is needed: grant the token
  `Actions: read` so CI runs can be watched. Meanwhile `scripts/check.sh`
  (the same thing CI runs) is the local gate and is green.

## Log

- 2026-12-26: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-26: M0 skeleton — package, check.sh, CI, vendored conformance suite (441 cases) and CLDR 49.1 data with SOURCE.md + decision 0001, spec text + ABNF, docs/SPEC.md, conformance harness with expected-failures list (0/441 starting pass counts). check.sh green locally.
- 2026-12-26: M0 merged into main (81ee7a9, PR #2).
- 2026-12-26: M1 — parser, data model, serializer, 27 parser tests; harness wired to the parser; syntax + syntax-errors cases all pass; expected-failures 441 → 194; check.sh green.
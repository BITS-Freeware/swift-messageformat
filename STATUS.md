# Status

- **Current milestone:** M4 (Numbers) — all six number functions landed with numeric-payload inheritance; 437/441 conformance cases pass; `scripts/check.sh` green. Working directly on `main` (per the maintainer's instruction: no branches, no PRs).
- **Last done:** M4 on `main` (`0ef1fd7`, `91f0253`, `84d49bf`, `deb4ec0`): the `:number`, `:integer`, `:currency`, `:percent`, `:offset` functions with their options and errors; `ResolvedValue` carries a `NumberPayload` (literal, options, sign display, currency) so `:offset`/`:currency` over a number-function value inherit it; `:number` on a fallback operand emits bad-operand; test functions are LTR (not bidi-isolated). M3's CLDR plural-rule evaluator (all 3681 cardinal samples) underpins plural/ordinal selection. Harness: **437/441**; expected-failures list: 4.
- **Next step:** the last 4 conformance cases are the select=literal-as-selector-operand rule (integer 11, number 38 — using a `select=exact` value as another number function's operand emits bad-option + bad-selector) and the pattern-selection `:test:select` edges; then M5 (limits, fuzzing, performance) and M6 (docs + 0.1.0).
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
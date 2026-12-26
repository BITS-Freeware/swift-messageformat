# Status

- **Current milestone:** M4 (Numbers) — COMPLETE: the full MessageFormat 2.0 conformance suite passes, 441/441; `scripts/check.sh` green. Working directly on `main` (per the maintainer's instruction: no branches, no PRs).
- **Last done:** M4 finished on `main` (`f1a9604`): the select=literal-as-selector-operand rule (bad-option, formatting unaffected, selection disabled), the missing-selector-annotation check follows the variable reference chain, and the expected-failures list is now EMPTY. The whole conformance suite (syntax, syntax-errors, data-model-errors, bidi, fallback, u-options, pattern-selection, and all six function files) passes: **441/441**. M1–M4 are complete.
- **Next step:** M5 (Limits, fuzzing, and performance): the loop-step budgets and input limits, a fuzz harness, and release-mode performance measurements; then M6 (documentation and 0.1.0).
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
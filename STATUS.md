# Status

- **Current milestone:** M3 (Plural rules and selection) — the CLDR plural-rule evaluator and locale fallback landed; 335/441 conformance cases pass; `scripts/check.sh` green. Working directly on `main` (per the maintainer's instruction: no branches, no PRs).
- **Last done:** M3 start on `main` (`eecc74e`): `PluralRules` evaluates the CLDR plural rules from their rule syntax (variables n, i, v, e, f, t, w; operators =, !=, %, .., and, or, not, parentheses; comma-separated value lists), with `f` as the integer value of the fraction digits; the locale fallback walks parentLocales, likelySubtags, and progressive subtag stripping. PluralRulesTests checks en/pl/ar rules, locale fallback, and every CLDR cardinal sample (3681 samples pass). M2 was completed earlier (`8f18f01`): functions/string 9/9, u-options 10/10, data-model-errors 23/23. Harness: **335/441**; expected-failures list: 106 (95 are the number functions, M4).
- **Next step:** finish M3 — wire the plural rules into the `:number`/`:integer` selection (`select=plural`/`ordinal`) so the selection cases pass, then M4 (the number functions: number, integer, currency, percent, offset with their options and exact decimal arithmetic).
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
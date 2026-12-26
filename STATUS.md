# Status

- **Current milestone:** M2 (Resolution and `:string`) — formatter, resolved values, test-function registry, selector resolution, `:string` selection, test-function fail modes, fallbacks, markup `u:dir`, multi-scalar grapheme clusters, and NFC variant keys landed; 335/441 conformance cases pass; `scripts/check.sh` green. Working directly on `main` (per the maintainer's instruction: no branches, no PRs).
- **Last done:** M2 on `main` (`5d1d99f`, `3d2ad08`, `8c74211`, `9446d21`, `8f18f01`): `Formatter`, `ResolvedValue`, `:string`, the test-only registry functions, bidi handling, selector resolution, and the harness running the M2 files. M2-scope conformance is now essentially complete: functions/string 9/9, u-options 10/10, data-model-errors 23/23, pattern-selection 20/22, fallback 7/8, bidi 19/27. The remaining M2-scope failures (bidi 4,9,10,12,13,16,19,20; fallback 3; pattern-selection 4,5) all need `:number` (M4) or ar-locale bidi. Harness: **335/441**; expected-failures list: 106 (95 are the number functions, M3/M4).
- **Next step:** M3 (Plural rules and selection): plural and ordinal rules for every CLDR locale, evaluated from the rule syntax, with locale fallback through the parent and likely-subtags tables; `.match`, key matching, variant sorting, and the selection algorithm. The number functions (M4) unblock the last bidi/fallback/pattern-selection cases.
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
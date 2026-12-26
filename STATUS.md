# Status

- **Current milestone:** M2 (Resolution and `:string`) — formatter, resolved values, test-function registry, selector resolution, and `:string` selection semantics landed; 322/441 conformance cases pass; `scripts/check.sh` green. Working directly on `main` (per the maintainer's instruction: no branches, no PRs).
- **Last done:** M2 on `main` (`5d1d99f`, `3d2ad08`, `8c74211`): `Formatter` (declaration binding, literal/variable/function resolution, pattern selection with Match/BetterThan and the spec's variant comparison, Default Bidi Strategy), `ResolvedValue`, `:string` (NFC-normalized, selectable even over a fallback operand), the test-only registry functions `:test:function`/`:test:select`/`:test:format`, bidi handling in the parser (leading `o` kept as text; name bidi stripped), and the harness running the M2 files. Harness: **322/441** (bidi 19/27, data-model-errors 23/23, fallback 4/8, functions/string 7/9, pattern-selection 17/22, u-options 5/10; the number functions are M3/M4). Expected-failures list: 119.
- **Next step:** finish M2 — the remaining M2-scope cases need `:test:function` FailsFormat/FailsSelect error emission, `:test:select` not-formattable handling, `:test:format` selector handling, bidi isolation details (bidi 4,9,10,12,13,16,19,20 need `:number`), and `u:id`/`u:dir` on markup; then M3 (plural rules).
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
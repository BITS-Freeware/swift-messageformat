# Status

- **Current milestone:** M1 (Syntax and the data model) — parser, data model, serializer, and data-model validation complete; all syntax (133+114) and 22/23 data-model cases pass; 28 unit tests green; `scripts/check.sh` green. Working directly on `main` (per the maintainer's instruction: no branches, no PRs).
- **Last done:** M1 on `main` (`2aab96d`, `ca2b7a9`): the parser, data model (WG schema types), serializer (round-trip verified), `DataModelValidator` (duplicate declarations, variant-key mismatch, missing fallback, duplicate variant, missing selector annotation, duplicate option names), and the harness wired to both. Harness: **269/441** (all syntax + syntax-errors + 22/23 data-model cases; the last data-model case and everything else wait on M2+). Expected-failures list: 172.
- **Next step:** M2 (resolution and `:string`): variables, declarations, literals, the function registry with `:string`, markup, attributes, `u:` options, fallback values, bidi isolation of placeholders.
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
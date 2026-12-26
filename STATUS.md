# Status

- **Current milestone:** M1 (Syntax and the data model) — parser, data model, and serializer complete; all 133 syntax-errors cases and 114/114 syntax cases pass at the parse level; 27 parser unit tests green; `scripts/check.sh` green. Working directly on `main` (per the maintainer's instruction: no branches, no PRs).
- **Last done:** M0 merged into `main` as `81ee7a9` (PR #2, opened by the maintainer). M1 work on `main`: `Sources/MessageFormat/Scalar.swift` (ABNF character classes; name-start/simple-start judged by the first scalar so multi-scalar grapheme clusters with combining marks work; combining-mark ranges added to name-char per UTR #31), `DataModel.swift` (the WG data-model schema as Swift types: `.message(declarations, pattern)` / `.select(declarations, selectors, variants)`; the ABNF's simple-start folds into the pattern's first text run), `ParseError.swift`, `Parser.swift` (recursive-descent parser for the whole message.abnf: function-expression vs literal/variable-expression whitespace, `{{` top-level detection, non-consuming attribute `=` lookahead, trailing-content rejection after a complex body, emoji-capable unquoted literals), `Serialize.swift` (model back to message text; serialize-then-parse gives an equal model), `Tests/MessageFormatTests/ParserTests.swift` (27 tests), and the conformance harness wired to the parser. Expected-failures list shrunk 441 → 194. Harness: **247/441** (all 133 syntax-errors + 114 syntax cases pass; the rest wait on M2+).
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
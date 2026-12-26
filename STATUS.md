# Status

- **Current milestone:** M1 (Syntax and the data model) — parser and data model written, on branch `m1-syntax-data-model` (made from `main` at `81ee7a9`, the M0 merge).
- **Last done:** M0 merged into `main` as `81ee7a9` (PR #2). M1 work in progress: `Sources/MessageFormat/Scalar.swift` (Unicode character classes from the ABNF code-point ranges), `DataModel.swift` (the WG data-model schema as Swift types: `Message` is `.message(declarations, pattern)` or `.select(declarations, selectors, variants)`; the ABNF's simple-start folds into the pattern's first text run), `ParseError.swift`, `Parser.swift` (recursive-descent parser for the whole message.abnf), `Serialize.swift` (model back to message text; the M1 round-trip), and `Tests/MessageFormatTests/ParserTests.swift` (27 tests: simple/complex messages, expressions, markup, declarations, matchers, syntax errors, and the serialize-then-parse round-trip). All 27 parser tests pass; `scripts/check.sh` is green.
- **Next step:** wire the parser into the conformance harness so the syntax and data-model cases stop being expected failures and the M1 "done when" line is met; then commit and push `m1-syntax-data-model`.
- **Blocked on:** nothing.

## Needs the Maintainer

- **PR creation and CI visibility are blocked by the token.** The M0 branch was pushed (`207167e`) and the maintainer merged it (`81ee7a9`, PR #2), but the GitHub token in `~/.hermes/profiles/geist5/gh-token` is a fine-grained PAT that lacks pull-request write access (`gh pr create` and the REST pulls endpoint both return 403 "Resource not accessible by personal access token") and lacks Actions read access (the runs list returns 0 and the workflow file is invisible to the token on `main`). To unblock future milestones:
  1. Grant the token `Pull requests: read and write` so the bot can open each milestone PR.
  2. Confirm GitHub Actions is enabled for the repository and grant the token `Actions: read` so the PR's CI run can be watched.
  Meanwhile the bot pushes each milestone branch and the maintainer opens the PR (or the token is granted the permissions above).

## Log

- 2026-12-26: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-26: M0 skeleton — package, check.sh, CI, vendored conformance suite (441 cases) and CLDR 49.1 data with SOURCE.md + decision 0001, spec text + ABNF, docs/SPEC.md, conformance harness with expected-failures list (0/441 starting pass counts). check.sh green locally.

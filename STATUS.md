# Status

- **Current milestone:** M0 (Skeleton, data, and CI) — implementation complete, on branch `m0-skeleton-data-ci`.
- **Last done:** M0 skeleton committed on `m0-skeleton-data-ci`: the `MessageFormat` package (Swift 5.9+, macOS 13+/iOS 16+/Linux, one library product, no dependencies), `scripts/check.sh` (build + table-drift placeholder + bounded `swift test` via `scripts/run-bounded.py`), `.github/workflows/ci.yml` (ubuntu-latest + macos-latest, `contents: read`, actions/checkout pinned to SHA `08c6903` = v5.0.0), the vendored MessageFormat 2.0 conformance suite (441 cases in 13 files, from CLDR `release-49-1`) and CLDR 49.1 data (plurals, ordinals, likelySubtags, parentLocales, numberingSystems, currencyData, and number/currency patterns for en, de, fr, ar, hi, ja, pl, ru, sw, zh) with `Tests/Conformance/SOURCE.md` and decision `0001`, the spec text and ABNF, `docs/SPEC.md`, the conformance harness (`Tests/ConformanceTests/`) that prints the pass count per file and fails only on a harness error, and `expected-failures.txt` + `harness/expected-failures.json` listing all 441 cases as expected failures at M0. `scripts/check.sh` passes locally: **starting pass counts 0/441** (every case is an expected failure; the harness reports `TOTAL 0/441`).
- **Next step:** push `m0-skeleton-data-ci`, open the M0 PR, and confirm CI is green on both platforms; then start M1 (parser + data model). The table generator (`scripts/generate-tables.sh`) is a check.sh placeholder until M1 adds it.
- **Blocked on:** nothing.

## Needs the Maintainer

- **PR creation is blocked by the token.** The `m0-skeleton-data-ci` branch is
  pushed (commit `6480b25`, CI workflow included), but the GitHub token in
  `~/.hermes/profiles/geist5/gh-token` is a fine-grained PAT without
  pull-request write access: `gh pr create` and the REST pulls endpoint both
  return 403 "Resource not accessible by personal access token", even though
  the token has admin/maintain/push on the repo and `main` is protected. The
  M0 PR must be opened by Mahler (or the token needs `Pull requests: read and
  write`): https://github.com/Zyniker13/Geist5/pull/new/m0-skeleton-data-ci
  Base `main`, head `m0-skeleton-data-ci`. The branch's CI workflow runs on
  push, so a run should already be queued for it.

## Log

- 2026-12-26: repository set up with README, AGENTS, ROADMAP, and STATUS.
- 2026-12-26: M0 skeleton — package, check.sh, CI, vendored conformance suite (441 cases) and CLDR 49.1 data with SOURCE.md + decision 0001, spec text + ABNF, docs/SPEC.md, conformance harness with expected-failures list (0/441 starting pass counts). check.sh green locally.

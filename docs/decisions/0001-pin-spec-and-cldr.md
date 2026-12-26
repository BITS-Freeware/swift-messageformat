# 0001 — Pin the specification and CLDR version

## Context

ROADMAP.md fixes the specification as "the MessageFormat 2.0 text in the LDML
release that matches the pinned CLDR version, which is the latest CLDR release
when M0 starts. Pin it in one place and name it in `docs/SPEC.md`." The
conformance tests and the CLDR data (plural rules, number symbols and
patterns, currency data, parent-locale and likely-subtags tables) must come
from a single, named version so that the tables, the test suite, and the
specification text all agree, and so that a future CLDR upgrade is a deliberate,
reviewable change rather than a drift.

## Decision

Pin CLDR **49.1** (Unicode 16.0.0), the latest CLDR release when M0 started
(tag `release-49-1`, published 2026-12-23). Take the data from the `cldr-json`
npm packages that carry it: `cldr-core@49.1.0` (supplemental: plurals,
ordinals, likelySubtags, parentLocales, numberingSystems, currencyData) and
`cldr-numbers-full@49.1.0` (per-locale number symbols, grouping, and
decimal/percent/currency patterns, plus currency data), vendored under
`Tests/Conformance/cldr-data/`.

Take the MessageFormat 2.0 conformance tests from the CLDR `release-49-1`
tree at `common/testData/messageFormat/` (the working group's suite as carried
by the pinned CLDR; it is identical to the working-group copy except
`functions/string.json`, where CLDR is newer). Vendor under
`Tests/Conformance/conformance/tests/`.

Take the specification text from the working group's `spec/` at commit
`f7de92a0593b2700e57bddc28233f17ea0876549` (2026-12-07), vendored under
`Tests/Conformance/conformance/spec/`. The LDML release matching CLDR 49.1
carries the same MessageFormat 2.0 text (LDML Part 9, UTS #35).

Record all of this, with the licenses, in `Tests/Conformance/SOURCE.md`, and
name the pin in `docs/SPEC.md`.

## Consequences

- The tables generator reads the vendored CLDR data and writes Swift string
  literals; `scripts/check.sh` regenerates and fails on any difference, so the
  committed tables always match the pinned data.
- Every conformance case, plural sample, and number fixture is checked against
  this one version. Upgrading CLDR is a single deliberate change: re-vendor
  the data and tests from the new release, regenerate the tables, and update
  the expected-failures list and `SOURCE.md`.
- The Unicode License v3 (data and tests) and Unicode copyright (spec text)
  are noted in `SOURCE.md`; vendoring is allowed with the license noted. The
  spec text is referenced by section, not reproduced in the library source.
- The committed number locales are `en`, `de`, `fr`, `ar`, `hi`, `ja`, `pl`,
  `ru`, `sw`, `zh` (chosen for their symbols, grouping, and numbering
  systems), per ROADMAP.md.
# SPEC.md — the pinned specification

This library implements Unicode MessageFormat 2.0 as defined in Unicode
Technical Standard #35 (LDML), Part 9, "Message Format", at the version that
matches the pinned CLDR release.

## The pin

- **CLDR release:** 49.1 (Unicode 16.0.0), the latest CLDR release when M0
  started. Pinned in one place: `Tests/Conformance/SOURCE.md` records the
  CLDR tag (`release-49-1`) and the npm data packages (`cldr-core@49.1.0`,
  `cldr-numbers-full@49.1.0`) that carry it.
- **Specification text:** the MessageFormat working group's editor's copy at
  commit `f7de92a0593b2700e57bddc28233f17ea0876549` (2026-12-07), vendored
  under `Tests/Conformance/conformance/spec/`. The LDML release that matches
  CLDR 49.1 carries the same MessageFormat 2.0 text (LDML Part 9).
- **Conformance tests:** the working group's test suite as carried by CLDR
  `release-49-1` (`common/testData/messageFormat/`), vendored under
  `Tests/Conformance/conformance/tests/`. 441 cases in 13 files; see
  `Tests/Conformance/SOURCE.md` for the per-file counts and the case shape.

The rules below are written in this repository's own words and cite the
specification by section; the specification text itself is under Unicode
copyright and is not reproduced here.

## The syntax (spec: syntax.md, message.abnf)

A message is either a *simple message* (an optional start character followed
by a pattern of text, escapes, and placeholders) or a *complex message* (any
number of `.input`/`.local` declarations followed by a body that is either a
quoted pattern `{{ … }}` or a `.match` selection). Placeholders are
expressions (`{ literal :function @attr }`, `{ $var :function }`,
`{ :function }`) or markup (`{#tag …}`, `{/tag …}`). Identifiers are
`[namespace:]name`, where a name is a bidi-mark-delimited run of name-start
and name-char characters; the full character classes are in `message.abnf`,
which is the parser oracle (a generator writes valid and invalid messages
from it and the parser must accept exactly the valid ones).

## The data model (spec: data-model/)

A parsed message is a tree: a simple message is text plus placeholders; a
complex message is declarations plus a body. A body is a quoted pattern (a
pattern with no selectors) or a matcher (a selector plus one or more
variants, each a key and a quoted pattern; `*` is the default/fallback
variant). An expression is a literal, a variable reference, or a function
call, each with optional `u:`-namespace options and `@` attributes. The data
model is represented as Swift types (M1) and serializes back to message text.

## Resolution and formatting (spec: formatting.md)

Formatting resolves each placeholder to a value, then formats it. Variables
resolve from `.input` declarations, `.local` declarations, and the external
parameter set; an unresolved variable emits `unresolved-variable` and uses a
fallback value. Functions are looked up in a registry; an unknown function
emits `unknown-function`. The default registry at 0.1.0 provides `:string`
and the numeric functions the pinned specification lists (`:number`,
`:integer`, `:currency`, `:percent`, `:offset`, and the others it names).
Bidi isolation wraps placeholder output in Unicode isolates according to the
`u:dir` option and the default strategy. Formatting returns a string or a
list of parts with their source spans and directions, and always the list of
errors, without throwing.

## Selection (spec: formatting.md, "Pattern Selection")

A `.match` body selects a variant by matching the selector's resolved value
against each variant key, then by a "better than" comparison when several
keys match, with `*` as the fallback. For numeric selectors the selection
uses the CLDR plural rules of the resolved locale (M3); for strings it uses
NFC-normalized string equality (the `:string` function normalizes both the
selector and the keys).

## Plural rules (CLDR plurals.json / ordinals.json)

Each locale's cardinal and ordinal plural categories are evaluated from the
CLDR rule syntax (`i`, `v`, `n`, `w`, `f`, `t` conditions with `@integer` /
`@decimal` / `@ordinal` samples), for every locale in the pinned data, with
locale fallback through the parent-locale and likely-subtags tables. Every
`@integer` and `@decimal` sample in `plurals.json` and `ordinals.json` must
select its own category (the CLDR plural-samples oracle).

## Numbers (spec: functions/number.md, CLDR number data)

Number formatting uses the CLDR number symbols, grouping sizes, numbering
systems, and decimal/percent/currency patterns of the resolved locale, with
exact decimal arithmetic on the input (no `Double` rounding errors). The
numeric options are those the pinned specification lists: `select`
(`plural`/`ordinal`/`exact`), `signDisplay`, `useGrouping`, the digit-size
options (`minimumIntegerDigits`, `minimumFractionDigits`,
`maximumFractionDigits`, `minimumSignificantDigits`,
`maximumSignificantDigits`), `trailingZeroDisplay`, `roundingPriority`,
`roundingIncrement`, `roundingMode`, and for `:currency` the `currency`,
`currencySign`, `currencyDisplay`, and `fractionDigits` options. Where ICU's
output and the CLDR data disagree, the data wins and the case is recorded in
`docs/DIFFERENCES.md`.

## Errors (spec: errors.md)

The error types the specification names and the conformance suite expects:
`syntax-error`, `variant-key-mismatch`, `missing-fallback-variant`,
`missing-selector-annotation`, `duplicate-declaration`,
`duplicate-option-name`, `duplicate-variant`, `unresolved-variable`,
`unknown-function`, `bad-operand`, `bad-option`, `bad-selector`. Formatting
never throws; it returns the errors alongside the result.

## Out of scope for 0.1.0

The date and time functions (`:datetime`, `:date`, `:time`) come after
0.1.0. Their conformance cases are listed in
`Tests/Conformance/out-of-scope.txt`, one per line, so they are never
skipped silently.
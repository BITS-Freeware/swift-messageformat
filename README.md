# swift-messageformat

Unicode MessageFormat 2.0 for Swift, the same on every platform: the message syntax, data model, formatting, selection, plural rules for every CLDR locale, and number formatting, held to the MessageFormat working group's conformance tests and CLDR's own plural samples. No dependencies. Works on macOS, iOS, and Linux.

## Status

The library passes the full MessageFormat 2.0 conformance suite (441/441 cases). See `ROADMAP.md`, `STATUS.md`, `docs/FUZZ.md`, and `docs/PERF.md`. License: MIT.

## Install

Add the package to your `Package.swift`:

```swift
dependencies: [
  .package(url: "https://github.com/BITS-Freeware/swift-messageformat.git", from: "0.2.3"),
]
```

and add `"MessageFormat"` to your target's dependencies.

## Usage

Parse a message, then format it with the input values:

```swift
import MessageFormat

let message = try Parser.parse(".input {$count :number} .match $count one {{1 item}} * {{{$count} items}}")
var formatter = Formatter(inputs: ["count": "1"], bidiStrategy: "default")
let result = formatter.format(message)
print(result.string)  // "1 item"
```

`Parser.parse(_:)` returns a `Message` (the data model) or throws a `ParseError`.
`Formatter.format(_:)` returns a `FormatResult` with the formatted `string` and
any `errors` emitted during resolution.

### The data model

A parsed message is either:

- `.message(declarations:pattern:)` — a message with declarations and a pattern
  (a simple message has empty declarations), or
- `.select(declarations:selectors:variants:)` — a message with a matcher.

`Serializer.serialize(_:)` turns a `Message` back into message text; serializing
then parsing gives an equal model.

### Functions

The built-in functions are `:string`, `:number`, `:integer`, `:currency`,
`:percent`, and `:offset`. A function with no handler emits an
`unknown-function` error and formats as a fallback value.

### Input limits

The parser enforces limits on the message length, nesting depth, option count,
declaration count, and variant count (see `Limits`), so a pathological message
cannot exhaust memory or stack.

### Fuzzing and benchmarking

- `Tests/MessageFormatTests/FuzzTests.swift` runs a deterministic 100,000-message
  fuzz (set `FUZZ_COUNT` to override); the recorded run is in `docs/FUZZ.md`.
- `Tests/MessageFormatTests/BenchmarkTests.swift` runs a release-mode benchmark
  (set `BENCH=1`); the recorded run is in `docs/PERF.md`.

## Development

```
scripts/check.sh        # the full gate: build, tests, conformance harness
```

The conformance harness prints the pass count per file and a total; the
expected-failures list (`Tests/ConformanceTests/Conformance/harness/expected-failures.json`)
is empty — the whole suite passes.
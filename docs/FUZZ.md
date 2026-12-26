# Fuzz run record

The fuzz harness (`Tests/MessageFormatTests/FuzzTests.swift`) generates mutated
messages from a set of well-formed seeds, parses and formats each, and asserts
that nothing crashes or hangs: every message either parses (and formats) or
throws a `ParseError` / `DataModelError`.

## Full run (100,000 messages)

- Date: 2026-12-26
- Command: `FUZZ_COUNT=100000 swift test --filter FuzzTests` (debug build)
- Result: **100,000 messages, 54,450 parsed, 45,550 rejected, 54,450 formatted**
- **Zero crashes, zero hangs.** The run completed in ~1.3 seconds.
- Generator: deterministic xorshift64* seeded `0x9E3779B97F4A7C15`, so the run
  is reproducible. Each message mutates a seed 0–3 times (truncate, swap a
  character, or insert a character from an alphabet that includes the MessageFormat
  delimiters and bidi controls).

## Quick mode

`scripts/check.sh` runs the fuzz test with a smaller default count (the test's
default is 100,000; set `FUZZ_COUNT` to override) so the gate stays fast. The
full 100,000-message run above is the recorded milestone run.
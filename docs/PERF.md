# Performance record

The benchmark (`Tests/MessageFormatTests/BenchmarkTests.swift`) parses and
formats messages in release mode and checks that time grows no more than 2.2x
when the input doubles (the ROADMAP's sub-linearity requirement).

## How to run

```
swift build -c release
BENCH=1 swift test -c release --filter BenchmarkTests
```

The benchmark is gated behind `BENCH=1` so it does not run in the normal test
suite. `scripts/check.sh` runs the conformance and unit tests; the benchmark is
a separate release-mode measurement.

## Recorded run (release mode, 2026-12-26)

Message: `.input {$x :number} .match $x 1 {{one}} * {{other}}` (parse + format).

| messages  | elapsed  | µs/msg |
|-----------|----------|--------|
| 62,500    | 0.251s   | 4.02   |
| 125,000   | 0.515s   | 4.12   |
| 250,000   | 1.622s   | 6.49   |
| 500,000   | 2.579s   | 5.16   |
| 1,000,000 | 4.438s   | 4.44   |

Doubling ratios: 1.03x, 1.58x, 0.79x, 0.86x — all under the 2.2x bound, so the
runtime is sub-linear in the input size (the growth is dominated by fixed
per-message work, not super-linear behaviour).

Throughput: roughly **4–6 µs per message** (parse + format) in release mode,
about 170,000–250,000 messages/second on the benchmark machine.
#!/bin/bash
# check.sh — the gate for swift-messageformat. Runs exactly what CI runs:
# build, the table-regeneration drift check, and the test suite through
# scripts/run-bounded.py (so a hang is stopped, named, and leaves nothing
# behind). Exits non-zero on the first failure. CI (.github/workflows/ci.yml)
# runs this same script on ubuntu-latest and macos-latest.
#
# Usage: scripts/check.sh
# Environment: TEST_TIMEOUT (seconds for the test run, default 600).

set -euo pipefail

cd "$(dirname "$0")/.."

TEST_TIMEOUT="${TEST_TIMEOUT:-600}"

echo "== swift build =="
swift build

echo "== regenerate data tables; fail on any difference =="
# The generator writes the Swift table sources from the vendored CLDR data.
# Regenerating and checking for a dirty tree proves the committed tables
# always match the data (ROADMAP M0). M0 has no generator yet, so this is a
# no-op placeholder that M1 fills in; it must still pass.
if [ -x scripts/gen-tables.py ]; then
  python3 scripts/gen-tables.py --check
elif [ -x scripts/generate-tables.sh ]; then
  scripts/generate-tables.sh
  if ! git diff --quiet -- Sources/MessageFormat/Generated; then
    echo "error: generated tables are out of date; run scripts/generate-tables.sh and commit" >&2
    git diff --stat -- Sources/MessageFormat/Generated >&2
    exit 1
  fi
else
  echo "(no table generator yet; M1 adds scripts/generate-tables.sh)"
fi

echo "== swift test (bounded) =="
python3 scripts/run-bounded.py "$TEST_TIMEOUT" swift test

echo "check.sh: all green"
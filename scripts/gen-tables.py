#!/usr/bin/env python3
"""Generate Sources/MessageFormat/Generated/*.swift from the vendored CLDR
data under data/cldr/. Run locally; needs only the Python standard library.

The generated files carry the CLDR tables as Swift string literals decoded at
first use via JSONSerialization (never large typed array or dictionary
literals — see AGENTS.md). The library reads no file at run time.

Inputs (pinned, vendored):
  data/cldr/supplemental/plurals.json        cldr-core 49.1.0
  data/cldr/supplemental/ordinals.json       cldr-core 49.1.0
  data/cldr/supplemental/likelySubtags.json  cldr-core 49.1.0
  data/cldr/supplemental/parentLocales.json  cldr-core 49.1.0
  data/cldr/supplemental/numberingSystems.json
  data/cldr/supplemental/currencyData.json
  data/cldr/main/<locale>/numbers.json       cldr-numbers-full 49.1.0

Output: Sources/MessageFormat/Generated/*.swift

Usage: python3 scripts/gen-tables.py [--check]
  --check  regenerate into a scratch folder and fail (exit 1) on any
           difference from the committed files; otherwise write in place.
"""

import argparse
import json
import os
import shutil
import sys
import tempfile

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(REPO, "data", "cldr")
OUT = os.path.join(REPO, "Sources", "MessageFormat", "Generated")
NUMBERS_MAIN = os.path.join(DATA, "main")
SUPPLEMENTAL = os.path.join(DATA, "supplemental")

# Number-format fields the library needs. The verbose compact-decimal data
# (long/short formats, unit patterns, minimal pairs, misc patterns) is dropped:
# the library formats with the standard, accounting, and percent patterns.
ESSENTIAL_KEYS = (
    "defaultNumberingSystem",
    "otherNumberingSystems",
    "minimumGroupingDigits",
)
ESSENTIAL_PREFIXES = ("symbols-", "decimalFormats-", "percentFormats-", "currencyFormats-")
ESSENTIAL_VARIANTS = {"standard", "accounting"}

BATCH_SIZE = 50  # locales per NumberFormatsNN.swift file

# The locales the ROADMAP M7 names for the ICU fixtures. Their currency
# symbols are carried in a compact table (the full 657-locale symbol set is
# 7 MB and unnecessary for the library's run-time path).
FIXTURE_LOCALES = [
    "en", "de", "fr", "ar", "hi", "ja", "pl", "ru", "sw", "zh", "en-IN",
    "tr", "eu", "blo", "nb", "nl", "fa", "he", "de-CH",
]


def escape_for_swift(s: str) -> str:
    """Escape a string for a Swift triple-quoted string literal."""
    out = []
    for ch in s:
        if ch == "\\":
            out.append("\\\\")
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\r":
            out.append("\\r")
        elif ch == "\t":
            out.append("\\t")
        elif ord(ch) < 0x20:
            out.append(f"\\u{{{ord(ch):04X}}}")
        else:
            out.append(ch)
    return "".join(out)


def chunk_json(json_str: str, chunk_size: int = 4000):
    """Split a JSON string into chunks, breaking after a top-level comma so
    each chunk is a standalone fragment of the serialized JSON."""
    chunks = []
    i = 0
    n = len(json_str)
    while i < n:
        end = min(i + chunk_size, n)
        if end < n:
            last_comma = json_str.rfind(",", max(i, end - 200), end)
            if last_comma > i:
                end = last_comma + 1
        chunks.append(json_str[i:end])
        i = end
    return chunks


def write_table_file(path, header, enum_name, tables):
    """Write one generated Swift file: file-scope string constants plus an
    enum namespace with the decoded static tables."""
    lines = [header, "", "import Foundation", ""]

    decoded = []
    for name, json_str in tables:
        chunks = chunk_json(json_str)
        refs = []
        for ci, chunk in enumerate(chunks):
            const_name = f"_data_{name}_{ci}"
            lines.append(f"private let {const_name}: String = \"\"\"")
            lines.append(escape_for_swift(chunk))
            lines.append('"""')
            lines.append("")
            refs.append(const_name)
        decoded.append((name, refs))

    lines.append(f"enum {enum_name} {{")
    lines.append("")
    for name, refs in decoded:
        lines.append(f"  /// The decoded {name} table.")
        lines.append(f"  static let {name}: [String: Any] = decode([{', '.join(refs)}])")
        lines.append("")
    lines.append("  /// Concatenate the chunks and decode as JSON.")
    lines.append("  private static func decode(_ parts: [String]) -> [String: Any] {")
    lines.append("    let json = parts.joined()")
    lines.append("    guard let data = json.data(using: .utf8),")
    lines.append("      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {")
    lines.append('      preconditionFailure("Generated table failed to decode")')
    lines.append("    }")
    lines.append("    return obj")
    lines.append("  }")
    lines.append("}")

    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")


def load_json(*parts):
    with open(os.path.join(*parts)) as f:
        return json.load(f)


def compact(obj) -> str:
    return json.dumps(obj, ensure_ascii=False, separators=(",", ":"))


def essential_numbers(locale_dir):
    """The number-format fields the library uses, for one locale."""
    nums = load_json(locale_dir, "numbers.json")["main"]
    locale = os.path.basename(locale_dir)
    nums = nums[locale]["numbers"]
    keep = {}
    for k, v in nums.items():
        if k in ESSENTIAL_KEYS:
            keep[k] = v
        elif k.startswith("symbols-"):
            # The symbols table is kept whole (decimal, group, percentSign,
            # plusSign, minusSign, …); it has no "standard" sub-key.
            keep[k] = v
        elif k.startswith(ESSENTIAL_PREFIXES):
            if isinstance(v, dict) and "standard" in v:
                if k.startswith("currencyFormats-"):
                    sub = {kk: vv for kk, vv in v.items() if kk in ESSENTIAL_VARIANTS}
                    # currencySpacing (the symbol/number spacing rules) lives
                    # inside the currencyFormats entry; keep it too.
                    if "currencySpacing" in v:
                        sub["currencySpacing"] = v["currencySpacing"]
                    if sub:
                        keep[k] = sub
                else:
                    keep[k] = {"standard": v["standard"]}
    return keep


def numbering_digits(ns):
    """Map numbering-system id -> its digit string. CLDR stores the digits as
    a single string under '_digits' (e.g. '0123456789')."""
    out = {}
    for system, info in ns.items():
        if isinstance(info, dict) and "_digits" in info:
            out[system] = info["_digits"]
    return out


def currency_fractions(cd):
    """The currency fraction table (currency code -> fraction digits)."""
    return cd.get("fractions", {})


def currency_symbols():
    """Currency symbols for the fixture locales: locale -> code -> symbol.
    The full 657-locale symbol set is 7 MB; the library only needs the
    locales the ROADMAP names."""
    out = {}
    for loc in FIXTURE_LOCALES:
        path = os.path.join(NUMBERS_MAIN, loc, "currencies.json")
        if not os.path.exists(path):
            continue
        currencies = load_json(path)["main"][loc]["numbers"]["currencies"]
        syms = {}
        for code, info in currencies.items():
            if isinstance(info, dict) and "symbol" in info:
                syms[code] = info["symbol"]
        if syms:
            out[loc] = syms
    return out


def generate(out_dir):
    """Write every generated file into out_dir."""
    # Plural rules (cardinal + ordinal).
    card = load_json(SUPPLEMENTAL, "plurals.json")["supplemental"]["plurals-type-cardinal"]
    ordn = load_json(SUPPLEMENTAL, "ordinals.json")["supplemental"]["plurals-type-ordinal"]
    write_table_file(
        os.path.join(out_dir, "PluralRulesTable.swift"),
        "// PluralRulesTable.swift — Generated by scripts/gen-tables.py. Do not edit.\n"
        "// CLDR 49.1.0 plural rules (cardinal and ordinal) as JSON string literals,\n"
        "// decoded at first use via JSONSerialization.",
        "GeneratedPluralRules",
        [("cardinal", compact(card)), ("ordinal", compact(ordn))],
    )

    # Locale tables: likely subtags, parent locales, numbering systems.
    ls = load_json(SUPPLEMENTAL, "likelySubtags.json")["supplemental"]["likelySubtags"]
    pl = load_json(SUPPLEMENTAL, "parentLocales.json")["supplemental"]["parentLocales"]["parentLocale"]
    ns = load_json(SUPPLEMENTAL, "numberingSystems.json")["supplemental"]["numberingSystems"]
    # A small lookup table: numbering-system id -> its digits, and currency
    # code -> fraction digits. Both are derived from the vendored CLDR data so
    # the library never hard-codes them.
    digits = numbering_digits(ns)
    fractions = currency_fractions(load_json(SUPPLEMENTAL, "currencyData.json")["supplemental"]["currencyData"])
    write_table_file(
        os.path.join(out_dir, "LocaleTables.swift"),
        "// LocaleTables.swift — Generated by scripts/gen-tables.py. Do not edit.\n"
        "// CLDR 49.1.0 likely subtags, parent locales, numbering systems, numbering\n"
        "// digits, and currency fractions as JSON string literals, decoded at first\n"
        "// use via JSONSerialization.",
        "GeneratedLocaleTables",
        [
            ("likelySubtags", compact(ls)),
            ("parentLocales", compact(pl)),
            ("numberingSystems", compact(ns)),
            ("numberingDigits", compact(digits)),
            ("currencyFractions", compact(fractions)),
        ],
    )

    # Currency data (fractions and regions) plus the fixture locales' currency
    # symbols.
    cd = load_json(SUPPLEMENTAL, "currencyData.json")["supplemental"]["currencyData"]
    symbols = currency_symbols()
    write_table_file(
        os.path.join(out_dir, "CurrencyData.swift"),
        "// CurrencyData.swift — Generated by scripts/gen-tables.py. Do not edit.\n"
        "// CLDR 49.1.0 currency data (fractions, regions, and the fixture locales'\n"
        "// currency symbols) as JSON string literals, decoded at first use via\n"
        "// JSONSerialization.",
        "GeneratedCurrencyData",
        [
            ("currencyData", compact(cd)),
            ("currencySymbols", compact(symbols)),
        ],
    )

    # Number formats, in batches of BATCH_SIZE locales.
    locales = sorted(
        d for d in os.listdir(NUMBERS_MAIN) if os.path.isdir(os.path.join(NUMBERS_MAIN, d))
    )
    formats = {loc: essential_numbers(os.path.join(NUMBERS_MAIN, loc)) for loc in locales}
    for batch_start in range(0, len(locales), BATCH_SIZE):
        batch = locales[batch_start : batch_start + BATCH_SIZE]
        batch_idx = batch_start // BATCH_SIZE
        batch_name = f"NumberFormats{batch_idx:02d}"
        write_table_file(
            os.path.join(out_dir, f"{batch_name}.swift"),
            f"// {batch_name}.swift — Generated by scripts/gen-tables.py. Do not edit.\n"
            f"// CLDR 49.1.0 number formats for locales {batch[0]}..{batch[-1]} as JSON\n"
            f"// string literals, decoded at first use via JSONSerialization.",
            f"Generated{batch_name}",
            [(f"locales{batch_start:06d}", compact({loc: formats[loc] for loc in batch}))],
        )


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument(
        "--check",
        action="store_true",
        help="regenerate into a scratch folder and fail on any difference",
    )
    args = ap.parse_args()

    if args.check:
        scratch = tempfile.mkdtemp(prefix="gen-tables-")
        try:
            generate(scratch)
            committed = sorted(os.listdir(OUT))
            fresh = sorted(os.listdir(scratch))
            if committed != fresh:
                print("gen-tables: file list differs", file=sys.stderr)
                print("  committed:", committed, file=sys.stderr)
                print("  fresh:    ", fresh, file=sys.stderr)
                return 1
            for name in committed:
                a = open(os.path.join(OUT, name), "rb").read()
                b = open(os.path.join(scratch, name), "rb").read()
                if a != b:
                    print(f"gen-tables: {name} differs from the committed copy", file=sys.stderr)
                    return 1
            print("gen-tables: committed tables are up to date")
            return 0
        finally:
            shutil.rmtree(scratch, ignore_errors=True)

    generate(OUT)
    print(f"gen-tables: wrote {len(os.listdir(OUT))} files to {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
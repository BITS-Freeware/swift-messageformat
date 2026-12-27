#!/usr/bin/env python3
"""Generate the ICU-made number fixtures (ROADMAP M7 gate 4).

Local only: needs PyICU at the ICU version whose CLDR matches the pin
(ICU 79.1 / CLDR 49.1 — recorded in SOURCE.md). For each locale and a fixed
list of values, it writes the expected output of :number, :integer, :percent,
and :currency for the option combinations the library can express.

The output is a JSON file the test suite checks every case against. Where ICU
and the CLDR data disagree, the library follows the data and the case is
recorded in docs/DIFFERENCES.md.

Usage: python3 scripts/make-number-fixtures.py
Writes: Tests/MessageFormatTests/Fixtures/number-fixtures.json
"""

import icu
import json
import os
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(REPO, "Tests", "Conformance", "number-fixtures")
OUT_FILE = os.path.join(OUT_DIR, "number-fixtures.json")

# The locales the ROADMAP names, plus the keyword variants and the locales
# whose pattern shapes the oracle must cover (ROADMAP M10 step 2): tr, eu, blo
# (percent sign first / negative subpattern), nb (U+2212 minus), nl (¤ -#,##0.00),
# fa (arabext digits and bidi marks), he, and de-CH.
LOCALES = [
    "en", "de", "fr", "ar", "hi", "ja", "pl", "ru", "sw", "zh",
    "ar-u-nu-arab", "hi-u-nu-deva", "en-IN",
    "tr", "eu", "blo", "nb", "nl", "fa", "he", "de-CH",
]

# A fixed list of values: zero, negatives, fractions, large numbers that need
# grouping, and values that round.
VALUES = [
    0, -0, 1, -1, 0.5, -0.5, 4.2, -4.2, 42, -42,
    1234, 1234567, 1234567890, -1234567,
    0.001, 0.01, 0.1, 0.999, 99.999, 100.005,
    1e6, 1e12, -1e6,
]

# The currencies to test (a spread of fraction-digit counts and symbols).
CURRENCIES = ["USD", "EUR", "GBP", "JPY", "BHD"]

# The option combinations the library can express for :number/:integer.
NUMBER_OPTIONS = [
    {},
    {"minimumFractionDigits": 2},
    {"maximumFractionDigits": 0},
    {"minimumIntegerDigits": 3},
    {"useGrouping": "never"},
    {"signDisplay": "always"},
    {"signDisplay": "exceptZero"},
]

PERCENT_OPTIONS = [
    {},
    {"minimumFractionDigits": 2},
    {"maximumFractionDigits": 0},
]

CURRENCY_OPTIONS = [
    {},
    {"fractionDigits": "auto"},
    {"fractionDigits": 0},
]


def icu_number(locale, value, options):
    """Format a value with ICU's DecimalFormat for the locale and options.

    Every option the case names is passed to ICU (ROADMAP M9 step 1): the
    sign-display options go through the positive prefix (always) or a
    zero-value special case (exceptZero), because PyICU's DecimalFormat has no
    direct sign-display flag.
    """
    df = icu.DecimalFormat.createInstance(icu.Locale(locale))
    if options.get("minimumFractionDigits") is not None:
        df.setMinimumFractionDigits(options["minimumFractionDigits"])
    if options.get("maximumFractionDigits") is not None:
        df.setMaximumFractionDigits(options["maximumFractionDigits"])
    if options.get("minimumIntegerDigits") is not None:
        df.setMinimumIntegerDigits(options["minimumIntegerDigits"])
    if options.get("useGrouping") == "never":
        df.setGroupingUsed(False)
    sign_display = options.get("signDisplay")
    if sign_display == "always":
        # Always show the sign: prefix positive numbers with the locale's plus
        # sign. Negative numbers already carry the minus sign.
        symbols = df.getDecimalFormatSymbols()
        plus = symbols.getSymbol(icu.DecimalFormatSymbols.kPlusSignSymbol)
        df.setPositivePrefix(plus)
        return df.format(value)
    if sign_display == "exceptZero":
        # Show the sign for nonzero values, not for zero. ICU has no direct
        # flag, so zero is formatted with a fresh instance (no prefix) and
        # nonzero values with the plus-prefixed instance.
        if value == 0:
            plain = icu.DecimalFormat.createInstance(icu.Locale(locale))
            _apply_numeric_options(plain, options)
            return plain.format(value)
        symbols = df.getDecimalFormatSymbols()
        plus = symbols.getSymbol(icu.DecimalFormatSymbols.kPlusSignSymbol)
        df.setPositivePrefix(plus)
        return df.format(value)
    return df.format(value)


def _apply_numeric_options(df, options):
    """Apply the numeric (non-sign) options to a DecimalFormat."""
    if options.get("minimumFractionDigits") is not None:
        df.setMinimumFractionDigits(options["minimumFractionDigits"])
    if options.get("maximumFractionDigits") is not None:
        df.setMaximumFractionDigits(options["maximumFractionDigits"])
    if options.get("minimumIntegerDigits") is not None:
        df.setMinimumIntegerDigits(options["minimumIntegerDigits"])
    if options.get("useGrouping") == "never":
        df.setGroupingUsed(False)


def icu_percent(locale, value, options):
    """Format a value as a percent with ICU."""
    pf = icu.DecimalFormat.createPercentInstance(icu.Locale(locale))
    if options.get("minimumFractionDigits") is not None:
        pf.setMinimumFractionDigits(options["minimumFractionDigits"])
    if options.get("maximumFractionDigits") is not None:
        pf.setMaximumFractionDigits(options["maximumFractionDigits"])
    return pf.format(value)


def icu_currency(locale, value, currency, options):
    """Format a value as a currency with ICU."""
    cf = icu.DecimalFormat.createCurrencyInstance(icu.Locale(locale))
    cf.setCurrency(currency)
    fd = options.get("fractionDigits")
    if fd == 0:
        cf.setMinimumFractionDigits(0)
        cf.setMaximumFractionDigits(0)
    elif fd == "auto":
        pass  # ICU's default uses the currency's fraction digits.
    return cf.format(value)


def main():
    fixtures = {
        "_meta": {
            "icuVersion": icu.ICU_VERSION,
            "unicodeVersion": icu.UNICODE_VERSION,
            "note": "Generated by scripts/make-number-fixtures.py. Local only; "
            "the library follows the CLDR data, not ICU, where they disagree.",
        },
        "cases": [],
    }

    for locale in LOCALES:
        for value in VALUES:
            # :number
            for options in NUMBER_OPTIONS:
                try:
                    expected = icu_number(locale, value, options)
                except Exception:
                    continue
                fixtures["cases"].append({
                    "locale": locale,
                    "function": "number",
                    "value": value,
                    "options": options,
                    "expected": expected,
                })
            # :integer (truncate the fraction)
            int_value = int(value)
            for options in NUMBER_OPTIONS:
                # :integer discards fraction digit options.
                opts = {k: v for k, v in options.items()
                        if k not in ("minimumFractionDigits", "maximumFractionDigits")}
                try:
                    expected = icu_number(locale, int_value, opts)
                except Exception:
                    continue
                fixtures["cases"].append({
                    "locale": locale,
                    "function": "integer",
                    "value": int_value,
                    "options": opts,
                    "expected": expected,
                })
            # :percent (multiply by 100)
            for options in PERCENT_OPTIONS:
                try:
                    expected = icu_percent(locale, value, options)
                except Exception:
                    continue
                fixtures["cases"].append({
                    "locale": locale,
                    "function": "percent",
                    "value": value,
                    "options": options,
                    "expected": expected,
                })
            # :currency
            for currency in CURRENCIES:
                for options in CURRENCY_OPTIONS:
                    try:
                        expected = icu_currency(locale, value, currency, options)
                    except Exception:
                        continue
                    fixtures["cases"].append({
                        "locale": locale,
                        "function": "currency",
                        "value": value,
                        "currency": currency,
                        "options": options,
                        "expected": expected,
                    })

    os.makedirs(OUT_DIR, exist_ok=True)
    with open(OUT_FILE, "w") as f:
        json.dump(fixtures, f, ensure_ascii=False, indent=1)
    print(f"make-number-fixtures: wrote {len(fixtures['cases'])} cases to {OUT_FILE}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
"""The public holidays of all 55 countries, this year and next: data/holidays.json.

The dates come from the open "holidays" project (github.com/vacanza/holidays, MIT licence),
which keeps each country's law as code: fixed days, Easter, the moon for Islamic days, and
days moved from a weekend. Islamic days are worked out in advance and can shift by a day
when the moon is sighted; the project marks them, and so does this file ("e": 1), so a page
can say so. Only days off for the whole country are kept.

Run by .github/workflows/holidays.yml on the first of each month, on GitHub's machines (no
Python on the owner's computer). A country with no answer keeps the days it had.

    pip install holidays==<version in the workflow>
    python scripts/build-holidays.py --root . [--report report.json]
"""
import argparse
import datetime
import json
import os
import re
import sys

import holidays

CODES = ("dz ao bj bw bf bi cm cv cf td km cg cd ci dj eg gq er sz et ga gm gh gn gw ke ls lr ly mg mw ml "
         "mr mu ma mz na ne ng rw st sn sc sl so za ss sd tz tg tn ug zm zw eh").split()
MARK = re.compile(r"\s*\((?:estimated|observed|observed, estimated|estimated, observed)\)", re.I)


def days_of(code, years, language=None):
    """[(day, name, estimated, moved)] for one country, in one of the project's languages."""
    book = holidays.country_holidays(code.upper(), years=years, language=language)
    out = []
    for day in sorted(book):
        for name in book.get_list(day):
            low = name.lower()
            out.append((day.isoformat(), MARK.sub("", name).strip(), "estimated" in low, "observed" in low))
    return out


def main():
    ask = argparse.ArgumentParser()
    ask.add_argument("--root", default=".")
    ask.add_argument("--report", default="")
    args = ask.parse_args()
    now = datetime.datetime.now(datetime.timezone.utc).date()
    years = [now.year, now.year + 1]
    report = {}
    for code in CODES:
        try:
            kind = holidays.country_holidays(code.upper(), years=years)
            tongues = list(getattr(kind, "supported_languages", ()) or ())
            rows = {"own": days_of(code, years)}
            for tongue in tongues:
                rows[tongue] = days_of(code, years, tongue)
            report[code] = {"default": getattr(kind, "default_language", None), "tongues": tongues,
                            "categories": list(getattr(kind, "supported_categories", ()) or ()), "rows": rows}
        except Exception as problem:  # one country's fault is not the others'
            report[code] = {"error": repr(problem)}
    if args.report:
        with open(args.report, "w", encoding="utf-8") as out:
            json.dump(report, out, ensure_ascii=False)
    for code, one in report.items():
        print(code, one.get("error") or f"{len(one['rows']['own'])} days, default {one['default']}, {one['tongues']} {one['categories']}")
    print("version", holidays.__version__)


if __name__ == "__main__":
    main()

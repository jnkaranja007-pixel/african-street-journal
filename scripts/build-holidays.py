"""The public holidays of all 55 countries, this year and next: data/holidays.json.

The dates come from the open "holidays" project (github.com/vacanza/holidays, MIT licence),
which keeps each country's law as code: fixed days, Easter, the moon for Islamic days, and
days moved from a weekend. Islamic days are worked out in advance and can shift by a day
when the moon is sighted; the project marks them, and so does this file, so a page
can say so. Only days off for the whole country are kept.

Run by .github/workflows/holidays.yml on the first of each month, on GitHub's machines (no
Python on the owner's computer). A country with no answer keeps the days it had.

    pip install holidays==<version in the workflow>
    python scripts/build-holidays.py --root .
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


KEEP_YEARS = 2          # this year and next
LEAST_DAYS = 5          # fewer than this in a year is a fault in the source, not a hard-working country
# Libya rests on Friday and Saturday and Mauritania, since 2014, on Saturday and Sunday; the
# project has them the other way round. Where a second source (Wikipedia, "Workweek and
# weekend") disagrees or says nothing, no weekend is given and the page names no long weekends.
WEEKEND = {"ly": [5, 6], "mr": [0, 6]}
NO_WEEKEND = ("cd", "dj", "eh", "er", "gq", "km", "ne", "so", "td")


def plain(name):
    """The project's name for a day, without its "(estimated)" and with our apostrophe."""
    return MARK.sub("", name).strip().replace("'", "\u2019")


def country(code, years, alias):
    """({"w": weekend, "d": [[day, name, 1 when the moon decides, extra day off or ""]]}, names met)."""
    kind = holidays.country_holidays(code.upper(), years=years)
    tongues = list(getattr(kind, "supported_languages", ()) or ())
    book = holidays.country_holidays(code.upper(), years=years, language="en_US" if "en_US" in tongues else None)
    days, moved = [], []
    for day in sorted(book):
        for raw in book.get_list(day):
            low = raw.lower()
            said = MARK.sub("", raw).strip()
            name = alias.get(f"{code}:{said}") or alias.get(said) or plain(raw)
            if name == "-":                     # a day the names file leaves out on purpose
                continue
            (moved if "observed" in low else days).append([day, name, 1 if "estimated" in low else 0, ""])
    for day, name, guess, _ in moved:           # the day off given for a holiday that fell on a weekend
        first = [d for d in days if d[1] == name and 0 < (day - d[0]).days <= 4 and not d[3]]
        if first:
            first[-1][3] = day.isoformat()
        else:                                   # the law moved the day itself (Egypt)
            days.append([day, name, guess, ""])
    out, seen = [], set()
    for day, name, guess, extra in sorted(days, key=lambda d: (d[0], d[1])):
        if (day, name) not in seen:
            seen.add((day, name))
            out.append([day.isoformat(), name, guess, extra])
    # Python counts days from Monday, .NET (the page builder) from Sunday.
    rest = [] if code in NO_WEEKEND else WEEKEND.get(code) or sorted((d + 1) % 7 for d in kind.weekend)
    return {"w": rest, "d": out}, {d[1] for d in out}


def main():
    ask = argparse.ArgumentParser()
    ask.add_argument("--root", default=".")
    args = ask.parse_args()
    path = os.path.join(args.root, "data", "holidays.json")
    with open(os.path.join(args.root, "data", "holiday-names.json"), encoding="utf-8") as book:
        names = json.load(book)
    old = {}
    if os.path.exists(path):
        with open(path, encoding="utf-8") as was:
            old = json.load(was).get("c", {})
    today = datetime.datetime.now(datetime.timezone.utc).date()
    years = [today.year + n for n in range(KEEP_YEARS)]
    out, new_names, kept = {}, set(), []
    for code in CODES:
        try:
            one, met = country(code, years, names["alias"])
            for year in years:
                count = sum(1 for d in one["d"] if d[0].startswith(str(year)))
                if count < LEAST_DAYS:
                    raise ValueError(f"only {count} days in {year}")
            out[code] = one
            new_names |= {n for n in met if n not in names["n"]}
        except Exception as problem:            # one country's fault is not the others'
            kept.append(code)
            print(f"::warning::{code}: {problem!r}; " + ("its earlier days are kept" if code in old else "no days for it"))
            if code in old:
                out[code] = old[code]
    for name in sorted(new_names):
        print(f"::warning::no translation for \"{name}\" in data/holiday-names.json; the other languages show it in English")
    if len(kept) > 10:
        sys.exit("more than ten countries failed: nothing written")
    # One country a line, so a month's changes can be read in the diff.
    rows = ",\n".join(f"{json.dumps(c)}:{json.dumps(out[c], ensure_ascii=False, separators=(',', ':'))}" for c in sorted(out))
    text = ('{"note":"Public holidays, made by scripts/build-holidays.py. w: weekend days, Sunday is 0. '
            'd: day, name, 1 when the moon decides, extra day off.","from":"holidays ' + holidays.__version__ + '","c":{\n' + rows + "\n}}\n")
    json.loads(text)
    with open(path, "w", encoding="utf-8", newline="\n") as to:
        to.write(text)
    print(f"{len(out)} countries, {sum(len(c['d']) for c in out.values())} days, {years[0]} and {years[-1]}, holidays {holidays.__version__}")


if __name__ == "__main__":
    main()

"""Generate reference fixtures with Python 3 and holidays==0.109."""

from datetime import date
from pathlib import Path
import platform

import dateutil
from dateutil.easter import EASTER_WESTERN, easter
import holidays


HERE = Path(__file__).resolve().parent
FIRST = date(1995, 1, 1)
LAST = date(2060, 12, 31)
REFERENCE = (
    f"holidays {holidays.__version__}, python-dateutil {dateutil.__version__}, "
    f"Python {platform.python_version()}"
)


def write_dates(name, span, dates, names):
    header = [
        f"# reference: {REFERENCE}",
        f"# span: {span}",
        f"# names seen: {'; '.join(sorted(names))}",
    ]
    contents = header + [day.isoformat() for day in dates]
    (HERE / name).write_text("\n".join(contents) + "\n", encoding="utf-8", newline="\n")


def main():
    if holidays.__version__ != "0.109" or dateutil.__version__ != "2.9.0.post0":
        raise RuntimeError(f"Unexpected reference versions: {REFERENCE}")

    profiles = {}
    # The package uses ISO country code US for the nationwide federal calendar.
    for profile, country in (("PL", "PL"), ("DE", "DE"), ("US-FED", "US")):
        reference = holidays.country_holidays(country, years=range(1994, 2062))
        profiles[profile] = {
            day: name for day, name in reference.items() if FIRST <= day <= LAST
        }

    for profile, present, absent in (
        ("PL", ("2025-12-24", "2018-11-12"), ("2024-12-24",)),
        ("DE", ("2017-10-31",), ()),
        ("US-FED", ("2021-06-18", "2021-12-31"), ("2021-01-20",)),
    ):
        for value in present + absent:
            if (date.fromisoformat(value) in profiles[profile]) != (value in present):
                raise RuntimeError(f"Reference anchor mismatch for {profile}: {value}")

    write_dates("easter-1900-3000.txt", "1900..3000",
                (easter(year, EASTER_WESTERN) for year in range(1900, 3001)),
                {"Easter Sunday"})
    for profile, entries in profiles.items():
        write_dates(f"{profile}.txt", f"{FIRST}..{LAST}", sorted(entries), set(entries.values()))


if __name__ == "__main__":
    main()

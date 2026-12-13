"""Профиль tpch.tiny: счётчики, суммы, даты и базовый Q9."""
from __future__ import annotations

import argparse
import datetime as dt
import json
import sys
from decimal import Decimal

from lib.env import ROOT, load_env, trino_url
from lib.trino import TrinoClient

TABLES = ["region", "nation", "customer", "supplier", "part", "partsupp", "orders", "lineitem"]
Q9_SQL = """
SELECT n.name AS nation,
       extract(year FROM o.orderdate) AS o_year,
       CAST(sum(CAST(l.extendedprice AS DECIMAL(18,2)) * (1 - CAST(l.discount AS DECIMAL(18,2)))
                - CAST(ps.supplycost AS DECIMAL(18,2)) * CAST(l.quantity AS DECIMAL(18,2)))
            AS DECIMAL(38,2)) AS amount
FROM tpch.tiny.part p
JOIN tpch.tiny.lineitem l ON p.partkey = l.partkey
JOIN tpch.tiny.supplier s ON s.suppkey = l.suppkey
JOIN tpch.tiny.partsupp ps ON ps.partkey = l.partkey AND ps.suppkey = l.suppkey
JOIN tpch.tiny.orders o ON o.orderkey = l.orderkey
JOIN tpch.tiny.nation n ON s.nationkey = n.nationkey
JOIN tpch.tiny.region r ON n.regionkey = r.regionkey
WHERE r.name = 'EUROPE' AND p.name LIKE '%green%'
GROUP BY n.name, extract(year FROM o.orderdate)
ORDER BY n.name, o_year
"""


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true", help="записать tests/expected_profile.json")
    args = parser.parse_args(argv)
    env = load_env()
    trino = TrinoClient(trino_url(env=env), user=env["TRINO_USER"])
    trino.wait_ready(120)

    counts = {name: int(trino.scalar(f"SELECT count(*) FROM tpch.tiny.{name}")) for name in TABLES}
    sums = {
        "totalprice": trino.scalar("SELECT CAST(sum(totalprice) AS DECIMAL(38,2)) FROM tpch.tiny.orders"),
        "extendedprice": trino.scalar("SELECT CAST(sum(extendedprice) AS DECIMAL(38,2)) FROM tpch.tiny.lineitem"),
    }
    date_rows = trino.execute(
        "SELECT orderdate, count(*) AS orders FROM tpch.tiny.orders GROUP BY orderdate ORDER BY orderdate"
    ).rows
    dates = [(dt.date.fromisoformat(str(row[0])), int(row[1])) for row in date_rows]
    date_set = {d for d, _ in dates}
    min_date = min(date_set)
    max_date = max(date_set)
    empty_candidate = None
    cursor = min_date
    while cursor <= max_date:
        if cursor not in date_set:
            empty_candidate = cursor
            break
        cursor += dt.timedelta(days=1)
    top = sorted(dates, key=lambda item: (-item[1], item[0]))[:3]
    demo_dates = [str(d) for d, _ in top]
    boundary = [
        str(d)
        for d, _ in dates
        if (d.month == 12 and d.day == 31) or (d.month == 1 and d.day == 1)
    ][:4]

    q9_rows = trino.execute(Q9_SQL).rows
    q9_groups = [{"nation": row[0], "year": int(row[1]), "amount": str(row[2])} for row in q9_rows]
    total_q9 = str(sum((Decimal(str(row[2])) for row in q9_rows), start=Decimal(0)))
    profile = {
        "generated_from": "tpch.tiny",
        "counts": counts,
        "sums": sums,
        "date_stats": {
            "min": str(min_date),
            "max": str(max_date),
            "distinct": len(dates),
            "top": [{"date": str(d), "orders": n} for d, n in top],
            "empty_candidate": None if empty_candidate is None else str(empty_candidate),
            "year_boundary": boundary,
        },
        "demo_dates": demo_dates,
        "q9_baseline": {"rows": len(q9_rows), "groups": q9_groups, "total_amount": total_q9},
    }
    print(json.dumps(profile, ensure_ascii=False, indent=2))
    if args.write:
        out = ROOT / "tests" / "expected_profile.json"
        out.write_text(json.dumps(profile, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"\nЗаписано: {out.relative_to(ROOT)}")
        md = ROOT / "docs" / "evidence" / "profile_tiny.md"
        md.parent.mkdir(parents=True, exist_ok=True)
        md.write_text(
            "# Профиль tpch.tiny\n\n"
            f"- Строки: {counts}\n"
            f"- Суммы: {sums}\n"
            f"- Даты: {min_date} .. {max_date}, различных {len(dates)}\n"
            f"- Демонстрационные даты: {demo_dates}\n"
            f"- Пустая дата: {empty_candidate}\n"
            f"- Q9 (EUROPE, green): строк {len(q9_rows)}, итог {total_q9}\n",
            encoding="utf-8",
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())

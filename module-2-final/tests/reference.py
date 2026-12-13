"""Независимый эталон источника: счётчики и суммы без хешей загрузчика."""
from __future__ import annotations

from decimal import Decimal

RELATIONS = ["region", "nation", "customer", "supplier", "part", "partsupp", "orders", "lineitem"]


def _ctes(dates: list[str] | None) -> str:
    if dates:
        order_filter = "o.orderdate IN (" + ", ".join(f"DATE '{d}'" for d in dates) + ")"
        line_filter = "l.orderkey IN (SELECT orderkey FROM sel_orders)"
        cust_filter = "c.custkey IN (SELECT custkey FROM sel_orders)"
        supp_filter = "s.suppkey IN (SELECT suppkey FROM sel_lineitem)"
        part_filter = "p.partkey IN (SELECT partkey FROM sel_lineitem)"
    else:
        order_filter = line_filter = cust_filter = supp_filter = part_filter = "TRUE"
    return f"""WITH sel_orders AS (
  SELECT o.orderkey, o.custkey, o.totalprice FROM tpch.tiny.orders o WHERE {order_filter}
),
sel_lineitem AS (
  SELECT l.* FROM tpch.tiny.lineitem l WHERE {line_filter}
),
sel_customer AS (
  SELECT c.* FROM tpch.tiny.customer c WHERE {cust_filter}
),
sel_supplier AS (
  SELECT s.* FROM tpch.tiny.supplier s WHERE {supp_filter}
),
sel_part AS (
  SELECT p.* FROM tpch.tiny.part p WHERE {part_filter}
),
sel_partsupp AS (
  SELECT ps.* FROM tpch.tiny.partsupp ps
  WHERE {('TRUE' if dates is None else 'EXISTS (SELECT 1 FROM sel_lineitem l WHERE l.partkey = ps.partkey AND l.suppkey = ps.suppkey)')}
),
sel_nation AS (
  SELECT n.* FROM tpch.tiny.nation n
  WHERE {('TRUE' if dates is None else 'n.nationkey IN (SELECT nationkey FROM sel_customer UNION SELECT nationkey FROM sel_supplier)')}
),
sel_region AS (
  SELECT r.* FROM tpch.tiny.region r
  WHERE {('TRUE' if dates is None else 'r.regionkey IN (SELECT regionkey FROM sel_nation)')}
)"""


def relation_counts(trino, dates: list[str] | None = None) -> dict[str, int]:
    sql = _ctes(dates) + """
SELECT 'region', count(*) FROM sel_region
UNION ALL SELECT 'nation', count(*) FROM sel_nation
UNION ALL SELECT 'customer', count(*) FROM sel_customer
UNION ALL SELECT 'supplier', count(*) FROM sel_supplier
UNION ALL SELECT 'part', count(*) FROM sel_part
UNION ALL SELECT 'partsupp', count(*) FROM sel_partsupp
UNION ALL SELECT 'orders', count(*) FROM sel_orders
UNION ALL SELECT 'lineitem', count(*) FROM sel_lineitem
ORDER BY 1"""
    return {str(row[0]): int(row[1]) for row in trino.execute(sql).rows}


def relation_sums(trino, dates: list[str] | None = None) -> dict[str, str]:
    sql = _ctes(dates) + """
SELECT
  (SELECT CAST(sum(totalprice) AS DECIMAL(38,2)) FROM sel_orders) AS totalprice,
  (SELECT CAST(sum(extendedprice) AS DECIMAL(38,2)) FROM sel_lineitem) AS extendedprice"""
    row = trino.execute(sql).rows[0]
    return {"totalprice": str(row[0]), "extendedprice": str(row[1])}


def customer_without_orders(trino) -> int:
    return int(trino.scalar("""
SELECT count(*) FROM tpch.tiny.customer c
WHERE NOT EXISTS (SELECT 1 FROM tpch.tiny.orders o WHERE o.custkey = c.custkey)
"""))


def sum_decimal(values) -> str:
    return str(sum((Decimal(str(v)) for v in values), start=Decimal(0)))


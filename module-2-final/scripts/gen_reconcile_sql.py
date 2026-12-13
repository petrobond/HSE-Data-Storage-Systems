"""Генерация пошаговой сверки: один INSERT на отношение, чтобы не упереться
в лимит стадий Trino при больших WITH-запросах."""
from __future__ import annotations

import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "sql" / "70_checks" / "20_reconcile.sql"

COMMON = """WITH ctx AS (
  SELECT load_mode, batch_date, run_id FROM postgresql.stg.run_context
),
mode_state AS (
  SELECT EXISTS (
           SELECT 1 FROM postgresql.audit.run_events
           WHERE event = 'COMPLETED' AND load_mode = 'FULL'
         ) OR (SELECT load_mode = 'FULL' FROM ctx) AS is_full
),
days AS (
  SELECT batch_date FROM postgresql.audit.run_events WHERE event = 'COMPLETED' AND load_mode = 'DAY'
  UNION
  SELECT batch_date FROM ctx WHERE load_mode = 'DAY'
),
sel_orders AS (
  SELECT o.orderkey, o.custkey FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state) OR o.orderdate IN (SELECT batch_date FROM days)
)"""

SEL_CUSTOMER = """,
sel_customer AS (
  SELECT c.* FROM tpch.tiny.customer c
  WHERE (SELECT is_full FROM mode_state) OR c.custkey IN (SELECT custkey FROM sel_orders)
),
sel_supplier AS (
  SELECT s.* FROM tpch.tiny.supplier s
  WHERE (SELECT is_full FROM mode_state) OR s.suppkey IN (
    SELECT l.suppkey FROM tpch.tiny.lineitem l
    WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
  )
)"""

SEL_LINEITEM = """,
sel_lineitem AS (
  SELECT l.* FROM tpch.tiny.lineitem l
  WHERE (SELECT is_full FROM mode_state) OR l.orderkey IN (SELECT orderkey FROM sel_orders)
)"""

LAST = {
    "region": """,
last_region AS (
  SELECT parent_hk, name, comment FROM (
    SELECT parent_hk, name, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_region
  ) WHERE rn = 1
)""",
    "nation": """,
last_nation AS (
  SELECT parent_hk, name, comment FROM (
    SELECT parent_hk, name, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_nation
  ) WHERE rn = 1
)""",
    "customer": """,
last_customer AS (
  SELECT parent_hk, name, address, phone, acctbal, mktsegment, comment FROM (
    SELECT parent_hk, name, address, phone, acctbal, mktsegment, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_customer
  ) WHERE rn = 1
)""",
    "supplier": """,
last_supplier AS (
  SELECT parent_hk, name, address, phone, acctbal, comment FROM (
    SELECT parent_hk, name, address, phone, acctbal, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_supplier
  ) WHERE rn = 1
)""",
    "part": """,
last_part AS (
  SELECT parent_hk, name, mfgr, brand, type, size, container, retailprice, comment FROM (
    SELECT parent_hk, name, mfgr, brand, type, size, container, retailprice, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_part
  ) WHERE rn = 1
)""",
    "partsupp": """,
last_partsupp AS (
  SELECT parent_hk, availqty, supplycost, comment FROM (
    SELECT parent_hk, availqty, supplycost, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_partsupp
  ) WHERE rn = 1
)""",
    "orders": """,
last_order AS (
  SELECT parent_hk, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment FROM (
    SELECT parent_hk, orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_order
  ) WHERE rn = 1
)""",
    "lineitem": """,
last_lineitem AS (
  SELECT parent_hk, quantity, extendedprice, discount, tax, returnflag, linestatus,
         shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment FROM (
    SELECT parent_hk, quantity, extendedprice, discount, tax, returnflag, linestatus,
           shipdate, commitdate, receiptdate, shipinstruct, shipmode, comment,
           row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) AS rn
    FROM postgresql.dds.sat_lineitem
  ) WHERE rn = 1
)""",
}
EXP = {
    "region": """
  SELECT r.regionkey, r.name, r.comment
  FROM tpch.tiny.region r
  WHERE (SELECT is_full FROM mode_state)
     OR r.regionkey IN (
       SELECT n.regionkey FROM tpch.tiny.nation n
       WHERE (SELECT is_full FROM mode_state)
          OR n.nationkey IN (
            SELECT nationkey FROM sel_customer
            UNION
            SELECT nationkey FROM sel_supplier
          )
     )
""",
    "nation": """
  SELECT n.nationkey, n.name, n.regionkey, n.comment
  FROM tpch.tiny.nation n
  WHERE (SELECT is_full FROM mode_state)
     OR n.nationkey IN (
       SELECT nationkey FROM sel_customer
       UNION
       SELECT nationkey FROM sel_supplier
     )
""",
    "customer": """
  SELECT c.custkey, c.name, c.address, c.nationkey, c.phone,
         CAST(c.acctbal AS DECIMAL(18,2)) AS acctbal, c.mktsegment, c.comment
  FROM tpch.tiny.customer c
  WHERE (SELECT is_full FROM mode_state)
     OR c.custkey IN (SELECT custkey FROM sel_orders)
""",
    "supplier": """
  SELECT s.suppkey, s.name, s.address, s.nationkey, s.phone,
         CAST(s.acctbal AS DECIMAL(18,2)) AS acctbal, s.comment
  FROM tpch.tiny.supplier s
  WHERE (SELECT is_full FROM mode_state)
     OR s.suppkey IN (SELECT suppkey FROM sel_lineitem)
""",
    "part": """
  SELECT p.partkey, p.name, p.mfgr, p.brand, p.type, p.size, p.container,
         CAST(p.retailprice AS DECIMAL(18,2)) AS retailprice, p.comment
  FROM tpch.tiny.part p
  WHERE (SELECT is_full FROM mode_state)
     OR p.partkey IN (SELECT partkey FROM sel_lineitem)
""",
    "partsupp": """
  SELECT ps.partkey, ps.suppkey, ps.availqty,
         CAST(ps.supplycost AS DECIMAL(18,2)) AS supplycost, ps.comment
  FROM tpch.tiny.partsupp ps
  WHERE (SELECT is_full FROM mode_state)
     OR EXISTS (
       SELECT 1 FROM sel_lineitem l
       WHERE l.partkey = ps.partkey AND l.suppkey = ps.suppkey
     )
""",
    "orders": """
  SELECT o.orderkey, o.custkey, o.orderstatus, CAST(o.totalprice AS DECIMAL(18,2)) AS totalprice,
         o.orderdate, o.orderpriority, o.clerk, o.shippriority, o.comment
  FROM tpch.tiny.orders o
  WHERE (SELECT is_full FROM mode_state)
     OR o.orderdate IN (SELECT batch_date FROM days)
""",
    "lineitem": """
  SELECT l.orderkey, l.partkey, l.suppkey, l.linenumber,
         CAST(l.quantity AS DECIMAL(18,2)) AS quantity,
         CAST(l.extendedprice AS DECIMAL(18,2)) AS extendedprice,
         CAST(l.discount AS DECIMAL(18,2)) AS discount,
         CAST(l.tax AS DECIMAL(18,2)) AS tax,
         l.returnflag, l.linestatus, l.shipdate, l.commitdate, l.receiptdate,
         l.shipinstruct, l.shipmode, l.comment
  FROM sel_lineitem l
""",
}

CUR = {
    "region": """
  SELECT h.regionkey, s.name, s.comment
  FROM postgresql.dds.hub_region h
  JOIN last_region s ON s.parent_hk = h.hk
""",
    "nation": """
  SELECT n.nationkey, s.name, r.regionkey, s.comment
  FROM postgresql.dds.hub_nation n
  JOIN last_nation s ON s.parent_hk = n.hk
  JOIN postgresql.dds.lnk_nation_region l ON l.nation_hk = n.hk
  JOIN postgresql.dds.hub_region r ON r.hk = l.region_hk
""",
    "customer": """
  SELECT c.custkey, s.name, s.address, n.nationkey, s.phone, s.acctbal, s.mktsegment, s.comment
  FROM postgresql.dds.hub_customer c
  JOIN last_customer s ON s.parent_hk = c.hk
  JOIN postgresql.dds.lnk_customer_nation l ON l.customer_hk = c.hk
  JOIN postgresql.dds.hub_nation n ON n.hk = l.nation_hk
""",
    "supplier": """
  SELECT s.suppkey, a.name, a.address, n.nationkey, a.phone, a.acctbal, a.comment
  FROM postgresql.dds.hub_supplier s
  JOIN last_supplier a ON a.parent_hk = s.hk
  JOIN postgresql.dds.lnk_supplier_nation l ON l.supplier_hk = s.hk
  JOIN postgresql.dds.hub_nation n ON n.hk = l.nation_hk
""",
    "part": """
  SELECT p.partkey, s.name, s.mfgr, s.brand, s.type, s.size, s.container, s.retailprice, s.comment
  FROM postgresql.dds.hub_part p
  JOIN last_part s ON s.parent_hk = p.hk
""",
    "partsupp": """
  SELECT p.partkey, s.suppkey, ps.availqty, ps.supplycost, ps.comment
  FROM postgresql.dds.lnk_part_supplier l
  JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk
  JOIN postgresql.dds.hub_supplier s ON s.hk = l.supplier_hk
  JOIN last_partsupp ps ON ps.parent_hk = l.hk
""",
    "orders": """
  SELECT o.orderkey, c.custkey, s.orderstatus, s.totalprice, s.orderdate, s.orderpriority,
         s.clerk, s.shippriority, s.comment
  FROM postgresql.dds.hub_order o
  JOIN last_order s ON s.parent_hk = o.hk
  JOIN postgresql.dds.lnk_order_customer l ON l.order_hk = o.hk
  JOIN postgresql.dds.hub_customer c ON c.hk = l.customer_hk
""",
    "lineitem": """
  SELECT o.orderkey, p.partkey, s.suppkey, l.linenumber,
         li.quantity, li.extendedprice, li.discount, li.tax, li.returnflag, li.linestatus,
         li.shipdate, li.commitdate, li.receiptdate, li.shipinstruct, li.shipmode, li.comment
  FROM postgresql.dds.lnk_lineitem l
  JOIN postgresql.dds.hub_order o ON o.hk = l.order_hk
  JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk
  JOIN postgresql.dds.hub_supplier s ON s.hk = l.supplier_hk
  JOIN last_lineitem li ON li.parent_hk = l.hk
""",
}
def statement(name: str, extra: str, last_name: str) -> str:
    return f"""INSERT INTO postgresql.audit.reconcile_result (run_id, relation, diff_rows, checked_dts)
{COMMON}{extra}{LAST[last_name]},
exp_{name} AS (
{EXP[name]}
),
cur_{name} AS (
{CUR[name]}
),
diff_{name} AS (
  (SELECT * FROM exp_{name} EXCEPT ALL SELECT * FROM cur_{name})
  UNION ALL
  (SELECT * FROM cur_{name} EXCEPT ALL SELECT * FROM exp_{name})
)
SELECT (SELECT run_id FROM ctx), '{name}', count(*), current_timestamp(6)
FROM diff_{name};
"""


def main() -> int:
    specs = [
        ("region", SEL_CUSTOMER, "region"),
        ("nation", SEL_CUSTOMER, "nation"),
        ("customer", "", "customer"),
        ("supplier", SEL_LINEITEM, "supplier"),
        ("part", SEL_LINEITEM, "part"),
        ("partsupp", SEL_LINEITEM, "partsupp"),
        ("orders", "", "orders"),
        ("lineitem", SEL_LINEITEM, "lineitem"),
    ]
    chunks = [
        "-- Сверка восстановленных отношений с источником. Один INSERT на отношение,\n"
        "-- чтобы Trino не упёрся в лимит стадий. Ожидание: FULL, если был успешный\n"
        "-- FULL или текущий режим FULL; иначе успешные DAY и текущая дата.\n"
    ]
    chunks.extend(statement(*spec) for spec in specs)
    chunks.append(
        "-- Остановка при любом расхождении; при успехе результат 1.\n"
        "SELECT CAST(MAX(CASE WHEN diff_rows = 0 THEN '1' ELSE 'RECONCILIATION FAILED' END) AS BIGINT)\n"
        "FROM postgresql.audit.reconcile_result\n"
        "WHERE run_id = (SELECT run_id FROM postgresql.stg.run_context);\n"
    )
    OUT.write_text("\n".join(chunks), encoding="utf-8")
    print(f"Записано: {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())



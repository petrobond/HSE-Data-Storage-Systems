"""Обязательные проверки M/D/F на полной загрузке."""
from __future__ import annotations

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import hash_reference as hr  # noqa: E402
import model  # noqa: E402
import reference  # noqa: E402
from framework import Report  # noqa: E402
from scenarios.common import ScenarioEnv  # noqa: E402


def run_full(report: Report, env: ScenarioEnv) -> None:
    schema = model.expected_schema()
    expected_cols = {
        (t["schema"], t["name"], c["name"], c["type"], "YES" if c["nullable"] else "NO")
        for t in schema["tables"] for c in t["columns"]
    }
    actual_cols = {
        (row[0], row[1], row[2], row[3], row[4])
        for row in env.trino.execute(
            "SELECT table_schema, table_name, column_name, data_type, is_nullable "
            "FROM postgresql.information_schema.columns "
            "WHERE table_schema IN ('stg', 'dds', 'audit')"
        ).rows
    }
    report.check("D1", "схема stg/dds/audit совпадает с expected_schema.json",
                 (len(expected_cols), 0, 0),
                 (len(actual_cols), len(expected_cols - actual_cols), len(actual_cols - expected_cols)),
                 [f"missing={sorted(expected_cols - actual_cols)[:5]}",
                  f"extra={sorted(actual_cols - expected_cols)[:5]}"])
    dds_tables = int(env.trino.scalar(
        "SELECT count(*) FROM postgresql.information_schema.tables WHERE table_schema='dds'"
    ))
    report.check("D1", "в dds ровно 20 base table", 20, dds_tables)

    profile = model.expected_profile()
    staging = {name: env.counts()[f"stg.{name}"] for name in reference.RELATIONS}
    report.check("F1", "staging FULL совпадает со счётчиками профиля", profile["counts"], staging)
    rejects = int(env.trino.scalar(
        "SELECT count(*) FROM postgresql.audit.rejects WHERE run_id = "
        "(SELECT run_id FROM postgresql.stg.run_context)"
    ))
    report.check("F1", "нет отклонённых строк на tiny", 0, rejects)

    expected_counts = reference.relation_counts(env.trino, None)
    actual_counts = env.relation_counts()
    report.check("F2", "восстановленные отношения совпадают по числу строк", expected_counts, actual_counts)
    expected_sums = reference.relation_sums(env.trino, None)
    report.check("F2", "суммы totalprice/extendedprice совпадают", expected_sums, env.dd_sums())
    source_without = reference.customer_without_orders(env.trino)
    report.check("F2", "клиенты без заказов присутствуют в DDS", source_without, env.customers_without_orders_dds())

    diffs = env.reconcile_diff()
    report.check("F2", "audit.reconcile_result: все отношения без расхождений", {k: 0 for k in diffs}, diffs)

    field_map = schema["field_map"]
    report.check("M1", "field_map покрывает 61 исходное поле", 61, len(field_map))
    missing_fields = [item for item in field_map if item["source"] not in reference.RELATIONS]
    report.check("M1", "field_map ссылается только на 8 отношений источника", 0, len(missing_fields))

    constraint_expected = model.expected_constraint_count()
    constraint_actual = int(env.trino.scalar(
        "SELECT cnt FROM TABLE(postgresql.system.query(query => '"
        "SELECT count(*) AS cnt FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace "
        "WHERE n.nspname = ''dds'''))"
    ))
    report.check("D3", "число физических ограничений dds", constraint_expected, constraint_actual)

    decimal_type = env.trino.scalar(
        "SELECT data_type FROM postgresql.information_schema.columns "
        "WHERE table_schema='dds' AND table_name='sat_lineitem' AND column_name='extendedprice'"
    )
    ts_type = env.trino.scalar(
        "SELECT data_type FROM postgresql.information_schema.columns "
        "WHERE table_schema='dds' AND table_name='sat_lineitem' AND column_name='load_dts'"
    )
    report.check("D2", "тип денежной суммы", "decimal(18,2)", decimal_type)
    report.check("D2", "тип времени наблюдения", "timestamp(6) with time zone", ts_type)
    # M3: независимый пересчёт ключей и hashdiff.
    hub_bad = []
    for hub, bk in [("hub_region", "regionkey"), ("hub_nation", "nationkey"),
                    ("hub_customer", "custkey"), ("hub_supplier", "suppkey"),
                    ("hub_part", "partkey"), ("hub_order", "orderkey")]:
        for row in env.trino.execute(f"SELECT {bk}, hk FROM postgresql.dds.{hub}").rows:
            expected = hr.hub_hk(hub, [int(row[0])])
            if expected != row[1]:
                hub_bad.append((hub, row[0], row[1], expected))
    report.check("M3", "hk всех хабов совпадают с hashlib", 0, len(hub_bad), [str(x) for x in hub_bad[:5]])

    link_bad = []
    for row in env.trino.execute(
        "SELECT o.orderkey, p.partkey, s.suppkey, l.linenumber, l.hk "
        "FROM postgresql.dds.lnk_lineitem l "
        "JOIN postgresql.dds.hub_order o ON o.hk=l.order_hk "
        "JOIN postgresql.dds.hub_part p ON p.hk=l.part_hk "
        "JOIN postgresql.dds.hub_supplier s ON s.hk=l.supplier_hk"
    ).rows:
        expected = hr.link_hk("lnk_lineitem", [int(row[0]), int(row[1]), int(row[2]), int(row[3])])
        if expected != row[4]:
            link_bad.append((row, expected))
    report.check("M3", "hk lnk_lineitem совпадают с hashlib", 0, len(link_bad), [str(x) for x in link_bad[:5]])

    sat_checks = {
        "sat_region": ("name, comment", ["name", "comment"]),
        "sat_nation": ("name, comment", ["name", "comment"]),
        "sat_customer": ("name, address, phone, acctbal, mktsegment, comment",
                         ["name", "address", "phone", "acctbal", "mktsegment", "comment"]),
        "sat_supplier": ("name, address, phone, acctbal, comment", ["name", "address", "phone", "acctbal", "comment"]),
        "sat_part": ("name, mfgr, brand, type, size, container, retailprice, comment",
                     ["name", "mfgr", "brand", "type", "size", "container", "retailprice", "comment"]),
        "sat_partsupp": ("availqty, supplycost, comment", ["availqty", "supplycost", "comment"]),
        "sat_order": ("orderstatus, totalprice, orderdate, orderpriority, clerk, shippriority, comment",
                      ["orderstatus", "totalprice", "orderdate", "orderpriority", "clerk", "shippriority", "comment"]),
        "sat_lineitem": ("quantity, extendedprice, discount, tax, returnflag, linestatus, shipdate, commitdate, "
                         "receiptdate, shipinstruct, shipmode, comment",
                         ["quantity", "extendedprice", "discount", "tax", "returnflag", "linestatus", "shipdate",
                          "commitdate", "receiptdate", "shipinstruct", "shipmode", "comment"]),
    }
    sat_bad = []
    for sat, (columns, fields) in sat_checks.items():
        for row in env.trino.execute(f"SELECT {columns}, hashdiff FROM postgresql.dds.{sat}").rows:
            expected = hr.hashdiff(sat, list(row[:-1]))
            if expected != row[-1]:
                sat_bad.append((sat, expected, row[-1]))
    report.check("M3", "hashdiff всех сателлитов совпадают с hashlib", 0, len(sat_bad), [str(x) for x in sat_bad[:5]])

    pair_missing = int(env.trino.scalar(
        "SELECT count(*) FROM postgresql.dds.lnk_lineitem l "
        "LEFT JOIN postgresql.dds.lnk_part_supplier p "
        "ON p.part_hk = l.part_hk AND p.supplier_hk = l.supplier_hk "
        "WHERE p.hk IS NULL"
    ))
    report.check("M2", "каждая позиция ссылается на существующую пару part_supplier", 0, pair_missing)
    duplicate_hk = int(env.trino.scalar(
        "SELECT (SELECT count(*) - count(DISTINCT hk) FROM postgresql.dds.hub_order) + "
        "(SELECT count(*) - count(DISTINCT hk) FROM postgresql.dds.lnk_lineitem)"
    ))
    report.check("M2", "нет совпавших hk у разных ключей", 0, duplicate_hk)

    report.check("D3", "режим ограничений physical зафиксирован", "physical",
                 "physical" if constraint_actual > 0 else "logical")


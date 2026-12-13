"""Экспорт ожидаемой схемы из живого стенда в tests/expected_schema.json.

JSON фиксирует имена, типы, обязательность и физические ограничения. После
генерации файл коммитится и используется тестами D1 и генератором проверки схемы.
"""
from __future__ import annotations

import argparse
import json
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "src"))

from lib.env import ROOT, load_env, trino_url  # noqa: E402
from lib.trino import TrinoClient  # noqa: E402


def field_map() -> list[dict[str, str]]:
    mapping: list[dict[str, str]] = []

    def add(source: str, fields: list[tuple[str, str]]) -> None:
        for field, target in fields:
            mapping.append({"source": source, "field": field, "target": target})

    add("region", [("regionkey", "dds.hub_region.regionkey"), ("name", "dds.sat_region.name"), ("comment", "dds.sat_region.comment")])
    add("nation", [("nationkey", "dds.hub_nation.nationkey"), ("name", "dds.sat_nation.name"),
                   ("regionkey", "dds.lnk_nation_region.region_hk"), ("comment", "dds.sat_nation.comment")])
    add("customer", [("custkey", "dds.hub_customer.custkey"), ("name", "dds.sat_customer.name"),
                     ("address", "dds.sat_customer.address"), ("nationkey", "dds.lnk_customer_nation.nation_hk"),
                     ("phone", "dds.sat_customer.phone"), ("acctbal", "dds.sat_customer.acctbal"),
                     ("mktsegment", "dds.sat_customer.mktsegment"), ("comment", "dds.sat_customer.comment")])
    add("supplier", [("suppkey", "dds.hub_supplier.suppkey"), ("name", "dds.sat_supplier.name"),
                     ("address", "dds.sat_supplier.address"), ("nationkey", "dds.lnk_supplier_nation.nation_hk"),
                     ("phone", "dds.sat_supplier.phone"), ("acctbal", "dds.sat_supplier.acctbal"),
                     ("comment", "dds.sat_supplier.comment")])
    add("part", [("partkey", "dds.hub_part.partkey"), ("name", "dds.sat_part.name"), ("mfgr", "dds.sat_part.mfgr"),
                 ("brand", "dds.sat_part.brand"), ("type", "dds.sat_part.type"), ("size", "dds.sat_part.size"),
                 ("container", "dds.sat_part.container"), ("retailprice", "dds.sat_part.retailprice"),
                 ("comment", "dds.sat_part.comment")])
    add("partsupp", [("partkey", "dds.lnk_part_supplier.part_hk"), ("suppkey", "dds.lnk_part_supplier.supplier_hk"),
                     ("availqty", "dds.sat_partsupp.availqty"), ("supplycost", "dds.sat_partsupp.supplycost"),
                     ("comment", "dds.sat_partsupp.comment")])
    add("orders", [("orderkey", "dds.hub_order.orderkey"), ("custkey", "dds.lnk_order_customer.customer_hk"),
                   ("orderstatus", "dds.sat_order.orderstatus"), ("totalprice", "dds.sat_order.totalprice"),
                   ("orderdate", "dds.sat_order.orderdate"), ("orderpriority", "dds.sat_order.orderpriority"),
                   ("clerk", "dds.sat_order.clerk"), ("shippriority", "dds.sat_order.shippriority"),
                   ("comment", "dds.sat_order.comment")])
    add("lineitem", [("orderkey", "dds.lnk_lineitem.order_hk"), ("partkey", "dds.lnk_lineitem.part_hk"),
                     ("suppkey", "dds.lnk_lineitem.supplier_hk"), ("linenumber", "dds.lnk_lineitem.linenumber"),
                     ("quantity", "dds.sat_lineitem.quantity"), ("extendedprice", "dds.sat_lineitem.extendedprice"),
                     ("discount", "dds.sat_lineitem.discount"), ("tax", "dds.sat_lineitem.tax"),
                     ("returnflag", "dds.sat_lineitem.returnflag"), ("linestatus", "dds.sat_lineitem.linestatus"),
                     ("shipdate", "dds.sat_lineitem.shipdate"), ("commitdate", "dds.sat_lineitem.commitdate"),
                     ("receiptdate", "dds.sat_lineitem.receiptdate"), ("shipinstruct", "dds.sat_lineitem.shipinstruct"),
                     ("shipmode", "dds.sat_lineitem.shipmode"), ("comment", "dds.sat_lineitem.comment")])
    return mapping


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)
    env = load_env()
    trino = TrinoClient(trino_url(env=env), user=env["TRINO_USER"])
    trino.wait_ready(120)
    rows = trino.execute(
        "SELECT table_schema, table_name, column_name, data_type, is_nullable "
        "FROM postgresql.information_schema.columns "
        "WHERE table_schema IN ('stg', 'dds', 'audit') "
        "ORDER BY table_schema, table_name, ordinal_position"
    ).rows
    tables: dict[tuple[str, str], dict] = {}
    for schema, table, column, data_type, nullable in rows:
        key = (schema, table)
        entry = tables.setdefault(key, {"schema": schema, "name": table, "columns": [], "constraints": []})
        entry["columns"].append({"name": column, "type": data_type, "nullable": nullable == "YES"})
    constraints = trino.execute(
        "SELECT * FROM TABLE(postgresql.system.query(query => '"
        "SELECT c.conname, c.contype, c.conrelid::regclass::text AS table_name, "
        "pg_get_constraintdef(c.oid) AS definition "
        "FROM pg_constraint c JOIN pg_namespace n ON n.oid = c.connamespace "
        "WHERE n.nspname = ''dds'''))"
    ).rows
    by_table = {entry["schema"] + "." + entry["name"]: entry for entry in tables.values()}
    for name, contype, table_name, definition in constraints:
        entry = by_table.get(str(table_name))
        if entry is not None:
            entry["constraints"].append({"name": name, "type": contype, "definition": definition})
    payload = {
        "version": 1,
        "snapshot": "tpch.tiny",
        "catalog": "postgresql",
        "tables": sorted(tables.values(), key=lambda item: (item["schema"], item["name"])),
        "field_map": field_map(),
    }
    text = json.dumps(payload, ensure_ascii=False, indent=2) + "\n"
    out = ROOT / "tests" / "expected_schema.json"
    if args.check:
        current = out.read_text(encoding="utf-8") if out.exists() else ""
        if current != text:
            print("FAIL: expected_schema.json отличается от живого стенда", file=sys.stderr)
            return 1
        print("OK: expected_schema.json совпадает")
        return 0
    if args.write:
        out.write_text(text, encoding="utf-8")
        print(f"Записано: {out.relative_to(ROOT)}; таблиц {len(tables)}, полей {len(rows)}, field_map {len(payload['field_map'])}")
    else:
        print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())


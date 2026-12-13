"""X3-X4: контролируемая история цены и Q9 на history-стенде."""
from __future__ import annotations

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "src"))

from lib.psql import PsqlClient  # noqa: E402
from framework import Report  # noqa: E402
from scenarios.common import ROOT, ScenarioEnv  # noqa: E402


def q9_demo(env: ScenarioEnv) -> list[tuple]:
    results = env.trino.execute_file(ROOT / "sql" / "80_demo" / "10_profit_q9.sql")
    return results[-1].result.rows


def profit_germany(env: ScenarioEnv) -> str:
    for row in q9_demo(env):
        if row[0] == "dds" and row[1] == "GERMANY":
            return str(row[3])
    return ""


def version_count(env: ScenarioEnv, partkey: int = 10, suppkey: int = 20) -> int:
    return int(env.trino.scalar(
        "SELECT count(*) FROM postgresql.dds.sat_partsupp s "
        "JOIN postgresql.dds.lnk_part_supplier l ON l.hk = s.parent_hk "
        "JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk "
        "JOIN postgresql.dds.hub_supplier h ON h.hk = l.supplier_hk "
        f"WHERE p.partkey = {partkey} AND h.suppkey = {suppkey}"
    ))


def run_history(report: Report, env: ScenarioEnv, source: PsqlClient) -> None:
    source.psql(file=ROOT / "tests" / "fixtures" / "history_source.sql")
    env.reset()
    env.run_release("FULL")
    report.check("X3", "FULL контрольного примера: строки",
                 {"region": 2, "nation": 3, "customer": 2, "supplier": 2,
                  "part": 1, "partsupp": 2, "orders": 2, "lineitem": 3}, env.relation_counts())
    report.check("X3", "версий пары (10,20) после первого запуска", 1, version_count(env))
    report.check("X3", "прибыль GERMANY после первого запуска", "60.00", profit_germany(env))
    report.check("X3", "у пары (10,21) одна версия", 1, version_count(env, 10, 21))

    source.psql(file=ROOT / "tests" / "fixtures" / "history_update_31.sql")
    env.run_release("FULL")
    report.check("X3", "версий после 31", 2, version_count(env))
    report.check("X3", "прибыль GERMANY после 31", "56.00", profit_germany(env))
    second_run = env.current_run_id
    second_cost = env.trino.scalar(
        "SELECT CAST(max(supplycost) AS varchar) FROM postgresql.dds.sat_partsupp s "
        "JOIN postgresql.dds.lnk_part_supplier l ON l.hk = s.parent_hk "
        "JOIN postgresql.dds.hub_part p ON p.hk = l.part_hk "
        "JOIN postgresql.dds.hub_supplier h ON h.hk = l.supplier_hk "
        "WHERE p.partkey = 10 AND h.suppkey = 20 AND s.run_id = "
        f"'{second_run}'"
    )
    report.check("X3", "версия второго запуска содержит 31", "31.00", second_cost)

    env.run_release("FULL")
    report.check("X3", "повтор без изменения не создаёт версию", 2, version_count(env))
    report.check("X3", "прибыль GERMANY после повтора", "56.00", profit_germany(env))

    source.psql(file=ROOT / "tests" / "fixtures" / "history_update_30.sql")
    env.run_release("FULL")
    report.check("X3", "версий после возврата 30", 3, version_count(env))
    report.check("X3", "прибыль GERMANY после возврата 30", "60.00", profit_germany(env))

    rows = q9_demo(env)
    diff_rows = [row for row in rows if row[0] == "compare_diff_rows"]
    report.check("X4", "Q9 source и DDS совпадают", "0.00", str(diff_rows[0][3]) if diff_rows else "нет строки")
    two_lines = int(env.trino.scalar(
        "SELECT count(*) FROM postgresql.dds.lnk_lineitem l "
        "JOIN postgresql.dds.hub_order o ON o.hk = l.order_hk "
        "WHERE o.orderkey = 100"
    ))
    report.check("M2", "две одинаковые позиции заказа 100 дают два линка", 2, two_lines)
    trace = env.trino.execute_file(ROOT / "sql" / "80_demo" / "30_trace_lineitem.sql")[-1].result.rows
    report.check("X4", "трассировка одной позиции непустая", 1, len(trace))

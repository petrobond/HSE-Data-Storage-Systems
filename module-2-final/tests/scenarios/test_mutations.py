"""X5: контрольные ошибки в изолированных копиях SQL."""
from __future__ import annotations

import pathlib
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "src"))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "fixtures"))

import mutations  # noqa: E402
import hash_reference as hr  # noqa: E402
from framework import Report  # noqa: E402
from lib.sqlsplit import split_statements  # noqa: E402
from scenarios.common import RELEASE, ROOT, ScenarioEnv  # noqa: E402


def write_mutation(name: str) -> pathlib.Path:
    text = RELEASE.read_text(encoding="utf-8")
    out = ROOT / "build" / "mutations" / f"{name}.sql"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(mutations.build(text, name), encoding="utf-8")
    return out


def run_mutated_file(env: ScenarioEnv, mutation: str) -> int:
    path = write_mutation(mutation)
    result = subprocess.run(
        [sys.executable, "src/run_sql.py", "--file", str(path)],
        cwd=str(ROOT), capture_output=True, text=True,
    )
    return result.returncode


def q9_diff(env: ScenarioEnv, mutation: str) -> str:
    path = write_mutation(mutation)
    statements = split_statements(path.read_text(encoding="utf-8"))
    target = [s for s in statements if s.section == "sql/80_demo/10_profit_q9.sql"]
    if not target:
        raise RuntimeError("не найден Q9 в мутации")
    rows = env.trino.execute(target[0].text).rows
    for row in rows:
        if row[0] == "compare_diff_rows":
            return str(row[3])
    return "нет строки сравнения"


def run_mutations(report: Report, env: ScenarioEnv) -> None:
    env.reset()
    env.run_release("FULL")
    report.check("X5", "частичное соединение partsupp ломает Q9", True, q9_diff(env, "partsupp_join_by_partkey") != "0.00")

    for mutation, test_id in [
        ("lineitem_hash_without_linenumber", "M3"),
        ("lineitem_filter_by_shipdate", "J1"),
        ("exclude_customer_without_orders", "F2"),
    ]:
        env.reset()
        code = run_mutated_file(env, mutation)
        detected = code != 0
        if not detected and mutation == "lineitem_hash_without_linenumber":
            rows = env.trino.execute(
                "SELECT o.orderkey, p.partkey, s.suppkey, l.linenumber, l.hk "
                "FROM postgresql.dds.lnk_lineitem l "
                "JOIN postgresql.dds.hub_order o ON o.hk=l.order_hk "
                "JOIN postgresql.dds.hub_part p ON p.hk=l.part_hk "
                "JOIN postgresql.dds.hub_supplier s ON s.hk=l.supplier_hk"
            ).rows
            detected = any(
                row[4] != hr.link_hk("lnk_lineitem", [int(row[0]), int(row[1]), int(row[2]), int(row[3])])
                for row in rows
            )
        report.check("X5", f"мутация {mutation} обнаружена ({test_id})", True, detected)

"""P1: детерминированная сборка и запуск в отдельном Compose-проекте."""
from __future__ import annotations

import os
import pathlib
import subprocess
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "src"))

import model  # noqa: E402
import reference  # noqa: E402
from framework import Report  # noqa: E402
from lib.env import ROOT, load_env  # noqa: E402
from lib.psql import PsqlClient  # noqa: E402
from lib.sqlsplit import split_statements  # noqa: E402
from lib.trino import TrinoClient, TrinoError  # noqa: E402

PROJECT = "module2-release"
COMPOSE = ["docker", "compose", "-f", str(ROOT / "docker" / "compose.yaml"), "-p", PROJECT]
ENV = os.environ.copy()
ENV.update({
    "TRINO_PORT": "8082",
    "TRINO_HISTORY_PORT": "8083",
    "POSTGRES_PORT": "15433",
    "POSTGRES_DB": "warehouse",
    "POSTGRES_USER": "trino",
    "POSTGRES_PASSWORD": "trino",
})


def build(out: pathlib.Path) -> str:
    subprocess.run([sys.executable, "scripts/build_sql.py", "--out", str(out)], cwd=str(ROOT), check=True, env=ENV)
    return (pathlib.Path(str(out) + ".sha256")).read_text(encoding="utf-8").split()[0]


def wait_release(trino: TrinoClient) -> None:
    deadline = time.monotonic() + 240
    while time.monotonic() < deadline:
        try:
            trino.wait_ready(5)
            return
        except TrinoError:
            time.sleep(2)
    raise TrinoError("release Trino не готов")


def run_release(report: Report) -> None:
    first = build(ROOT / "build" / "release_a.sql")
    second = build(ROOT / "build" / "release_b.sql")
    report.check("P1", "две сборки совпадают по SHA-256", first, second)
    release_env = load_env()
    release_env.update({"POSTGRES_PORT": "15433", "POSTGRES_DB": "warehouse"})
    trino = TrinoClient("http://localhost:8082")
    try:
        subprocess.run(COMPOSE + ["up", "-d"], cwd=str(ROOT), check=True, env=ENV,
                       capture_output=True, text=True)
        wait_release(trino)
        pg = PsqlClient(env=release_env, project=PROJECT)
        pg.reset_schemas(db="warehouse")
        text = (ROOT / "dist" / "Бондарев_Петр_Итоговое_ДЗ_модуль_2_DDS_Data_Vault_Trino.sql").read_text(encoding="utf-8")
        for statement in split_statements(text):
            trino.execute(statement.text)
        profile = model.expected_profile()
        staging = {name: int(trino.scalar(f"SELECT count(*) FROM postgresql.stg.{name}")) for name in reference.RELATIONS}
        report.check("P1", "FULL в чистом проекте: staging", profile["counts"], staging)
        diffs = {row[0]: int(row[1]) for row in trino.execute(
            "SELECT relation, diff_rows FROM postgresql.audit.reconcile_result "
            "WHERE run_id=(SELECT run_id FROM postgresql.stg.run_context)"
        ).rows}
        report.check("P1", "FULL в чистом проекте: сверка", {k: 0 for k in diffs}, diffs)

        pg.reset_schemas(db="warehouse")
        day = profile["demo_dates"][0]
        day_text = text.replace("SELECT 'FULL', CAST(NULL AS DATE)", f"SELECT 'DAY', DATE '{day}'", 1)
        for statement in split_statements(day_text):
            trino.execute(statement.text)
        report.check("P1", "DAY в чистом проекте: отношения",
                     reference.relation_counts(trino, [day]),
                     {row[0]: int(row[1]) for row in trino.execute(
                         "SELECT 'region', count(*) FROM postgresql.dds.hub_region "
                         "UNION ALL SELECT 'nation', count(*) FROM postgresql.dds.hub_nation "
                         "UNION ALL SELECT 'customer', count(*) FROM postgresql.dds.hub_customer "
                         "UNION ALL SELECT 'supplier', count(*) FROM postgresql.dds.hub_supplier "
                         "UNION ALL SELECT 'part', count(*) FROM postgresql.dds.hub_part "
                         "UNION ALL SELECT 'partsupp', count(*) FROM postgresql.dds.lnk_part_supplier "
                         "UNION ALL SELECT 'orders', count(*) FROM postgresql.dds.hub_order "
                         "UNION ALL SELECT 'lineitem', count(*) FROM postgresql.dds.lnk_lineitem"
                     ).rows})
        protocol = ROOT / "docs" / "evidence" / "release_protocol.md"
        protocol.write_text(
            "# Релизная проверка\n\n"
            f"- SHA-256 сборки: `{first}`\n"
            f"- Trino: 484, PostgreSQL: 16.16\n"
            f"- FULL staging: `{staging}`\n"
            f"- DAY date: `{day}`\n"
            "- Запуск: отдельный Compose-проект `module2-release`, порты 8082/15433\n",
            encoding="utf-8",
        )
        report.check("P1", "протокол релиза записан", True, protocol.exists())
    finally:
        subprocess.run(COMPOSE + ["down", "-v"], cwd=str(ROOT), env=ENV, capture_output=True, text=True)

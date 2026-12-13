"""F1 negative inputs и D3 физические ограничения."""
from __future__ import annotations

import pathlib
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "src"))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "fixtures"))

import hash_reference as hr  # noqa: E402
from framework import Report  # noqa: E402
from lib.psql import PsqlClient  # noqa: E402
from scenarios.common import RELEASE, ROOT, ScenarioEnv  # noqa: E402


def run_negative(report: Report, env: ScenarioEnv, source: PsqlClient) -> None:
    # D3 требует существующую полную DDS; это единственный полный прогон в сценарии.
    source.psql(file=ROOT / "tests" / "fixtures" / "history_source.sql")
    env.reset()
    env.run_release("FULL")
    # D3: транзакционные попытки нарушения ограничений не меняют данные.
    duplicate = env.psql.psql(
        sql="BEGIN; INSERT INTO dds.hub_region (hk, regionkey, load_dts, record_source, run_id) "
            "SELECT hk, regionkey, load_dts, record_source, run_id FROM dds.hub_region LIMIT 1; ROLLBACK;",
        check=False,
    )
    orphan = env.psql.psql(
        sql="BEGIN; INSERT INTO dds.lnk_nation_region (hk, nation_hk, region_hk, load_dts, record_source, run_id) "
            "VALUES ('x', 'missing-nation', 'missing-region', now(), 'test', 'test'); ROLLBACK;",
        check=False,
    )
    report.check("D3", "дубликат PK отвергнут PostgreSQL", True, duplicate.returncode != 0)
    report.check("D3", "осиротевшая ссылка отвергнута PostgreSQL", True, orphan.returncode != 0)

    try:
        hr.enc(None)
        null_rejected = False
    except ValueError:
        null_rejected = True
    report.check("M3", "NULL в ключе отвергается эталоном", True, null_rejected)

    for fixture in ["rejects_invalid_fk.sql", "rejects_duplicate_pk.sql", "rejects_wrong_pair.sql"]:
        source.psql(file=ROOT / "tests" / "fixtures" / "history_source.sql")
        source.psql(file=ROOT / "tests" / "fixtures" / fixture)
        env.reset()
        result = subprocess.run(
            [sys.executable, "src/run_sql.py", "--trino-url", "http://localhost:8081",
             "--file", str(RELEASE)],
            cwd=str(ROOT), capture_output=True, text=True,
        )
        rejects = env.trino.execute(
            "SELECT reason FROM postgresql.audit.rejects "
            "WHERE run_id = (SELECT run_id FROM postgresql.stg.run_context)"
        ).rows
        report.check("F1", f"негативный вход {fixture} отвергнут с причиной",
                     True, result.returncode != 0 and len(rejects) > 0,
                     [str(row) for row in rejects[:5]])

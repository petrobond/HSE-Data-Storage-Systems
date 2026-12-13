"""Общее окружение сценариев: запуск собранного SQL и снимки DDS."""
from __future__ import annotations

import pathlib
import re
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2] / "src"))

from lib.env import ROOT, load_env, trino_url  # noqa: E402
from lib.psql import PsqlClient  # noqa: E402
from lib.sqlsplit import split_statements  # noqa: E402
from lib.trino import TrinoClient  # noqa: E402

RELEASE = ROOT / "dist" / "Бондарев_Петр_Итоговое_ДЗ_модуль_2_DDS_Data_Vault_Trino.sql"
FULL_RE = re.compile(r"SELECT\s+'FULL'\s*,\s*CAST\(NULL AS DATE\)", re.IGNORECASE)
COUNTED = [
    "stg.region", "stg.nation", "stg.customer", "stg.supplier", "stg.part", "stg.partsupp", "stg.orders", "stg.lineitem",
    "dds.hub_region", "dds.hub_nation", "dds.hub_customer", "dds.hub_supplier", "dds.hub_part", "dds.hub_order",
    "dds.lnk_nation_region", "dds.lnk_customer_nation", "dds.lnk_supplier_nation", "dds.lnk_order_customer",
    "dds.lnk_part_supplier", "dds.lnk_lineitem",
    "dds.sat_region", "dds.sat_nation", "dds.sat_customer", "dds.sat_supplier", "dds.sat_part",
    "dds.sat_partsupp", "dds.sat_order", "dds.sat_lineitem",
]


class ScenarioEnv:
    def __init__(self, history: bool = False, db: str | None = None, trino_url_override: str | None = None):
        self.env = load_env()
        self.trino = TrinoClient(trino_url_override or trino_url(history=history, env=self.env), user=self.env["TRINO_USER"])
        self.psql = PsqlClient(db=db, env=self.env)
        self.db = db or self.env["POSTGRES_DB"]
        self.current_run_id = ""

    def reset(self) -> None:
        self.psql.reset_schemas(db=self.db)
        self.current_run_id = ""

    def _parameterized(self, mode: str, date: str | None) -> str:
        text = RELEASE.read_text(encoding="utf-8")
        replacement = "SELECT 'FULL', CAST(NULL AS DATE)" if mode == "FULL" else f"SELECT 'DAY', DATE '{date}'"
        if not FULL_RE.search(text):
            raise RuntimeError("в собранном файле нет блока параметров")
        return FULL_RE.sub(replacement, text, count=1)

    def run_release(self, mode: str = "FULL", date: str | None = None, file: pathlib.Path | None = None):
        if file is None:
            text = self._parameterized(mode, date)
            statements = split_statements(text)
        else:
            statements = split_statements(file.read_text(encoding="utf-8"))
        executed = []
        for statement in statements:
            executed.append(self.trino.execute(statement.text))
        self.current_run_id = self.trino.scalar("SELECT run_id FROM postgresql.stg.run_context")
        return executed

    def run_release_until(self, mode: str, date: str | None, section_marker: str):
        text = self._parameterized(mode, date)
        statements = split_statements(text)
        executed = []
        for statement in statements:
            executed.append(self.trino.execute(statement.text))
            if section_marker in statement.section:
                break
        self.current_run_id = self.trino.scalar("SELECT run_id FROM postgresql.stg.run_context")
        return executed

    def sample_rows(self, table: str, columns: str, limit: int = 5) -> list[tuple]:
        return self.trino.execute(
            f"SELECT {columns} FROM postgresql.dds.{table} ORDER BY 1 LIMIT {limit}"
        ).rows

    def counts(self) -> dict[str, int]:
        result = {}
        for name in COUNTED:
            result[name] = int(self.trino.scalar(f"SELECT count(*) FROM postgresql.{name}"))
        return result

    def relation_counts(self) -> dict[str, int]:
        pairs = {
            "region": "hub_region", "nation": "hub_nation", "customer": "hub_customer",
            "supplier": "hub_supplier", "part": "hub_part", "partsupp": "lnk_part_supplier",
            "orders": "hub_order", "lineitem": "lnk_lineitem",
        }
        return {name: int(self.trino.scalar(f"SELECT count(*) FROM postgresql.dds.{table}")) for name, table in pairs.items()}

    def dd_sums(self) -> dict[str, str]:
        totalprice = self.trino.scalar(
            "SELECT CAST(sum(totalprice) AS DECIMAL(38,2)) FROM ("
            "SELECT totalprice, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) rn "
            "FROM postgresql.dds.sat_order) WHERE rn=1"
        )
        extendedprice = self.trino.scalar(
            "SELECT CAST(sum(extendedprice) AS DECIMAL(38,2)) FROM ("
            "SELECT extendedprice, row_number() OVER (PARTITION BY parent_hk ORDER BY load_dts DESC) rn "
            "FROM postgresql.dds.sat_lineitem) WHERE rn=1"
        )
        return {"totalprice": totalprice, "extendedprice": extendedprice}

    def reconcile_diff(self) -> dict[str, int]:
        rows = self.trino.execute(
            "SELECT relation, diff_rows FROM postgresql.audit.reconcile_result "
            "WHERE run_id = (SELECT run_id FROM postgresql.stg.run_context) ORDER BY relation"
        ).rows
        return {str(row[0]): int(row[1]) for row in rows}

    def completed(self, run_id: str | None = None) -> int:
        rid = run_id or self.current_run_id
        return int(self.trino.scalar(
            "SELECT count(*) FROM postgresql.audit.run_events "
            f"WHERE run_id = '{rid}' AND event = 'COMPLETED'"
        ))

    def customers_without_orders_dds(self) -> int:
        return int(self.trino.scalar(
            "SELECT count(*) FROM postgresql.dds.hub_customer h WHERE NOT EXISTS ("
            "SELECT 1 FROM postgresql.dds.lnk_order_customer l WHERE l.customer_hk = h.hk)"
        ))

    def snapshot_metadata(self) -> dict[str, int]:
        return {name: int(self.trino.scalar(f"SELECT count(*) FROM postgresql.{name}")) for name in COUNTED}

"""Проверка возможностей стенда и фиксация environment.md."""
from __future__ import annotations

import json
import pathlib
import subprocess
import sys

from lib.env import ROOT, load_env, trino_url
from lib.psql import PsqlClient
from lib.trino import TrinoClient, TrinoError

CONTROL_HASH = "b34a9f8aa6b9e2ad25c42c3afcdf39013a7a329e5cfc4bc22e99f39b89a28393"


def enc(v: str) -> str:
    return f"{len(v.encode('utf-8'))}:{v}"


def control_input() -> str:
    return enc("v1") + enc("tpch.tiny") + enc("hub_order") + enc("100")


def try_sql(trino: TrinoClient, sql: str) -> tuple[bool, str]:
    try:
        result = trino.execute(sql)
        if result.columns:
            header = " | ".join(result.columns)
            rows = "; ".join(" | ".join("" if v is None else str(v) for v in row) for row in result.rows[:5])
            return True, f"{header}\n{rows}"
        return True, "OK"
    except TrinoError as exc:
        return False, exc.message


def main() -> int:
    env = load_env()
    trino = TrinoClient(trino_url(env=env), user=env["TRINO_USER"])
    trino.wait_ready(120)
    pg = PsqlClient(env=env)
    checks: list[tuple[str, bool, str]] = []

    def add(name: str, sql: str) -> None:
        ok, detail = try_sql(trino, sql)
        checks.append((name, ok, detail))

    add("Версия Trino", "SELECT version()")
    add("Каталоги", "SHOW CATALOGS")
    add("TPC-H tiny region", "SELECT count(*) AS regions FROM tpch.tiny.region")
    expression = (
        "lower(to_hex(sha256(to_utf8("
        "CAST(length(to_utf8('v1')) AS varchar) || ':' || 'v1' || "
        "CAST(length(to_utf8('tpch.tiny')) AS varchar) || ':' || 'tpch.tiny' || "
        "CAST(length(to_utf8('hub_order')) AS varchar) || ':' || 'hub_order' || "
        "CAST(length(to_utf8(CAST(100 AS varchar))) AS varchar) || ':' || CAST(100 AS varchar)"
        "))))"
    )
    ok, detail = try_sql(trino, f"SELECT {expression} AS hk")
    checks.append(("Контрольный хеш M3", ok and detail.endswith(CONTROL_HASH), detail))
    add("Длина UTF-8 (кириллица)", "SELECT length(to_utf8('Привет')) AS bytes, length('Привет') AS chars")
    add("Точность времени", "SELECT current_timestamp(6) AS ts, CAST(current_timestamp(6) AS varchar) AS txt")
    add("GREATEST и интервал", "SELECT GREATEST(current_timestamp(6), current_timestamp(6) + INTERVAL '0.000001' SECOND) AS ts")
    add("DECIMAL как строка", "SELECT CAST(CAST(100 AS DECIMAL(18,2)) AS varchar) AS txt, CAST(CAST(0.1 AS DOUBLE) AS DECIMAL(18,2)) AS dec")
    add("DATE как строка", "SELECT CAST(DATE '1995-03-15' AS varchar) AS txt")
    add("TRUNCATE", "CREATE SCHEMA IF NOT EXISTS postgresql.probe")
    add("probe table", "CREATE TABLE IF NOT EXISTS postgresql.probe.t (id BIGINT NOT NULL)")
    ok, detail = try_sql(
        trino,
        "CALL postgresql.system.execute(query => 'DO $$ BEGIN "
        "IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = ''probe_t_pkey'') THEN "
        "ALTER TABLE probe.t ADD CONSTRAINT probe_t_pkey PRIMARY KEY (id); END IF; END $$')",
    )
    checks.append(("system.execute + DO + PK", ok, detail))
    add("system.query", "SELECT * FROM TABLE(postgresql.system.query(query => 'SELECT 1 AS x'))")
    add("insert probe", "INSERT INTO postgresql.probe.t (id) VALUES (1)")
    add("truncate probe", "TRUNCATE TABLE postgresql.probe.t")
    add("drop probe", "DROP TABLE IF EXISTS postgresql.probe.t")
    add("drop probe schema", "DROP SCHEMA IF EXISTS postgresql.probe")
    add("Самочтение целевой таблицы", "SELECT count(*) FROM postgresql.information_schema.tables")

    lines = ["# Проверка стенда", "", f"Trino: `{trino_url(env=env)}`", f"PostgreSQL: `localhost:{env['POSTGRES_PORT']}`", ""]
    lines += ["| Проверка | Статус | Фактический результат |", "|---|---|---|"]
    for name, ok, detail in checks:
        safe = detail.replace("\n", "<br>").replace("|", "\\|")
        lines.append(f"| {name} | {'PASS' if ok else 'FAIL'} | {safe} |")
    lines += ["", "## Образы", ""]
    for image in ("trinodb/trino:484", "postgres:16.16-alpine"):
        try:
            digest = subprocess.check_output(
                ["docker", "image", "inspect", "--format", "{{.Id}}", image], text=True, cwd=str(ROOT)
            ).strip()
        except Exception as exc:  # noqa: BLE001
            digest = f"не найден: {exc}"
        lines.append(f"- `{image}`: `{digest}`")
    out = ROOT / "docs" / "evidence" / "environment.md"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\n".join(f"{'PASS' if ok else 'FAIL'}  {name}: {detail.splitlines()[0] if detail else ''}" for name, ok, detail in checks))
    failed = [name for name, ok, _ in checks if not ok]
    print(f"\nЗаписано: {out.relative_to(ROOT)}; провалено: {len(failed)}")
    print("PostgreSQL ping:", pg.scalar("SELECT 1"))
    return 0 if not failed else 1


if __name__ == "__main__":
    sys.exit(main())

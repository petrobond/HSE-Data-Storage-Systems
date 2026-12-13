"""Генерация проверки схемы до DML из tests/expected_schema.json."""
from __future__ import annotations

import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
EXPECTED = ROOT / "tests" / "expected_schema.json"
OUT = ROOT / "build" / "generated" / "verify_schema.sql"


def q(value: str) -> str:
    return "'" + str(value).replace("'", "''") + "'"


def generate() -> str:
    payload = json.loads(EXPECTED.read_text(encoding="utf-8"))
    rows: list[str] = []
    for table in payload["tables"]:
        for column in table["columns"]:
            rows.append(
                "(" + ", ".join([
                    q(table["schema"]),
                    q(table["name"]),
                    q(column["name"]),
                    q(column["type"]),
                    q("YES" if column["nullable"] else "NO"),
                ]) + ")"
            )
    values = ",\n    ".join(rows)
    return f"""-- Сгенерировано gen_verify_schema.py из tests/expected_schema.json.
-- Сравнивает каталог PostgreSQL с ожидаемой схемой и останавливает скрипт
-- до очистки staging и записи DDS при любом расхождении.
WITH expected AS (
  SELECT * FROM (VALUES
    {values}
  ) AS t(table_schema, table_name, column_name, data_type, is_nullable)
),
actual AS (
  SELECT table_schema, table_name, column_name, data_type, is_nullable
  FROM postgresql.information_schema.columns
  WHERE table_schema IN ('stg', 'dds', 'audit')
),
diff AS (
  SELECT * FROM expected EXCEPT ALL SELECT * FROM actual
  UNION ALL
  SELECT * FROM actual EXCEPT ALL SELECT * FROM expected
)
SELECT CAST(MIN(CASE WHEN cnt = 0 THEN '1' ELSE 'SCHEMA MISMATCH' END) AS BIGINT)
FROM (SELECT count(*) AS cnt FROM diff) t;
"""


def main() -> int:
    if not EXPECTED.exists():
        print(f"FAIL: нет {EXPECTED}", file=sys.stderr)
        return 1
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(generate(), encoding="utf-8")
    print(f"Записано: {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

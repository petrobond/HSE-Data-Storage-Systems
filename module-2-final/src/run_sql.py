"""Исполнение SQL-файла через Trino с подстановкой блока параметров."""
from __future__ import annotations

import argparse
import pathlib
import re
import sys
import time

from lib.env import load_env, trino_url
from lib.sqlsplit import split_statements
from lib.trino import TrinoClient, TrinoError

FULL_RE = re.compile(r"SELECT\s+'FULL'\s*,\s*CAST\(NULL AS DATE\)", re.IGNORECASE)


def apply_parameters(text: str, mode: str, date: str | None) -> str:
    if mode.upper() == "FULL":
        replacement = "SELECT 'FULL', CAST(NULL AS DATE)"
    else:
        if not date:
            raise ValueError("для режима DAY нужна дата")
        replacement = f"SELECT 'DAY', DATE '{date}'"
    if not FULL_RE.search(text):
        raise ValueError("в файле не найден блок параметров 'SELECT ''FULL'', CAST(NULL AS DATE)'")
    return FULL_RE.sub(replacement, text, count=1)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--file", required=True)
    parser.add_argument("--trino-url", default=None)
    parser.add_argument("--mode", default="FULL")
    parser.add_argument("--date", default=None)
    parser.add_argument("--stop-after", type=int, default=None)
    args = parser.parse_args(argv)
    env = load_env()
    url = args.trino_url or trino_url(env=env)
    trino = TrinoClient(url, user=env["TRINO_USER"])
    path = pathlib.Path(args.file)
    text = apply_parameters(path.read_text(encoding="utf-8"), args.mode, args.date)
    statements = split_statements(text)
    started = time.monotonic()
    executed = 0
    for statement in statements:
        if args.stop_after is not None and statement.ordinal > args.stop_after:
            print(f"STOP: после оператора {args.stop_after} (эмуляция сбоя)")
            return 0
        t0 = time.monotonic()
        try:
            result = trino.execute(statement.text)
        except TrinoError as exc:
            print(f"FAIL [{statement.ordinal}] {statement.section}: {exc.message}", file=sys.stderr)
            details = exc.message.replace("'", "''")[:500]
            try:
                trino.execute(
                    "INSERT INTO postgresql.audit.run_events "
                    "(run_id, event, object_name, event_dts, details, load_mode, batch_date) "
                    "SELECT run_id, 'FAILED', 'run', current_timestamp(6), "
                    f"'{details}', load_mode, batch_date "
                    "FROM postgresql.stg.run_context",
                    fetch=False,
                )
            except Exception:  # noqa: BLE001 - журнал может быть ещё не создан
                pass
            return 1
        executed += 1
        rows = len(result.rows) if result.columns else 0
        print(f"OK [{statement.ordinal:03d}] {time.monotonic() - t0:6.2f}s rows={rows} {statement.section}")
    print(f"Готово: операторов {executed}, время {time.monotonic() - started:.2f}s")
    return 0


if __name__ == "__main__":
    sys.exit(main())

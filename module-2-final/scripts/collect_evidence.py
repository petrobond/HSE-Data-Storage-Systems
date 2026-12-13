"""Сборка протокола и кратких свидетельств текущего запуска."""
from __future__ import annotations

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "src"))

from lib.env import ROOT, load_env, trino_url  # noqa: E402
from lib.trino import TrinoClient  # noqa: E402


def main() -> int:
    env = load_env()
    trino = TrinoClient(trino_url(env=env), user=env["TRINO_USER"])
    trino.wait_ready(120)
    run = trino.execute("SELECT run_id, load_mode, batch_date, load_dts FROM postgresql.stg.run_context").rows
    if not run:
        print("FAIL: нет run_context", file=sys.stderr)
        return 2
    run_id, mode, batch_date, load_dts = run[0]
    events = trino.execute(
        "SELECT event, object_name, rows_read, rows_inserted, rows_rejected "
        "FROM postgresql.audit.run_events "
        f"WHERE run_id = '{run_id}' ORDER BY event_dts"
    ).rows
    reconcile = trino.execute(
        "SELECT relation, diff_rows FROM postgresql.audit.reconcile_result "
        f"WHERE run_id = '{run_id}' ORDER BY relation"
    ).rows
    q9 = [row for row in trino.execute_file(ROOT / "sql" / "80_demo" / "10_profit_q9.sql")[-1].result.rows
          if row[0] == "dds"]
    lines = [
        "# Протокол запуска",
        "",
        f"- run_id: `{run_id}`",
        f"- режим: `{mode}`",
        f"- дата: `{batch_date}`",
        f"- время наблюдения: `{load_dts}`",
        "",
        "## События",
        "",
        "| Событие | Объект | Прочитано | Вставлено | Отклонено |",
        "|---|---|---:|---:|---:|",
    ]
    lines += [f"| {e[0]} | {e[1]} | {e[2]} | {e[3]} | {e[4]} |" for e in events]
    lines += ["", "## Сверка", "", "| Отношение | Расхождений |", "|---|---:|"]
    lines += [f"| {r[0]} | {r[1]} |" for r in reconcile]
    lines += ["", "## Q9 (DDS)", "", "| Страна | Год | Прибыль |", "|---|---:|---:|"]
    lines += [f"| {q[1]} | {q[2]} | {q[3]} |" for q in q9]
    out = ROOT / "docs" / "evidence" / "protocol.md"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Записано: {out.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

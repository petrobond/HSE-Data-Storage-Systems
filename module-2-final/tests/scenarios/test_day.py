"""J1-J5: загрузка дня на собранном файле."""
from __future__ import annotations

import pathlib
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import model  # noqa: E402
import reference  # noqa: E402
from framework import Report  # noqa: E402
from scenarios.common import RELEASE, ScenarioEnv  # noqa: E402


def run_day(report: Report, env: ScenarioEnv) -> None:
    profile = model.expected_profile()
    dates = profile["demo_dates"][:2]
    empty = profile["date_stats"]["empty_candidate"]
    env.reset()

    env.run_release("DAY", dates[0])
    report.check("J1", "DAY(d1) завершён", 1, env.completed())
    report.check("J1", "DAY(d1) отношения и зависимости",
                 reference.relation_counts(env.trino, [dates[0]]), env.relation_counts())
    report.check("J1", "DAY(d1) суммы",
                 reference.relation_sums(env.trino, [dates[0]]), env.dd_sums())

    before = env.relation_counts()
    env.run_release("DAY", dates[0])
    report.check("J2", "повтор DAY(d1) не меняет счётчики", before, env.relation_counts())
    report.check("J2", "повтор DAY(d1) завершён", 1, env.completed())
    new_rows = int(env.trino.scalar(
        "SELECT (SELECT count(*) FROM postgresql.dds.hub_order WHERE run_id = "
        "(SELECT run_id FROM postgresql.stg.run_context)) + "
        "(SELECT count(*) FROM postgresql.dds.lnk_lineitem WHERE run_id = "
        "(SELECT run_id FROM postgresql.stg.run_context)) + "
        "(SELECT count(*) FROM postgresql.dds.sat_lineitem WHERE run_id = "
        "(SELECT run_id FROM postgresql.stg.run_context))"
    ))
    report.check("J2", "повтор не вставил строк в hub_order/lnk_lineitem/sat_lineitem", 0, new_rows)

    dates2 = [dates[0], dates[1]]
    env.run_release("DAY", dates[1])
    report.check("J2", "после d1,d1,d2 отношения совпадают с эталоном",
                 reference.relation_counts(env.trino, dates2), env.relation_counts())
    report.check("J2", "reconcile после двух дней", {k: 0 for k in env.reconcile_diff()}, env.reconcile_diff())

    before_empty = env.relation_counts()
    env.run_release("DAY", empty)
    report.check("J3", "пустой день завершён", 1, env.completed())
    report.check("J3", "пустой день не изменил DDS", before_empty, env.relation_counts())

    result = subprocess.run(
        [sys.executable, "src/run_sql.py", "--file", str(RELEASE), "--mode", "DAY"],
        cwd=str(RELEASE.parents[1]), capture_output=True, text=True,
    )
    report.check("J4", "DAY без даты отвергнут до DML", 1, result.returncode)

    env.run_release("FULL")
    report.check("J5", "DAY→FULL совпадает с полным эталоном",
                 reference.relation_counts(env.trino, None), env.relation_counts())
    env.run_release("DAY", dates[0])
    report.check("J5", "FULL→DAY не меняет полную DDS",
                 reference.relation_counts(env.trino, None), env.relation_counts())

    report.check("J5", "накопленные DAY-данные после FULL остаются полными",
                 reference.relation_counts(env.trino, None), env.relation_counts())

"""X1-X2: порядок дней, пропуск, повтор и восстановление после обрыва."""
from __future__ import annotations

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent))
import model  # noqa: E402
import reference  # noqa: E402
from framework import Report  # noqa: E402
from scenarios.common import ScenarioEnv  # noqa: E402


def check_dates(report: Report, env: ScenarioEnv, dates: list[str], test_id: str, name: str) -> None:
    report.check(test_id, name,
                 reference.relation_counts(env.trino, dates), env.relation_counts())


def run_replay(report: Report, env: ScenarioEnv) -> None:
    dates = model.expected_profile()["demo_dates"][:3]
    env.reset()
    env.run_release("DAY", dates[0])
    check_dates(report, env, [dates[0]], "X1", "прямой порядок: первый день")
    env.run_release("DAY", dates[1])
    check_dates(report, env, dates[:2], "X1", "прямой порядок: второй день")
    env.run_release("DAY", dates[2])
    check_dates(report, env, dates, "X1", "прямой порядок: третий день")

    env.reset()
    for d in reversed(dates):
        env.run_release("DAY", d)
    check_dates(report, env, dates, "X1", "обратный порядок дней")

    env.reset()
    env.run_release("DAY", dates[0])
    env.run_release("DAY", dates[2])
    env.run_release("DAY", dates[1])
    check_dates(report, env, dates, "X1", "пропуск и дозагрузка")
    env.run_release("DAY", dates[1])
    check_dates(report, env, dates, "X1", "повтор после дозагрузки")

    for marker, label in [
        ("90_audit_hubs.sql", "после хабов"),
        ("90_audit_links.sql", "после линков"),
        ("15_sat_partsupp.sql", "в середине сателлитов"),
    ]:
        env.reset()
        env.run_release_until("DAY", dates[0], marker)
        partial_run = env.current_run_id
        partial_completed = env.completed(partial_run)
        before = env.sample_rows("hub_order", "hk, load_dts, run_id")
        report.check("X2", f"обрыв {label}: нет COMPLETED", 0, partial_completed)
        env.run_release("DAY", dates[0])
        after = env.sample_rows("hub_order", "hk, load_dts, run_id")
        report.check("X2", f"восстановление {label}: COMPLETED", 1, env.completed())
        report.check("X2", f"восстановление {label}: данные совпали",
                     reference.relation_counts(env.trino, [dates[0]]), env.relation_counts())
        report.check("X2", f"восстановление {label}: старые строки не заменены", before, after)

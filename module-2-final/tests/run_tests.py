"""Оркестратор испытаний модуля 2."""
from __future__ import annotations

import argparse
import pathlib
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tests"))
sys.path.insert(0, str(ROOT / "src"))

import framework  # noqa: E402
from scenarios.common import ScenarioEnv  # noqa: E402
from scenarios.test_day import run_day  # noqa: E402
from scenarios.test_full import run_full  # noqa: E402
from scenarios.test_history import run_history  # noqa: E402
from scenarios.test_mutations import run_mutations  # noqa: E402
from scenarios.test_negative import run_negative  # noqa: E402
from scenarios.test_release import run_release  # noqa: E402
from scenarios.test_replay import run_replay  # noqa: E402
from lib.psql import PsqlClient  # noqa: E402


def run_full_suite(report, env: ScenarioEnv, rerun: bool) -> None:
    env.reset()
    env.run_release("FULL")
    run_full(report, env)
    if rerun:
        before = env.counts()
        env.run_release("FULL")
        after = env.counts()
        expected = dict(before)
        report.check("F3", "повтор FULL не изменил число строк", expected, after)
        new_rows = int(env.trino.scalar(
            "SELECT (SELECT count(*) FROM postgresql.dds.hub_order WHERE run_id = "
            "(SELECT run_id FROM postgresql.stg.run_context)) + "
            "(SELECT count(*) FROM postgresql.dds.lnk_lineitem WHERE run_id = "
            "(SELECT run_id FROM postgresql.stg.run_context)) + "
            "(SELECT count(*) FROM postgresql.dds.sat_lineitem WHERE run_id = "
            "(SELECT run_id FROM postgresql.stg.run_context))"
        ))
        report.check("F3", "повтор FULL не вставил строк", 0, new_rows)
        report.check("F3", "новый запуск отмечен COMPLETED", 1, env.completed())


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--suite", default="full",
                        choices=("full", "day", "replay", "history", "mutations", "negative", "plans", "release", "all"))
    parser.add_argument("--date", default=None)
    parser.add_argument("--trino-url", default=None)
    parser.add_argument("--history-url", default=None)
    parser.add_argument("--rerun", action="store_true", help="выполнить F3 повторным FULL")
    args = parser.parse_args(argv)
    report = framework.Report()
    started = time.monotonic()
    try:
        env = ScenarioEnv(trino_url_override=args.trino_url)
        if args.suite in ("full", "all"):
            run_full_suite(report, env, args.rerun or args.suite == "all")
        if args.suite in ("day", "all"):
            run_day(report, env)
        if args.suite == "replay":
            run_replay(report, env)
        if args.suite == "history":
            hist_env = ScenarioEnv(history=True, db="hist_target", trino_url_override=args.history_url)
            run_history(report, hist_env, PsqlClient(db="hist_source", env=hist_env.env))
        if args.suite == "negative":
            hist_env = ScenarioEnv(history=True, db="hist_target", trino_url_override=args.history_url)
            run_negative(report, hist_env, PsqlClient(db="hist_source", env=hist_env.env))
        if args.suite == "mutations":
            run_mutations(report, env)
        if args.suite == "plans":
            print("X6 отложен: нет измерения планов", file=sys.stderr)
        if args.suite == "release":
            run_release(report)
    except Exception as exc:  # noqa: BLE001
        report.add(framework.TestResult("ENV", "инфраструктурная ошибка", "", str(exc), "FAIL", time.monotonic() - started))
    md = ROOT / "docs" / "evidence" / "tests_report.md"
    js = ROOT / "docs" / "evidence" / "tests_report.json"
    report.write(md, js)
    print(f"Проверок: {len(report.results)}, провалено: {report.failed()}; отчёт: {md.relative_to(ROOT)}")
    for result in report.results:
        if result.status != "PASS":
            print(f"  {result.test_id} {result.name}: {result.actual}")
    return 0 if report.failed() == 0 else 1


if __name__ == "__main__":
    sys.exit(main())

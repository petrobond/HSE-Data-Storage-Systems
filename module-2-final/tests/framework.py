"""Минимальный отчёт о проверках в стиле ACCEPTANCE §5."""
from __future__ import annotations

import json
import time
from dataclasses import dataclass, field


@dataclass
class TestResult:
    test_id: str
    name: str
    expected: str = ""
    actual: str = ""
    status: str = "PASS"
    duration: float = 0.0
    samples: list[str] = field(default_factory=list)


class Report:
    def __init__(self) -> None:
        self.results: list[TestResult] = []

    def add(self, result: TestResult) -> None:
        self.results.append(result)

    def check(self, test_id: str, name: str, expected, actual, samples: list[str] | None = None) -> bool:
        ok = expected == actual
        self.add(TestResult(test_id, name, str(expected), str(actual), "PASS" if ok else "FAIL", 0.0, samples or []))
        return ok

    def run(self, test_id: str, name: str, fn) -> bool:
        started = time.monotonic()
        try:
            expected, actual, samples = fn()
            status = "PASS" if expected == actual else "FAIL"
            result = TestResult(test_id, name, str(expected), str(actual), status, time.monotonic() - started, samples or [])
        except Exception as exc:  # noqa: BLE001 - любой сбой теста фиксируется как FAIL
            result = TestResult(test_id, name, "PASS", f"ERROR: {exc}", "FAIL", time.monotonic() - started)
        self.add(result)
        return result.status == "PASS"

    def failed(self) -> int:
        return sum(1 for result in self.results if result.status != "PASS")

    def write(self, md_path, json_path) -> None:
        lines = ["# Протокол испытаний", "", "| ID | Проверка | Ожидаемое | Фактическое | Статус | Сек. |", "|---|---|---|---|---|---|"]
        for r in self.results:
            safe = lambda value: str(value).replace("|", "\\|").replace("\n", "<br>")
            lines.append(f"| {r.test_id} | {safe(r.name)} | {safe(r.expected)} | {safe(r.actual)} | {r.status} | {r.duration:.2f} |")
            for sample in r.samples[:5]:
                lines.append(f"|  | пример расхождения |  | {safe(sample)} |  |  |")
        lines += ["", f"Итого: {len(self.results)}, провалено: {self.failed()}", ""]
        md_path.parent.mkdir(parents=True, exist_ok=True)
        md_path.write_text("\n".join(lines), encoding="utf-8")
        json_path.write_text(
            json.dumps([r.__dict__ for r in self.results], ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )

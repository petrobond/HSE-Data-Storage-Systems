"""Детерминированная сборка единого SQL-файла из sql/."""
from __future__ import annotations

import argparse
import hashlib
import pathlib
import re
import sys
from dataclasses import dataclass

ROOT = pathlib.Path(__file__).resolve().parents[1]
VERSION = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
ORDER = ROOT / "sql" / "build_order.txt"
GENERATED = ROOT / "build" / "generated"
DEFAULT_OUT = ROOT / "dist" / "Бондарев_Петр_Итоговое_ДЗ_модуль_2_DDS_Data_Vault_Trino.sql"
FULL_RE = re.compile(r"SELECT\s+'FULL'\s*,\s*CAST\(NULL AS DATE\)", re.IGNORECASE)
FORBIDDEN = ("psql", "docker", "localhost", "password", "/users/", "drop schema dds")


@dataclass
class BuildConfig:
    mode: str = "FULL"
    date: str | None = None
    catalog: str = "postgresql"
    constraints: str = "physical"
    out: pathlib.Path = DEFAULT_OUT

    def validate(self) -> None:
        self.mode = self.mode.upper()
        if self.mode not in ("FULL", "DAY"):
            raise ValueError("режим должен быть FULL или DAY")
        if self.mode == "FULL":
            self.date = None
        elif not self.date:
            raise ValueError("для DAY нужна дата")
        else:
            import datetime as dt

            dt.date.fromisoformat(self.date)
        if self.constraints not in ("physical", "logical"):
            raise ValueError("ограничения: physical или logical")


def apply_parameters(text: str, mode: str, date: str | None) -> str:
    if mode == "FULL":
        replacement = "SELECT 'FULL', CAST(NULL AS DATE)"
    else:
        replacement = f"SELECT 'DAY', DATE '{date}'"
    if not FULL_RE.search(text):
        raise ValueError("в sql/20_batch/10_parameters.sql не найден блок FULL")
    return FULL_RE.sub(replacement, text, count=1)


def collect_parts(cfg: BuildConfig) -> list[tuple[str, str]]:
    parts: list[tuple[str, str]] = []
    for raw in ORDER.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if line.startswith("@generated/"):
            path = GENERATED / line.removeprefix("@generated/")
            label = line
        else:
            path = ROOT / line
            label = line
        if cfg.constraints == "logical" and line == "sql/10_ddl/70_dds_constraints.sql":
            continue
        if not path.exists():
            raise FileNotFoundError(f"нет части сборки: {path}")
        text = path.read_text(encoding="utf-8")
        if cfg.constraints == "logical" and line == "sql/70_checks/40_constraints.sql":
            text = "SELECT 'LOGICAL CONSTRAINTS MODE' AS constraints_mode;\n"
        parts.append((label, text))
    return parts


def render_part(section: str, text: str) -> str:
    body = text.replace("\r\n", "\n").replace("\r", "\n").strip("\n").rstrip()
    if not body.endswith(";"):
        body += ";"
    return f"-- ==== {section} ====\n{body}\n"


def render_header(cfg: BuildConfig) -> str:
    date = cfg.date or "NULL"
    return f"""-- ============================================================================
-- DDS/Data Vault на Trino и PostgreSQL · итоговое ДЗ модуля 2
-- Версия: {VERSION}
-- Источник: tpch.tiny (TPC-H 3.0.1, схема tiny)
-- Каталог PostgreSQL: {cfg.catalog}; схемы: stg, dds, audit
-- Режим запуска: {cfg.mode}; дата: {date}; ограничения: {cfg.constraints}
-- Модель: 6 хабов, 6 линков, 8 сателлитов; 20 таблиц DDS; 61 исходное поле
-- Сборка: scripts/build_sql.py; внешние файлы и шаблоны не нужны
-- Проверки: 10_counts.sql, 20_reconcile.sql, 40_constraints.sql, Q9, история, трассировка
-- Порядок: preflight -> DDL -> параметры -> staging -> DDS -> проверки -> демо
-- Параметры: единственный блок в разделе 20_batch/10_parameters.sql
-- В SQL-клиенте выполняйте скрипт целиком с остановкой при первой ошибке.
-- ============================================================================
"""


def guard_forbidden(text: str) -> list[str]:
    low = text.lower()
    return [token for token in FORBIDDEN if token in low]


def build_text(cfg: BuildConfig) -> str:
    cfg.validate()
    parts = collect_parts(cfg)
    body = render_header(cfg) + "\n".join(render_part(section, text) for section, text in parts)
    body = apply_parameters(body, cfg.mode, cfg.date)
    if cfg.catalog != "postgresql":
        body = body.replace("postgresql.", cfg.catalog + ".")
    problems = guard_forbidden(body)
    if problems:
        raise ValueError("запрещённые токены в сборке: " + ", ".join(problems))
    if not body.endswith("\n"):
        body += "\n"
    return body


def sha256_file(path: pathlib.Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def write_release(text: str, out: pathlib.Path) -> str:
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(text, encoding="utf-8", newline="\n")
    digest = hashlib.sha256(text.encode("utf-8")).hexdigest()
    (out.parent / (out.name + ".sha256")).write_text(f"{digest}  {out.name}\n", encoding="utf-8")
    return digest


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", default="FULL")
    parser.add_argument("--date", default=None)
    parser.add_argument("--catalog", default="postgresql")
    parser.add_argument("--constraints", default="physical", choices=("physical", "logical"))
    parser.add_argument("--out", default=str(DEFAULT_OUT))
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args(argv)
    cfg = BuildConfig(mode=args.mode, date=args.date, catalog=args.catalog,
                      constraints=args.constraints, out=pathlib.Path(args.out))
    try:
        text = build_text(cfg)
    except (ValueError, FileNotFoundError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1
    if args.check:
        if not cfg.out.exists():
            print(f"FAIL: нет файла {cfg.out}", file=sys.stderr)
            return 1
        current = cfg.out.read_text(encoding="utf-8")
        if current != text:
            print(f"FAIL: {cfg.out} не совпадает с пересборкой", file=sys.stderr)
            return 1
        print(f"OK: SHA-256 {sha256_file(cfg.out)}")
        return 0
    digest = write_release(text, cfg.out)
    print(f"Записано: {cfg.out}")
    print(f"SHA-256: {digest}")
    return 0


if __name__ == "__main__":
    sys.exit(main())


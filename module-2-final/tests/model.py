"""Загрузка зафиксированной модели и ожидаемой схемы."""
from __future__ import annotations

import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[1]
EXPECTED_SCHEMA = ROOT / "tests" / "expected_schema.json"
EXPECTED_PROFILE = ROOT / "tests" / "expected_profile.json"


def expected_schema() -> dict:
    return json.loads(EXPECTED_SCHEMA.read_text(encoding="utf-8"))


def expected_profile() -> dict:
    return json.loads(EXPECTED_PROFILE.read_text(encoding="utf-8"))


def field_count() -> int:
    return len(expected_schema()["field_map"])


def expected_constraint_count() -> int:
    return sum(len(table["constraints"]) for table in expected_schema()["tables"] if table["schema"] == "dds")


def dds_table_names() -> list[str]:
    return [table["name"] for table in expected_schema()["tables"] if table["schema"] == "dds"]

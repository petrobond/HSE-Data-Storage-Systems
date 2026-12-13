"""Проверка сдаваемого SQL: UTF-8, запрещённые токены, обязательные разделы, SHA-256."""
from __future__ import annotations

import hashlib
import pathlib
import sys

FORBIDDEN = ("psql", "docker", "localhost", "password", "/users/", "drop schema dds")
REQUIRED = (
    "DDS/Data Vault",
    "20_batch/10_parameters.sql",
    "20_reconcile.sql",
    "COMPLETED",
    "dds.hub_region",
    "dds.sat_lineitem",
    "tpch.tiny",
)


def check(path: pathlib.Path) -> list[str]:
    errors: list[str] = []
    if not path.exists():
        return [f"нет файла {path}"]
    if not path.name.endswith(".sql"):
        errors.append("расширение не .sql")
    if "Бондарев_Петр" not in path.name or "модуль_2" not in path.name:
        errors.append("в имени нет фамилии/имени или номера модуля")
    raw = path.read_bytes()
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        return errors + [f"не UTF-8: {exc}"]
    if b"\r" in raw:
        errors.append("есть CR; требуется LF")
    low = text.lower()
    for token in FORBIDDEN:
        if token in low:
            errors.append(f"запрещённый токен: {token}")
    for marker in REQUIRED:
        if marker not in text:
            errors.append(f"нет обязательного раздела: {marker}")
    sha_file = path.parent / (path.name + ".sha256")
    if not sha_file.exists():
        errors.append("нет файла .sha256")
    else:
        expected = sha_file.read_text(encoding="utf-8").split()[0]
        actual = hashlib.sha256(raw).hexdigest()
        if expected != actual:
            errors.append(f"SHA-256 не совпадает: {expected} != {actual}")
    return errors


def main(argv: list[str] | None = None) -> int:
    target = pathlib.Path(argv[0]) if argv else pathlib.Path(
        "dist/Бондарев_Петр_Итоговое_ДЗ_модуль_2_DDS_Data_Vault_Trino.sql"
    )
    errors = check(target)
    if errors:
        for error in errors:
            print(f"FAIL: {error}", file=sys.stderr)
        return 1
    print(f"OK: {target}; SHA-256 {hashlib.sha256(target.read_bytes()).hexdigest()}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

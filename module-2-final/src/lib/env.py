"""Загрузка простого KEY=VALUE .env без внешних зависимостей."""

from __future__ import annotations

import pathlib

ROOT = pathlib.Path(__file__).resolve().parents[2]
ENV_FILE = ROOT / ".env"

DEFAULTS: dict[str, str] = {
    "TRINO_PORT": "8080",
    "TRINO_HISTORY_PORT": "8081",
    "TRINO_USER": "guest",
    "POSTGRES_PORT": "15432",
    "POSTGRES_USER": "trino",
    "POSTGRES_PASSWORD": "trino",
    "POSTGRES_DB": "warehouse",
}


def load_env(path: pathlib.Path | str | None = None) -> dict[str, str]:
    """Читает .env, добавляя значения по умолчанию для локального стенда."""
    values = dict(DEFAULTS)
    p = pathlib.Path(path) if path else ENV_FILE
    if not p.exists():
        return values
    for line in p.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip()
    return values


def trino_url(history: bool = False, env: dict[str, str] | None = None) -> str:
    env = env or load_env()
    port = env["TRINO_HISTORY_PORT"] if history else env["TRINO_PORT"]
    return f"http://localhost:{port}"


def pg_port(env: dict[str, str] | None = None) -> str:
    return (env or load_env())["POSTGRES_PORT"]

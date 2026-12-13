"""Независимая реализация M3 на hashlib для проверки SQL-хешей."""
from __future__ import annotations

import datetime as dt
import hashlib
from decimal import Decimal, ROUND_HALF_UP

SNAPSHOT = "tpch.tiny"
FORMAT = "v1"


def canon(v) -> str:
    if isinstance(v, Decimal):
        return format(v.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP), "f")
    if isinstance(v, dt.date):
        return v.isoformat()
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, float):
        return format(Decimal(str(v)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP), "f")
    return str(v)


def enc(v, *, allow_null: bool = False) -> str:
    if v is None:
        if allow_null:
            return "N;"
        raise ValueError("NULL в ключе")
    text = canon(v)
    return f"{len(text.encode('utf-8'))}:{text}"


def digest(parts: list[str]) -> str:
    return hashlib.sha256("".join(parts).encode("utf-8")).hexdigest()


def hk(entity: str, values: list) -> str:
    parts = [enc(FORMAT), enc(SNAPSHOT), enc(entity)] + [enc(v) for v in values]
    return digest(parts)


def hub_hk(hub: str, bk: list) -> str:
    return hk(hub, bk)


def link_hk(link: str, values: list) -> str:
    return hk(link, values)


def hashdiff(sat: str, fields: list) -> str:
    return digest([enc(FORMAT), enc(sat)] + [enc(v, allow_null=True) for v in fields])
